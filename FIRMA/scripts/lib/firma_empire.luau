-- Organization progression and local demand. Existing contracts and career stay authoritative.
local M={}
local okAuto,Autonomy=pcall(require,"firma_autonomy")
if not okAuto then Autonomy=require("./firma_autonomy") end
local titles={"Independente","Comerciante","Distribuidor","Chefe local","Chefe regional","Barao","Magnata","Dono da cidade"}
local benefits={"Mercado local","Gestao delegada","Chefe de seguranca","Gerente geral","Mais 1 vaga na sede","Feira regional","Mais 1 vaga por boca","Fachadas +$500 por dia"}
local roles={director="Gerente",chief="Seguranca"}
local choices={"Manual","Consultiva","Delegada"}
-- Simulated market profiles tied to the 23 stable property IDs.
local profiles={1,4,2,4,2,3,1,2,1,5,3,3,1,1,1,4,1,4,4,3,5,4,3}
local markets={"Residencial","Comercial","Turistico","Industrial","Alta renda"}
local events={{"Dia comum",0,0},{"Festival local",14,5},{"Movimento fraco",-16,-7},{"Evento no bairro",24,9},{"Evento esportivo",8,0},{"Feira regional",30,10}}
local function num(v,max)
    local n=tonumber(v)
    assert(n and n>=0 and n%1==0 and n<=(max or 1e12))
    return n
end
local function site()
    return {ops=Autonomy.blank(),policy=1,regulars=0,pressure=0,order=0,products={},concern=0}
