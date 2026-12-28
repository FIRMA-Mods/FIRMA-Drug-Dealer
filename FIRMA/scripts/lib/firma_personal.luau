-- Private purchases use the same wallet queue as the office, never a gang's safe.
local M={}
function M.new(host,p,office,money,cars,guards)
    local api={}
    local driver,guard=cars.new(host),guards.new(host)
    local tick,seconds,pending=0,0,nil
    local key="firma_personal1"
    -- auto, contract, on duty, four vehicle titles
    local ok,raw=pcall(host.storage.get,key)
    local tiers={
        {name="Executivo",price=25000,info="Um agente de terno e colete oculto. Acompanha voce no carro."},
        {name="Elite",price=60000,info="Dois agentes de terno e colete oculto. Embarcam se houver lugares livres."},
        {name="Presidencial",price=150000,info="Quatro agentes de terno e colete oculto. Embarcam no seu carro conforme os lugares livres."}
    }
    -- Old contracts are permanent Executive plans. Keep the original vehicle bits.
    local paid,level=0,0
    if ok and type(raw)=="string" and #raw==9 and raw:match("^[01]1[01][01][01][01][01][123][123]$") then
        paid,level=tonumber(raw:sub(8,8)),tonumber(raw:sub(9,9))
        if level<=paid then raw=raw:sub(1,7) end
    elseif ok and type(raw)=="string" and #raw==7 and raw:sub(2,2)=="1" then
        paid,level=1,1
    end
    local locked=not ok or (raw~=nil and raw~="" and (type(raw)~="string" or not raw:match("^[01][01][01][01][01][01][01]$")))
    local flags=(locked or not raw or raw=="") and "1000000" or raw
    local function on(i) return flags:sub(i,i)=="1" end
    local function change(s,i,v) return s:sub(1,i-1)..(v and "1" or "0")..s:sub(i+1) end
    local function save(s,maximum,current)
        if locked then return false end
        maximum,current=maximum or paid,current or level
        local packed=maximum>0 and s..maximum..current or s
        local wrote,res=pcall(host.storage.set,key,packed)
        if not wrote or res==false then return false end
        local read,value=pcall(host.storage.get,key)
        if not read or value~=packed then locked=true;return false end
        flags,paid,level=s,maximum,current
        return true
    end
    local function notice(s) p.notice(s,tick) end
    function api.auto() return on(1) end
    function api.rows(add)
        local function row(a,b,cmd,hint)
            add(a,b,cmd,nil,{"",a,b,"FIRMA",hint})
        end
        if locked then add("Registro protegido","Reinicie o jogo");return end
        if pending then add("Pagamento em andamento",pending);return end
        local credit=paid==0 and 0 or tiers[paid].price
        for i,plan in ipairs(tiers) do
            local status=i>paid and money(plan.price-credit) or i==level and (on(3) and "Em servico" or "Chamar") or "Selecionar"
            row(plan.name,status,"private|plan"..i,plan.info.." "..(i>paid and paid>0 and "Pague apenas a diferenca." or "Contrato permanente. Reposicao em 1 min."))
        end
        if on(2) then
            row("Seguranca pessoal",on(3) and "Dispensar" or "Chamar","private|0","Mantem o contrato. Ao entrar em um imovel, a equipe aguarda do lado de fora.")
            if on(3) then
                row("Reagrupar equipe","Gratis","private|recall","Use a pe na rua. A equipe se posiciona ao seu redor.")
                add("Escolta",guard.status())
            end
        end
        if not flags:sub(4,7):find("1") then return end
        for i,item in ipairs(cars.models) do
            if on(3+i) then
                row(item.name,"Solicitar","private|"..i,"Solicite a pe em rua livre.")
                row("Posicionar a frente",item.name,"private|front"..i,"Escolha uma area livre a frente.")
            end
        end
        add("Garagem",driver.status())
        add("Remover rastreador","Blindado FIRMA","private|clean")
        add("Inspecionar carro atual","Enter","private|inspect")
        add("Recolher blindado","Enter","private|park")
    end
    function api.act(cmd,now)
        tick=now
        if pending or locked then notice(pending and "Aguarde o pagamento" or "Registro protegido");return end
        if cmd=="private|auto" then
            if save(change(flags,1,not on(1))) then notice(on(1) and "Instalacao automatica em todos os imoveis" or "Instalacao manual em todos os imoveis")
            else notice("Falha ao salvar a preferencia") end
            return
        end
        if cmd=="private|recall" and on(2) and on(3) then notice(guard.recall(seconds));return end
        local front=tonumber(cmd:match("^private|front([1-4])$"))
        if front then
            if not on(3+front) then notice("Veiculo nao adquirido");return end
            local ok,msg=driver.request(front,seconds,true)
            notice(msg or (ok and "Solicitado" or "Indisponivel"));return
        end
        if cmd=="private|clean" then notice(driver.clean());return end
        if cmd=="private|inspect" then notice(driver.inspect());return end
        if cmd=="private|park" then
            if p.confirm(cmd,"Recolher blindado",tick) then driver.clear();notice("Solicitacao encerrada") end
            return
        end
        local plan=tonumber(cmd:match("^private|plan([1-3])$"))
        if cmd=="private|0" and not on(2) then plan=1 end
        if plan and plan<=paid then
            if plan==level and on(3) then notice("Equipe em servico");return end
            if save(change(flags,3,true),paid,plan) then
                notice(tiers[plan].name.." selecionado")
            else notice("Falha ao salvar") end
            return
        end
        if not plan then
            local i=tonumber(cmd:match("^private|([1-4])$"))
            if i and on(3+i) then
                local success,msg=driver.request(i,seconds)
                notice(msg or (success and "Solicitado" or "Indisponivel"))
            elseif cmd=="private|0" and on(2) then
                if not save(change(flags,3,not on(3))) then notice("Falha ao salvar");return end
                if not on(3) then guard.clear() end
                notice(on(3) and "Escolta solicitada" or "Escolta em espera")
            end
            return
        end
        local title="Escolta "..tiers[plan].name
        local price=tiers[plan].price-(paid>0 and tiers[paid].price or 0)
        if not p.confirm(cmd,title.." "..money(price),tick) then return end
        if not save(flags) then notice("Sem espaco para salvar");return end
        pending=title
        office.personalCharge(price,function(paid)
            pending=nil
            if not paid then notice("Pagamento recusado");return end
            local updated=change(change(flags,2,true),3,true)
            if not save(updated,plan,plan) then
                office.personalRefund(price,function(done) notice(done and "Compra estornada" or "Confira o estorno na carteira") end)
                return
            end
            pcall(host.events.emit,"firma_entry","upgrade|"..price.."|"..title)
            notice("Escolta contratada")
        end)
    end
    function api.step(now,t)
        tick,seconds=t,now
        driver.step(now)
        guard.step(now,on(2) and on(3),level)
        if host.log and t%120==0 then
            local s=guard.status().." / "..driver.status()
            if s~=api.last then host.log("FIRMA pessoal "..s);api.last=s end
        end
    end
    function api.clear() guard.clear();driver.clear() end
    return api
end
return M

