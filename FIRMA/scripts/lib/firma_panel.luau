-- Firma preferences and view state.
local M={development=false}
local function lookup(list,id)
    for _,v in list do if v[1]==id then return v end end
end
local function number(s) return tonumber(s) or 0 end
function M.new(host,refresh,units,names,money,icons)
    local p={itemName=names or {},qty=units and units.qty,indexes={},last=1,homes={},lots={},gangs={},districts={},history={},seen={}}
    local function read(k)
        if host.storage then
            local ok,v=pcall(host.storage.get,"firma_"..k)
            if ok then return v end
        end
    end
    local function store(k,v)
        if host.storage then pcall(host.storage.set,"firma_"..k,v) end
    end
    p.remember=read("remember")~="0"
    local function feed(event,key,min)
        pcall(host.events.on,event,function(s)
            if type(s)~="string" or s==p.seen[key] then return end
            local out={}
            for record in s:gmatch("[^;]+") do
                local f=string.split(record,"|")
                if #f>=min and f[1]~="" then table.insert(out,f) end
            end
            p.seen[key],p[key]=s,out
            refresh()
        end)
    end
    feed("firma_homes","homes",13)
    local captions={unknown="Verificar posse",absent="A venda",buy="Comprar",paying="Pagando",sell="Vender",residential="Residencia",
        confirm="Confirmar",active="Ativa",paused="Suspensa",closed="Encerrada"}
    local residences={}
    local function status(payload)
        if type(payload)~="string" then return end
        local f=string.split(payload,"|")
        local k=f[1]
        if not k:match("^[g-w]$") or not captions[f[2]] or not f[5] then return end
        if p.living then p.living.status(payload) end
        if residences[k] and residences[k].last==payload then return end
        residences[k]={state=f[2],inside=f[3]=="1",meters=tonumber(f[4]),name=f[5],price=tonumber(f[6]) or 0,id=f[7],entry=f[8]=="1",last=payload}
        refresh()
    end
    pcall(host.events.on,"firma_property_status",status)
    local function estateKey()
        return p.view and (p.view=="salton" and "g" or p.view:match("^house([h-w])$") or p.view:match("^estate([g-w])$"))
    end
    local types={Mansion="Mansao",Apartment="Apartamento",Houseboat="Casa flutuante",Cottage="Chale",Cabin="Cabana",Condo="Apartamento",Trailer="Trailer"}
    function p.here()
        for _,v in ipairs(p.homes) do
            if v[6]=="1" then return v[1],v[2],true end
        end
        for id,r in pairs(residences) do
            if r.inside and (r.state=="residential" or r.state=="confirm" or r.state=="sell" or r.state=="active") then
                return id,r.name,r.state=="active"
            end
        end
    end
    function p.estateInfo(key)
        local k=key or estateKey()
        local r=residences[k]
        if not r then return end
        local s=p.business and p.business.get(k)
        local info=table.clone(r)
        info.key,info.kind=k,r.name:match("^(%a+) %d+$") or types[r.name:match("(%w+)$")] or "Casa"
        info.capacity,info.slots=s and s.capacity or 5000,s and s.slots or 2
        return info
    end
    function p.saltonAction(action,tick)
        local k=estateKey()
        if not k then return end
        if p.living and action:match("^living") then p.living.act(k,action,tick);return end
        if action=="retire" then
            local biz=p.business
            if not biz or not biz.retire then p.notice("Gestao indisponivel",tick);return end
            local can,msg,value=biz.retire(k,true)
            if not can then p.notice(msg,tick);return end
            if not p.confirm("retire|"..k.."|"..value,value>0 and "Liquidar "..money(value) or "Voltar a residencia",tick) then return end
            local ok,reason=biz.retire(k,false)
            if not ok then p.notice(reason,tick);return end
        end
        local ok,n=pcall(host.events.emit,"firma_property_action",k.."|"..action)
        if not ok or n==0 then p.notice("Imovel indisponivel",tick) end
        refresh()
    end
    feed("firma_lighting","lighting",3)
    feed("firma_lots","lots",6)
    feed("firma_history","history",5)
    feed("firma_reputation","gangs",6)
    feed("firma_districts","districts",19)
    function p.sync()
        for _,k in {"homes","lots","reputation"} do pcall(host.events.emit,"firma_"..k.."_ask","") end
    end
    function p.notice(text,tick)
        p.message,p.untilTick=text,tick+135
        refresh()
    end
    function p.step(tick)
        if p.message and tick>=p.untilTick then p.message=nil;refresh() end
        if p.ask and tick>=p.deadline then p.ask=nil;refresh() end
        if tick==120 then p.sync() end
    end
    function p.move(old,sel,to)
        if to==7 then to=1 end
        if not p.view then p.indexes[old]=sel end
        p.view,p.ask,p.message=nil,nil,nil
        p.last=to
        return to,p.remember and p.indexes[to] or 1
    end
    function p.home(offer)
        local target=if offer or not p.remember then 1 else p.last
        p.view,p.ask,p.message=nil,nil,nil
        return target,offer and 1 or (p.remember and p.indexes[target] or 1)
    end
    function p.detail(value,sel)
        if not p.view then p.parent=sel end
        p.view,p.ask,p.message=value,nil,nil
        return value and 1 or p.parent or 1
    end
    function p.confirm(cmd,label,tick)
        if p.ask==cmd and tick<p.deadline then p.ask,p.message=nil,nil;return true end
        p.ask,p.deadline=cmd,tick+135
        p.notice("Confirmar? "..label,tick)
        return false
    end
    function p.action(cmd,tick)
        local patrol=cmd:match("^patrol(%d%d?)$")
        if cmd=="language" and p.language then
            local saved=p.language.next()
            p.changeLanguage()
            p.notice(saved and "Idioma salvo" or "Idioma temporario",tick)
        elseif patrol then
            local ok,n=pcall(host.events.emit,"firma_patrol",patrol)
            if not ok or n==0 then p.notice("Territorios indisponiveis",tick) end
        elseif cmd=="remember" then
            p.remember=not p.remember;store("remember",p.remember and "1" or "0")
        end
    end
    function p.catalog(add)
        for id in ("ghijklmnopqrstuvw"):gmatch(".") do
            local r=residences[id]
            if r and r.state~="active" and r.state~="unknown" then
                add((r.inside and "Aqui / " or "")..r.name,(r.state=="absent" or r.state=="buy") and money(r.price) or captions[r.state],id=="g" and "view|salton" or "view|house"..id,icons.pin)
            end
        end
    end
    function p.build(page,row,canLab,lab)
        local function add(a,b,c,icon) row(icon or icons.dot,a,b or "",c) end
        local function back() add("Voltar","<","view|") end
        local function focus(list)
            local r=lookup(list,p.view)
            if not r then p.view=nil end
            return r
        end
        if page==6 then
            if p.mail and p.view and (p.view=="mail" or p.view:match("^letter%d+$") or p.view:match("^week[a-w]?$")) then
                return p.mail.build(add)
            end
            if p.view=="summary" and p.business then
                local cash,wages,debt,free,gap,net,issues,sites=0,0,0,0,0,0,0,0
                for _,h in ipairs(p.homes) do
                    local s=p.business.get(h[1])
                    if not s then continue end
                    sites+=1
                    local balance=p.business.available(s)
                    cash+=s.cash
                    wages+=s.payroll
                    debt+=s.debt
                    free+=math.max(0,balance)
                    gap+=math.max(0,-balance)
                    net+=s.income-s.expense
                    local label=h[2]:gsub("^Boca d[aeo] ","")
                    local function issue(text,page)
                        issues+=1
                        add(label,text,"biz|"..h[1].."|view|"..page)
                    end
                    if s.alert>0 then issue("Invasao "..s.alert.." h","security") end
                    if s.debt>0 then issue("Atraso "..money(s.debt),"finance")
                    elseif balance<0 then issue("Falta "..money(-balance),"finance") end
                    if s.open and s.auto and not s.manager then issue("Sem gerente","staff") end
                    if s.open and s.outage>0 then issue("Reparo "..s.outage.." h","history") end
                end
                if issues==0 then add(sites>0 and "Sem pendencias" or "Atualizando","") end
                add("Caixa total",money(cash))
                add("Folha diaria",money(wages))
                add("Em atraso",money(debt))
                add("Falta nas bocas",money(gap))
                add("Excedente local",money(free))
                add("Resultado hoje",(net<0 and "-" or "")..money(math.abs(net)))
                back()
                return "Resumo da rede",tostring(issues),"Abrir pendencia","Enter"
            end
            if p.view=="catalog" then
                p.catalog(add)
                back()
                return "Imobiliaria VDT","Comprar","Selecione o imovel","Enter"
            end
            local selected=estateKey()
            local info=p.estateInfo()
            local function details()
                if p.living and selected then p.living.rows(selected,add) end
                if not info then return end
                if info.entry then add("Acesso local","Na entrada") end
                add("Tipo",info.kind)
                add("Valor",money(info.price))
                add("Distancia",info.meters and info.meters>=0 and info.meters.." m" or "GPS")
                add("Estoque",tostring(info.capacity).." un.")
                add("Vagas na equipe",tostring(info.slots))
                add("Pecas no interior","16")
                if selected=="j" then add("Fechadura","Aproxime da porta") end
            end
            if info and p.view=="estate"..selected and info.state=="active" then
                local biz=p.business
                if biz and biz.retire then
                    local can,reason,value=biz.retire(selected,true)
                    if can then
                        add(value>0 and "Liquidar ativos" or "Voltar a residencia",value>0 and money(value) or "Encerrar","salton|retire")
                        add("Bens e melhorias","Revenda 50%")
                        add("Encerramento","Remove o layout")
                    else
                        add("Para encerrar",reason)
                    end
                end
                add("Trancar / destrancar","Porta","salton|lock")
                add("Marcar rota","GPS","salton|route",icons.pin)
                details()
                back()
                return info.name,"Ativa","Imobiliaria VDT",""
            end
            local salton=residences[selected]
            if salton and not lookup(p.homes,selected) then
                local state=salton.state
                if state=="confirm" then
                    add("Confirmar conversao","$0","salton|confirm")
                    add("Cancelar","","salton|cancel")
                    return salton.name,"VDT","Inicia fechada","Sem nova compra"
                elseif state=="residential" then
                    if salton.inside then
                        add("Transformar em boca","$0","salton|activate")
                    else
                        add("Marcar rota",salton.meters and salton.meters>=0 and salton.meters.." m" or "GPS","salton|route",icons.pin)
                        add("Ativar a pe","Na entrada ou dentro")
                    end
                    add("Trancar / destrancar","Porta","salton|lock")
                    add("Vender residencia",money(salton.price),"salton|sell")
                elseif state=="absent" then
                    add("Comprar",money(salton.price),"salton|buy")
                    add("Marcar rota","GPS","salton|route",icons.pin)
                elseif state=="buy" or state=="sell" then
                    local buy=state=="buy"
                    add(buy and "Confirmar compra" or "Confirmar venda",money(salton.price),buy and "salton|pay" or "salton|accept")
                    add("Cancelar","","salton|cancel")
                elseif state=="paying" then
                    add("Aguardando BuckMe")
                elseif state=="closed" then
                    add("Reconquistar","Ctrl J / Gestao")
                elseif state=="active" then
                    add("Atualizando imoveis...")
                else
                    add("Verifique o VDT")
                    add("Posse nao confirmada")
                end
                details()
                back()
                return salton.name,captions[state],"Origem","VDT"
            elseif selected then p.view=selected end
            local h=focus(p.homes)
            if not h then
                for _,v in p.homes do
                    local state=p.business and p.business.get(v[1])
                    local label=(state and state.name or v[2]):gsub("^Boca d[aeo] ","")
                    if state and state.hq then label="Sede "..label end
                    local status=state and state.alert>0 and "Alerta "..state.alert.." h" or v[6]=="1" and "Aqui" or v[5].." m"
                    add(label,status,"view|"..v[1],icons.pin)
                end
                for id in ("ghijklmnopqrstuvw"):gmatch(".") do
                    local r=residences[id]
                    if r and not lookup(p.homes,id) and r.state~="absent" and r.state~="buy" and r.state~="unknown" then
                        add(r.name,captions[r.state],id=="g" and "view|salton" or "view|house"..id,icons.pin)
                    end
                end
                add("Imobiliaria VDT","Fotos: Ctrl J","view|catalog",icons.pin)
                if #p.homes>0 and p.business then
                    add("Gestao completa","Ctrl + J")
                    add("Resumo da rede","Pendencias","view|summary")
                end
                if p.mail and (#p.homes>0 or p.mail.hasLetters()) then
                    add("Recados",p.mail.unread().." novos","view|mail")
                    if #p.homes>0 then add("Ultimos 7 dias","Resultado","view|week") end
                end
                if #p.homes==0 then add("Fotos e detalhes","Ctrl + J") end
                return "Meus imoveis",#p.homes.." de 23",#p.homes==0 and "Nenhum adquirido" or "Enter abre a ficha",""
            end
            local k=h[1]
            local inside=h[6]=="1"
            local state=p.business and p.business.get(k)
            add("Enviar estoque","Transferir","biz|"..k.."|view|move")
            if not inside then add(h[11]=="1" and "Tirar rota" or "Marcar rota",h[5].." m","p|tw"..k,icons.pin) end
            add("Decoracao",inside and "Editar" or "Ver catalogo","biz|"..k.."|view|layout")
            add("Melhorias",state and ("Nivel "..state.tier) or "Abrir","biz|"..k.."|view|upgrades")
            if h[12]~="--" then add("Porta",h[12],"p|tlock"..k) end
            if inside then
                add("Luz"..(h[8]=="1" and " reforcada" or ""),h[7],"p|tlight"..k)
                local level,tint="Normal","Quente"
                for _,l in ipairs(p.lighting or {}) do
                    if l[1]==k then level,tint=l[2],l[3];break end
                end
                add("Intensidade",level,"p|tbright"..k)
                add("Cor da luz",tint,"p|ttint"..k)
                if number(h[9])>0 and h[8]~="1" then add(h[10]=="1" and "Confirmar luz" or "Reforcar luz",money(number(h[9])),"p|tboost"..k,icons.cash) end
                if canLab then add(lab and "Remover laboratorio" or "Montar laboratorio","","k|mark",icons.pot) end
            end
            if k>="g" then add("Gerir imovel","Imobiliaria","view|estate"..k) else add("Compra",money(number(h[3])),nil,icons.cash) end
            add("Equipe geral","Gerenciar","ui|goto|11")
            add("Iluminacao",money(number(h[4])),nil,icons.cash)
            add("Fogao",h[13]=="1" and "Identificado" or "Nao detectado")
            if h[14] and h[14]~="" then
                local any=false
                for i,n in string.split(h[14],",") do
                    if names[i] and number(n)>0 then
                        any=true;add(names[i],units.qty(number(n),names[i]),nil,icons[names[i]])
                    end
                end
                if not any then add("Estoque","Vazio") end
            else add("Estoque","Sem dados") end
            back()
            return h[2],inside and "Aqui" or "","Investido",money(number(h[3])+number(h[4])+(state and state.investment or 0))
        elseif page==8 then
            if p.view=="history" then
                back()
                for _,e in p.history do
                    add("#"..e[1].." "..e[2],units.qty(number(e[3]),e[2]),nil,icons[e[2]])
                    add(e[4],tonumber(e[5]) and money(number(e[5])) or "Sem dados")
                end
                return "Entradas recentes",tostring(#p.history),"Ultimas 12 entradas",""
            end
            local l=focus(p.lots)
            if l then
                back()
                local q=number(l[4])
                local grade=if q<70 then "Baixa" elseif q<85 then "Regular" else "Boa"
                add(grade,q.."%")
                add("Quantidade",units.qty(number(l[3]),l[2]))
                add("Origem",l[5])
                add("Custo do lote",tonumber(l[6]) and money(number(l[6])) or "Sem dados")
                if tonumber(l[6]) and number(l[3])>0 then add(units.qty(1,l[2])==units.mass(1) and "Custo por grama" or "Custo unitario",string.format("$%.2f",number(l[6])/number(l[3]))) end
                return l[2],"#"..l[1],"Qualidade",q.."%",math.clamp(q/100,0,1)
            end
            for _,v in p.lots do add("#"..v[1].." "..v[2],v[4].."%","view|"..v[1],icons[v[2]]) end
            if #p.lots==0 then add("Ver estoque","","ui|goto|2") end
            if #p.history>0 then add("Historico de entradas",tostring(#p.history),"view|history",icons.text) end
            return "Lotes em maos",#p.lots==40 and "40 visiveis" or tostring(#p.lots),"Mais antigos primeiro",""
        elseif page==9 then
            if p.view=="districts" then
                back()
                local own,alerts=0,0
                for _,d in ipairs(p.districts) do
                    if d[3]=="Firma" then own+=1 end
                    if d[5]=="Critico" then alerts+=1 end
                    add((d[7]=="1" and "* " or "")..d[2],d[3].." "..d[4].."%","view|block"..d[1],icons.pin)
                end
                return "Dominio",own.."/"..#p.districts,"Em risco de perda",tostring(alerts)
            end
            local block=p.view and p.view:match("^block(%d+)$")
            if block then
                local d=lookup(p.districts,block)
                add("Todos os territorios","<","view|districts",icons.pin)
                if not d then return "Area indisponivel","","Volte para a lista","" end
                add("Dominio",d[3])
                add("Distancia da divisa",d[11]=="0" and "Aqui" or d[11].." m")
                add("Risco",d[5])
                add("Pontos de rua",d[6])
                if d[3]=="Firma" then
                    add("Rival local",d[12])
                    add("Bonus de pontos hoje",money(number(d[8])))
                    add("Recuperacao / dia","+"..d[15].."%")
                    add("Perda do territorio",d[13].."%")
                    add("Ataque ao territorio","-"..d[14].."%")
                    if d[7]=="1" then
                        add("Retirar patrulha","Ativa","opt|patrol0")
                    else
                        local other=false
                        for _,v in ipairs(p.districts) do if v[7]=="1" then other=true end end
                        add(other and "Transferir patrulha" or "Enviar patrulha","-"..d[18].."% dano","opt|patrol"..d[1])
                    end
                    add("Patrulha unica","1 area")
                else
                    add("Acordo",d[10])
                    add("Inicio da disputa",d[17].." rivais")
                    add("Progresso da disputa",d[16].."/"..d[9])
                    add("Meta menor a partir de",d[19].."%")
                    add("Dominio por influencia","100%")
                end
                add("Territorios proximos","","ui|goto|5",icons.pin)
                return d[2],d[5],"Seu controle",d[4].."%",math.clamp(number(d[4])/100,0,1)
            end
            local g=focus(p.gangs)
            if g then
                back()
                add("Respeito",g[3].."/100")
                add("Medo",g[4].."/100")
                add("Vulnerabilidade",g[5].."/100")
                add("Ver territorios","","ui|goto|5",icons.pin)
                return g[2],g[6],"Percepcao da gangue",""
            end
            if #p.districts>0 then add("Controle territorial",tostring(#p.districts),"view|districts",icons.pin) end
            for _,v in p.gangs do add(v[2],v[6],"view|"..v[1],icons.pin) end
            if #p.gangs==0 then add("Ver territorios","","ui|goto|5",icons.pin) end
            return "Gangues conhecidas",tostring(#p.gangs),"Relacoes locais",""
        elseif page==10 then
            if p.language then add("Idioma",p.language.name(),"opt|language") end
            add("Unidades de peso",units.us and "oz / lb" or "g / kg","ui|units")
            add("Lembrar abas",p.remember and "ON" or "OFF","opt|remember")
            return "Ajustes","Firma","Preferencias do app",""
        end
    end
    return p
end
return M