end
local function parse(raw)
    local rows=string.split(raw or "",";")
    local head=string.split(rows[1],"|")
    assert(#head==4 and head[1]=="1")
    local level=num(head[2],8)
    assert(level>=1)
    local officers={director=head[3],chief=head[4]}
    for _,v in pairs(officers) do assert(v=="" or v:match("^%d+$")) end
    local sites={}
    for i=2,#rows do
        local f=string.split(rows[i],"|")
        local k=f[1]
        assert(k:match("^[a-w]$") and not sites[k] and #f>=6)
        local r=site()
        r.policy,r.regulars,r.pressure,r.order,r.concern=num(f[2],3),num(f[3],100),num(f[4],100),num(f[5],3),num(f[6],1)
        assert(r.policy>=1)
        for j=7,#f do
            if f[j]:sub(1,2)=="@:" then r.ops=Autonomy.decode(f[j]);continue end
            local a=string.split(f[j],":")
            assert(#a==5 and a[1]:match("^[%w ]+$"))
            r.products[a[1]]={qty=num(a[2]),income=num(a[3]),cost=num(a[4],1e15),unknown=num(a[5])}
        end
        sites[k]=r
    end
    return level,officers,sites
end
function M.new(host,biz,owned,history,mail)
    local api={}
    local key="firma_empire_v1"
    local level,officers,sites=1,{director="",chief=""},{}
    local positions={}
    local dirty,locked=false,false
    if host.storage then
        local ok,raw=pcall(host.storage.get,key)
        if not ok then locked=true
        elseif raw~=nil and raw~="" then
            local good,l,o,ss=pcall(parse,raw)
            if good then level,officers,sites=l,o,ss else locked=true end
        end
    end
    local function record(s)
        if not sites[s.k] then sites[s.k]=site() end
        return sites[s.k]
    end
    function api.flush()
        if not dirty or locked or not host.storage then return end
        local rows={table.concat({"1",level,officers.director,officers.chief},"|")}
        for k,r in pairs(sites) do
            local f={k,r.policy,r.regulars,r.pressure,r.order,r.concern,Autonomy.encode(r.ops)}
            for name,p in pairs(r.products) do
                table.insert(f,table.concat({name,p.qty,p.income,p.cost,p.unknown},":"))
            end
            table.insert(rows,table.concat(f,"|"))
        end
        local raw=table.concat(rows,";")
        local ok,result=pcall(host.storage.set,key,raw)
        local read,value=pcall(host.storage.get,key)
        if not ok or result==false or not read or value~=raw then
            locked=true
            pcall(host.events.emit,"drug_state","M|Firma - Falha ao gravar dados da organizacao")
        else dirty=false end
    end
    local function active(s,w,role)
        return s.open and not s.losing and not (biz.recovering and biz.recovering(w)) and w.role==roles[role] and w.active and w.owed<w.wage*2 and w.loyalty>=60
    end
    local function find(role)
        if officers[role]=="" then return end
        for _,s in pairs(owned()) do
            for _,w in ipairs(s.staff) do
                if w.id==officers[role] and w.role==roles[role] then return w,s,active(s,w,role) end
            end
        end
    end
    function api.revoke(w)
        for role,id in pairs(officers) do if w.id==id then officers[role]="";dirty=true end end
    end
    local auto=Autonomy.new(biz,owned,history,function(s) return record(s).ops end,function() return level end,function()
        dirty=true
        api.flush()
        return not locked and not dirty
    end)
    api.feed,api.influence,api.gross,api.cancelPause=auto.feed,auto.influence,auto.gross,auto.cancelPause
    function api.products(s) return record(s).products end
    function api.supply(s) return record(s).ops end
    function api.operations(s)
        if locked then return false end
        return auto.operations(s)
    end
    function api.lost(k)
        sites[k]=nil;dirty=true
        for _,r in pairs(sites) do
            if r.ops.dest==k then r.ops.dest,r.ops.enabled="",false end
        end
    end
    local function goal()
        local n,open,sales,units,managers,safe,elite=0,0,0,0,0,0,0
        for _,s in pairs(owned()) do
            n+=1
            if s.open then open+=1 end
            units+=s.totalSales
            sales+=s.totalIncome
            if s.guards>0 then safe+=1 end
            if s.tier==5 then elite+=1 end
            if s.localManager then managers+=1 end
        end
        if level==1 then return "Unidades vendidas",units,25
        elseif level==2 then return "Bocas abertas",open,2
        elseif level==3 then return "Gerentes locais ativos",managers,1
        elseif level==4 then return "Bocas com seguranca",safe,2
        elseif level==5 then return "Receita acumulada",sales,250000
        elseif level==6 then return "Bocas de nivel 5",elite,3 end
        if level==7 then
            local count=0
            for _,s in ipairs(owned()) do
                if s.open and s.shop==1 and api.influence(s)>=60 then count+=1 end
            end
            return "Fachadas com influencia 60",count,4
        end
        return "Bocas na rede",n,n
    end
    function api.advance()
        if locked then return end
        local old=level
        while level<8 do
            local _,have,need=goal()
            if have<need then break end
            level+=1
            dirty=true
        end
        if level~=old then
            pcall(host.events.emit,"drug_state","M|Firma - "..titles[level].." - "..benefits[level])
            return true
        end
    end
    function api.slots(s) return (level>=5 and s.hq and 1 or 0)+(level>=7 and 1 or 0) end
    function api.defense(s)
        if not s.open or s.guards==0 then return 0 end
        local _,base,on=find("chief")
        return on and (base==s and 10 or 6) or 0
    end
    function api.managed(s)
        local _,_,on=find("director")
        return on and s.open and record(s).policy==3 or false
    end
    pcall(host.events.on,"firma_home_locations",function(data)
        if type(data)~="string" then return end
        positions={}
        for row in data:gmatch("[^;]+") do
            local k,x,y=row:match("^([a-w])|([%d.%-]+)|([%d.%-]+)|")
            if tonumber(x) and tonumber(y) then positions[k]={tonumber(x),tonumber(y)} end
        end
    end)
    pcall(host.events.on,"firma_neighbor",function(k)
        local s=biz.get(k)
        if s and s.open and not locked then record(s).concern=1;dirty=true end
    end)
    local function district(s)
        local idx=string.byte(s.k)-96
        if profiles[idx] then return profiles[idx] end
        local p=positions[s.k]
        if not p then return 1+(string.byte(s.k)-97)%4 end
        return 1+(math.floor(p[1]/400)+math.floor(p[2]/400)*3)%4
    end
    local function label(role)
        local w,_,on=find(role)
        if not w then return "Vago" end
        return w.name..(on and "" or " (pausa)")
    end
    local localRival={}
    pcall(host.events.on,"firma_influence",function(raw)
        if type(raw)~="string" then return end
        local nextRival={}
        for row in raw:gmatch("[^;]+") do
            local k,name,pct,zone=row:match("^([a-w])|([^|]+)|(%d+)|(%a+)$")
            if k and (zone=="rival" or zone=="rivalBorder" or zone=="war") and name~="Firma" then
                nextRival[k]={name=name,pct=math.clamp(tonumber(pct),0,100)}
            end
        end
        localRival=nextRival
    end)
    local marketShift=require(vise and "firma_market" or "./firma_market").new(host)
    function api.summary(s)
        local r=record(s)
        local districtId=district(s)
        local day=s.days
        local seed=(day*17+string.byte(s.k)*7+districtId*3)%31
        local event=events[seed<5 and seed+1 or level>=6 and seed==6 and 6 or 1]
        local pos=positions[s.k]
        local nearby=localRival[s.k]
        local competition=nearby and 6+math.floor((100-nearby.pct)*0.12) or s.zone=="rival" and 12 or s.zone=="war" and 18 or 0
        local shift=marketShift(s,pos,r.pressure,competition,districtId)
        local demand=100+shift.demand+({0,6,10,-4,0})[districtId]+event[2]-competition+math.floor((s.rep-45)/4+r.regulars/5-r.pressure*0.55)
        local price=100
        local decision="Padrao"
        local delegated=r.policy==3 and s.manager and s.auto
        if r.order==1 or (r.order==0 and delegated and r.pressure>=45) then
            decision="Moderar";demand=math.floor(demand*0.65)
        elseif r.order==2 or (r.order==0 and delegated and demand>105) then
            decision="Volume";demand+=15
        elseif r.order==3 or r.order==0 and delegated then
            decision="Fidelizar";demand-=6
        end
        local localName,regionalName="Vago","Vago"
        for _,worker in ipairs(s.staff) do
            if worker.role=="Gerente" and active(s,worker,"director") then localName=worker.name;break end
        end
        if s.regional then
            for _,base in pairs(owned()) do
                for _,worker in ipairs(base.staff) do
                    if worker.id==s.supervisor then regionalName=worker.name end
                end
            end
        end
        return {shift=shift,rep=s.rep,localName=localName,regionalName=regionalName,level=level,title=titles[level],event=event[1],demand=math.clamp(demand,35,165),price=math.clamp(price,70,135),
            regulars=r.regulars,director=label("director"),chief=label("chief"),pressure=r.pressure,competition=competition,
            district=markets[districtId],decision=decision,policy=choices[r.policy],locked=locked}
    end
    -- Share the existing contact list and its saved preferences. Do not add
    -- duplicate customers, manipulate loyalty or settle an unrelated order.
    local contacts={}
    pcall(host.events.on,"drug_state",function(raw)
        if type(raw)~="string" or not raw:match("^L|%d+|") then return end
        local list={}
        for name,loy,fav,count in raw:sub(raw:find("|",3,true)+1):gmatch("([^,:]+):(%d+):([^,:]+):(%d+)") do
            if tonumber(loy)>0 then table.insert(list,{name=name,fav=fav,loyalty=tonumber(loy),orders=tonumber(count)}) end
        end
        table.sort(list,function(a,b)return a.name<b.name end)
        contacts=list
    end)
    pcall(host.events.on,"firma_supplier_terms",function(raw)
        local name,credit=raw:match("^([^|]+)|(%d+)$")
        if name then api.supplier={name=name,credit=tonumber(credit)} end
    end)
    function api.contact(s,face)
        if not face or #contacts==0 or face>record(s).regulars then return end
        return contacts[(string.byte(s.k)-97+face-1)%#contacts+1]
    end
    -- A stable local face returns more often as repeat business grows.
    function api.regular(s,serial,count)
        local n=record(s).regulars
        if n==0 or count<1 then return end
        local seed=string.byte(s.k)
        if (serial*37+seed)%100<math.min(55,10+n) then
            return 1+(seed+math.floor(serial/7)%math.min(n,count))%count
        end
    end
    function api.sale(s,qty,details)
        if locked then return end
        local r=record(s)
        r.pressure=math.min(100,r.pressure+math.clamp(math.ceil(qty/2),2,20))
        if s.rep>=35 and r.pressure<85 then r.regulars=math.min(100,r.regulars+(api.summary(s).decision=="Fidelizar" and 2 or 1)) end
        for item in tostring(details or ""):gmatch("[^,]+") do
            local name,q,gross,cost=item:match("^([%w ]+)=(%d+)=(%d+)=?([%d.]*)$")
            if not name then continue end
            local row=r.products[name] or {qty=0,income=0,cost=0,unknown=0}
            row.qty+=tonumber(q);row.income+=tonumber(gross)
            if tonumber(cost) then row.cost+=math.round(tonumber(cost)*100) else row.unknown+=tonumber(q) end
            r.products[name]=row
        end
        dirty=true
    end
    function api.hour(s)
        if locked then return end
        local r=record(s)
        if r.pressure>0 then r.pressure=math.max(0,r.pressure-(s.open and 1 or 3));dirty=true end
        if r.concern>0 then
            r.concern=0;dirty=true
            if s.open then
                s.heat=math.min(100,s.heat+2)
                history(s,"Reclamacao de vizinho. Movimento alto.",true,"security","Gerente","Vizinhanca")
            end
        end
    end
    function api.daily(s)
        local r=record(s)
        if locked then return end
        if s.sales==0 or s.debt>0 then r.regulars=math.max(0,r.regulars-3) end
        r.order=0;dirty=true
        local t=api.summary(s)
        if t.event~="Dia comum" then history(s,t.event.." - demanda "..t.demand.."%",true,"finance","Gerente","Mercado") end
        if s.manager and r.policy>1 and (s.mode=="Mista" or s.mode=="Vendas") then
            local msg=r.policy==3 and s.auto and "Estrategia: "..t.decision or (r.pressure>40 and "Sugiro moderar as vendas." or "Sugiro fidelizar clientes.")
            history(s,msg,true,"finance","Gerente","Gestao")
        end
    end
    function api.action(s,kind,arg,id)
        if locked then return false,"Organizacao protegida" end
        local r=record(s)
        if kind=="supply" or kind=="front" then return auto.action(s,kind,arg) end
        local oldPolicy,oldOrder,oldOfficer=r.policy,r.order,officers[kind]
        if kind=="policy" then
            local n=tonumber(arg)
            if not n or not choices[n] then return false,"Politica invalida" end
            if n==3 and level<2 then return false,"Exige nivel 2" end
            if n==3 and not s.localManager and not s.regional and not select(3,find("director")) then return false,"Nomeie um gerente" end
            r.policy=n
        elseif roles[kind] then
            if level<(kind=="director" and 4 or 3) then return false,"Nivel insuficiente" end
            if arg=="none" then officers[kind]=""
            else
                local chosen
                for _,base in pairs(owned()) do
                    for _,w in ipairs(base.staff) do
                        if w.id==arg and active(base,w,kind) then chosen=w end
                    end
                end
                if not chosen then return false,"Funcionario indisponivel" end
                officers[kind]=chosen.id
            end
        elseif kind=="order" then
            local order=tonumber(arg)
            if not order or order%1~=0 or order<0 or order>3 then return false,"Ordem invalida" end
            if id and id~="" then
                local letter=mail and mail.find and mail.find(id)
                if not letter or letter[3]~=s.k then return false,"Recado expirado" end
            end
            if not s.manager then return false,"Sem gerente ativo" end
            r.order=order
        else return false,"Comando invalido" end
        dirty=true
        api.flush()
        if locked then
            r.policy,r.order=oldPolicy,oldOrder
            if roles[kind] then officers[kind]=oldOfficer end
            return false,"Falha ao gravar a direcao"
        end
        if kind=="policy" and r.policy==3 then s.auto=true end
        if kind=="order" and mail then
            pcall(mail.post,s,"Combinado. "..api.summary(s).decision.." ate o fechamento.","finance","Gerente","Resposta")
        end
        local msg=kind=="policy" and choices[r.policy] or kind=="order" and "Orientacao enviada" or "Direcao atualizada"
        return true,msg
    end
    function api.build(s,page,id,add,money)
        local t=api.summary(s)
        local r=record(s)
        if locked then add("Dados protegidos","Somente leitura") end
        if page=="supply" or page=="fronts" then return auto.build(s,page,add,money,id) end
        if page=="empire" then
            local text,have,need=goal()
            add(t.title,"Nivel "..level)
            add(text,have.."/"..need)
            if level<8 then add("Proximo",titles[level+1]) end
            for i,b in ipairs(benefits) do add(i.." "..b,i<=level and "Ativo" or "Bloqueado") end
            add("Direcao",t.director,"view|leaders")
            return "Organizacao",level.."/8","Metas da rede",""
        elseif page=="regulars" then
            for i=1,math.min(4,#contacts,r.regulars) do
                local c=api.contact(s,i)
                add(c.name,c.fav)
                add("Fidelidade",c.loyalty.."/10")
            end
            if r.regulars==0 or #contacts==0 then add("Sem clientes vinculados") end
            return "Clientes recorrentes","Balcao","Preferencia se disponivel",""
        elseif page=="market" then
            add("Perfil da area",t.district)
            add("Evento",t.event)
            add("Demanda",t.demand.."%")
            add("Preco local",t.price.."%")
            add("Policia","-"..t.shift.police.." pts")
            if t.shift.conflict then add("Conflito","-30 pts") end
            add("Qualidade","Por lote")
            if localRival[s.k] then add("Rival na area",localRival[s.k].name) end
            add("Concorrencia rival","-"..t.competition.."%")
            add("Saturacao",t.pressure.."%")
            add("Reputacao",s.rep.."%")
            add("Clientes fieis",tostring(t.regulars),"view|regulars")
            if api.supplier then add(api.supplier.name,"Credito "..money(api.supplier.credit)) end
            add("Estrategia",t.decision,"view|respond")
            add("Margem por produto","Ver","view|profits")
            return "Mercado",t.district,"Media de referencia","100%"
        elseif page=="profits" then
            local names={}
            for name in pairs(r.products) do table.insert(names,name) end
            table.sort(names)
            if #names==0 then add("Aguarde novas vendas") end
            for _,name in ipairs(names) do
                local a=r.products[name]
                add(name,a.qty.." un.")
                add("Receita",money(a.income))
                local gross=math.round(a.income-a.cost/100)
                add("Lucro bruto",a.unknown>0 and "Custo incompleto" or (gross<0 and "-" or "")..money(math.abs(gross)))
            end
            return "Produtos","Acumulado","Desde a atualizacao",""
        elseif page=="leaders" then
            add("Organizacao",t.title,"view|empire")
            add("Gerente geral",t.director,"view|director")
            add("Chefe de seguranca",t.chief,"view|chief")
            add("Gerencia regional",s.regional and "Ativa" or "Vincular","view|regions")
            add("Gerente local",s.localManager and "Ativo" or "Equipe","view|staff")
            add("Diretriz comercial",t.decision,"view|respond")
            for i,choice in ipairs(choices) do
                add(choice,r.policy==i and "Atual" or "Escolher",r.policy~=i and "govern|policy|"..i or nil)
            end
            add("Consultiva","Sugere no dia")
            add("Delegada","Ajusta volume")
            add("Gestao automatica",s.auto and "Ligada" or "Desligada","auto")
            return "Direcao",t.policy,"Autonomia comercial",""
        elseif roles[page] then
            local min=page=="director" and 4 or 3
            add("Cargo atual",t[page])
            if level<min then add("Exige nivel "..min,"Metas","view|empire")
            else
                if officers[page]~="" then add("Remover cargo","Confirmar","govern|"..page.."|none") end
                if page=="director" then add("Cobre filiais","Delegadas")
                else add("Equipe com guarda","+6 defesa");add("Base do chefe","+10 defesa") end
                for _,base in pairs(owned()) do
                    for _,w in ipairs(base.staff) do
                        if w.role~=roles[page] then continue end
                        local valid=active(base,w,page)
                        add(w.name,valid and base.name or "Indisponivel",valid and "govern|"..page.."|"..w.id or nil)
                    end
                end
                add("Funcao exigida",roles[page]);add("Lealdade minima","60")
            end
            return page=="director" and "Gerente geral" or "Chefe de seguranca","Rede","Sem novo salario",""
        elseif page=="respond" then
            if id and id~="" and mail and mail.find then
                local a=mail.find(id)
                if not a or a[3]~=s.k then return "Recado expirado","","","" end
                add("Assunto",a[9]);add("Remetente",a[5])
            end
            add("Atual",t.decision)
            if s.manager then
                for i,title in ipairs({"Moderar","Priorizar volume","Fidelizar clientes","Seguir politica"}) do
                    add(title,({"Menos demanda","Mais demanda","Mais recorrencia","Restaurar"})[i],"govern|order|"..(i%4).."|"..(id or ""))
                end
            else add("Sem gerente","Equipe","view|staff") end
            return "Orientar gerente","Local","Ate o fechamento",""
        end
    end
    return api
end
return M
