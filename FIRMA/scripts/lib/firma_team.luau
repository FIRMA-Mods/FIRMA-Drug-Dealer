local Team={}
local names={"Os da Ilha","Costa Sul","Nova Ordem","Familia Vice","Os da Norte","Linha Verde"}
local colors={{69,218,143,"Verde"},{255,167,65,"Laranja"},{98,186,255,"Azul"},{211,136,255,"Roxo"}}
local marks={"F","X","V"}
local Uniform=require(vise and "firma_uniform" or "./firma_uniform")
local styles=Uniform.styles
local letters={"ABCDEF","GHIJKL","MNOPQR","STUVWX","YZ0123","456789"}
local suggestions={"Centro","Praia","Norte","Sul","Leste","Oeste","Porto","Estacao"}
function Team.new(host,refresh,p,c,icons,money)
    local t={rank=0,staff={},vendors={},jobs={},corner={}}
    local stack,now,nextUpdate,pending={},0,0,nil
    local pendingUntil=0
    local org={1,1,1,4}
    local active=false
    local draft=""
    local overview=1
    local function distance(a)
        if a[15]=="1" then return "Aqui" end
        local m=tonumber(a[16])
        if not m then return "GPS" end
        if m<10 then return "<10 m" end
        return m>=1000 and string.format("%.1f km",m/1000) or m.." m"
    end
    if host.storage then
        local ok,s=pcall(host.storage.get,"firma_org_v1")
        if ok and type(s)=="string" then
            local fields=string.split(s,"|")
            for i,opts in ipairs({names,colors,marks,styles}) do
                local n=tonumber(fields[i])
                if not n or not opts[n] then break end
                org[i]=n
                active=i==4
            end
        end
    end
    local function emit(k,s) pcall(host.events.emit,"firma_"..k,s or "") end
    local presence
    t.styles=styles
    function t.attach(p) presence=p end
    function t.style() return active and org[4] or 4 end
    function t.uniformModel() return t.style() end
    p.hasUniform=function() return t.style()~=4 end
    local function identity()
        if host.log then host.log("drug_dealer: CUST @ 0 0000000000000000") end
        emit("uniform_style",tostring(t.style()))
        if active then emit("identity",names[org[1]].."|1") end
    end
    function t.cancelPreview()
        if presence then presence.cancelPreview() end
    end
    function t.preview(i)
        if not styles[i] or not presence then return false,"Equipe indisponivel" end
        return presence.preview(i,now)
    end
    local function store(values)
        if not host.storage then return false end
        local data=table.concat(values,"|")
        local ok,res=pcall(host.storage.set,"firma_org_v1",data)
        local read,actual=pcall(host.storage.get,"firma_org_v1")
        return ok and res~=false and read and actual==data
    end
    function t.choose(i)
        if not styles[i] then return false,"Variacao invalida" end
        local nextOrg=table.clone(org)
        nextOrg[4]=i
        if not store(nextOrg) then return false,"Falha ao salvar" end
        org,active=nextOrg,true
        identity()
        t.cancelPreview()
        refresh()
        return true,"Uniforme: "..styles[i]
    end
    function t.badge() return colors[active and org[2] or 1],marks[active and org[3] or 1] end
    for key,event in pairs({staff="staff",vendors="vendors",jobs="jobs",corner="vendor_job"}) do
        pcall(host.events.on,"firma_"..event,function(s)
            if type(s)~="string" then return end
            local data={}
            for record in s:gmatch("[^;]+") do
                local a=string.split(record,"|")
                if #a>=((key=="jobs" or key=="corner") and 5 or 11) then table.insert(data,a) end
            end
            t[key]=data
            refresh()
        end)
    end
    pcall(host.events.on,"firma_candidate_hired",function(id)
        if id==pending then
            pending=nil
            if p.view and p.view:sub(1,5)=="team|" then
                p.detail(nil,1)
                p.notice("Contratado! Veja a equipe.",now)
            end
        end
        nextUpdate=0
        refresh()
    end)
    function t.step(blocked,rank,tick)
        now=tick
        c.step(blocked)
        if tick>=nextUpdate or (rank and rank~=t.rank) then
            t.rank=rank or t.rank
            if t.rank>0 then emit("rank",tostring(t.rank)) end
            identity()
            emit("staff_ask")
            emit("vendor_ask")
            nextUpdate=tick+150
        end
    end
    local function find(list,id)
        for _,r in ipairs(list) do if r[1]==id then return r end end
    end
    function t.back(sel)
        local last=table.remove(stack)
        p.detail(last and last.view or nil,sel)
        return last and last.sel or 1
    end
    function t.act(cmd,sel,tick)
        local f=string.split(cmd,"|")
        local action,key,id=f[2],f[3],f[4]
        if action=="back" then return t.back(sel) end
        if action=="cycle" then
            overview=overview%5+1
            refresh()
            return sel
        end
        if action=="rename" then
            local point=find(t.vendors,id)
            draft=point and point[4] or ""
        elseif action=="type" then
            local char=f[5]
            if char=="del" then draft=draft:sub(1,-2)
            elseif char=="clear" then draft=""
            elseif char=="space" then
                if #draft>0 and #draft<14 and draft:sub(-1)~=" " then draft..=" " end
            elseif char:match("^[A-Z0-9]$") then
                if #draft<14 then draft..=char else p.notice("Maximo de 14 caracteres",tick) end
                return t.back(sel)
            elseif table.find(suggestions,char) then draft=char;return t.back(sel) end
            refresh()
            return sel
        elseif action=="saveName" then
            if not find(t.vendors,id) then p.notice("Ponto indisponivel",tick);return end
            local text=f[5]=="reset" and "" or draft:gsub(" +$","")
            if text=="" and f[5]~="reset" then p.notice("Escolha um nome",tick);return end
            emit("vendor_cmd","rename|"..id.."|"..text)
            nextUpdate=0
            return t.back(sel)
        end
        if action=="hire" then
            local job=find(t[key],id)
            local r=c.find(f[5])
            if not job or job[5]~="1" or not r then p.notice("Vaga indisponivel",tick);return end
            if pending and tick<pendingUntil then return end
            if p.confirm(cmd.."|"..job[4],money(tonumber(job[4])),tick) then
                pending=r.id
                pendingUntil=tick+135
                emit(key=="corner" and "vendor_cmd" or "staff_cmd",table.concat({"hire",id,r.name,r.model,r.id,r.steady},"|"))
            end
        elseif action=="dismiss" then
            if p.confirm(cmd,"Dispensar candidato",tick) then c.dismiss(key) end
        elseif action=="toggle" or action=="route" or action=="supply" or action=="collect" then
            if find(t[key],id) then emit(key=="vendors" and "vendor_cmd" or "staff_cmd",action.."|"..id);nextUpdate=0 end
        elseif action=="edit" and (active or t.rank>=4) then
            if not active and key then return end
            local prior,wasActive=table.clone(org),active
            local i=tonumber(key)
            if i and i>=1 and i<=4 and i%1==0 then org[i]=org[i]%({#names,#colors,#marks,#styles})[i]+1 end
            active=true
            local ok,result=store(org),true
            if not ok or result==false then org,active=prior,wasActive;p.notice("Falha ao salvar",tick);return end
            identity()
        else
            if not p.view then stack={} end
            table.insert(stack,{view=p.view,sel=sel})
            nextUpdate=0
            return p.detail(cmd,sel)
        end
    end
    function t.build(row)
        local function add(a,b,cmd) row(icons.dot,a,b or "",cmd) end
        local f=string.split(p.view or "","|")
        local page,key,id=f[2],f[3],f[4]
        local title,value,hint,right="Equipe","","Voltar","<"
        if not page then
            add("Contratar","Vagas","team|jobs")
            if #t.vendors>0 then
                local empty=0
                for _,a in ipairs(t.vendors) do if tonumber(a[7])==0 then empty+=1 end end
                add("Minhas esquinas",empty>0 and empty.." sem estoque" or #t.vendors.." pontos","team|points")
            end
            for _,h in ipairs(p.homes or {}) do
                local s=p.business and p.business.get(h[1])
                if s then add(h[2]:gsub("^Boca d[aeo] ",""),#s.staff.."/"..s.slots.." locais","work|"..h[1]) end
            end
            for _,k in ipairs({"vendors","staff"}) do
                for _,a in ipairs(t[k]) do add(a[2],k=="vendors" and a[4] or a[5],"team|worker|"..k.."|"..a[1]) end
            end
            add("Ver candidatos",tostring(#c.list),"team|pool")
            add("Organizacao",active and names[org[1]] or t.rank>=4 and "Criar" or "800 pts","team|org")
            add("Territorios","Abrir","ui|goto|5")
            add("Gangues","Relacoes","ui|goto|9")
            return active and names[org[1]] or "Minha equipe","Por local","Convidar na rua","F7"
        elseif page=="points" then
            local sales,revenue,cash,empty=0,0,0,0
            local totals={}
            title,value="Minhas esquinas",tostring(#t.vendors)
            hint,right="Abrir ficha","Enter"
            add("Exibir",({"Estoque","Caixa","Vendas hoje","Receita hoje","Distancia"})[overview],"team|cycle")
            for _,a in ipairs(t.vendors) do
                local data=string.split(a[14] or "",",")
                local n,r,b=tonumber(data[1]) or 0,tonumber(data[2]) or 0,tonumber(a[8]) or 0
                sales+=n
                revenue+=r
                cash+=b
                local items=0
                for i,q in ipairs(string.split(a[13] or "",",")) do
                    local count=tonumber(q) or 0
                    if count>0 then totals[i]=(totals[i] or 0)+count;items+=1 end
                end
                if tonumber(a[7])==0 then empty+=1 end
                local status=tonumber(a[7])==0 and "Vazio" or items==0 and "Atualizando" or items==1 and "1 produto" or items.." produtos"
                if tonumber(a[7])==0 then status="Vazio"
                elseif a[5]~="Vendendo" then status=a[5]
                elseif (tonumber(a[19]) or 100)<20 then status="Baixo "..a[19].."%" end
                add((a[15]=="1" and "* " or "")..a[4],({status,money(b),tostring(n),money(r),distance(a)})[overview],"team|worker|vendors|"..a[1])
            end
            add("Sem estoque",empty.."/"..#t.vendors)
            add("Caixa a recolher",money(cash))
            add("Vendas hoje",tostring(sales))
            add("Receita hoje",money(revenue))
            if next(totals) then
                add("Estoque nas ruas","Total")
                local ids={}
                for i in pairs(totals) do table.insert(ids,i) end
                table.sort(ids)
                for _,i in ipairs(ids) do
                    local label=p.itemName and p.itemName[i] or ("Produto "..i)
                    add(label,p.qty and p.qty(totals[i],label) or tostring(totals[i]))
                end
            end
        elseif page=="worker" then
            local a=find(t[key],id)
            if a then
                title,value=a[2],a[5]
                add("Funcao",a[3])
                add(key=="vendors" and "Nome do ponto" or "Local",a[4],key=="vendors" and "team|rename|vendors|"..id or nil)
                add("Confianca",a[6].."/100")
                if key=="vendors" then
                    if a[15]=="1" then
                        add("Abastecer aqui","Produtos","team|supply|vendors|"..id)
                        add("Recolher no local",money(tonumber(a[8])),"team|collect|vendors|"..id)
                    else
                        add("Marcar no GPS",distance(a),"team|route|vendors|"..id)
                        add("Para abastecer","Ate 25 m")
                    end
                    local items=0
                    for i,n in ipairs(string.split(a[13] or "",",")) do
                        if (tonumber(n) or 0)>0 then
                            local label=p.itemName and p.itemName[i] or ("Produto "..i)
                            items+=1
                            add(label,p.qty and p.qty(tonumber(n),label) or n)
                        end
                    end
                    if items==0 then add("Estoque",a[7]=="0" and "Vazio" or "Atualizando") end
                    hint,right="Mercadorias",tostring(items)
                    add("Resumo do ponto",money(tonumber(a[8])),"team|report|vendors|"..id)

                else
                    add("Estoque",a[7].." g")
                    add("A receber",money(tonumber(a[8])))
                    add("Experiencia",a[11].." min")
                    if a[9]=="1" then add(a[10]=="1" and "Retomar" or "Pausar","Enter","team|toggle|staff|"..id) end
                end
            else add("Fora da equipe") end
        elseif page=="report" then
            local a=find(t.vendors,id)
            if a then
                title,value=a[4],money(tonumber(a[8]))
                hint,right="Vendedor",a[2]
                local data=string.split(a[14] or "",",")
                add("Estoque restante",(a[19] or "--").."%")
                add("Comissao atual",(a[17] or "30").."%")
                add("Diferenca de caixa","$"..(a[18] or "0"))
                add("Vendas hoje",data[1] or "0")
                add("Receita hoje",money(tonumber(data[2]) or 0))
                add("Recolhido hoje",money(tonumber(data[3]) or 0))
                add("Vendas totais",data[4] or "0")
                add("Receita total",money(tonumber(data[5]) or 0))
                add("Total recolhido",money(tonumber(data[6]) or 0))
                add("Nome do ponto",a[4],"team|rename|vendors|"..id)
            else add("Ponto encerrado") end
        elseif page=="rename" or page=="letters" or page=="suggest" then
            title,value=draft~="" and draft or "Novo nome",#draft.."/14"
            hint,right="Nome do ponto","Enter"
            local typeCmd="team|type|vendors|"..id.."|"
            if page=="rename" then
                add("Sugestoes",">","team|suggest|vendors|"..id)
                add("Limpar nome","Enter",typeCmd.."clear")
                for i,group in ipairs(letters) do
                    add(group,">","team|letters|vendors|"..id.."|"..i)
                end
                add("Espaco","+",typeCmd.."space")
                add("Apagar letra","<",typeCmd.."del")
                add("Salvar nome","Enter","team|saveName|vendors|"..id)
                add("Nome original","Restaurar","team|saveName|vendors|"..id.."|reset")
            elseif page=="letters" then
                for ch in letters[tonumber(f[5])]:gmatch(".") do add(ch,"+",typeCmd..ch) end
            else
                for _,v in ipairs(suggestions) do add(v,"Enter",typeCmd..v) end
            end
        elseif page=="jobs" then
            title,value="Escolha o local","Vagas"
            hint,right="Depois, a funcao","Enter"
            for _,h in ipairs(p.homes or {}) do
                local s=p.business and p.business.get(h[1])
                if s then
                    local full=#s.staff>=s.slots
                    add(h[2]:gsub("^Boca d[aeo] ",""),full and "Lotada" or (s.slots-#s.staff).." livres","work|"..h[1]..(full and "" or "|hire"))
                end
            end
            for _,k in ipairs({"corner","jobs"}) do
                for _,a in ipairs(t[k]) do
                    local ready=a[5]=="1"
                    local titleJob=k=="corner" and ("Rua "..(a[6] or "0").."/"..(a[7] or "1")) or a[2]
                    local lock=k=="corner" and (a[8]=="" and "Lotado" or (a[8] or "350").." pts") or "Sem bancada"
                    add(titleJob,ready and money(tonumber(a[4])) or lock,ready and "team|pick|"..k.."|"..a[1] or nil)
                end
            end
            if #t.vendors>0 then add("Meus pontos","Areas","ui|goto|5") end
            if #t.jobs==0 then add("Producao",t.rank<2 and "100 pts" or "Va ao lab") end
            add("Meus imoveis","Abrir","ui|goto|6")
        elseif page=="pick" or page=="pool" then
            local job=page=="pick" and find(t[key],id)
            if page=="pick" and (not job or job[5]~="1") then
                add("Vaga indisponivel")
            else
                title,value=job and job[2] or "Candidatos",job and money(tonumber(job[4])) or "Lista"
                for _,r in ipairs(c.list) do
                    add(r.name,r.source.." "..r.steady,job and "team|hire|"..key.."|"..id.."|"..r.id or "team|dismiss|"..r.id)
                end
                hint,right="Confianca /100",job and "Contratar" or "Dispensar"
                if job and key=="corner" then hint,right="A pe, distancia",(job[9] or "150").." m" end
                if not job then add("Foque a pe ate 5 m","F7") end
            end
        elseif page=="org" then
            title="Organizacao"
            if active then
                add("Nome",names[org[1]],"team|edit|1")
                add("Cor",colors[org[2]][4],"team|edit|2")
                add("Simbolo",marks[org[3]],"team|edit|3")
                add("Uniforme da gangue",styles[org[4]],"team|edit|4")
                hint,right="Alternar","Enter"
            elseif t.rank>=4 then add("Fundar equipe","Criar","team|edit")
            else add("Respeito exigido","800 pts");add("Nivel","Distribuidor") end
        end
        add("Voltar","<","team|back")
        return title,value,hint,right
    end
    return t
end
return Team
