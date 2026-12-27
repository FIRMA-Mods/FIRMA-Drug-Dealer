-- Named sellers use the same crew, inventory, payment and collection as old corners.
local M = {}
-- Each limit is the number of individually hired street sellers.
M.limits={{3,2,350},{4,3,800},{5,5,1500},{6,8,3000}}
local KEY = "firma_vendors_v1"
local REPORT = "firma_point_report_v1"
local RECEIPTS = "firma_receipts_v1"
local function label(s)
    if type(s)~="string" or #s>14 or s:find("[^%w %-]") then return nil end
    return (s:gsub("^ +",""):gsub(" +$",""):gsub(" +"," "))
end

local function key(c)
    return string.format("%.2f,%.2f,%.2f", c.x, c.y, c.z)
end

local function parse(raw)
    local name,model,id,steady = raw:match("^([%a ]+)|(%x+)|([ps]%d+)|(%d+)$")
    if name and #name <= 48 and #model == 16 and not model:match("^0+$") and tonumber(steady) <= 100 then
        return {name=name, model=model, id=id, steady=tonumber(steady)}
    end
end

function M.new(host, cfg, corners, say)
    local v = {rank=0, pending=true}
    local command
    local day=-1
    local deliveries,receipts,order={},{},{}
    -- name, game date, today's count/net sales/withdrawals, lifetime equivalents.
    local function stats(c)
        local r=c.firmaReport
        if not r then
            r={"",day,0,0,0,0,0,0}
            c.firmaReport=r
        end
        if day>=0 and r[2]~=day then
            if r[2]>=0 then r[3],r[4],r[5]=0,0,0 end
            r[2]=day
        end
        return r
    end
    function v.date(current)
        if current>=0 and day~=current then day=current;v.pending=true end
    end
    function v.label(c,index)
        local name=stats(c)[1]
        return name~="" and name or "Esquina "..index
    end
    local P=cfg.pricing
    function v.rate(c)
        local trust=c.rc and c.rc.m or (c.vendor and c.vendor.steady) or 50
        return math.clamp((cfg.corner.cut or 30)-math.floor(math.clamp(trust,0,100)/20)-math.min(5,math.floor(stats(c)[6]/20)),10,40)
    end
    function v.adjust(c,delta)
        c.expected=(c.expected or c.cash)+delta
    end
    local function queue(c,i)
        c.basis=c.basis or {}
        local a=c.basis[i] or {}
        c.basis[i]=a
        local sum=0
        for _,r in ipairs(a) do sum+=r.n end
        if sum~=c.stock[i] then
            a={}
            P.push(a,c.stock[i],nil)
            c.basis[i]=a
        end
        return a
    end
    local function level(c)
        local n=c.sum or 0
        if not c.filled then
            local ok,value=pcall(cfg.sv_get,"firma_fill_"..key(c))
            c.filled=ok and tonumber(value) or n
        end
        c.filled=math.max(n,c.filled)
        return c.filled>0 and math.floor(100*n/c.filled) or 0
    end
    function v.add(c,i,n,cost)
        c.filled=(c.sum or 0)+n
        c.warned=false
        if P then P.push(queue(c,i),n,cost) end
    end
    function v.worth(c,i,n,name,price)
        local cost=c.basis and P.take(c.basis[i],n)
        return P.base(name,n,cost,price*n)*(100-v.rate(c))/100
    end
    function v.consume(c,i,n) return P.take(queue(c,i),n,true) end
    function v.sale(c,cash)
        local r=stats(c)
        r[3]+=1;r[4]+=cash;r[6]+=1;r[7]+=cash
    end
    function v.collected(c,cash)
        local r=stats(c)
        r[5]+=cash;r[8]+=cash
    end
    local function saveReports()
        local rows={}
        for _,c in ipairs(corners) do
            table.insert(rows,key(c).."|"..table.concat(stats(c),"|"))
        end
        pcall(cfg.sv_set,REPORT,table.concat(rows,";"))
    end
    local function emit(event, data)
        pcall(host.events.emit, event, data)
    end
    function v.capacity(legacy)
        return math.max(legacy or 0, v.rank >= 5 and 3 or v.rank >= 3 and 1 or 0)
    end
    function v.vacancy(legacy)
        local cap,goal=legacy or 0,nil
        local used=0
        for _,c in ipairs(corners) do if c.vendor then used+=1 end end
        for _,line in ipairs(M.limits) do
            if v.rank>=line[1] then cap=math.max(cap,line[2])
            elseif line[2]>cap then goal=line[3];break end
        end
        return used<cap,used,cap,goal
    end
    function v.load()
        if P then
            for _,c in ipairs(corners) do
                local ok,s=pcall(cfg.sv_get,"firma_fifo_"..key(c))
                c.basis={}
                if ok and type(s)=="string" then
                    local a=string.split(s,";")
                    c.expected=tonumber(a[1])
                    c.gap=tonumber(a[2])
                    for j=3,#a do c.basis[j-2]=P.read(a[j]) end
                end
                c.expected=c.expected or c.cash
            end
        end
        local ok, data = pcall(cfg.sv_get, KEY)
        if ok and type(data) == "string" then
            local names = {}
            for spot,raw in data:gmatch("([^;|]+)|([^;]+)") do names[spot] = parse(raw) end
            for _,c in ipairs(corners) do c.vendor = names[key(c)] end
        end
        local reports={}
        ok,data=pcall(cfg.sv_get,REPORT)
        if ok and type(data)=="string" then
            for spot,raw in data:gmatch("([^;|]+)|([^;]+)") do
                local fields=string.split(raw,"|")
                if #fields~=8 or not label(fields[1]) then continue end
                for j=2,8 do
                    local n=tonumber(fields[j])
                    fields[j]=n and n%1==0 and n>=(j==2 and -1 or 0) and n or 0
                end
                reports[spot]=fields
            end
        end
        for _,c in ipairs(corners) do c.firmaReport=reports[key(c)] end
        ok,data=pcall(cfg.sv_get,RECEIPTS)
        if ok and type(data)=="string" then
            for id,result in data:gmatch("([%w_:%-.]+)|([01]);") do
                if not receipts[id] then
                    receipts[id]=result
                    table.insert(order,id)
                end
            end
        end
        v.pending = true
    end
    function v.save()
        local rows = {}
        for _,c in ipairs(corners) do
            local a = c.vendor
            if P then
                local pct=level(c)
                if c.filled>0 and c.sum>0 and pct<20 and not c.warned then
                    say(v.label(c,table.find(corners,c)).." com estoque baixo ("..pct.."%).")
                    c.warned=true
                end
                if c.savedFill~=c.filled then
                    pcall(cfg.sv_set,"firma_fill_"..key(c),tostring(c.filled))
                    c.savedFill=c.filled
                end
                local diff=c.cash-(c.expected or c.cash)
                if diff~=0 then
                    c.gap=(c.gap or 0)+diff
                    say("Diferença de caixa em "..v.label(c,table.find(corners,c))..": $"..diff)
                end
                c.expected=c.cash
                local out={c.cash,c.gap or 0}
                for i in ipairs(c.stock) do table.insert(out,P.write(queue(c,i))) end
                pcall(cfg.sv_set,"firma_fifo_"..key(c),table.concat(out,";"))
            end
            if a then table.insert(rows, table.concat({key(c),a.name,a.model,a.id,a.steady},"|")) end
        end
        pcall(cfg.sv_set, KEY, table.concat(rows,";"))
        saveReports()
        v.pending = true
    end
    local function publish(capacity,at)
        local rows,points = {},{}
        local prices=cfg.corner.upgrades or {}
        for i,c in ipairs(corners) do
            local a = c.vendor
            local status=c.sum<=0 and "Sem estoque" or (cfg.pointStatus and cfg.pointStatus(c)) or "Vendendo"
            table.insert(rows,table.concat({key(c),a and a.name or "Equipe "..i,"Vendedor",v.label(c,i),
                status,a and a.steady or 0,c.sum,c.cash,0,0,0,a and a.model or "",table.concat(c.stock or {},","),table.concat(stats(c),",",3,8),c==at and 1 or 0,c.far or "",P and v.rate(c) or 30,c.gap or 0,level(c),c.up or 0,prices.men or "",prices.guns or "",prices.armour or ""},"|"))
            table.insert(points,table.concat({key(c),v.label(c,i),c.x,c.y,c.z,c.sum,table.concat(c.stock or {},",")},"|"))
        end
        emit("firma_point_list",table.concat(points,";"))
        emit("firma_vendors", table.concat(rows,";"))
        local ready,used,cap,goal=v.vacancy(capacity)
        emit("firma_vendor_job",table.concat({"corner","Vendedor","Esquina aqui",cfg.corner.fee,ready and 1 or 0,used,cap,goal or "",cfg.corner.apart or 150},"|"))
    end
    function v.step(capacity, at, hire, collect, upgrade)
        local cmd = command
        command, v.pending = nil, false
        if v.destination and (v.destination == at or not table.find(corners,v.destination)) then
            v.destination = nil
            host.log("drug_dealer: ROUT 2 off")
        end
        if cmd then
            local raw = cmd:match("^hire|corner|(.+)$")
            if raw then
                local candidate = parse(raw)
                local duplicate=false
                for _,c in ipairs(corners) do
                    if candidate and c.vendor and c.vendor.id==candidate.id then duplicate=true end
                end
                if not candidate then say("Candidatura inválida.")
                elseif duplicate then say("Essa pessoa já tem um ponto.")
                elseif capacity < 1 then say("Vendedores liberados no nível 3.")
                elseif not v.vacancy(capacity) then say("Sem vagas para vendedores de rua.")
                else hire(candidate) end
            else
                local action,id = cmd:match("^(%a+)|(.+)$")
                local title
                if action=="rename" then id,title=id:match("^([^|]+)|(.*)$") end
                for _,c in ipairs(corners) do
                    if key(c) ~= id then continue end
                    if action=="rename" then
                        local value=label(title)
                        if value then
                            stats(c)[1]=value
                            saveReports()
                            say(value=="" and "Nome original restaurado." or "Nome do ponto salvo.")
                        else say("Nome inválido.") end
                    elseif action == "route" then
                        if at == c then say("Você já está na esquina.")
                        else
                            v.destination = c
                            host.log(string.format("drug_dealer: ROUT 2 %.2f %.2f %.2f",c.x,c.y,c.z))
                            say("Esquina marcada no GPS.")
                        end
                    elseif action=="upa" or action=="upb" or action=="upc" then
                        local bit=action=="upa" and 1 or action=="upb" and 2 or 4
                        if at~=c then say("Va ao ponto para melhorar.")
                        elseif (c.up or 0)//bit%2==1 then say("Melhoria ja adquirida.")
                        elseif upgrade then upgrade(action)
                        else say("Melhoria indisponivel.") end
                    elseif action=="supply" then
                        if at~=c then say("Va ao ponto marcado para abastecer.")
                        else
                            local ok,heard=pcall(host.events.emit,"drug_list","5")
                            if not ok or heard==0 then say("Lista de produtos indisponivel.") end
                        end
                    elseif action == "collect" then
                        if at ~= c then say("Vá até essa esquina para recolher.")
                        elseif c.cash < 1 then say("Ainda não há dinheiro para recolher.")
                        else collect(c) end
                    end
                    break
                end
            end
        end
        publish(capacity,at)
    end
    local function ack(id,status)
        v.pending=true
        emit("firma_point_receipt",id.."|"..status)
    end
    pcall(host.events.on,"firma_point_delivery",function(raw)
        if type(raw)~="string" then return end
        local f=string.split(raw,"|")
        local id=f[1]
        if #id>48 or not id:match("^[%w_:%-.]+$") then return end
        if receipts[id] then ack(id,receipts[id]);return end
        for _,item in ipairs(deliveries) do if item[1]==id then return end end
        if #deliveries>=32 then ack(id,"0");return end
        table.insert(deliveries,f)
    end)
    function v.deliver(names,stocked,save)
        if #deliveries==0 then return end
        local f=table.remove(deliveries,1)
        local id,point,drug,qty=f[1],f[2],f[3],tonumber(f[4])
        local pure=#f==4 and qty or tonumber(f[5])
        local i=drug and table.find(names,drug)
        local status="0"
        if i and (#f==4 or #f==5 or #f==6) and qty and qty>0 and qty<=1000000 and qty%1==0 and pure and pure>=0 and pure<=qty then
            for _,c in ipairs(corners) do
                if key(c)==point and c.stock[i]~=nil then
                    v.add(c,i,qty,tonumber(f[6]))
                    c.stock[i]+=qty
                    stocked(c,i,qty,pure,corners)
                    save()
                    status="1"
                    break
                end
            end
        end
        receipts[id]=status
        table.insert(order,id)
        while #order>128 do receipts[table.remove(order,1)]=nil end
        local keys={}
        for _,k in ipairs(order) do table.insert(keys,k.."|"..receipts[k]..";") end
        pcall(cfg.sv_set,RECEIPTS,table.concat(keys))
        if cfg.sv_step then cfg.sv_step(true) end
        ack(id,status)
    end
    pcall(host.events.on,"firma_vendor_cmd",function(text)
        if type(text)=="string" and not command then command,v.pending = text,true end
    end)
    pcall(host.events.on,"firma_vendor_ask",function() v.pending = true end)
    pcall(host.events.on,"firma_rank",function(data)
        local rank = tonumber(data)
        if rank and rank ~= v.rank then v.rank,v.pending = rank,true end
    end)
    return v
end
return M
