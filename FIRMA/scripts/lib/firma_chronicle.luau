-- Chronology reuses confirmed office operations, daily totals and district updates.
local M={}
local groups={"Todos","Territórios","Equipe","Conflitos","Finanças","Estoque"}
local function field(s,n)
    local value=tostring(s or ""):gsub("[|;\r\n]"," ")
    if #value<=n then return value end
    while n>1 and (value:byte(n+1) or 0)>=128 and value:byte(n+1)<192 do n-=1 end
    return value:sub(1,n)
end
function M.new(host,p,money)
    local key="firma_chronicle_v1"
    local api={filter=1}
    local records,peaks,areas={},{},{}
    local ok,raw=pcall(host.storage.get,key)
    local locked=not ok or raw and type(raw)~="string"
    if not locked then
        for row in (raw or ""):gmatch("[^;]+") do
            local v=string.split(row,"|")
            if #v==3 and v[1]=="P" and tonumber(v[3]) then peaks[v[2]]=tonumber(v[3])
            elseif #v==5 and groups[tonumber(v[1])] then table.insert(records,v)
            else locked=true end
        end
    end
    local dirty=false
    function api.flush()
        if locked or not dirty then return end
        local rows={}
        for k,v in pairs(peaks) do table.insert(rows,"P|"..k.."|"..v) end
        for _,v in ipairs(records) do table.insert(rows,table.concat(v,"|")) end
        local data=table.concat(rows,";")
        local wrote,result=pcall(host.storage.set,key,data)
        local read,value=pcall(host.storage.get,key)
        locked=not wrote or result==false or not read or value~=data
        dirty=false
    end
    if host.on_unload then pcall(host.on_unload,api.flush) end
    local function add(g,site,title,detail)
        local stamp="Agora"
        if host.native then
            local function time(part)
                local valid,v=pcall(host.native.call,"CLOCK::GET_CLOCK_"..part,"->i32")
                return valid and tonumber(v) or 0
            end
            stamp=string.format("%02d/%02d %02d:%02d",time("DAY_OF_MONTH"),time("MONTH")+1,time("HOURS"),time("MINUTES"))
        end
        table.insert(records,1,{tostring(g),stamp,field(site,40),field(title,35),field(detail,145)})
        if #records>36 then table.remove(records) end
        dirty=true
    end
    function api.history(s,text,page,subject)
        local label=s.name or s.k
        if page=="police" or page=="security" then add(4,label,subject or "Segurança",text)
        elseif text:match("^Admissao") then add(3,label,"Contratação",text)
        elseif text:find(" virou ",1,true) then add(3,label,"Mudança de cargo",text)
        elseif text:match("^Dispensa") then add(3,label,"Desligamento",text)
        elseif text:match("^Transferido") or text:match("^Chegou ") or page=="staff" then add(3,label,subject or "Equipe",text)
        elseif page=="finance" then add(5,label,subject or "Finanças",text) end
    end
    function api.close(s)
        local net=s.income-(s.operatingExpense or s.expense)
        if net>0 and net>(peaks[s.k] or 0) then
            peaks[s.k]=net
            add(5,s.name,"Recorde diário","Dia "..s.days.." de atividade. Resultado de "..money(net).." após despesas.")
        end
    end
    function api.ship(s,d,n,automatic)
        if n>=50 then add(6,s.name,"Transferência",n.." un. para "..d.name..(automatic and " por reposição automática." or " por envio manual.")) end
    end
    host.events.on("firma_districts",function(data)
        if type(data)~="string" then return end
        for row in data:gmatch("[^;]+") do
            local k,name,owner=row:match("^([^|]+)|([^|]+)|([^|]+)|")
            if not k then continue end
            local old=areas[k]
            if old and old~=owner and (owner=="Firma" or old=="Firma") then
                add(2,name,owner=="Firma" and "Área conquistada" or "Área perdida",old.." > "..owner)
            end
            areas[k]=owner
        end
    end)
    local pending={}
    host.events.on("firma_takeover_status",function(data)
        local k,state,_,_,gang=tostring(data):match("^([a-w])|(%a+)|(%d+)|(%d+)|(.+)$")
        if not k then return end
        if state=="win" then pending[k]=gang
        elseif state=="cancel" then pending[k]=nil end
    end)
    host.events.on("firma_homes",function(data)
        for row in tostring(data):gmatch("[^;]+") do
            local k,name=row:match("^([a-w])|([^|]+)|")
            if pending[k] then add(2,name,"Boca conquistada","Posse confirmada após confronto com "..pending[k]);pending[k]=nil end
        end
    end)
    function api.loss(s) add(2,s.name,"Boca perdida","A operação local foi encerrada.") end
    function api.next() api.filter=api.filter%#groups+1 end
    function api.build(row)
        local n=0
        for _,v in ipairs(records) do
            local group=tonumber(v[1])
            if api.filter~=1 and group~=api.filter then continue end
            row(v[4],v[2],nil,nil,v)
            n+=1
        end
        if n==0 then row("Sem acontecimentos","") end
        return groups[api.filter],locked and "Histórico em memória / gravação indisponível" or "F   Filtrar   /   Mais recentes primeiro   /   Últimos 36 eventos"
    end
    return api
end
return M
