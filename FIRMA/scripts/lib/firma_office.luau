local M={}
local function installed(key,k,biz)
    if key~="Reforma" and key~="Oculto" and biz.equipmentInstalled and not biz.equipmentInstalled(k,key) then return "Guardado" end
    if key=="Cameras" then return "Ativas" end
    if key=="Reforma" or key=="Porta" then return "Ativa" end
    return "Ativo"
end
local zoneNames={own="Seu",neutral="Neutro",rival="Rival",war="Guerra"}
local descriptions={Vendedor="Vendas locais",Gerente="Automacao",Seguranca="Defesa",Embalador="Volume",Motorista="Transferencias",Recrutador="Contratacao"}
local function name(h) return (h[2]:gsub("^Boca d[aeo] ","")) end
local function employee(s,id)
    for _,w in ipairs(s.staff) do if w.id==id then return w end end
end
function M.new(host,p,refresh,c,engine,money,icons)
    local function import(name)
        local ok,module=pcall(require,name)
        if ok then return module end
        return require("./"..name) -- Standalone Luau uses relative paths.
    end
    local Diplomacy=import("firma_diplomacy")
    local diplomacy=Diplomacy.new(host,refresh)
    local ui,io,zones,locations,queue={},{},{},{},{}
    local serial,nextPosts,tick=0,0,0
    local stamp=tostring(math.random(1,999999999))
    local function answer(id,a,b,products)
        local q=queue[id]
        if not q then return end
        queue[id]=nil
        if q.action=="sell" then q.done(a,b,products)
        elseif q.action=="move" then q.done(b,products)
        elseif q.action=="seize" then q.done(a==1 and b or nil)
        else q.done(a==1) end
    end
    local function request(action,k,n,done,to)
        serial+=1
        local id=stamp.."_"..serial
        queue[id]={action=action,done=done,deadline=tick+5400}
        local payload=table.concat({id,action,k,n},"|")..(to and "|"..to or "")
        local ok,count=pcall(host.events.emit,"firma_biz_request",payload)
        if not ok or count==0 then answer(id,0,0) end
    end
    pcall(host.events.on,"firma_biz_response",function(s)
        if p.living then p.living.response(s) end
        local f=string.split(s,"|")
        answer(f[1],tonumber(f[2]) or 0,tonumber(f[3]) or 0,f[4])
    end)
    function ui.handoff(k,i,n,give,done)
        request(give and "handIn" or "handOut",k,n,done,tostring(i))
    end
    function io.entry(kind,amount,source,detail)
        if p.book then p.book.record(kind,amount,source,detail) end
    end
    function io.seize(k,n,cb) request("seize",k,n,cb) end
    function io.sell(k,n,cb,price,preferred)
        local quote=tostring(price or 100)
        request("sell",k,n,cb,preferred and quote.."|"..preferred or quote)
    end
    function io.transfer(k,to,n,cb,item,floor,target,minimum)
        local detail=item and to.."|"..item or to
        if floor~=nil and target~=nil then detail=table.concat({to,item or "",floor,target},"|") end
        if minimum then detail=detail.."|"..minimum end
        request("move",k,n,cb,detail)
    end
    function io.payout(n,cb) request("payout","0",n,cb) end
    function io.charge(n,cb) request("charge","0",n,cb) end
    function io.zone(k) return zones[k] or "neutral" end
    pcall(host.events.on,"firma_zones",function(s)
        for k,z in s:gmatch("([a-w])|(%a+)") do zones[k]=z end
    end)
    pcall(host.events.on,"firma_home_locations",function(s)
        locations={}
        for row in s:gmatch("[^;]+") do
            local f=string.split(row,"|")
            if #f>=4 then locations[f[1]]=table.concat(f,"|",1,4) end
        end
        nextPosts=0
    end)
    io.mail=p.mail
    local biz=engine.new(host,refresh,io)
    biz.finance=import("firma_finance").new(host,biz,p,money,import("firma_properties"))
    local function sellerStatus(s,w)
        if not w.active then return "Pausa" end
        if w.owed>=w.wage*2 then return "Sem salario" end
        if not s.open then return "Fechada" end
        if s.outage>0 then return "Em reparo" end
        if s.mode~="Mista" and s.mode~="Vendas" then return "Sem vendas" end
        for _,h in ipairs(p.homes or {}) do
            if h[1]~=s.k or not h[14] or h[14]=="" then continue end
            for _,q in ipairs(string.split(h[14],",")) do
                if (tonumber(q) or 0)>0 then return "Ativo" end
            end
            return "Sem estoque"
        end
        return "Sem dados"
    end
    function ui.sellers()
        local active,total=0,0
        for k in ("abcdefghijklmnopqrstuvw"):gmatch(".") do
            local s=biz.get(k)
            if s and not s.losing then
                for _,w in ipairs(s.staff) do
                    if w.role=="Vendedor" then
                        total+=1
                        if sellerStatus(s,w)=="Ativo" then active+=1 end
                    end
                end
            end
        end
        return active,total
    end
    function ui.cash()
        local cash,gap=0,0
        for k in ("abcdefghijklmnopqrstuvw"):gmatch(".") do
            local s=biz.get(k)
            if s and not s.losing then
                cash+=s.cash
                gap+=math.abs(s.cashGap or 0)
            end
        end
        return cash,gap
    end
    ui.biz=biz
    ui.personalCharge,ui.personalRefund=io.charge,io.payout
    p.business=biz
    ui.space=import("firma_space").new(host,biz,p,refresh)
    local previous
    function ui.step(now)
        tick=now
        for id,q in pairs(queue) do if now>=q.deadline then answer(id,0,0) end end
        if previous~=p.homes or now>=nextPosts then
            previous=p.homes
            biz.sync(p.homes)
            local lines={}
            for k,location in pairs(locations) do
                local s=biz.get(k)
                if not s then continue end
                local models={}
                if s.open then
                    for _,w in ipairs(s.staff) do
                        if w.role=="Seguranca" and w.active and w.owed<2*w.wage and not (biz.recovering and biz.recovering(w)) then table.insert(models,w.model) end
                    end
                end
                table.insert(lines,location.."|"..table.concat(models,","))
            end
            pcall(host.events.emit,"firma_posts",table.concat(lines,";"))
            nextPosts=now+150
        end
        ui.space.step(now)
        biz.step(now)
    end
    function ui.active() return p.view and p.view:sub(1,4)=="biz|" end
    local stack={}
    function ui.back(sel)
        if ui.decor and p.view and p.view:match("^biz|[a-w]|view|layout$") and ui.decor.back() then
            p.ask,p.message=nil,nil
            refresh()
            return 1
        end
        local item=table.remove(stack)
        p.detail(item and item.view or nil,sel)
        return item and item.sel or 1
    end
    function ui.act(cmd,sel,now)
        local f=string.split(cmd,"|")
        local k,action,arg,extra=f[2],f[3],f[4],f[5]
        local s=biz.get(k)
        if not s then return p.detail(nil,sel) end
        if action=="back" then return ui.back(sel) end
        if action=="visual" and biz.visual then p.notice(biz.visual(s,arg),now);return sel end
        if action=="diplomacy" then
            local ok,msg=diplomacy.act(arg)
            if msg then p.notice(msg,now) end
            refresh()
            return sel
        end
        if action=="space" then
            local leave=ui.space.act(s,arg,extra,now)
            refresh()
            return leave and ui.back(sel) or sel
        end
        if action=="region" then
            local ok,msg=ui.regions.act(k,arg,extra)
            if msg then p.notice(msg,now) end
            refresh()
            return sel
        end
        if action=="decor" then
            local target,msg=ui.decor.act(k,arg,extra,now)
            if msg then p.notice(msg,now) end
            refresh()
            return target or sel
        end
        if action=="view" then
            if arg=="move" then pcall(host.events.emit,"firma_home_stock_ask","") end
            if arg=="layout" then ui.decor.enter();if extra=="gear" then ui.decor.category=5;cmd="biz|"..k.."|view|layout" end end
            if not ui.active() then stack={} end
            table.insert(stack,{view=p.view,sel=sel})
            return p.detail(cmd,sel)
        end
        if (action=="pin" or action=="unpin") and p.pin and employee(s,arg) then
            if p.confirm(cmd,action=="pin" and "Fixar neste ponto" or "Posto automatico",now) then
                p.notice(p.pin(k,arg,action=="unpin"),now)
            end
            return sel
        end
        local label
        if biz.pending and action=="hire" then p.notice("Aguarde o pagamento",now);return end
        if action=="govern" then
            label=(arg=="supply" or arg=="front") and "Alterar operacao" or arg=="policy" and "Mudar autonomia" or arg=="order" and "Enviar orientacao" or "Alterar cargo"
            arg={kind=arg,value=extra,id=f[6]}
        elseif action=="lawyer" then label="Advogado "..money(1500)
        elseif action=="hire" then
            local r=c.find(extra)
            if not r then p.notice("Candidato indisponivel",now);return end
            label=money(biz.fee(k,arg))
            arg={candidate=r,role=arg}
        elseif action=="enterprise" then
            local o=biz.offers[arg]
            if not o or s[arg]~=0 or s.busy then return sel end
            label=o[1].." "..money(o[2])
        elseif action=="upgrade" then
            local price=biz.cost(k,arg)
            if not price or s.busy then p.notice(s.busy and "Pagamento pendente" or "Ja instalada",now);return sel end
            label=arg.." "..money(price)
        elseif action=="deposit" or action=="surplus" or action=="cover" then
            arg=tonumber(arg)
            label=(action=="surplus" and "Sacar " or "Depositar ")..money(arg)
        elseif action=="transfer" then arg={id=arg,to=extra};label="Transferir"
        elseif action=="toggle" then label=s.open and "Suspender" or "Risco de perda total"
        elseif action=="hq" then label="Definir sede"
        elseif action=="collect" then label="Tudo "..money(s.cash)
        elseif action=="move" then
            arg,label=ui.shipments.order(s,arg,extra,f[6])
            if not arg then p.ask=nil;p.notice(label,now);return sel end
        elseif action=="mode" and arg then label="Atividade "..arg
        elseif action=="fire" then label="Demitir"
        elseif action=="train" then
            local w=employee(s,arg)
            local skill=tonumber(extra)
            if not w or not skill or not biz.skills[skill] then return sel end
            arg={id=arg,skill=skill}
            label=biz.skills[skill].." "..money(biz.traits.training)
        elseif action=="raise" then
            local w=employee(s,arg)
            if not w then return sel end
            label="Diaria "..money(biz.nextWage(w))
        elseif action=="promote" then label="Promover" end
        if label and not p.confirm(cmd..label,label,now) then return end
        local ok,msg=biz.act(k,action,arg)
        nextPosts=0
        local target=sel
        if ok and action=="move" then
            target=ui.back(sel)
            target=ui.back(target)
        elseif ok and (action=="fire" or action=="transfer" or action=="hire") then
            target=ui.back(sel)
            if action=="transfer" then target=ui.back(target) end
        end
        if msg then p.notice(msg,now) end
        refresh()
        return target
    end
    function ui.build(row)
        local f=string.split(p.view,"|")
        local k,page,id=f[2],f[4],f[5]
        local s=biz.get(k)
        local function add(label,value,action)
            row(icons.dot,label,value or "",action and "biz|"..k.."|"..action or nil)
        end
        if not s then add("Voltar","Imoveis","back");return "Indisponivel","","","" end
        local title=s.name:gsub("^Boca d[aeo] ","")
        local value=s.open and "Aberta" or "Pausada"
        local hint,right="Caixa",money(s.cash)
        local function balance(n) return n<0 and "-"..money(-n) or money(n) end
        local function people() return #s.staff.."/"..s.slots end
        local function traits(w)
            local info=biz.profile(w)
            add("Ambicao",info.ambition.."/100")
            add("Experiencia diaria",info.fast and "+25 XP" or "+20 XP")
            add("Disciplina",info.discipline.."/100")
            add("Risco de desvio",info.honest and "Metade" or "Normal")
            add("Competencia",info.competence.."/100")
            add("Coragem",info.courage.."/100")
            add("Como seguranca",info.brave and "+"..biz.traits.courageBonus.." defesa" or "Normal")
        end
        if page=="site" or page=="name" or page=="batches" or page=="batchworker" then
            title,value,hint,right=ui.space.build(s,page,id,add)
        elseif page=="limits" or page=="journal" or page=="worth" or page=="result" or page=="average" then
            title,value,hint,right=biz.finance.build(s,page,id,add)
        elseif page=="diplomacy" then
            title,value="Faccoes","Relacoes"
            diplomacy.build(add)
            hint,right="Negociacoes","Rede"
        elseif page=="empire" or page=="leaders" or page=="chief" or page=="director" or page=="respond"
            or page=="market" or page=="regulars" or page=="profits" or page=="supply" or page=="fronts" then
            title,value,hint,right=biz.empire.build(s,page,id,add,money)
        elseif page=="main" then
            if s.alert>0 then add("Risco de tomada",s.alert.." h","view|security") end
            add(s.open and "Suspender" or "Abrir operacao",s.busy and "Aguarde" or "Enter","toggle")
            add("Evolucao","Nv "..s.tier.." / 5","view|tier")
            add("Equipe local",people(),"view|staff")
            add("Personalizar","Nome e postos","view|site")
            add("Producao","Lotes e equipe","view|batches")
            add("Empresas",(s.shop+s.warehouse+s.van).."/3","view|company")
            if biz.police then add("Policia",biz.police.label(s),"view|police") end
            add("Diagnostico","Ver","view|check")
            add("Financeiro",money(s.cash),"view|finance")
            add("Painel da rede","Gerir","view|network")
            local overview=biz.empire.summary(s)
            add("Mercado",overview.demand.."%","view|market")
            add("Organizacao",overview.title,"view|empire")
            add("Direcao",overview.policy,"view|leaders")
            add("Faccoes","Ver","view|diplomacy")
            add("Gestao regional",s.regional and "Ativa" or "Gerentes","view|regions")
            add("Decoracao",s.inside and "Editar" or "Ver catalogo","view|layout")
            add("Seguranca",s.security.."%","view|security")
            add("Melhorias","Nv "..s.level,"view|upgrades")
            add("Estoque local","Ver","view|stock")
            add("Atividade",s.mode,"view|activity")
            add("Abastecimento","Programar","view|supply")
            add("Gestao",s.auto and (s.manager and "Auto" or "Sem gerente") or "Manual","auto")
            add("Enviar estoque","Destino","view|move")
            add("Historico",tostring(#s.history),"view|history")
            add("Sede",s.hq and "Atual" or "Definir",not s.hq and "hq" or nil)
            add("Reputacao",s.rep.."%")
            hint,right="Resultado hoje",balance(s.income-(s.operatingExpense or s.expense))
            if s.outage>0 then hint,right="Reparo",s.outage.." h"
            elseif s.surge>0 then hint,right="Demanda alta",s.surge.." h" end

        elseif page=="check" then
            title,value="Diagnostico",s.open and "Aberta" or "Pausada"
            hint,right="Ver detalhes","Enter"
            if s.alert>0 then add("Invasao em",s.alert.." h","view|security") end
            if not s.open then add("Abrir operacao","Confirmar","toggle") end
            local free=biz.available(s)
            if s.debt>0 then add("Em atraso",money(s.debt),"view|finance") end
            if free<0 then add("Falta na folha",money(-free),"view|finance")
            else add("Folha coberta",money(s.payroll),"view|finance") end
            local function job(label,role,ready,reason)
                local best,score=nil,-1
                for _,w in ipairs(s.staff) do
                    if w.role~=role then continue end
                    local points=(w.active and 200 or 0)+(w.owed<2*w.wage and 110 or 0)+w.loyalty
                    if score<points then best,score=w,points end
                end
                if not best then
                    local room=#s.staff<s.slots
                    add(label,room and "Contratar" or "Sem vaga",room and "view|pick|"..role or "view|staff")
                    return
                end
                local status=not best.active and "Em pausa" or best.owed>=2*best.wage and "Sem salario" or
                    role=="Gerente" and best.loyalty<biz.traits.trust and ("Faltam "..(biz.traits.trust-best.loyalty).." pts") or
                    reason or (s.open and ready or "Aguardando")
                add(label,status,"view|worker|"..best.id)
            end
            if s.manager then
                add("Gestao",s.auto and "Automatica" or "Manual")
                if s.regional then add("Gerente regional","Ativo","view|regions") end
            else job("Gerente","Gerente","Disponivel") end
            if s.mode=="Mista" or s.mode=="Vendas" then
                job("Vendedor","Vendedor","Disponivel",s.outage>0 and "Reparo "..s.outage.." h" or nil)
                local status="Sem dados"
                for _,h in ipairs(p.homes) do
                    if h[1]~=k or not h[14] or h[14]=="" then continue end
                    local types=0
                    for n in h[14]:gmatch("[^,]+") do if (tonumber(n) or 0)>0 then types+=1 end end
                    status=types==0 and "Vazio" or types==1 and "1 produto" or types.." produtos"
                end
                add("Estoque local",status,"view|stock")
            else add("Vendas locais",s.mode) end
            if s.count.Motorista>0 then add("Enviar estoque",biz.transferLimit(s).." un.","view|move")
            else job("Motorista","Motorista","Disponivel") end
            add("Defesa",s.security.."%","view|security")
            for _,w in ipairs(s.staff) do
                if (w.raiseDue or 0)>0 then add(w.name,"Pediu aumento","view|worker|"..w.id) end
            end
        elseif page=="layout" then
            title,value,hint,right=ui.decor.build(k,add)
        elseif page=="regions" then
            title,value,hint,right="Gestao regional","Bocas","Vincular unidade","Enter"
            ui.regions.build(k,add)
        elseif page=="activity" then
            title,value="Atividade",s.mode
            for _,mode in {"Producao","Deposito","Vendas","Mista","Distribuicao"} do
                add(mode,s.mode==mode and "Atual" or "Escolher",s.mode~=mode and "mode|"..mode or nil)
            end
            local sales=s.mode=="Vendas" or s.mode=="Mista"
            local auto=s.mode=="Producao" or s.mode=="Mista"
            if auto then
                add("Recolha do laboratorio",not s.manager and "Sem gerente" or s.auto and "Auto" or "Manual",s.manager and "auto" or "view|staff")
                add("Exige equipe no laboratorio")
            end
            if sales then add("Vendedores",tostring(s.count.Vendedor),"view|staff") end
            if s.mode=="Distribuicao" then add("Limite de envio","2x","view|supply") end
            if s.mode=="Deposito" then add("Sem vendas nem recolha") end
            add("Estoque local",s.capacity.." max.","view|stock")
            add("Enviar estoque",biz.transferLimit(s).." un.","view|move")
            hint,right="Alterar atividade","Enter"
        elseif page=="staff" then
            value=people()
            if #s.staff<s.slots then add("Contratar","Vagas","view|jobs")
            else add("Ampliar equipe","Reforma","view|upgrades") end
            for _,w in ipairs(s.staff) do add(w.name,w.role=="Vendedor" and sellerStatus(s,w) or w.active and w.role or "Pausa","view|worker|"..w.id) end
            if #s.staff>0 then
                add(s.open and "Suspender" or "Abrir operacao",s.open and "Aberta" or "Pausada","toggle")
                add("Financeiro",money(s.cash),"view|finance")
            end
            hint,right="Folha diaria",money(s.payroll)
        elseif page=="jobs" then
            value=people()
            for _,role in ipairs(biz.roles) do add(role,money(biz.fee(k,role)),"view|pick|"..role) end
            hint,right="Escolha a funcao","Admissao"
        elseif page=="pick" then
            title,value=id,money(biz.fee(k,id))
            for _,r in ipairs(c.list) do add(r.name,r.source.." "..r.steady,"hire|"..id.."|"..r.id) end
            if #c.list>0 then add("Comparar perfis","Abrir","view|profiles|"..id) end
            add("Funcao",descriptions[id])
            add("Confianca","0 a 100")
            hint,right="Salario diario",money(biz.pay[id].wage)
        elseif page=="profiles" then
            title,value="Candidatos",id
            hint,right="Ver detalhes","Enter"
            for _,r in ipairs(c.list) do
                local info=biz.profile(r)
                add(r.name,info.ambition.."/"..info.honesty.."/"..info.courage,"view|candidate|"..id.."|"..r.id)
            end
            add("Ordem dos valores","")
            add("1 Ambicao","XP")
            add("2 Disciplina","Desvios")
            add("3 Coragem","Defesa")
            add("Bonus a partir de",biz.traits.traitHigh.."/100")
        elseif page=="candidate" then
            local r=c.find(f[6])
            if r and biz.pay[id] then
                title,value=r.name,id
                add("Contratar",money(biz.fee(k,id)),"hire|"..id.."|"..r.id)
                add("Confianca",r.steady.."/100")
                traits(r)
                hint,right="Salario diario",money(biz.pay[id].wage)
            else title="Sem candidato" end
        elseif page=="personality" then
            local w=employee(s,id)
            if w then
                title,value=w.name,"Perfil"
                traits(w)
                add("Treinar","Abrir","view|training|"..id)
                hint,right="Bonus a partir de",biz.traits.traitHigh.."/100"
            else title="Sem vinculo" end
        elseif page=="training" then
            local w=employee(s,id)
            if w then
                title,value="Treinamento",w.name
                for i,label in ipairs(biz.skills) do
                    local score=biz.traitValue(w,i)
                    add(label,score.."/100",score<100 and "train|"..id.."|"..i or nil)
                end
                add("Ambicao","Experiencia")
                add("Disciplina","Menos desvios")
                add("Coragem","Defesa")
                add("Competencia","Experiencia e producao")
                add("Caixa local",money(s.cash))
                hint,right="Ate +10 pontos",money(biz.traits.training)
            end
        elseif page=="file" then
            local w=employee(s,id)
            if w then
                title,value="Historico individual",w.name
                add("Detencoes",tostring(w.booked or 0))
                add("Interrogatorios",tostring(w.questioned or 0))
                add("Informacoes reveladas",tostring(w.informed or 0))
                for _,line in ipairs(w.cases or {}) do add(line) end
                hint,right="Ultimos seis registros",""
            end
        elseif page=="worker" then
            local w=employee(s,id)
            if w then
                title,value=w.name,"Nv "..w.level
                local role=w.role
                local status=not w.active and "Pausa" or w.owed>=w.wage*2 and "Sem salario" or not s.open and "Fechada" or "Ativo"
                if role=="Vendedor" then status=sellerStatus(s,w) end
                add(role,w.detained and "Detido "..w.detained.."h" or status)
                if biz.staffRows then biz.staffRows(s,w,add) end
                if p.presence then
                    local visual=not w.active and "Pausa" or not s.open and "Fechada" or w.owed>=w.wage*2 and "Sem salario" or p.presence(k,w.id)
                    add("Presenca",visual)

                end
                if not w.active then add("Retomar","Enter","pause|"..id)
                elseif w.owed>0 then add("Pagar atrasos","Caixa","view|finance")
                elseif not s.open then add("Abrir operacao","Enter","toggle")
                elseif role=="Gerente" then
                    if w.loyalty<60 then add("Lealdade minima","60%")
                    else add("Gestao",s.auto and "Auto" or "Manual","auto") end
                elseif role=="Motorista" then add("Enviar estoque","Destino","view|move")
                elseif role=="Seguranca" then add("Ver defesa",s.security.."%","view|security")
                elseif role=="Recrutador" then add("Contratar","-20%","view|jobs")
                elseif s.mode=="Vendas" or s.mode=="Mista" then add("Ver mercadorias","Estoque","view|stock")
                else add("Mudar atividade",s.mode,"view|activity") end
                if w.active then add("Pausar","Enter","pause|"..id) end
                if role=="Gerente" then add("Gestao regional","Bocas","view|regions") end
                if p.pin then
                    add("Fixar posto aqui","Enter","pin|"..id)
                    if p.hasPost(k,id) then add("Posto automatico","Restaurar","unpin|"..id) end
                end
                add("Personalidade","Ver perfil","view|personality|"..id)
                add("Treinar atributos",money(biz.traits.training),"view|training|"..id)
                add("Historico policial",(w.booked or 0).." detencoes","view|file|"..id)
                add("Lealdade",w.loyalty.."%")
                add("Dias",tostring(w.days))
                add("Em atraso",money(w.owed))
                add((w.raiseDue or 0)>0 and "Aceitar pedido de aumento" or "Aumentar salario",money(biz.nextWage(w)),"raise|"..id)
                add("Promover","Gerente","promote|"..id)
                add("Transferir","Destino","view|transfer|"..id)
                add("Demitir","Enter","fire|"..id)
                hint,right="Salario diario",money(w.wage)
            else title="Sem vinculo" end
        elseif page=="move" or page=="cargo" or page=="quantity" then
            title,value,hint,right=ui.shipments.build(s,page,id,f[6],add)
        elseif page=="transfer" then
            title,value="Destino","Equipe"
            for _,h in ipairs(p.homes) do
                if h[1]~=k then add(name(h),h[5].." m","transfer|"..id.."|"..h[1]) end
            end
            if #p.homes<2 then add("Falta outro imovel") end
        elseif page=="stock" then
            title,value="Estoque","Local"
            add("Capacidade de entrada",tostring(s.capacity))
            for _,h in ipairs(p.homes) do
                if h[1]~=k then continue end
                local found=false
                for i,n in ipairs(string.split(h[14] or "",",")) do
                    if (tonumber(n) or 0)>0 and p.itemName[i] then
                        add(p.itemName[i],p.qty(tonumber(n),p.itemName[i]))
                        found=true
                    end
                end
                if not found then add(h[14]=="" and "Sem dados" or "Vazio") end
            end
            add("Enviar estoque","Destino","view|move")
        elseif page=="network" then
            local r=biz.network()
            title,value="Painel da rede",r.open.."/"..r.homes.." abertas"
            add("Organizacao",biz.empire.summary(s).title,"view|empire")
            add("Direcao","Gerir","view|leaders")
            add("Faccoes","Ver","view|diplomacy")
            add("Comparar bocas","Resultado","view|compare")
            add("Equipes","Gerir","view|roster")
            add("Ocorrencias","Por boca","view|reports")
            if p.mail then row(icons.dot,"Recados",p.mail.unread().." novos","view|mail") end
            add("Receita hoje",money(r.income))
            add("Custo operacional",money(r.operatingExpense or r.expense))
            add("Investimentos hoje",money(r.todayInvestment or 0))
            add("Resultado hoje",balance(r.income-(r.operatingExpense or r.expense)))
            add("Resultado ontem",balance(r.lastIncome-r.lastExpense))
            add("Caixa somado",money(r.cash))
            add("Falta reservar",money(r.shortfall))
            add("Sobra nas bocas",money(r.surplus))
            add("Folha por dia",money(r.payroll))
            add("Em atraso",money(r.debt))
            add("Receita total",money(r.totalIncome))
            add("Despesas totais",money(r.totalExpense))
            add("Inclui melhorias e RH",money(r.investment))
            add("Resultado total",balance(r.totalIncome-r.totalExpense))
            add("Margem",r.totalIncome>0 and math.floor(100*(r.totalIncome-r.totalExpense)/r.totalIncome).."%" or "-")
            hint,right="Repasse estimado",money(r.payout)
        elseif page=="compare" or page=="roster" or page=="reports" then
            local r=biz.network()
            title,value="Comparar bocas","Resultado hoje"
            hint,right="Abrir financeiro","Enter"
            if page=="compare" then
                table.sort(r.sites,function(a,b)
                    local x,y=a.income-(a.operatingExpense or a.expense),b.income-(b.operatingExpense or b.expense)
                    if x==y then return a.k<b.k end
                    return x>y
                end)
            elseif page=="roster" then
                title,value,hint="Equipes","Vagas usadas","Abrir equipe"
            else
                title,value,hint="Ocorrencias","Por boca","Abrir historico"
            end
            for _,site in ipairs(r.sites) do
                local label=name({site.k,site.name})
                local metric,target=balance(site.income-(site.operatingExpense or site.expense)),"finance"
                if page=="roster" then
                    metric,target=#site.staff.."/"..site.slots,"staff"
                elseif page=="reports" then
                    metric,target=#site.history.." registros","history"
                end
                row(icons.dot,label,metric,"biz|"..site.k.."|view|"..target)
            end
        elseif page=="policy" then
            local state=not s.open and "Fechada" or not s.manager and "Sem gerente" or
                not s.auto and "Manual" or s.alert>0 and "Em alerta" or s.share==0 and "Retido" or "Ativo"
            title,value="Repasses",state
            add("Gestao",s.auto and "Automatica" or "Manual","auto")
            add("Reservar folha",s.reserveDays.." dia(s)","reserve")
            add("Repasse da sobra",s.share.."%","share")
            add("Reserva + dividas",money(biz.reserve(s)))
            add("Saldo livre",balance(biz.available(s)))
            add("Estimativa agora",money(biz.payout(s)))
            add("Fechamento","A cada 24h")
            add("Requer gerente","Leal")
            add("Risco de tomada","Pausa")
            hint,right="Caixa",money(s.cash)
        elseif page=="finance" then
            title,value="Financeiro",money(s.cash)
            local free=biz.available(s)
            add("Visao da rede","Resumo","view|network")
            add("Patrimonio","Rede","view|worth")
            add("Custo medio","Estoque","view|average")
            add("Resultado liquido","Comparar","view|result")
            add("Transferencias","Extrato","view|journal")
            add("Reserva e repasse",s.share.."%","view|policy")
            if free>0 then
                add("Sacar excedente",money(free),"surplus|"..free)
            elseif free<0 then
                add(s.reserveDays==1 and "Completar folha" or "Completar reserva",money(-free),"cover|"..(-free))
            else add("Folha coberta","Sem sobra") end
            add("Reserva necessaria",money(biz.reserve(s)))
            add("Recolher tudo",s.inside and money(s.cash) or "No local","collect")
            for _,n in ipairs({1000,5000,10000}) do add("Depositar",money(n),"deposit|"..n) end
            add("Resultado hoje",balance(s.income-(s.operatingExpense or s.expense)))
            add("Receita hoje",money(s.income))
            add("Custo operacional",money(s.operatingExpense or s.expense))
            add("Investimentos hoje",money(s.todayInvestment or 0))
            add("Folha diaria",money(s.payroll))
            add("Em atraso",money(s.debt))
            add("Resultado ontem",balance(s.lastIncome-s.lastExpense))
            add("Receita total",money(s.totalIncome))
            add("Despesas totais",money(s.totalExpense))
            add("Investimento",money(s.investment))
            hint,right="Resultado total",balance(s.totalIncome-s.totalExpense)
        elseif page=="police" and biz.police then
            title,value="Policia",biz.police.label(s)
            add("Investigacao",s.investigation.."%")
            add("Atencao",s.heat.."%")
            add("Ultima denuncia",({[0]="Nenhuma","Cliente","Morador"})[s.policeReport])
            add("Mandado de busca",s.policeRaid==1 and "Ativo" or "Nenhum")
            if biz.police.brief then biz.police.brief(s,add) end
            add("Advogado da equipe",s.counsel==1 and "Contratado" or money(1500),s.counsel~=1 and "lawyer" or nil)
            add("Tempo de detencao",s.counsel==1 and "6h" or "24h / com advogado 6h")
            for _,w in ipairs(s.staff) do
                if w.detained or (w.questioned or 0)>0 then add(w.name,w.detained and "Detido "..w.detained.."h" or "Historico","view|file|"..w.id) end
            end
            add("Buscas concluidas",tostring(s.warrants or 0))
            add("Depoimentos",tostring(s.interviews or 0))
            add("Prisoes",tostring(s.arrests or 0))
            add("Caixa apreendido",money(s.seizedCash))
            add("Estoque apreendido",s.seizedUnits.." un.")
            add("Historico","Ver","view|history")
            hint,right="Batida",s.policeRaid==1 and "Pendente" or "Sem ordem"
        elseif page=="company" then
            title,value="Empresas",money(s.shopTotal)
            add("Fachadas","Gerir","view|fronts")
            for _,key in ipairs({"warehouse","shop","van","accountant","mechanic"}) do
                local offer=biz.offers[key]
                add(offer[1],s[key]>0 and "Ativo" or money(offer[2]),"view|asset|"..key)
            end
            add("Hierarquia",s.hq and "Sede" or "Filial","view|chain")
            add("Enviar estoque",biz.transferLimit(s).." un.","view|move")
            hint,right="Receita da loja",money(s.shopTotal)
        elseif page=="chain" then
            title,value="Hierarquia",s.hq and "Sede" or "Filial"
            add("Direcao","Jogador")
            add("Gerencia regional",s.regional and "Ativa" or "Vincular","view|regions")
            add("Gerencia local",s.localManager and "Ativa" or "Vaga","view|staff")
            add("Equipe local",people(),"view|staff")
            add("Especialistas",(s.accountant+s.mechanic).."/2","view|company")
            hint,right="Folha diaria",money(s.payroll)
        elseif page=="asset" and biz.offers[id] then
            local o=biz.offers[id]
            title,value=o[1],s[id]>0 and "Ativo" or money(o[2])
            add(o[3],"")
            if id=="shop" then
                add("Previsao em 24h",money(biz.empire.gross(s)))
                add("Exige ponto aberto","24 h")
            elseif id=="van" then
                add("Por nivel de motorista",s.van==1 and "500 un." or "250 > 500")
                add("Enviar estoque",biz.transferLimit(s).." un.","view|move")
            elseif id=="warehouse" then add("Capacidade atual",tostring(s.capacity))
            elseif id=="mechanic" then add("Reparos","5h para 2h")
            elseif id=="accountant" then add("Requer loja","") end
            local contract=id=="accountant" or id=="mechanic"
            if s[id]==0 then add(contract and "Contratar" or "Comprar",money(o[2]),"enterprise|"..id) end
            hint,right=contract and "Contrato" or "Ativo local","Pagamento unico"
        elseif page=="security" then
            if biz.police then add("Investigacao",biz.police.label(s),"view|police") end
            title,value="Seguranca",s.security.."%"
            add("Tomadas globais",biz.risk,"risk")
            add("Territorio",zoneNames[s.zone])
            if biz.police and biz.police.intel then biz.police.intel(s,add) end
            add("Guardas",tostring(s.guards),"view|staff")
            add("Suspeita",s.heat.."%")
            add("Melhorias","Abrir","view|upgrades")
            add("Retomada","Ctrl J / Gestao")
            if s.alert>0 then add("Suspender",s.alert.." h","toggle") end
            hint,right="Alerta",s.alert>0 and s.alert.." h" or "Nenhum"
        elseif page=="tier" then
            title,value="Evolucao",s.tier.."/5"
            add(s.tierName,"")
            add("Equipamentos ativos",s.equipmentCount.."/7","view|layout|gear")
            add("Conforto",s.comfort.."%")
            add("Produtividade",s.productivity.."%")
            add("Seguranca",s.security.."%","view|security")
            add("Vagas na equipe",people(),"view|staff")
            add("Capacidade de entrada",tostring(s.capacity),"view|stock")
            add("Reformas",s.upgrades.Reforma.."/4","view|benefit|Reforma")
            hint,right="Proximo nivel",s.tier==5 and "Maximo" or math.min(7-s.equipmentCount,2-s.equipmentCount%2).." equip."
        elseif page=="upgrades" then
            title,value="Melhorias","Nv "..s.tier
            for _,key in ipairs(biz.upgrades) do
                if key=="Computador" or key=="Sofa" and s.upgrades.Sofa==0 then continue end
                local price=biz.cost(k,key)
                local name=({Oculto="Estoque oculto",Porta="Porta reforcada",ArCondicionado="Ar-condicionado",Estante="Estante de estoque",Sofa="Sofa da equipe"})[key] or key
                if key=="Reforma" then name=name.." "..(s.level-1).."/"..biz.maxReforms end
                add(name,price and money(price) or installed(key,k,biz),"view|benefit|"..key)
            end
            hint,right="Ver efeito e preco","Enter"
        elseif page=="benefit" then
            local effects={Estante={"+5000 un. de entrada","Ate 10000 un. em estoque"},Sofa={"+50 de conforto","+2 lealdade/dia sem atrasos"},ArCondicionado={"+20% no volume de vendas","+50 de conforto"},Reforma={"+1 vaga na equipe","+3 de seguranca"},Porta={"+14 de seguranca","Reforca a entrada"},Alarme={"+10 de seguranca","+12 h de alerta"},Cameras={"+12 de seguranca","Defesa contra invasoes"},Cofre={"Perda em ataque: 15% a 3%","Desvio: 10% a 2%"},Oculto={"Multa: de 8% para 2%","Menos pressao policial"}}
            local info=effects[id]
            local cost=biz.cost(k,id)
            title,value=id=="Oculto" and "Estoque oculto" or id,s.busy and "Aguarde" or cost and money(cost) or installed(id,k,biz)
            hint,right=info[1],id=="Reforma" and "Nivel "..s.level or ""
            if id~="Reforma" and id~="Oculto" then
                if s.inside then
                    if p.personal and p.personal.auto() then
                        add("Instalar automaticamente",cost and money(cost) or "Reposicionar","decor|auto|"..id)
                        add("Posicionar "..title,"Manual","decor|equip|"..id)
                    else
                    add("Posicionar "..title,"Manual","decor|equip|"..id)
                    add("Instalar automaticamente",cost and money(cost) or "Reposicionar","decor|auto|"..id)
                end
                else add("Entre no imovel","Para instalar") end
            elseif cost and not s.busy then add("Comprar",money(cost),"upgrade|"..id) end
            add(info[2],"")
            add("Seguranca atual",s.security.."%")
            add("Equipe",people())
        elseif page=="history" then
            title,value="Historico",tostring(#s.history)
            for _,line in ipairs(s.history) do
                while #line>29 do
                    local cut=line:sub(1,29):match("^.*() ") or 30
                    add(line:sub(1,cut-1))
                    line=line:sub(cut):gsub("^ +","")
                end
                add(line)
            end
            if #s.history==0 then add("Sem movimentos") end
        end
        add("Voltar",page=="benefit" and "Melhorias" or page=="layout" and ui.decor.category and "Categorias" or "<","back")
        return title,value,hint,right
    end
    return ui
end
return M
