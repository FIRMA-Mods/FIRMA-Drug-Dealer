-- Detached management HUD. Data and decisions share the existing office ledger.
local M={}
local labels={"Resumo","Finanças","Mapa","Gestão","Equipe","Alertas","Recados","Esquinas","Estoque","Uniforme","Imobiliária"}
local function signed(n,money) return n<0 and "-"..money(-n) or money(n) end
local function crop(text,n)
    local s=tostring(text or "")
    if #s<=n then return s end
    local i=n-2
    while i>1 and string.byte(s,i)>=128 and string.byte(s,i)<192 do i-=1 end
    return s:sub(1,i-1).."..."
end
local descriptions={
    layout="Escolha uma peca para posicionar ou use a instalacao automatica dentro do imovel.",
    upgrades="Consulte o efeito e o preco. A instalacao manual abre a peca diretamente no editor.",
    move="Escolha o destino, o produto e a quantidade. O limite depende dos motoristas e do espaco livre.",
    supply="Defina os limites e a reserva antes de ativar a reposicao entre imoveis.",
    staff="Veja os postos, salarios e disponibilidade. Abra uma ficha para treinar ou promover.",
    jobs="Confira custo, diaria e vagas antes de contratar.",
    market="Compare clientes e concorrencia rival. A demanda altera o volume vendido.",
    police="Acompanhe a investigacao, detencoes e o risco de mandado.",
    security="Confira a defesa e as regras de retomada.",
    finance="Consulte receitas, despesas e margem da unidade.",
    activity="Selecione producao, deposito, vendas ou operacao mista.",
    space="Defina postos e rotas no local. Preserve a passagem dos clientes.",
    network="Compare as unidades e acompanhe equipes e resultados.",
    guide="Escolha um capitulo. Use as setas laterais para mudar de pagina.",
    actions="Pedidos, contatos, fornecedores e ajustes do celular tambem estao aqui.",
    open_estates="Percorra as fotos e abra a ficha para comprar, converter ou marcar uma rota.",
    auto="A instalacao procura espaco livre e pede confirmacao antes da compra.",
    equip="Ajuste a posicao no ambiente. Enter confirma e Esc cancela.",
    livingbed="Fique ao lado da cama. Use K duas vezes para dormir oito horas.",
    livingfridge="Fique junto da geladeira. Use K duas vezes para recuperar ate 25 de vida.",
}
local function describe(row,api)
    local cmd=row and row[3] or ""
    local topic=cmd:match("|view|(%a+)") or cmd:match("|decor|(%a+)") or cmd:match("^salton|(%a+)") or cmd
    if descriptions[topic] then return descriptions[topic] end
    if cmd:match("^action|") then
        local notes={"Aceite, agende ou recuse pedidos e marque a entrega.","Veja o que carrega e as opcoes de preparo.","Localize fornecedores e marque rotas.","Consulte confianca e historico dos clientes.","Veja a situacao dos territorios.","Acesse portas, luzes, rotas e funcoes locais.",nil,"Confira a qualidade dos lotes.","Consulte as faccoes conhecidas.","Ajuste preferencias de jogo e medidas.","Gerencie vendedores, candidatos e a equipe de rua.","Entre no laboratorio para preparar ou guardar itens.","Compre nas proximidades de um fornecedor."}
        return notes[tonumber(cmd:sub(8))]
    end
    return api.note or api.filterHint or (row and row[3] and "Enter abre ou executa a opcao selecionada." or "Informacao da unidade selecionada.")
