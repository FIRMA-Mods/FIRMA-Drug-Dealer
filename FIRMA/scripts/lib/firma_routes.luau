-- Retire automatic street deliveries. Only reconcile persisted receipts,
-- preserving the old request ID so inventory cannot be debited twice.
local M={
    targets={25,50,100,250,500},
    products={"Auto","Weed","Cocaine","Acid","Crystal","MDMA","Shrooms","Percocets","Purple Drank","THC Vapes","Steroids","Crack"},
    retryTicks=320, floors={0,10,25,50,100,250,500}, caps={0,10,25,50,100,250},
}
local function validKey(key)
    return type(key)=="string" and key:match("^%-?%d+%.%d+,%-?%d+%.%d+,%-?%d+%.%d+$")~=nil
end
function M.new(host,biz,refresh)
    local api,points,index,config,owner={},{},{},{},{}
    local tick=0
    local function storageKey(k) return "firma_routes_v1_"..k end
    local function read(k)
        local o={floor=0,cap=0,paused=false,threshold=1,target=2,product=1,seq=0,cursor=0,selected={},last="",journal={}}
        if not host.storage then return o end
        local ok,raw=pcall(host.storage.get,storageKey(k))
        if not ok then o.locked=true;return o end
        if raw==nil or raw=="" then return o end
        if type(raw)~="string" then o.locked=true;return o end
        local f=string.split(raw,"|")
        local target,product,seq,cursor=tonumber(f[1]),tonumber(f[2]),tonumber(f[3]),tonumber(f[4])
        o.threshold=tonumber(f[11]) or 1
        if #f==14 then
            o.floor,o.cap,o.paused=tonumber(f[12]),tonumber(f[13]),f[14]=="1"
            if not table.find(M.floors,o.floor) or not table.find(M.caps,o.cap) or
                (f[14]~="0" and f[14]~="1") then o.locked=true;return o end
        end
        if (#f<9 or (#f>11 and #f~=14)) or not table.find({1,2,3},o.threshold) or not M.targets[target] or not M.products[product] or not seq or seq<0 or
           seq%1~=0 or seq>=1e12 or not cursor or cursor<0 or cursor%1~=0 then o.locked=true;return o end
        if f[6]~="" then
            if not validKey(f[6]) or not tonumber(f[7]) or not table.find(M.products,f[8]) then
                o.locked=true;return o
            end
            o.pending={key=f[6],qty=tonumber(f[7]),name=f[8]}
        end
        o.target,o.product,o.seq,o.cursor,o.last=target,product,seq,cursor,f[9]
        for row in (f[10] or ""):gmatch("[^;]+") do
            local label,msg=row:match("^([^:]+):(.+)$")
            if label and msg and #o.journal<3 then table.insert(o.journal,{label,msg}) end
        end
        for key in f[5]:gmatch("[^;]+") do
            if validKey(key) and not owner[key] then owner[key]=k;o.selected[key]=true end
        end
        return o
    end
    for k in ("abcdefghijklmnopqrstuvw"):gmatch(".") do
        local o=read(k)
        if o.pending and not o.locked then config[k]=o end
    end
    if not next(config) then
        function api.step() end
        return api
    end
    local function save(k)
        local o=config[k]
        if o.locked then return false end
        local keys={}
        for key in pairs(o.selected) do table.insert(keys,key) end
        table.sort(keys)
        local p=o.pending
        local entries={}
        for _,row in ipairs(o.journal) do table.insert(entries,row[1]..":"..row[2]) end
        local raw=table.concat({o.target,o.product,o.seq,o.cursor,table.concat(keys,";"),
            p and p.key or "",p and p.qty or "",p and p.name or "",o.last,table.concat(entries,";"),o.threshold,o.floor,o.cap,o.paused and "1" or "0"},"|")
        if host.storage then
            local ok,result=pcall(host.storage.set,storageKey(k),raw)
            if not ok or result==false then o.locked=true;refresh();return false end
        end
        refresh()
        return true
    end
    local function log(k,msg)
        if host.log then host.log("Firma: route "..k.." "..msg) end
    end
    local function send(k,o)
        local p=o.pending
        p.nextTick=tick+M.retryTicks
        local payload=table.concat({"R"..k..o.seq,p.key,p.qty,p.name,o.floor},"|")
        pcall(host.events.emit,"firma_route_request",payload)
    end
    local lastList
    pcall(host.events.on,"firma_point_list",function(s)
        if type(s)~="string" or lastList==s then return end
        lastList=s
        points,index={},{}
        for record in s:gmatch("[^;]+") do
            local f=string.split(record,"|")
            local key=f[1]
            local n=tonumber(f[6])
            if not validKey(key) or index[key] or not n or n<0 then continue end
            local entry={key=key,name=f[2],sum=n,stock=string.split(f[7] or "",",")}
            table.insert(points,entry)
            index[key]=entry
        end
        refresh()
    end)
    pcall(host.events.on,"firma_route_result",function(s)
        if type(s)~="string" then return end
        local k,seq,result,name,n=s:match("^R([a-w])(%d+)|(%a+)|([^|]*)|(%d+)$")
        local o=config[k]
        if not o or not o.pending or o.seq~=tonumber(seq) then return end
        local key=o.pending.key
        local dest=index[key]
        local label=dest and dest.name or "Ponto"
        if result=="ok" then
            o.last=name.." +"..n
            -- A replayed receipt can already be reflected in a restored snapshot.
            lastList=nil
            pcall(host.events.emit,"firma_vendor_ask","")
        elseif result=="reserved" then o.last="Reserva protegida"
        elseif result=="empty" then o.last="Sem estoque"
        elseif result=="refused" then o.last="Recusado"
        elseif result=="lost" then o.last="Cancelado"
        else return end
        o.pending=nil
        log(k,"#"..seq.." "..key.." "..o.last)
        local previous=o.journal[1]
        if not previous or result=="ok" or previous[1]~=label or previous[2]~=o.last then
            table.insert(o.journal,1,{label,o.last})
            if #o.journal>3 then table.remove(o.journal) end
        end
        save(k)
    end)
    pcall(host.events.on,"firma_home_lost",function(k)
        local o=config[k]
        if not o then return end
        for key in pairs(o.selected) do owner[key]=nil end
        o.selected,o.pending,o.last={},nil,"Cancelado"
        o.floor,o.cap,o.paused=0,0,false
        save(k)
    end)
    function api.step(now)
        tick=now
        if not lastList then return end
        for k,o in pairs(config) do
            if o.locked or not o.pending or tick<(o.pending.nextTick or 0) then continue end
            local s=biz.get(k)
            if s and not s.losing then send(k,o) end
        end
    end
    return api
end
return M
