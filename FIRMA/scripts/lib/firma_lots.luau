-- Firma. Ledger for loose inventory. Base quantity keys are authoritative;
-- an old save or an interrupted flush imports its measured total once.
local Lots={
    -- Tuning for confirmed loose purchases only. Packaged native items have no
    -- stable lot IDs and keep the inventory's previous behavior.
    minQuality=85,maxQuality=100,
    production={PURE=100,GOOD=90,LOW=65},
}
function Lots.purchase()
    return math.random(Lots.minQuality,Lots.maxQuality)
end
function Lots.estimate(threshold,count)
    if threshold and count<threshold then
        return " "..Lots.minQuality.."-"..Lots.maxQuality.."%"
    end
    return ""
end
function Lots.new(get,set,drugs,grams)
    local L={held={},homes={},news=true,homesDirty=true}
    local function read(key)
        local ok,value=pcall(get,key)
        if ok then return value end
        return nil
    end
    local function write(key,v)
        pcall(set,key,v)
    end
    local serial=tonumber(read("firma_serial")) or 0
    local function nextId()
        serial+=1
        write("firma_serial",serial)
        return serial
    end
    local function entry(n,pure,source,cost,id)
        return {id=id or nextId(),n=n,pure=pure,source=source or "Entrada",cost=cost}
    end
    local function add(a,x)
        -- Fold only at the persistence limit, keeping quantity, purity and cost.
        if #a>=48 then
            local y=table.remove(a,1)
            local z=a[1]
            z.n+=y.n
            z.pure+=y.pure
            z.cost=y.cost and z.cost and y.cost+z.cost or nil
            z.source="Agrupado"
        end
        table.insert(a,x)
    end
    local function measure(a)
        local n,p=0,0
        for _,r in a do n+=r.n; p+=r.pure end
        return n,p
    end
    local function key(i,prefix) return (prefix or "")..drugs[i].name end
    local function save(a,i,prefix)
        local out={}
        for _,r in a do
            table.insert(out,string.format("%d,%d,%.7f,%s,%s",r.id,r.n,r.pure,r.source,r.cost and string.format("%.5f",r.cost) or "?"))
        end
        local n,real=measure(a)
        write("firma_l1_"..key(i,prefix),table.concat(out,";"))
        write((prefix or "").."real_"..drugs[i].name,string.format("%.7f",real))
        if prefix then L.homesDirty=true else L.news=true end
    end
    local function load(i,n,prefix)
        local a={}
        local data=read("firma_l1_"..key(i,prefix))
        for id,qty,p,src,cost in tostring(data):gmatch("(%d+),(%d+),([%d.]+),(%a+),([%d.?]+)") do
            local v,q=tonumber(p),tonumber(qty)
            if v and q>0 and v<=q then
                serial=math.max(serial,tonumber(id))
                add(a,entry(q,v,src,tonumber(cost),tonumber(id)))
            end
        end
        if measure(a)~=n then
            a={}
            if n>0 then
                local real=tonumber(read((prefix or "").."real_"..drugs[i].name)) or n
                add(a,entry(n,math.clamp(real,0,n),"Anterior"))
            end
            save(a,i,prefix)
        end
        return a
    end
    local function home(i,prefix,n)
        local k=key(i,prefix)
        if not L.homes[k] or measure(L.homes[k])~=n then L.homes[k]=load(i,n,prefix) end
        return L.homes[k]
    end
    local function byId(a,b) return a.id<b.id end
    local function take(a,n,to)
        while n>0 and #a>0 do
            local r=a[1]
            if n>=r.n then
                table.remove(a,1)
                if to then add(to,r) end
                n-=r.n
            else
                local pure=r.pure*n/r.n
                local cost=r.cost and r.cost*n/r.n
                if to then add(to,entry(n,pure,r.source,cost)) end
                r.n-=n
                r.pure-=pure
                if cost then r.cost-=cost end
                break
            end
        end
    end
    local history={}
    local function fifo(list,n)
        local total=0
        for _,r in ipairs(list) do
            if n<=0 then break end
            if not r.cost or r.n<=0 then return nil end
            local q=math.min(n,r.n)
            total+=r.cost*q/r.n
            n-=q
        end
        if n==0 then return total end
    end
    function L.quote(i,n) return fifo(L.held[i] or {},n) end
    function L.start()
        history={}
        for r in tostring(read("firma_recent_v1") or ""):gmatch("[^;]+") do
            if #history<12 and #r<160 and r:match("^%d+|") then table.insert(history,r) end
        end
        for i in drugs do L.held[i]=load(i,grams[i]) end
        write("firma_serial",serial)
    end
    function L.sync(i,src,cost,quality)
        local a=L.held[i]
        local n=measure(a)
        local diff=grams[i]-n
        if diff<0 then
            take(a,-diff)
        elseif diff>0 then
            if src=="cut" and n>0 then
                -- A change made to the whole stack distributes its gain without
                -- replacing the quality or the acquisition cost of earlier lots.
                local seen,done=0,0
                for _,r in a do
                    seen+=r.n
                    local to=math.floor(seen*diff/n+0.5)
                    r.n+=to-done
                    done=to
                end
            else
                add(a,entry(diff,src=="cut" and 0 or diff*math.clamp(quality or 100,0,100)/100,src=="cut" and "Alterado" or src,cost))
            end
        else return end
        if diff>0 and src~="cut" then
            local r=a[#a]
            table.insert(history,1,table.concat({r.id,drugs[i].name,diff,r.source,r.cost and string.format("%.2f",r.cost) or "?"},"|"))
            if #history>12 then table.remove(history) end
            write("firma_recent_v1",table.concat(history,";"))
        end
        save(a,i)
    end
    function L.move(i,prefix,old,n,store)
        local h=home(i,prefix,old)
        if store then take(L.held[i],n,h) else take(h,n,L.held[i]) end
        table.sort(store and h or L.held[i],byId)
        save(h,i,prefix)
        save(L.held[i],i)
    end
    -- Move FIFO lots directly between houses, or return the measured sale
    -- quality. Personal stock must never pass through either operation.
    function L.relocate(i,prefix,old,n,destination,other)
        local from=home(i,prefix,old)
        local to=destination and home(i,destination,other)
        local cost=fifo(from,n)
        local _,before=measure(from)
        take(from,n,to)
        local _,after=measure(from)
        save(from,i,prefix)
        if to then
            table.sort(to,byId)
            save(to,i,destination)
        end
        return before-after,cost
    end
    function L.deposit(i,prefix,old,n,pure)
        local a=home(i,prefix,old)
        add(a,entry(n,pure,"Producao"))
        save(a,i,prefix)
    end
    function L.lose(i,prefix,old,n)
        if n<=0 then return end
        local a=home(i,prefix,old)
        take(a,n)
        save(a,i,prefix)
    end
    function L.suspend(i)
        local a=L.held[i]
        L.held[i]={}
        save(L.held[i],i)
        return a
    end
    function L.restore(i,list)
        for _,r in list do add(L.held[i],r) end
        table.sort(L.held[i],byId)
        save(L.held[i],i)
    end
    function L.pct(i)
        local n,p=measure(L.held[i])
        return n>0 and math.clamp(math.floor(100*p/n+0.5),0,100) or 100
    end
    function L.report(emit)
        if not L.news then return end
        L.news=false
        local out={}
        for i,d in drugs do
            local fifo={}
            for _,r in L.held[i] do
                table.insert(fifo,string.format("%d,%.7f",r.n,r.pure))
                table.insert(out,{id=r.id,name=d.name,r=r})
            end
            emit("firma_fifo",d.name.."|"..table.concat(fifo,";"))
        end
        table.sort(out,byId)
        local rows={}
        for j=1,math.min(40,#out) do
            local x=out[j]
            local r=x.r
            rows[j]=string.format("%d|%s|%d|%d|%s|%s",r.id,x.name,r.n,math.floor(100*r.pure/r.n+0.5),r.source,r.cost and string.format("%.2f",r.cost) or "?")
        end
        emit("firma_lots",table.concat(rows,";"))
        emit("firma_history",table.concat(history,";"))
    end
    function L.stock(emit,stored)
        if not L.homesDirty then return end
        L.homesDirty=false
        local homes,costs={},{}
        for h=101,123 do
            local t={}
            local prefix="kept"..h.."_"
            for i,d in drugs do
                t[i]=stored(prefix,d)
                if t[i]>0 then
                    local known,basis=0,0
                    for _,lot in ipairs(home(i,prefix,t[i])) do
                        if lot.cost then known+=lot.n;basis+=lot.cost end
                    end
                    table.insert(costs,table.concat({string.char(h-4),i,known,math.round(basis*100)},"|"))
                end
            end
            table.insert(homes,h.."|"..table.concat(t,","))
        end
        emit("firma_home_stock",table.concat(homes,";"))
        emit("firma_asset_costs",table.concat(costs,";"))
    end
    return L
end
function Lots.quote(text,qty,default)
    if not text or not qty or qty<1 then return default end
    local n,p=0,0
    for count,pure in text:gmatch("(%d+),([%d.]+)") do
        local q,v=tonumber(count),tonumber(pure)
        if not v or q<1 or v>q then return default end
        local take=math.min(q,qty-n)
        p+=take*v/q
        n+=take
        if n==qty then return math.clamp(math.floor(100*p/n+0.5),0,100) end
    end
    return default
end
return Lots