end
function M.new(host,p,office,money,key)
    local api={active=false,tab=1,sel=1,period=7,rows={},zoom=1,filter=1,sort=false}
    local foundMapper,moduleMapper=pcall(require,'firma_mapper')
    local mapper=(foundMapper and moduleMapper or require('./firma_mapper')).ui(host)
    local tabs=table.clone(labels)
    local previous,locations={},{}
    local biz=office.biz
    local rivals={}
    local intel={}
    host.events.on("firma_intel_report",function(payload)
        local parts=string.split(tostring(payload),"\n")
        local f=string.split(parts[1],"|")
        if not f[3] then return end
        intel={state=f[1],cost=tonumber(f[2]),trust=tonumber(f[3]),message=f[4]}
        for line in (parts[2] or ""):gmatch("[^;]+") do
            local v=string.split(line,"|")
            if v[1]:match("^[a-w]$") and v[4] then intel[v[1]]={lost=v[2]=="1",report=v[3],price=tonumber(v[4])} end
        end
    end)
    host.events.on("firma_rivals",function(data)
        rivals={}
        api.remaining=nil
        for record in data:gmatch("[^;]+") do
            local v=string.split(record,"|")
            if v[1]:match("^[a-w]$") and v[7] and tonumber(v[4]) and tonumber(v[5]) and tonumber(v[6]) then
                if v[7]=="fight" then
                    local n,total=v[3]:match("^(%d+)/(%d+)$")
                    if n then api.remaining=math.max(0,tonumber(total)-tonumber(n)) end
                end
                table.insert(rivals,v)
            end
        end
    end)
    host.events.on("firma_home_locations",function(data)
        locations={}
        for row in data:gmatch("[^;]+") do
            local f=string.split(row,"|")
            if tonumber(f[2]) and tonumber(f[3]) then locations[f[1]]={tonumber(f[2]),tonumber(f[3]),1,tonumber(f[4])} end
        end
    end)
    local function reset()
        api.mapping=nil
        p.view,p.ask,p.message=nil,nil,nil
        if api.corners then api.corners.reset() end
        if api.stock then api.stock.reset() end
        if api.preview then api.team.cancelPreview();api.preview=nil end
        api.sel=1
        api.section,api.reading,api.actionPage=nil,nil,nil
        if api.actions then api.actions.pick=0 end
        api.filter,api.sort=1,false
    end
    local function estate()
        return p.view and (p.view:match("^estate[g-w]$") or p.view=="catalog" or p.view=="salton" or p.view:match("^house[h-w]$"))
    end
    local filters={[3]={"Todos","Rede","Rivais","Aliados","Disputas"},[4]={"Todos","Abertas","Pausadas"},[5]={"Todos","Ativos","Inativos"},[6]={"Todos","Estoque","Seguranca","Gestao"}}
    local function build()
        local rows={}
        api.note,api.card,api.filterHint=nil,nil,nil
        local filter=filters[api.tab] and filters[api.tab][api.filter] or "Todos"
        api.rows=rows
        api.title=tabs[api.tab]
        local function add(label,value,cmd,xy,detail)
            local id=cmd and cmd:match("^biz|([a-w])|view|main$")
            if id and id==api.here then label="Aqui / "..label end
            table.insert(rows,{label,value or "",cmd,xy,detail})
        end
        local function row(_,label,value,cmd) add(label,value,cmd) end
        local r=biz.network()
        api.net=r
        api.here,api.hereName,api.converted=nil,nil,nil
        if p.here then api.here,api.hereName,api.converted=p.here() end
        if api.actions then tabs[12]="Ações" end
        api.person,api.branch,api.focus,api.case=nil,nil,nil,nil
        api.stats,api.overview=nil,nil
        if api.actionPage then
            local _,_,title,hint=api.actions.run(api.actionPage,api.sel,add)
            api.title,api.note=title,hint
        elseif api.tab==12 and api.actions then
            api.actions.index(add)
            api.note="Todos os atalhos do celular. Compras presenciais exigem proximidade."
        elseif office.active() then
            local title,val,hint,right=office.build(row)
            api.title=title.."   "..(val or "")
            api.note=(hint or "").."   "..(right or "")
            local branch,focus=p.view:match("^biz|([a-w])|view|(%a+)")
            if branch and focus=="police" then api.case=biz.get(branch) end
            if branch and biz.empire and biz.get(branch) and (focus=="leaders" or focus=="market" or focus=="chain" or focus=="main") then
                api.branch,api.focus=biz.empire.summary(biz.get(branch)),focus
            end
            local k,id=p.view:match("^biz|([a-w])|view|worker|(%d+)$")
            local s=k and biz.get(k)
            if s then
                for _,w in ipairs(s.staff) do if w.id==id then api.person=w end end
            end
        elseif p.book and p.book.active() then
            local title,val,hint,right=p.book.build(row)
            api.title=(title or "Extrato").."   "..(val or "")
            api.note=(hint or "").."   "..(right or "")
        elseif estate() then
            local title,val,hint,right=p.build(6,row)
            api.card=p.estateInfo and p.estateInfo()
            api.title=title.."   "..(val or "")
            api.note=(hint or "").."   "..(right or "")
        elseif p.view then
            api.title=p.mail.build(add)
        elseif api.tab==11 and p.catalog then
            if api.mapping then
                mapper.rows(add,money)
                api.note=mapper.message
            else
                add("Cadastrar imovel","Mapeador FIRMA","map|open")
                p.catalog(add)
                api.note="Enter   Abrir     /     Cadastro sem cobranca"
            end
        elseif api.tab==8 and api.corners then
            api.title=api.corners.build(add)
        elseif api.tab==9 and api.stock then
            api.title=api.stock.build(add)
        elseif api.tab==10 and api.team then
            for i,name in ipairs(api.team.styles) do
                add(name,i==api.team.style() and "Selecionado" or "Enter salva","style|"..i)
            end
        elseif api.tab==7 then
            p.view="mail"
            api.title=p.mail.build(add)
        else
            local first=r.sites[1]
            local function link(s,page) return "biz|"..s.k.."|view|"..page end
            if api.section=="timeline" and p.chronicle then
                local label,hint=p.chronicle.build(add)
                api.title="Acontecimentos / "..label
                api.filterHint=hint
            elseif api.section=="rank" then
                api.title="Ranking  /  Bocas e esquinas"
                local function rank(list,caption)
                    table.sort(list,function(a,b)
                        if a[2]==b[2] then return a[1]<b[1] end
                        return a[2]>b[2]
                    end)
                    add(caption,#list.." locais")
                    for i,t in ipairs(list) do add(i..". "..t[1],signed(t[2],money),t[3]) end
                end
                local homes,streets={},{}
                for _,s in ipairs(r.sites) do
                    table.insert(homes,{s.name,s.income-s.expense,link(s,"finance")})
                end
                for _,c in ipairs(api.corners and api.corners.list() or {}) do
                    local stats=string.split(c.raw and c.raw[14] or "",",")
                    if tonumber(stats[2]) then table.insert(streets,{c.name,tonumber(stats[2]),"corner|open|"..c.id}) end
                end
                rank(homes,"Bocas / resultado de hoje")
                rank(streets,"Esquinas / receita de hoje")
                if first then add("Margem acumulada","Comparar",link(first,"fronts|rank")) end
            elseif api.section=="cases" then
                api.title="Historico policial da rede"
                local warrants,interviews,arrests,cash,units=0,0,0,0,0
                for _,s in ipairs(r.sites) do
                    warrants+=s.warrants or 0;interviews+=s.interviews or 0;arrests+=s.arrests or 0
                    cash+=s.seizedCash or 0;units+=s.seizedUnits or 0
                    add(s.name,s.policeRaid==1 and "Mandado ativo" or s.investigation.."%",link(s,"police"))
                end
                add("Buscas concluidas",warrants)
                add("Depoimentos",interviews)
                add("Prisoes",arrests)
                add("Valor apreendido",money(cash))
                add("Estoque apreendido",units.." un.")
            elseif api.tab==1 then
                api.overview=true
                if p.language then add("Idioma / Language",p.language.name(),"language") end
                if api.here then
                    local k=api.here
                    if api.converted then
                        add(api.hereName,"Abrir","biz|"..k.."|view|main")
                        add("Decoracao e instalacoes","Aqui","biz|"..k.."|view|layout")
                        add("Melhorias","Aqui","biz|"..k.."|view|upgrades")
                    end
                    if k>="g" then add("Casa / "..api.hereName,"Aqui",api.converted and "view|estate"..k or k=="g" and "view|salton" or "view|house"..k) end
                end
                if api.actions then add("Todas as acoes","Pedidos e atalhos","actions") end
                if first then add("Painel da rede","Administrar",link(first,"network")) end
                if p.catalog then add("Imobiliaria","Cadastro e precos","open_estates") end
                add("Ranking de hoje","Bocas e esquinas","rank")
                add("Historico policial","Rede","cases")
                if p.chronicle then add("Central de acontecimentos","Histórico","timeline") end
                if api.guide then add("Tutorial detalhado","H   /   "..#api.guide.." capitulos","guide") end
                add("Caixa nas bocas",money(r.cash))
                add("Folha diaria",money(r.payroll))
                add("Em atraso",money(r.debt))
                add("Resultado de hoje",signed(r.income-r.expense,money))
                add("Recados novos",p.mail.unread(),"letters")
                for _,s in ipairs(r.sites) do
                    local info=biz.empire and biz.empire.summary(s)
                    add(s.name,info and "Nv "..info.level.."  "..info.title or s.mode,link(s,"main"))
                end
            elseif api.tab==2 then
                local t=p.mail.period(api.period)
                api.stats=t
                add("Dias ativos completos",api.period==1 and "1 dia  >" or api.period.." dias  >","period")
                add("Receita",money(t.income))
                add("Despesas",money(t.expense))
                add("Resultado",signed(t.income-t.expense,money))
                if p.book then add("Extrato detalhado","Abrir","dre|latest") end
                if first and biz.finance then
                    local worth,partial=biz.finance.worth()
                    add("Patrimonio"..(partial and " estimado" or ""),signed(worth,money),link(first,"worth"))
                    add("Resultado por produto","Comparar",link(first,"result"))
                    add("Transferencias","Historico",link(first,"journal|all"))
                end
                if first then add("Comparar margens","Acumulado",link(first,"fronts|rank")) end
                for _,s in ipairs(r.sites) do
                    local d=t.bySite[s.k]
                    add(s.name,d and d.count>0 and signed(d.net,money).." / "..d.count.."d" or "Sem dados",link(s,"finance"))
                end
            elseif api.tab==3 then
                for _,s in ipairs(r.sites) do
                    add(s.name,s.mode,link(s,"main"),locations[s.k])
                end
                if api.corners then
                    for _,c in ipairs(api.corners.list()) do
                        add(c.name,"Esquina","corner|open|"..c.id,{c.x,c.y,1,c.z})
                    end
                end
                for _,v in ipairs(rivals) do
                    add(v[2],v[3],"rival|"..v[1].."|route",{tonumber(v[4]),tonumber(v[5]),2,tonumber(v[6]),true})
                end
                for _,d in ipairs(p.districts or {}) do
                    local x,y=tonumber(d[20]),tonumber(d[21])
                    if x and y then
                        local side=d[3]=="Firma" and 1 or tostring(d[10]):match("^Alianca ") and 3 or 2
                        local risk=d[5]=="Disputa" or d[5]=="Confronto" or d[5]=="Guerra" or d[5]=="Critico"
                        add(d[2],d[3].." "..d[4].."% / "..(d[5] or ""),first and link(first,"diplomacy"),{x,y,side,nil,risk})
                    end
                end
            elseif api.tab==4 or api.tab==5 then
                for _,s in ipairs(r.sites) do
                    if api.tab==4 then
                        if filter=="Todos" or (filter=="Abertas")==s.open then
                            add(s.name,s.mode,link(s,"main"))
                            if s.k>="g" and p.estateInfo then add("Imovel / "..s.name,"Gerir","view|estate"..s.k) end
                        end
                    elseif filter=="Todos" then add(s.name,#s.staff.."/"..s.slots,link(s,"staff")) end
                end
                if api.tab==4 and filter=="Todos" then
                    if intel.state=="hire" then
                        add("Contratar informante",money(intel.cost or 2000),"rival|hire")
                    elseif intel.state then
                        add("Informante",intel.state=="ready" and ("Confiança "..(intel.trust or 0).."%") or "Indisponível")
                    end
                    if intel.message and intel.message~="" then add(intel.message,"") end
                    for _,v in ipairs(rivals) do
                        add(v[2],v[3],"rival|"..v[1].."|route")
                        if v[7]=="known" then
                            local info=intel[v[1]]
                            if info and info.report~="" and info.report~="Consultar" then add(info.report,"Informe") end
                            if info and intel.state=="ready" then add("Consultar / "..v[2],money(info.price or 500),"rival|"..v[1].."|brief") end
                            add((info and info.lost and "Reconquistar / " or "Disputar / ")..v[2],"Ate 45 m","rival|"..v[1].."|attack")
                        elseif v[7]=="fight" then add("Recuar","Cancelar","rival|"..v[1].."|cancel") end
                    end
                end

                if api.tab==5 then
                    for _,s in ipairs(r.sites) do
                        for _,w in ipairs(s.staff) do
                            local active=w.active and not w.detained and not (biz.recovering and biz.recovering(w)) or false
                            if filter=="Todos" or (filter=="Ativos")==active then add(w.name,w.role.." / "..s.name,link(s,"worker|"..w.id)) end
                        end
                    end
                end
            else
                for _,s in ipairs(r.sites) do
                    for _,w in ipairs(s.staff) do
                        if w.detained then add(w.name,"Detido "..w.detained.."h",link(s,"police")) end
                    end
                    if s.alert>0 then add(s.name,"Ataque "..s.alert.."h",link(s,"security")) end
                    if s.investigation>=75 or s.policeRaid==1 then add(s.name,"Policia "..s.investigation.."%",link(s,"police")) end
                    if s.debt>0 then add(s.name,"Atrasos "..money(s.debt),link(s,"finance")) end
                    if s.open and s.auto and not s.manager then add(s.name,"Sem gerente",link(s,"staff")) end
                    if s.outage>0 then add(s.name,"Reparo "..s.outage.."h",link(s,"history")) end
                end
                if biz.finance then
                    for _,v in ipairs(biz.finance.alerts()) do
                        add(v.name.." / "..v.item,"Estoque "..v.qty.." de "..v.min,"biz|"..v.source.."|view|limits|"..v.id)
                    end
                end
                if #rows==0 then add("Sem alertas ativos") end
                if first then add("Historico","Por boca",link(first,"reports")) end
            end
            if filters[api.tab] then
                if api.filter>1 and (api.tab==3 or api.tab==6) then
                    for i=#rows,1,-1 do
                        local q,cmd=rows[i][4],rows[i][3] or ""
                        local keep
                        if api.tab==3 then
                            keep=q and (api.filter==5 and q[5] or q[3]==api.filter-1)
                        else
                            local group=cmd:find("|limits",1,true) and 2 or (cmd:match("|police$") or cmd:match("|security$")) and 3 or 4
                            keep=api.filter==group
                        end
                        if not keep then table.remove(rows,i) end
                    end
                end
                if api.sort then
                    table.sort(rows,function(a,b)
                        local x,y=string.lower(a[1]),string.lower(b[1])
                        if x==y then return tostring(a[3])<tostring(b[3]) end
                        return x<y
                    end)
                end
                api.filterHint="F   Filtro / "..filter.."      O   Ordem / "..(api.sort and "A-Z" or "Padrao")
            end
            if #rows==0 then add(api.filter>1 and "Sem resultados" or "Nenhuma boca registrada") end
        end
        api.sel=math.clamp(api.sel,1,math.max(1,#rows))
        if api.tab==11 and not p.view and p.estateInfo then
            local cmd=rows[api.sel] and rows[api.sel][3] or ""
            local id=cmd=="view|salton" and "g" or cmd:match("^view|house([h-w])$")
            if id then api.card=p.estateInfo(id) end
        end
        if api.tab==5 and not p.view then
            local cmd=rows[api.sel] and rows[api.sel][3] or ""
            local k,id=cmd:match("^biz|([a-w])|view|worker|(%d+)$")
            if k then
                for _,w in ipairs(biz.get(k).staff) do if w.id==id then api.person=w end end
            end
        end
    end
    local function back()
        if api.tab==11 and api.mapping then api.mapping=nil;api.sel=1;return end
        if api.actionPage then
            local pos,id=api.actions.run(api.actionPage,api.sel,nil,"return")
            api.sel=pos
            if id==0 then api.actionPage=nil;api.sel=api.previousAction or 1 end
            p.ask,p.message=nil,nil
        elseif api.preview then api.team.cancelPreview();api.preview=nil;p.message=nil
        elseif not p.view and api.section then api.section=nil;api.sel=1
        elseif not p.view and api.tab==8 and api.corners.back() then api.sel=1
        elseif not p.view and api.tab==9 and api.stock.back() then api.sel=1
        elseif p.book and p.book.active() then api.sel=p.book.back()
        elseif estate() then
            if api.tab==11 then
                p.view=nil
                api.sel=api.listPos or 1
            else
                p.view=nil
                api.sel=1
            end
        elseif office.active() then api.sel=office.back(api.sel)
        elseif p.view and p.view~="mail" then api.sel=p.mail.back(api.sel)
        else reset();api.active=false end
    end
    local function use(tick,tryOn)
        local row=api.rows[api.sel]
        local cmd=row and row[3]
        if not cmd then return end
        if cmd=="map|open" then api.mapping=true;api.sel=1;return end
        if cmd:sub(1,4)=="map|" then
            mapper.use(cmd:sub(5))
            if cmd=="map|cancel" then api.mapping=nil;api.sel=1 end
            return
        end
        if cmd=="language" then p.action("language",tick);return end
        if cmd=="actions" then reset();api.tab=12;return end
        if cmd:sub(1,7)=="action|" then
            api.previousAction,api.actionPage,api.sel=api.sel,tonumber(cmd:sub(8)),1
            p.ask,p.message=nil,nil
            return
        end
        if cmd:sub(1,5)=="exec|" then
            api.sel,api.actionPage=api.actions.run(api.actionPage,api.sel,nil,cmd:sub(6))
            return
        end
        if cmd=="open_estates" then reset();api.tab=11;return end
        if cmd=="guide" then
            api.reading,api.page=api.bookmark or 1,1
            return
        end
        if cmd:sub(1,6)=="rival|" then
            local action=cmd:sub(7)
            if action:match("|attack$") and not p.confirm(cmd,"Disputar boca rival",tick) then return end
            if action=="hire" or action:match("|brief$") then
                if not p.confirm(cmd,row[1].." "..row[2],tick) then return end
                pcall(host.events.emit,"firma_rival_action",action)
                return
            end
            pcall(host.events.emit,"firma_rival_action",action)
            api.active=false;reset()
            return
        end
        if cmd:sub(1,6)=="stock|" then
            cmd=api.stock.act(cmd,tick)
            if cmd=="reset" then api.sel=1;return end
            if not cmd then return end
        end
        if cmd:sub(1,7)=="corner|" then
            if api.tab~=8 then reset();api.tab=8 end
            local result=api.corners.act(cmd,tick)
            if result=="reset" then api.sel=1
            elseif result=="close" then api.active=false;reset() end
        elseif cmd:sub(1,6)=="style|" then
            local i=tonumber(cmd:sub(7))
            if not tryOn then
                local ok,msg=api.team.choose(i)
                if ok then
                    api.preview=nil
                    local applied,detail=api.team.preview(i)
                    if applied then api.team.cancelPreview() end
                    msg="Salvo: "..api.team.styles[i].." / "..(applied and "Aplicado em " or "")..tostring(detail or "Sem previa")
                    if host.log then host.log("VDT uniforme: "..msg) end
                end
                p.notice(msg,tick)
            else
                local ok,msg=api.team.preview(i)
                api.preview=ok and i or nil
                api.expires=tick+430
                api.model=msg
                if not ok then p.notice(msg,tick) end
                if host.log then host.log("VDT previa: "..tostring(msg)) end
            end
        elseif cmd:sub(1,4)=="dre|" and p.book then api.sel=p.book.act(cmd,api.sel)
        elseif cmd:match("^view|estate[g-w]$") or cmd=="view|catalog" or cmd=="view|salton" or cmd:match("^view|house[h-w]$") then
            if api.tab==11 and not p.view then api.listPos=api.sel end
            p.view=cmd:sub(6)
            api.sel=1
        elseif cmd:sub(1,7)=="salton|" then
            p.saltonAction(cmd:sub(8),tick)
            if not cmd:match("^salton|living") then api.sel=1 end
        elseif cmd=="period" then api.period=api.period==7 and 30 or api.period==30 and 1 or 7
        elseif cmd=="rank" or cmd=="cases" or cmd=="timeline" then api.section=cmd;api.sel=1
        elseif cmd=="letters" or cmd=="view|mail" then reset();api.tab=7
        elseif cmd:sub(1,4)=="biz|" then api.sel=office.act(cmd,api.sel,tick) or api.sel
        elseif cmd:sub(1,7)=="letter|" then api.sel=p.mail.act(cmd:sub(8),api.sel)
        elseif cmd=="mailback|" or cmd=="view|" then back()
        end
    end
    function api.step(tick,busy,down)
        if not key or key==0 then return false end
        local hot=down(0x11) and down(key)
        local toggle=hot and not previous.hot
        previous.hot=hot
        if busy then
            if api.active then api.active=false;reset() end
            return false
        end
        if toggle then
            api.active=not api.active
            reset()
            if api.active then
                p.sync()
                for _,event in {"firma_vendor_ask","firma_home_stock_ask","firma_rivals_ask"} do pcall(host.events.emit,event,"") end
                build()
            end
            return true
        end
        if not api.active then return false end
        if office.space and p.view and p.view:match("^biz|[a-w]|view|name$") then
            local typing=office.space.keys(tick,down)
            if typing then
                if typing=="back" then back() end
                previous[13],previous[8]=down(13),down(8)
                build()
                return true
            end
        end
        if host.native then pcall(host.native.call,"PAD::DISABLE_CONTROL_ACTION","i32,u32,b->",0,0x4CF871D0,true) end
        if api.preview and tick>=api.expires then back() end
        local action
        for _,button in {37,39,38,40,13,8,80,33,34,71,70,79,72,187,189,107,109} do
            local pressed=down(button)
            if pressed and not previous[button] then action=button end
            previous[button]=pressed
        end
        if api.reading then
            if action==8 or action==72 then
                api.bookmark,api.reading=api.reading,nil
            elseif action==40 or action==38 then
                api.reading=(api.reading-1+(action==40 and 1 or -1))%#api.guide+1
                api.page=1
            elseif action==39 or action==13 then
                if api.page<(api.pages or 1) then api.page+=1
                else api.reading=api.reading%#api.guide+1;api.page=1 end
            elseif action==37 then
                if api.page>1 then api.page-=1
                else api.reading=(api.reading-2)%#api.guide+1 end
            elseif action==33 or action==34 then
                api.zoom=math.clamp(api.zoom+(action==33 and 0.1 or -0.1),0.7,1.5)
            end
            return true
        elseif action==72 and api.guide and not api.preview then
            api.reading,api.page=api.bookmark or 1,1
            p.ask,p.message=nil,nil
            return true
        elseif api.actionPage and api.actions.pick>0 and (action==187 or action==189 or action==107 or action==109) then
            api.actions.run(api.actionPage,api.sel,nil,(action==187 or action==107) and "inc" or "dec")
        elseif action==37 or action==39 then
            api.tab=(api.tab-1+(action==37 and -1 or 1))%#tabs+1
            reset()
        elseif action==38 or action==40 then
            api.sel=(api.sel-1+(action==38 and -1 or 1))%math.max(1,#api.rows)+1
            p.ask,p.message=nil,nil
            if api.preview then use(tick,true) end
        elseif action==70 and api.section=="timeline" and p.chronicle then
            p.chronicle.next();api.sel=1
        elseif (action==70 or action==79) and filters[api.tab] and not p.view then
            if action==70 then api.filter=api.filter%#filters[api.tab]+1 else api.sort=not api.sort end
            p.message,p.ask,api.sel=nil,nil,1
        elseif action==71 and api.tab==3 and not p.view then
            local selected=api.rows[api.sel]
            local xy=selected and selected[4]
            if xy and host.log and math.abs(xy[1])<10000 and math.abs(xy[2])<10000 then
                host.log(string.format("drug_dealer: ROUT 2 %.2f %.2f %.2f",xy[1],xy[2],xy[4] or 0))
                p.notice("GPS / "..selected[1],tick)
            else p.notice("Posicao indisponivel",tick) end
        elseif action==70 and api.tab==9 and not p.view and api.stock.toggle then
            api.stock.toggle();api.sel=1
        elseif action==80 and api.tab==10 and not p.view then use(tick,true)
        elseif action==33 or action==34 then
            api.zoom=math.clamp(api.zoom+(action==33 and 0.1 or -0.1),0.7,1.5)
        elseif action==13 then use(tick)
        elseif action==8 then back() end
        if office.decor and office.decor.world and office.decor.world() then api.active=false;return true end
        if api.active and (action or tick%20==0) then build() end
        return true
    end
    function api.drawFight(w,h)
        if not api.remaining then return end
        if host.ui.viewport_size then
            local ok,vw,vh=pcall(host.ui.viewport_size)
            if ok and type(vw)=="number" and type(vh)=="number" and vw>=480 and vh>=320 then w,h=vw,vh end
        end
        if w<=0 or h<=0 then return end
        local x,y=w/2-132,h*0.095
        host.ui.draw_rect(x,y,264,38,0.07,0.045,0.055,0.94,5)
        host.ui.draw_rect(x,y,4,38,0.95,0.27,0.22,1,2)
        host.ui.draw_text(x+16,y+10,(p.tr and p.tr("INIMIGOS RESTANTES") or "INIMIGOS RESTANTES").."   "..api.remaining,1,0.93,0.87,1)
    end
    function api.draw(w,h)
        if not api.active then return end
        if host.ui.viewport_size then
            local ok,vw,vh=pcall(host.ui.viewport_size)
            if ok and type(vw)=="number" and type(vh)=="number" and vw>=480 and vh>=320 then w,h=vw,vh end
        end
        if w<480 or h<320 then return end
        -- Keep all layout dimensions in logical pixels, including map points and portraits.
        local desired=h>=1800 and 1.35 or h>=1300 and 1.25 or 1.2
        local width,height=960,610
        local rail=(api.reading or api.preview) and 0 or 164
        local extent=width+rail
        local scale=math.min(desired*api.zoom,w*0.94/extent,h*0.91/height)
        local x,y=math.floor((w-extent*scale)/2+rail*scale),math.floor((h-height*scale)/2)
        local split=math.floor(width*0.62)
        local ink={0.92,0.96,0.99}
        local dim={0.64,0.72,0.8}
        local green={0.29,0.91,0.68}
        local red={1,0.49,0.39}
        local function rect(a,b,c,d,col)
            host.ui.draw_rect(x+a*scale,y+b*scale,c*scale,d*scale,col[1],col[2],col[3],0.98,2*scale)
        end
        local function text(a,b,v,col,maxWidth,translated)
            col=col or ink
            local tx,ty=math.round(x+a*scale),math.round(y+b*scale)
            local label=tostring(v)
            if p.tr and not translated then label=p.tr(label) end
            local size=math.round(17*scale)
            local weight=col==green and 1 or 0
            if host.ui.draw_text_px then
                if host.ui.measure_text_px then
                    local available=(maxWidth or (width-a-8))*scale
                    local used=host.ui.measure_text_px(label,size,weight)
                    if used and used>available then
                        local limit=math.max(4,math.floor(#label*available/used))
                        local short=crop(label,limit)
                        while limit>4 and (host.ui.measure_text_px(short,size,weight) or 0)>available do
                            limit-=1
                            short=crop(label,limit)
                        end
                        label=short
                    end
                end
                if host.ui.draw_text_px(tx,ty,label,size,col[1],col[2],col[3],1,weight,0) then return end
            end
            host.ui.draw_text(tx,ty,label,col[1],col[2],col[3],1)
        end
        if api.reading then
            local chapter=api.guide[api.reading]
            local lines={}
            local function fits(v)
                if host.ui.measure_text_px then
                    local size=host.ui.measure_text_px(v,math.round(17*scale),0)
                    if size then return size<=584*scale end
                end
                return #v<=52
            end
            for i=2,#chapter do
                local line,num="",i-1
                for word in chapter[i]:gmatch("%S+") do
                    local candidate=line=="" and word or line.." "..word
                    if line~="" and not fits(candidate) then
                        table.insert(lines,{num,line})
                        num,line=nil,word
                    else line=candidate end
                end
                table.insert(lines,{num,line})
                if i<#chapter then table.insert(lines,{}) end
            end
            api.pages=math.max(1,math.ceil(#lines/18))
            api.page=math.min(api.page,api.pages)
            rect(0,0,width,height,{0.035,0.055,0.09})
            rect(0,0,width,3,green)
            text(20,20,"F I R M A   /   TUTORIAL",green)
            text(311,20,chapter[1],ink,466,true)
            text(810,20,"Página "..api.page.." / "..api.pages,dim,138)
            rect(14,62,270,472,{0.06,0.09,0.135})
            local first=math.clamp(api.reading-7,1,math.max(1,#api.guide-15))
            for j=first,math.min(#api.guide,first+15) do
                local top=68+(j-first)*29
                if j==api.reading then rect(18,top,262,27,{0.11,0.23,0.29}) end
                text(24,top+4,string.format("%02d",j),j==api.reading and green or dim)
                text(56,top+4,api.guide[j][1],j==api.reading and green or ink,219,true)
            end
            for j=1,18 do
                local line=lines[(api.page-1)*18+j]
                if not line then break end
                local top=76+(j-1)*25
                if line[1] then text(310,top,tostring(line[1]),green) end
                if line[2] then text(343,top,line[2],ink,598,true) end
            end
            rect(16,545,928,3,{0.16,0.24,0.3})
            rect(16,545,928*api.reading/#api.guide,3,green)
            text(20,567,"Cima / baixo   Capítulo      < >   Página      Enter   Avançar      Backspace   Voltar",dim,744)
            text(775,567,"PgUp / PgDn   Zoom",green,176)
            return
        end
        if api.preview then
            x,y=math.floor(w*0.05),math.floor(h*0.08)
            rect(0,0,414,97,{0.035,0.055,0.09})
            text(14,10,api.team.styles[api.preview].." / "..crop(api.model,21),green,385)
            text(14,38,"Cima / baixo   Trocar traje",ink)
            text(14,65,"Enter   Salvar      Backspace   Cancelar",dim)
            return
        end
        rect(-rail,0,extent,height,{0.035,0.049,0.076})
        rect(-rail,0,rail,height,{0.052,0.077,0.108})
        rect(-rail,0,extent,3,green)
        rect(-rail+14,18,5,21,green)
        text(-rail+30,19,"F I R M A",green,120)
        for i,label in ipairs(tabs) do
            local top=56+(i-1)*39
            if i==api.tab then
                rect(-rail+8,top,rail-16,33,{0.08,0.235,0.235})
                rect(-rail+8,top,3,33,green)
            end
            text(-rail+19,top+7,label,i==api.tab and green or dim,rail-26)
        end
        text(-rail+18,548,"H   Tutorial",green,rail-24)
        text(-rail+18,578,"< >   Abas",dim,rail-24)
        text(20,15,api.title,ink,width-325)
        text(width-300,15,api.hereName and ("AQUI   /   "..api.hereName) or ("Recados novos   "..p.mail.unread()),api.hereName and green or dim,284)
        rect(14,48,width-28,32,{0.07,0.105,0.15})
        text(24,55,"OPÇÕES   /   "..#api.rows,dim,split-44)
        if #api.rows==0 then text(split+24,55,"DETALHES",green,310) end
        local count=math.floor((height-163)/29)
        local offset=math.max(0,api.sel-count)
        local row=api.rows[api.sel]
        for i=1,count do
            local r=api.rows[offset+i]
            if not r then break end
            local top=93+(i-1)*29
            if r==row then
                rect(14,top,split-19,27,{0.075,0.21,0.245})
                rect(14,top,3,27,green)
            elseif i%2==0 then rect(14,top,split-19,27,{0.045,0.071,0.11}) end
            local span=split*(r[2]=="" and 1 or 0.56)-28
            text(22,top+5,host.ui.measure_text_px and r[1] or crop(r[1],math.floor(span/9)),ink,span)
            text(split*0.56,top+5,r[2],r[3] and green or dim,split*0.44-12)
        end
        if #api.rows>count then
            local bar=math.floor(count*29*count/#api.rows)
            rect(split-3,93,3,count*29,{0.12,0.18,0.21})
            rect(split-3,93+math.floor((count*29-bar)*offset/(#api.rows-count)),3,bar,green)
        end
        local a,b=split+10,width-split-24
        rect(a,93,b,height-166,{0.06,0.09,0.135})
        local function lines(label,top,limit,color)
            if p.tr then label=p.tr(label) end
            local line,n="",0
            for word in tostring(label):gmatch("%S+") do
                if #line+#word>31 and #line>0 then
                    text(a+14,top+n*23,line,color,b-28,true)
                    n+=1
                    if n>=limit then return end
                    line=""
                end
                line=line=="" and word or line.." "..word
            end
            text(a+14,top+n*23,line,color,b-28,true)
        end
        if row and row[5] then
            local v=row[5]
            text(a+14,112,v[2],dim,b-28)
            text(a+14,153,v[4],green,b-28)
            text(a+14,192,v[3],ink,b-28)
            local line,y1="",246
            for word in v[5]:gmatch("%S+") do
                if #line+#word>29 then text(a+14,y1,line,ink,b-28);line="";y1+=26 end
                line=line=="" and word or line.." "..word
            end
            text(a+14,y1,line,ink,b-28)
        elseif api.card then
            local c=api.card
            text(a+14,110,c.name,green,b-28)
            local ok,shown=false,false
            if host.ui.draw_image and c.id and c.id:match("^%x+$") then
                ok,shown=pcall(host.ui.draw_image,"firma_imoveis/"..c.id..".jpg",x+(a+14)*scale,y+149*scale,(b-28)*scale,174*scale,1,1,1,1)
            end
            if not ok or not shown then text(a+14,217,c.kind or "Imovel",dim,b-28) end
            text(a+14,344,c.kind or "Imovel",dim,b-28)
            text(a+14,383,money(c.price or 0),green,b-28)
            text(a+14,421,"Capacidade   "..tostring(c.capacity or "--").." un.",ink,b-28)
            text(a+14,463,c.meters and c.meters>=0 and ("Distancia   "..c.meters.." m") or "GPS indisponivel",dim,b-28)
        elseif api.overview then
            local net=api.net
            local peak=math.max(1,net.income,net.expense,net.payroll)
            text(a+16,112,"HOJE   /   "..net.open.." de "..net.homes.." abertas",green,b-30)
            for i,t in ipairs({{"Receita",net.income,green},{"Despesas",net.expense,red},{"Folha diaria",net.payroll,dim}}) do
                local top=163+(i-1)*72
                text(a+16,top,t[1],dim,129)
                text(a+153,top,money(t[2]),ink,b-164)
                rect(a+16,top+31,b-32,8,{0.14,0.20,0.26})
                if t[2]>0 then rect(a+16,top+31,(b-32)*t[2]/peak,8,t[3]) end
            end
            text(a+16,389,"Resultado",dim)
            text(a+16,416,signed(net.income-net.expense,money),net.income>=net.expense and green or red,b-28)
            text(a+16,463,"Caixa   "..money(net.cash),ink,b-28)
            local ratio=net.income>0 and math.floor(100*(net.income-net.expense)/net.income) or nil
            text(a+16,497,"Margem hoje   "..(ratio and ratio.."%" or "--"),dim,b-28)
        elseif api.tab==3 and not p.view then
            local xmin,xmax,ymin,ymax=math.huge,-math.huge,math.huge,-math.huge
            for _,r in ipairs(api.rows) do
                local q=r[4]
                if q then xmin,xmax=math.min(xmin,q[1]),math.max(xmax,q[1]);ymin,ymax=math.min(ymin,q[2]),math.max(ymax,q[2]) end
            end
            local scale=math.min((b-40)/math.max(1,xmax-xmin),(height-260)/math.max(1,ymax-ymin))
            text(a+13,106,"N  /  G marca no GPS",green)
            for i=1,5 do
                rect(a+12+i*(b-24)/6,140,1,338,{0.10,0.14,0.20})
                rect(a+12,140+i*338/6,b-24,1,{0.10,0.14,0.20})
            end
            local function point(r)
                local q=r[4]
                if not q then return end
                local px,py=a+b/2+(q[1]-(xmin+xmax)/2)*scale,height/2+(ymax/2+ymin/2-q[2])*scale
                if r==row then rect(px-8,py-8,16,16,ink) end
                if q[5] then rect(px-6,py-6,12,12,{1,0.76,0.22}) end
                rect(px-4,py-4,8,8,q[3]==2 and red or q[3]==3 and green or {0.2,0.56,1})
            end
            for _,r in ipairs(api.rows) do if r~=row then point(r) end end
            if row then point(row) end
            text(a+12,484,"Azul sua / Verde aliada",dim,b-20)
            text(a+12,508,"Vermelho rival / Ouro disputa",dim,b-20)
        elseif api.tab==10 and not p.view then
            text(a+12,110,"PROVAR UNIFORME",green)
            for j,line in ipairs({"Enter salva de qualquer lugar.","P prova no funcionario da boca","a menos de 12 m, com uniforme","habilitado. Backspace cancela.","","A roupa disponivel depende","do modelo de cada NPC."}) do
                text(a+12,122+j*25,line,dim,b-20)
            end
        elseif api.case then
            local s=api.case
            local progress=math.clamp(s.investigation or 0,0,100)
            text(a+16,117,"INVESTIGAÇÃO",green)
            text(a+16,160,s.name,ink,b-32)
            text(a+16,199,progress.."%",progress>=75 and red or green)
            rect(a+16,237,b-32,9,{0.15,0.21,0.26})
            if progress>0 then rect(a+16,237,(b-32)*progress/100,9,progress>=75 and red or green) end
            text(a+16,280,s.policeRaid==1 and "Mandado ativo" or "Sem mandado ativo",dim,b-32)
            text(a+16,320,"Buscas   "..(s.warrants or 0),ink)
            text(a+16,357,"Depoimentos   "..(s.interviews or 0),ink)
            text(a+16,394,"Detenções   "..(s.arrests or 0),ink)
        elseif api.branch then
            local t=api.branch
            if api.focus=="leaders" or api.focus=="chain" then
                local gap=math.floor((height-208)/5)
                local function node(i,role,name)
                    local y=106+(i-1)*gap
                    if i>1 then rect(a+19,y-gap+9,2,gap,dim) end
                    rect(a+15,y+7,10,10,name=="Vago" and dim or green)
                    text(a+36,y,role,dim)
                    text(a+36,y+20,crop(name,math.floor((b-48)/9)),ink)
                end
                node(1,"Direcao","Jogador")
                node(2,"Gerente geral",t.director)
                node(3,"Regional",t.regionalName)
                node(4,"Local",t.localName)
                node(5,"Seguranca",t.chief)
            else
                text(a+14,109,t.district,green)
                text(a+14,137,crop(t.event,math.floor((b-28)/9)),dim)
                local gap=math.floor((height-270)/4)
                for j,data in ipairs({{"Demanda",t.demand,165},{"Concorrencia",t.competition or 0,30},{"Saturacao",t.pressure,100},{"Reputacao",t.rep,100}}) do
                    local y=175+(j-1)*gap
                    text(a+14,y,data[1].."    "..data[2].."%")
                    rect(a+14,y+23,b-28,6,{0.15,0.21,0.26})
                    rect(a+14,y+23,math.max(1,(b-28)*data[2]/data[3]),6,j==3 and red or green)
                end
            end
        elseif api.stats then
            local bars=api.stats.bars
            local max=1
            for _,n in ipairs(bars) do max=math.max(max,math.abs(n)) end
            text(a+12,108,"Resultado por dia",green)
            text(a+12,134,"Mais recente a direita",dim)
            local mid=height/2+24
            rect(a+12,mid,b-24,1,dim)
            local dw=(b-24)/api.period
            for i,n in ipairs(bars) do
                local size=math.abs(n)/max*(height-300)/2
                rect(a+b-12-i*dw,mid-(n>=0 and size or 0),dw-2,math.max(1,size),n>=0 and green or red)
            end
            text(a+12,height-104,api.stats.closed.."/"..api.period.." dias registrados",dim)
        else
            text(a+12,110,"REDE    "..api.net.open.."/"..api.net.homes.." abertas",green)
            text(a+12,145,"Caixa    "..money(api.net.cash))
            text(a+12,174,"Hoje    "..signed(api.net.income-api.net.expense,money))
            if api.person then
                local w=api.person
                text(a+12,221,"REGISTRO   "..w.id,green,b-24)
                text(a+12,250,"Experiencia   "..tostring(w.xp or 0).." XP",dim,b-24)
                text(a+12,295,crop(w.name,21))
                text(a+12,320,w.role.."  /  Nv "..w.level,green)
                local loyalty=math.clamp(w.loyalty or 0,0,100)
                text(a+12,366,"Lealdade    "..loyalty.."%",ink)
                rect(a+12,395,b-24,6,{0.15,0.21,0.26})
                if loyalty>0 then rect(a+12,395,(b-24)*loyalty/100,6,loyalty<40 and red or green) end
                text(a+12,425,"Diaria    "..money(w.wage or 0),dim)
                local status=w.detained and "Detido   "..w.detained.."h" or biz.recovering and biz.recovering(w) and "Em recuperacao" or not w.active and "Em pausa" or "Ativo"
                text(a+12,461,status,status=="Ativo" and green or red)
            else
                rect(a+12,210,b-24,1,{0.14,0.23,0.28})
                if row then
                    lines(row[1],231,2,green)
                    lines(row[2],286,3,ink)
                    lines(describe(row,api),365,6,dim)
                end
            end
        end
        if row then
            local caption=row[1]..(row[2]~="" and ("   /   "..tostring(row[2])) or "")
            text(a+12,55,caption,green,b-24)
        end
        rect(14,height-70,width-28,1,{0.13,0.19,0.25})
        text(20,height-58,crop(p.message or api.filterHint or api.note or (api.overview and "H   Tutorial detalhado") or (api.tab==9 and "F   Alternar entre todos e disponiveis") or "",math.floor((width-120)/9)),green)
        text(width-95,height-58,api.sel.." / "..#api.rows,dim)
        text(20,height-31,api.tab==10 and "Cima / baixo   Traje     Enter   Salvar     P   Provar     Backspace   Voltar" or "< > Abas    Cima / baixo Selecionar    Enter Abrir    Backspace Voltar",dim,width-245)
        text(width-218,height-31,"PgUp / PgDn   Tamanho",dim,210)
    end
    return api
end
return M
