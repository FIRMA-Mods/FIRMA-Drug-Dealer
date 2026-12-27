-- Local naming, routes and live production. Inventory and payroll stay in their original scripts.
local M={}
local paths={service="Atendimento",entry="Entrada",exit="Saida"}
local lighting={"Neutra","Quente","Azul","Verde"}
local letters="ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"
local function get(host,key)
    local ok,v=pcall(host.storage and host.storage.get,key)
    return ok and type(v)=="string" and v or ""
end
local function save(host,key,text)
    local ok,v=pcall(host.storage and host.storage.set,key,text)
    return ok and v~=false and get(host,key)==text
end
local function clean(s)
    return tostring(s or ""):gsub("[^%w .'-]",""):sub(1,23)
end
function M.new(host,biz,p,refresh)
    local a,cache,feed,helpers,original={},{},{},{},{}
    local edit,last
    local function read(k)
        if cache[k] then return cache[k] end
        local fields=string.split(get(host,"firma_space_"..k),"|")
        local t={label=clean(fields[1]),light=math.clamp(math.floor(tonumber(fields[2]) or 1),1,#lighting)}
        for i,key in ipairs({"service","entry","exit"}) do
            local x,y,z=(fields[i+2] or ""):match("^([%-%d.]+),([%-%d.]+),([%-%d.]+)$")
            if tonumber(x) and tonumber(y) and tonumber(z) then t[key]={tonumber(x),tonumber(y),tonumber(z)} end
        end
        cache[k]=t
        return t
    end
    local function write(k,t)
        local out={t.label,t.light}
        for _,key in ipairs({"service","entry","exit"}) do
            local pt=t[key]
            table.insert(out,pt and string.format("%.3f,%.3f,%.3f",pt[1],pt[2],pt[3]) or "")
        end
        if not save(host,"firma_space_"..k,table.concat(out,"|")) then return false end
        cache[k]=t
        local s=biz.get(k)
        if s then s.name=t.label~="" and t.label or original[k] or s.name end
        refresh()
        return true
    end
    function biz.siteName(k,fallback)
        original[k]=fallback
        local t=read(k)
        return t.label~="" and t.label or fallback
    end
    biz.space=read
    function biz.production(k) return feed[k] end
    pcall(host.events.on,"firma_home_lost",function(k)
        if not k:match("^[a-w]$") then return end
        cache[k],feed[k],helpers[k],original[k]=nil,nil,nil,nil
        save(host,"firma_space_"..k,"")
        save(host,"firma_output_"..k,"")
        if edit==k then edit=nil end
    end)
    pcall(host.events.on,"firma_production",function(msg)
        if type(msg)~="string" then return end
        local fresh={}
        for row in msg:gmatch("[^;]+") do
            local f=string.split(row,"|")
            local k=f[1]
            if #f==7 and k:match("^[a-w]$") then
                fresh[k]=fresh[k] or {}
                table.insert(fresh[k],{worker=f[2],drug=f[3],stage=f[4],pct=tonumber(f[5]) or 0,quality=tonumber(f[6]) or 0,held=tonumber(f[7]) or 0})
            end
        end
        feed=fresh
        if p.view and p.view:find("|view|batches",1,true) then refresh() end
    end)
    pcall(host.events.on,"firma_batch_done",function(msg)
        if type(msg)~="string" then return end
        local k,worker,drug,qty,quality=msg:match("^([a-w])|([^|;]+)|([^|;]+)|(%d+)|(%d+)$")
        if not k then return end
        local key="firma_output_"..k
        local list={table.concat({clean(worker),clean(drug),qty,quality},"|")}
        for row in get(host,key):gmatch("[^;]+") do
            if #list>=24 then break end
            table.insert(list,row)
        end
        if not save(host,key,table.concat(list,";")) and host.log then host.log("Firma output: nao gravou historico "..k) end
        refresh()
    end)
    function a.step(tick)
        if edit and p.view~="biz|"..edit.."|view|name" then edit=nil end
        if tick%120~=11 then return end
        for _,h in ipairs(p.homes or {}) do
            local s=biz.get(h[1])
            if not s then continue end
            local skill,n=0,0
            for _,w in ipairs(s.staff) do
                if w.active and w.role=="Embalador" and w.owed<w.wage*2 and not (biz.recovering and biz.recovering(w)) then
                    skill+=biz.profile(w).competence or 50
                    n+=1
                end
            end
            local score=s.open and s.outage==0 and (s.mode=="Producao" or s.mode=="Mista")
                and math.min(6,(s.qualityGear or 0)+(n>0 and math.floor(skill/n/25) or 0)) or 0
            if helpers[s.k]~=score or tick%600==11 then
                helpers[s.k]=score
                pcall(host.events.emit,"firma_lab_bonus",s.k.."|"..score)
            end
        end
    end
    local function enter(s,tick)
        local label=a.text:match("^%s*(.-)%s*$")
        local t=table.clone(read(s.k))
        t.label=clean(label)
        if not write(s.k,t) then p.notice("Erro ao salvar o nome",tick);return false end
        edit=nil
        p.notice(label~="" and "Nome atualizado" or "Nome original restaurado",tick)
        return true
    end
    function a.act(s,action,arg,now)
        local k=s.k
        local t=table.clone(read(k))
        if action=="type" then
            if arg=="save" then return enter(s,now) end
            if arg=="erase" then a.text=a.text:sub(1,-2)
            elseif arg=="clear" then a.text=""
            elseif #a.text<23 then a.text..=arg=="space" and " " or clean(arg):sub(1,1) end
            refresh()
            return
        elseif action=="light" then
            t.light=t.light%#lighting+1
        elseif paths[action] then
            local pos=false
            if arg~="clear" then
                if not p.capturePath then p.notice("Posicao indisponivel",now);return end
                local point,why=p.capturePath(k,action)
                if not point then p.notice(why,now);return end
                pos=point
            end
            t[action]=pos or nil
        else return end
        p.notice(write(k,t) and "Ajuste salvo" or "Falha ao salvar",now)
    end
    function a.keys(tick,down)
        if not edit or p.view~="biz|"..edit.."|view|name" then return end
        local s=biz.get(edit)
        if not s then edit=nil;return end
        local keys={13,8,27,32,189,46}
        for i=48,57 do table.insert(keys,i) end
        for i=65,90 do table.insert(keys,i) end
        local pressed
        for _,code in ipairs(keys) do
            local active=down(code)
            if active and not last[code] then pressed=code end
            last[code]=active
        end
        if pressed==27 then edit=nil;return "back" end
        if pressed==13 then return enter(s,tick) and "back" or "edit" end
        if pressed and not down(17) and not down(18) then
            local arg=pressed==8 and "erase" or pressed==46 and "clear" or pressed==32 and "space" or pressed==189 and "-" or string.char(pressed)
            a.act(s,"type",arg,tick)
        end
        return "edit"
    end
    function a.build(s,page,id,add)
        local k=s.k
        local t=read(k)
        if page=="name" then
            if edit~=k then edit,last,a.text=k,{[13]=true},t.label end
            add("Salvar nome",a.text~="" and a.text or "Original","space|type|save")
            add("Apagar letra","Backspace","space|type|erase")
            add("Limpar","Del","space|type|clear")
            add("Espaco"," ","space|type|space")
            for ch in letters:gmatch(".") do add(ch,"Adicionar","space|type|"..ch) end
            return "Digite o nome",#a.text.."/23","Enter salva","Esc cancela"
        elseif page=="batches" then
            local live=feed[k] or {}
            add("Em andamento",tostring(#live))
            for _,v in ipairs(live) do
                add(v.worker,v.stage.." "..v.pct.."%")
                add(v.drug,v.quality.."% pureza")
                add("Pronto",v.held.." un.")
            end
            local history=get(host,"firma_output_"..k)
            local totals,rows,order={},{},{}
            for row in history:gmatch("[^;]+") do
                local f=string.split(row,"|")
                if #f~=4 or not tonumber(f[3]) then continue end
                if not totals[f[1]] then totals[f[1]]=0;table.insert(order,f[1]) end
                totals[f[1]]+=tonumber(f[3])
                table.insert(rows,f)
            end
            add("Historico local",#rows.." / 24")
            for i,name in ipairs(order) do add(name,totals[name].." un.","view|batchworker|"..i) end
            for _,f in ipairs(rows) do add(f[1],f[2].." x"..f[3].." "..f[4].."%") end
            return s.name,"Producao","Ultimos lotes","Por pessoa"
        elseif page=="batchworker" then
            local rows,seen,order={},{},{}
            for row in get(host,"firma_output_"..k):gmatch("[^;]+") do
                local f=string.split(row,"|")
                if #f~=4 or not tonumber(f[3]) then continue end
                if not seen[f[1]] then seen[f[1]]=true;table.insert(order,f[1]) end
                table.insert(rows,f)
            end
            local worker=order[tonumber(id)]
            for _,f in ipairs(rows) do
                if f[1]==worker then add(f[2].." x"..f[3],f[4].."%") end
            end
            return worker or "Sem registro","Lotes",s.name,""
        end
        add("Nome do local",s.name,"view|name")
        add("Iluminacao",lighting[t.light],"space|light")
        add("Producao","Historico","view|batches")
        for _,key in ipairs({"service","entry","exit"}) do
            add(paths[key].." aqui",t[key] and "Trocar" or "Marcar","space|"..key)
            if t[key] then add("Restaurar "..paths[key],"Auto","space|"..key.."|clear") end
        end
        add("Postos da equipe",#s.staff.." pessoas")
        for _,w in ipairs(s.staff) do
            add(w.name,p.hasPost and p.hasPost(k,w.id) and "Fixo" or "Auto","view|worker|"..w.id)
        end
        add("Placa e divisoria","Celular > Decoracao")
        return "Personalizar",s.name,"A pe no local","Marcar aqui"
    end
    return a
end
return M
