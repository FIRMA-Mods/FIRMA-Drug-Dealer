-- Inventory, wallet and producer bridges. Each script owns its normal save.
local Ops={}
-- Same base unit amounts as drug_orders, before retail and condition modifiers.
Ops.prices={Weed=10,Cocaine=80,Acid=10,Crystal=30,MDMA=60,Shrooms=9,Percocets=30,
    ["Purple Drank"]=200,["THC Vapes"]=30,Steroids=50,Crack=90}
local function house(k)
    if type(k)=="string" and k:match("^[a-w]$") then return 100+string.byte(k)-96 end
end
local function prefix(k) return "kept"..house(k).."_" end
local function requests(host,allowed,perform)
    local past,order={},{}
    host.events.on("firma_biz_request",function(s)
        if type(s)~="string" then return end
        local f=string.split(s,"|")
        local id,action,k,n=f[1],f[2],f[3],tonumber(f[4])
        if not allowed[action] or #id<1 or #id>96 then return end
        local function send(result)
            pcall(host.events.emit,"firma_biz_response",id.."|"..result)
        end
        if past[id]~=nil then
            if past[id] then send(past[id]) end
            return
        end
        past[id]=false
        local function done(value)
            if past[id]~=false then return end
            local result=tostring(value)
            past[id]=result
            table.insert(order,id)
            if #order>128 then past[table.remove(order,1)]=nil end
            send(result)
        end
        if not n or n%1~=0 or n<=0 or n>100000000 then
            done((action=="sell" or action=="move") and "0|0" or "0")
            return
        end
        perform(action,k,n,f[5],done,f[6],f[7],f[8],f[9])
    end)
end
function Ops.money(host)
    local m={}
    requests(host,{charge=true,payout=true},function(action,k,n,_,done)
        if action=="payout" then
            -- Same persistent wallet overflow queue as a corner collection.
            local ok,heard=pcall(host.events.emit,"drug_aside",tostring(n))
            done(ok and type(heard)=="number" and heard>0 and 1 or 0)
        elseif m.amount then done(0)
        else m.amount,m.done=n,done end
    end)
    function m.take()
        local n,done=m.amount,m.done
        m.amount,m.done=nil,nil
        return n,done
    end
    return m
end
-- Reserve one FIFO slice for a trip. A retry with the same sequence only
-- resubmits the delivery. If the destination declines, restore the slice.
local function routeInventory(host,a,owned,indices,write)
    local cache={}
    local function key(k) return "firma_driver_v1_"..k end
    local function bag(k) return "firma_transit_"..k.."_" end
    local function report(k,r)
        pcall(host.events.emit,"firma_route_result",table.concat({"R"..k..r.seq,r.status,r.name,r.qty},"|"))
    end
    local function flush()
        if a.flush then a.flush(true) end
    end
    local function save(k,r)
        local text=table.concat({r.seq,r.status,r.to,r.name,r.qty,r.pure,r.before},"|")
        if a.set(key(k),text)==false then return false end
        flush()
        cache[k]=r
        return true
    end
    local function read(k)
        if cache[k] then return cache[k] end
        if not a.get then return nil end
        local ok,raw=pcall(a.get,key(k))
        if not ok then return false end
        if not raw or raw=="" then return nil end
        if type(raw)~="string" then return false end
        local f=string.split(raw,"|")
        local seq,qty,pure,before=tonumber(f[1]),tonumber(f[5]),tonumber(f[6]),tonumber(f[7])
        if #f~=7 or not seq or not qty or not pure or not before or qty<0 or qty>10000 or
           (qty>0 and not indices[f[4]]) then return false end
        local r={seq=seq,status=f[2],to=f[3],name=f[4],qty=qty,pure=pure,before=before}
        cache[k]=r
        return r
    end
    local function complete(k,r,status)
        r.status=status
        if save(k,r) then report(k,r) end
    end
    local function rollback(k,r)
        local i=indices[r.name]
        local current=a.stored(prefix(k),a.drugs[i])
        if r.status~="returning" then
            r.before,r.status=current,"returning"
            if not save(k,r) then return end
        end
        if current==r.before then
            a.lots.relocate(i,bag(k),r.qty,r.qty,prefix(k),current)
            write(k,i,current+r.qty)
        elseif current~=r.before+r.qty then return end
        complete(k,r,"refused")
    end
    host.events.on("firma_point_receipt",function(s)
        if type(s)~="string" then return end
        local k,num,ok=s:match("^R([a-w])(%d+)|([01])$")
        if not k then return end
        local r=read(k)
        if not r or r.status~="held" or r.seq~=tonumber(num) then return end
        if ok=="1" then
            a.lots.lose(indices[r.name],bag(k),r.qty,r.qty)
            complete(k,r,"ok")
        elseif owned[k] then rollback(k,r) end
    end)
    host.events.on("firma_route_request",function(data)
        if type(data)~="string" then return end
        local k,num,to,amount,product,minimum=data:match("^R([a-w])(%d+)|([^|;]+)|(%d+)|([^|;]+)|(%d+)$")
        if not k then
            k,num,to,amount,product=data:match("^R([a-w])(%d+)|([^|;]+)|(%d+)|([^|;]+)$")
        end
        local floor=tonumber(minimum) or 0
        if floor>10000 then return end
        local seq,limit=tonumber(num),tonumber(amount)
        if not k or not owned[k] or #num>12 or limit<1 or limit>10000 then return end
        local r=read(k)
        if r==false or (r and r.seq>seq) then return end
        if not r or r.seq~=seq then
            if r and (r.status=="held" or r.status=="prep" or r.status=="returning") then return end
            local reserved=false
            r={seq=seq,status="prep",to=to,name="",qty=0,pure=0,before=0}
            for _,d in ipairs(a.drugs) do
                if not Ops.prices[d.name] or (product~="Auto" and d.name~=product) then continue end
                local stock=a.stored(prefix(k),d)
                if stock>0 and stock<=floor then reserved=true end
                if stock>floor then
                    r.name,r.qty,r.before=d.name,math.min(limit,stock-floor),stock
                    break
                end
            end
            if r.qty==0 then complete(k,r,reserved and "reserved" or "empty");return end
            if not save(k,r) then return end
        end
        if r.to~=to then return end
        if r.status=="returning" then rollback(k,r);return end
        if r.status=="prep" then
            local i=indices[r.name]
            local current=a.stored(prefix(k),a.drugs[i])
            if current==r.before then
                r.pure,r.cost=a.lots.relocate(i,prefix(k),current,r.qty,bag(k),0)
                write(k,i,current-r.qty)
            elseif current==r.before-r.qty and a.get then
                r.pure=tonumber(a.get(bag(k).."real_"..r.name))
                if not r.pure then return end
            else return end
            r.status="held"
            r.pure=math.clamp(r.pure,0,r.qty)
            if not save(k,r) then return end
        end
        if r.status~="held" then report(k,r);return end
        local msg=table.concat({"R"..k..seq,to,r.name,r.qty,string.format("%.7f",r.pure),r.cost or "?"},"|")
        pcall(host.events.emit,"firma_point_delivery",msg)
    end)
    return function(k)
        if not house(k) then return end
        local r=read(k)
        if r and (r.status=="held" or r.status=="returning" or r.status=="prep") then
            a.lots.lose(indices[r.name],bag(k),r.qty,r.qty)
            complete(k,r,"lost")
        end
    end
end
function Ops.inventory(host,a)
    -- The rack expands incoming shipments. Existing goods and withdrawals stay untouched.
    local capacities={}
    host.events.on("firma_capacity",function(data)
        local k,n=tostring(data):match("^([a-w])|(%d+)$")
        if k and (n=="5000" or n=="10000" or n=="15000" or n=="20000" or n=="25000") then capacities[k]=tonumber(n) end
    end)
    local function room(k)
        local used=0
        for _,d in a.drugs do used+=a.stored(prefix(k),d) end
        return math.max(0,(capacities[k] or 5000)-used)
    end
    local owned={}
    local indices={}
    for i,d in a.drugs do indices[d.name]=i end
    host.events.on("firma_home_locations",function(s)
        if type(s)~="string" then return end
        table.clear(owned)
        for row in s:gmatch("[^;]+") do
            local k=row:match("^([a-w])|")
            if k then owned[k]=true end
        end
    end)
    local function write(k,i,count)
        local name=prefix(k)..a.drugs[i].name
        a.set(name,count)
        a.refresh(house(k),i,count)
    end
    requests(host,{handIn=true,handOut=true},function(action,k,n,index,done)
        local i=tonumber(index)
        if not owned[k] or not i or not a.drugs[i] or not a.bag or not a.saveBag then done(0);return end
        local stock=a.stored(prefix(k),a.drugs[i])
        local pocket=a.bag[i]
        local give=action=="handIn"
        if give and n>room(k) then done(0);return end
        if not pocket or n>(give and pocket or stock) then done(0);return end
        a.lots.move(i,prefix(k),stock,n,give)
        a.bag[i]=pocket+(give and -n or n)
        write(k,i,stock+(give and n or -n))
        a.saveBag(i)
        a.lots.homesDirty=true
        if a.flush then a.flush(true) end
        done(1)
    end)
    local cancelRoute=routeInventory(host,a,owned,indices,write)
    host.events.on("firma_home_lost",function(k)
        if not house(k) then return end
        owned[k]=nil
        capacities[k]=nil
        cancelRoute(k)
        for i,d in a.drugs do
            local old=a.stored(prefix(k),d)
            if old>0 then
                a.lots.lose(i,prefix(k),old,old)
                write(k,i,0)
            end
        end
    end)
    requests(host,{seize=true},function(_,k,percent,_,done)
        if not owned[k] or percent~=10 then done("0|0");return end
        local total=0
        for i,d in a.drugs do
            local old=a.stored(prefix(k),d)
            local n=math.floor(old*percent/100)
            if n>0 then
                a.lots.lose(i,prefix(k),old,n)
                write(k,i,old-n)
                total+=n
            end
        end
        if total>0 then
            a.lots.homesDirty=true
            if a.flush then a.flush(true) end
        end
        done("1|"..total)
    end)
    requests(host,{sell=true,move=true},function(action,k,limit,to,done,selection,reserve,target,minimum)
        if not owned[k] or action=="move" and (k==to or not owned[to]) then done("0|0");return end
        local item
        if action=="move" then
            if reserve~=nil or target~=nil then
                local floor,goal=tonumber(reserve),tonumber(target)
                if not floor or floor%1~=0 or floor<0 or floor>50000 or not goal or goal%1~=0 or goal<0 or goal>50000 then
                    done("0|0");return
                end
                local from,dst=0,0
                local chosen=tonumber(selection)
                if minimum then
                    local trigger=tonumber(minimum)
                    if not chosen or not a.drugs[chosen] or not trigger or trigger%1~=0 or trigger<1 or trigger>goal
                        or a.stored(prefix(to),a.drugs[chosen])>=trigger then done("0|0");return end
                end
                for i,d in a.drugs do
                    if chosen and i~=chosen then continue end
                    from+=a.stored(prefix(k),d)
                    dst+=a.stored(prefix(to),d)
                end
                limit=math.min(limit,from-floor,goal-dst)
                if limit<=0 then done("0|0");return end
                if selection=="" then selection=nil end
            end
            if selection~=nil then
                item=tonumber(selection)
                if not item or item%1~=0 or not a.drugs[item] then done("0|0");return end
            end
            limit=math.min(limit,room(to))
        end
        local rate=100
        if action=="sell" and to then
            rate=tonumber(to)
            if not rate or rate%1~=0 or rate<70 or rate>135 then done("0|0");return end
        end
        if action=="sell" and selection then
            local preferred=indices[selection]
            if preferred and Ops.prices[selection] and a.stored(prefix(k),a.drugs[preferred])>0 then item=preferred end
        end
        local dollars,qty,products=0,0,{}
        for i,d in a.drugs do
            if item and item~=i then continue end
            local old=a.stored(prefix(k),d)
            local take=math.min(limit-qty,old)
            if take<=0 then continue end
            if action=="move" then
                local other=a.stored(prefix(to),d)
                a.lots.relocate(i,prefix(k),old,take,prefix(to),other)
                write(to,i,other+take)
                table.insert(products,d.name.."="..take)
            else
                local price=Ops.prices[d.name]
                if not price then continue end
                local pure,cost=a.lots.relocate(i,prefix(k),old,take)
                local value=math.floor(price*(0.25*take+0.75*pure)+0.5)
                if a.lots.price then value=a.lots.price(d.name,take,cost,value) end
                value=math.max(1,math.floor(value*rate/100+0.5))
                dollars+=value
                table.insert(products,d.name.."="..take.."="..value..(cost and "="..string.format("%.5f",cost) or ""))
            end
            write(k,i,old-take)
            qty+=take
            if qty>=limit then break end
        end
        if qty>0 then
            a.lots.homesDirty=true
            if a.flush then a.flush(true) end
        end
        done((action=="sell" and dollars or qty>0 and 1 or 0).."|"..qty..(#products>0 and "|"..table.concat(products,",") or ""))
    end)
    host.events.on("firma_delivery",function(s)
        local id,k,name,n,pure=s:match("^(%d+)|([a-w])|([^|]+)|(%d+)|(%d+)$")
        n,pure=tonumber(n),tonumber(pure)
        local i=indices[name]
        if not id then return end
        local ok=owned[k] and i and n>0 and pure<=n and n<=room(k)
        if ok then
            local old=a.stored(prefix(k),a.drugs[i])
            a.lots.deposit(i,prefix(k),old,n,pure)
            write(k,i,old+n)
        end
        pcall(host.events.emit,"firma_delivered",id.."|"..(ok and 1 or 0))
    end)
end
function Ops.producers(host,a)
    local labs,auto,pending,serial,manual={},{},{},0,{}
    local benches,bonus={},{}
    host.events.on("firma_lab_bonus",function(msg)
        local k,value=tostring(msg):match("^([a-w])|([0-6])$")
        if k then bonus[k]=tonumber(value) end
    end)
    local function profile(w,k)
        local name,skill
        if a.crew and a.crew.firma_skill then name,skill=a.crew.firma_skill(w) end
        local label=tostring(name or (w.g=="grow" and "Cultivador" or "Cozinha "..tostring(w.g))):gsub("[|;]"," "):sub(1,26)
        local quality=math.clamp(81+math.floor((skill or 50)*0.11)+2*(benches[k] or 0)+(bonus[k] or 0),65,100)
        return label,quality
    end
    if a.bindProduction then
        -- Production is measured when a batch finishes, not when collected.
        -- Keep an average for the held output so equipment changes cannot
        -- retroactively improve lots. Pre-2.4 output keeps its former purity.
        a.bindProduction(function(w,added)
            local k=labs[w.k] or manual[w.k]
            if not k or added<=0 then return end
            local who,q=profile(w,k)
            local old=math.max(0,w.held-added)
            w.quality=((w.quality or 100)*old+q*added)/math.max(1,w.held)
            local r=a.recipes[w.r]
            local item=w.g=="grow" and "Weed" or r.drug
            local n=added*(w.g=="grow" and 1 or r.out)
            pcall(host.events.emit,"firma_batch_done",table.concat({k,who,item,n,q},"|"))
        end)
    end
    host.events.on("firma_benches",function(s)
        local k,n=tostring(s):match("^([a-w])|([012])$")
        if k then benches[k]=tonumber(n) end
    end)
    if a.bindSpeed then
        a.bindSpeed(function(lab)
            local k=labs[lab] or manual[lab]
            return 1+0.05*(benches[k] or 0)
        end)
    end
    host.events.on("firma_manual_labs",function(s)
        manual={}
        for row in s:gmatch("[^;]+") do
            local f=string.split(row,"|")
            local x,y=tonumber(f[2]),tonumber(f[3])
            if house(f[1]) and x and y then manual[string.format("%.0f_%.0f",x,y)]=f[1] end
        end
    end)
    host.events.on("firma_home_locations",function(s)
        labs={}
        for row in s:gmatch("[^;]+") do
            local f=string.split(row,"|")
            local x,y=tonumber(f[5]),tonumber(f[6])
            if house(f[1]) and x and y then labs[string.format("%.0f_%.0f",x,y)]=f[1] end
        end
    end)
    host.events.on("firma_biz_auto",function(s)
        local k,on=s:match("^([a-w])|([01])$")
        if k then auto[k]=on=="1" end
    end)
    host.events.on("firma_home_lost",function(k) auto[k],benches[k],bonus[k]=nil,nil,nil end)
    host.events.on("firma_home_lab_lost",function(s)
        local f=string.split(s,"|")
        local x,y=tonumber(f[2]),tonumber(f[3])
        if not house(f[1]) or not x or not y then return end
        local lab=string.format("%.0f_%.0f",x,y)
        labs[lab],auto[f[1]]=nil,nil
        for id,r in pending do if r.w.k==lab then pending[id]=nil end end
        a.remove(lab)
    end)
    local function finish(id,ok)
        local r=pending[id]
        if not r then return end
        pending[id]=nil
        if not ok and table.find(a.workers,r.w) then
            if r.quality then r.w.quality=((r.w.quality or 100)*r.w.held+r.quality*r.count)/(r.w.held+r.count) end
            r.w.held+=r.count
            a.save()
        end
    end
    host.events.on("firma_delivered",function(s)
        local id,result=s:match("^(%d+)|([01])$")
        finish(id,result=="1")
    end)
    local previous,refresh="",0
    return function()
        local progress={}
        for _,w in a.workers do
            local k=labs[w.k] or manual[w.k]
            if k and a.bindProduction then
                local who,q=profile(w,k)
                local grow=w.g=="grow"
                local r=a.recipes[w.r]
                local pct=math.clamp(math.floor(100*(w.t or 0)/math.max(1,a.seconds or 60)),0,100)
                local stage=(w.rest or w.away) and "Pausa" or w.broke and "Sem saldo"
                    or w.full and "Pronto" or grow and "Cultivo" or not w.stock and "Reposicao"
                    or pct<35 and "Insumos" or pct<78 and "Preparo" or "Finalizando"
                local n=w.held*(grow and 1 or r.out)
                if w.full then pct=100 end
                table.insert(progress,table.concat({k,who,grow and "Weed" or r.drug,stage,pct,math.floor((w.quality or q)+0.5),n},"|"))
            end
            if not auto[k] or w.held<1 or w.rest or w.broke or w.owed>0 or (w.debt or 0)>0 then continue end
            local r=a.recipes[w.r]
            local lot=w.g=="grow" and {drug="Weed",grams=w.held} or {drug=r.drug,grams=w.held*r.out}
            if a.crew then a.crew.collected(w,lot) end
            serial+=1
            local id=tostring(serial)
            pending[id]={w=w,count=w.held,quality=w.quality}
            local pure=math.clamp(math.floor((lot.grams-(lot.weak or 0))*(w.quality or 100)/100+0.5),0,lot.grams)
            w.held,w.full,w.quality=0,false,nil
            a.save()
            local ok,n=pcall(host.events.emit,"firma_delivery",table.concat({id,k,lot.drug,lot.grams,pure},"|"))
            if not ok or type(n)~="number" or n<1 then finish(id,false) end
        end
        if a.bindProduction then
            local data=table.concat(progress,";")
            refresh+=1
            if previous~=data or refresh>=8 then
                previous,refresh=data,0
                pcall(host.events.emit,"firma_production",data)
            end
        end
    end
end
return Ops
