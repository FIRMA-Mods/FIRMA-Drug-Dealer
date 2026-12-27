-- Keep the original worker, slot and ped for the lifetime of each confirmation.
local M={}
local BACK,ENTER=8,13
local buttons={BACK,ENTER,37,38,39,40}
local function clean(value,limit)
    local text=tostring(value):gsub("%c"," ")
    if #text<=limit then return text end
    local last=limit-3
    while last>0 and text:byte(last+1)>=128 and text:byte(last+1)<192 do last-=1 end
    return text:sub(1,last).."..."
end
local function roleName(name)
    return name=="Seguranca" and "Segurança" or name
end
function M.new(host,p,office,bag)
    local field,biz,ui={},office.biz,host.gameui
    local a,card,clock
    local controls={}
    if host.joaat and host.native and host.native.call then
        for _,name in ipairs({"INPUT_PHONE","INPUT_OPEN_PHONE","INPUT_CONTEXT","INPUT_FRONTEND_ACCEPT","INPUT_FRONTEND_CANCEL","INPUT_GAME_MENU_ACCEPT","INPUT_SPRINT"}) do
            table.insert(controls,host.joaat(name))
        end
    end
    local function cancel()
        if card then pcall(ui.cancel,card);card=nil end
    end
    function field.clear()
        cancel()
        a=nil
    end
    local function show(body)
        cancel()
        local ok,id=pcall(ui.notice,"card",clean(a.w.name,60),clean(body,250),nil,15)
        if not ok or type(id)~="number" then field.clear();return end
        card=id
        a.deadline=clock+450
        return id
    end
    local function finish(msg)
        if host.log then host.log("Firma: field "..a.k.."/"..a.w.id.." "..msg) end
        field.clear()
        pcall(ui.notice,"tip","",clean(msg,250),nil,4)
    end
    local function summary()
        local hint=" | Enter: ordens • Backspace: sair"
        return show(clean(a.summary,250-#hint)..hint)
    end
    function field.open(k,w,slot,h,slotIndex,tick,text,key)
        field.clear()
        if not ui or not ui.notice then return end
        clock=tick
        a={k=k,w=w,slot=slot,h=h,i=slotIndex,summary=text,held={},stack={},check=tick+12,role=w.role}
        for _,vk in ipairs(buttons) do a.held[vk]=key(vk) end
        return summary()
    end
    local function render()
        local page=a.stack[#a.stack]
        if not page then return summary() end
        local row=page.rows[page.index]
        if row.confirm then
            return show("Confirmar? "..row.label.." | Enter: confirmar • Backspace: cancelar")
        end
        return show(string.format("%s  %d/%d  |  < %s >  |  Setas: escolher • Enter: selecionar • Backspace: voltar",
            page.title,page.index,#page.rows,row.label))
    end
    local function push(title,rows)
        table.insert(a.stack,{title=title,index=1,rows=rows})
        render()
    end
    local function orders()
        local s=biz.get(a.k)
        local choices={
            {label="Acompanhar",mode=1},{label="Defender",mode=2},
            {label="Ficar aqui",mode=3},{label="Voltar ao posto",mode=0},
            {label="Entregar à boca",hand=true},{label="Retirar da boca",hand=false},
            {label="Recolher excedente ($"..math.max(0,biz.available(s))..")",action="surplus"},
            {label="Trocar função",roles=true},
            {label="Promover a gerente",action="promote"},{label="Demitir",action="fire"},
        }
        if not p.hasUniform or p.hasUniform() then
            table.insert(choices,5,{label=a.slot.uniform and "Usar roupa pessoal" or "Usar uniforme",uniform=true})
        end
        push("Ordens",choices)
    end
    local function source(hand)
        if hand then return bag or {} end
        for _,home in ipairs(p.homes) do
            if home[1]==a.k then return string.split(home[14] or "",",") end
        end
        return {}
    end
    local function count(items,i)
        return math.floor(tonumber(items[i]) or 0)
    end
    local function items(hand)
        local rows,stock={},source(hand)
        for i,name in ipairs(p.itemName) do
            local n=count(stock,i)
            if n>0 then table.insert(rows,{label=name.." • "..p.qty(n,name),hand=hand,item=i}) end
        end
        if #rows==0 then return finish(hand and "Você não carrega mercadorias" or "Estoque local vazio") end
        push(hand and "Entregar à boca" or "Retirar da boca",rows)
    end
    local function quantity(row)
        local i=row.item
        local name,limit=p.itemName[i],count(source(row.hand),i)
        if limit<1 then return finish("Estoque mudou") end
        local rows={}
        for _,n in ipairs({1,5,10,25,50,100,250,500,1000,limit}) do
            if n>limit then continue end
            table.insert(rows,{label=(n==limit and "Tudo • " or "")..p.qty(n,name),hand=row.hand,item=i,n=n})
            if n==limit then break end
        end
        push(name,rows)
    end
    local function roles()
        local rows={}
        for _,role in ipairs(biz.roles) do
            if role~=a.w.role and role~="Gerente" then
                local wage=biz.roleWage(a.w,role)
                table.insert(rows,{label=roleName(role).." • $"..wage.."/dia",role=role,wage=wage,action="role"})
            end
        end
        push("Nova função",rows)
    end
    local function handoff(row)
        if count(source(row.hand),row.item)<row.n then return finish("Estoque mudou") end
        local session=a
        session.pending=true
        if not show("Transferência em andamento") then return end
        local function done(ok)
            if a==session and session.pending then
                session.pending=false
                finish(ok and "Transferência concluída" or "Transferência recusada")
            end
        end
        local ok,result=pcall(office.handoff,a.k,row.item,row.n,row.hand,done)
        if not ok or result==false then done(false) end
    end
    local function choose()
        local page=a.stack[#a.stack]
        if not page then return orders() end
        local row=page.rows[page.index]
        if row.mode~=nil then
            a.slot.mode,a.slot.nextTick=row.mode,0
            return finish("Ordem • "..row.label)
        end
        if row.uniform then
            if p.hasUniform and not p.hasUniform() then return finish("Escolha o uniforme na organização") end
            local on=not a.slot.uniform
            if not host.storage then return finish("Sem acesso às preferências") end
            local ok,saved=pcall(host.storage.set,"firma_uniform_"..a.k.."_"..a.w.id,on and "1" or "0")
            if not ok or saved==false then return finish("Falha ao salvar o uniforme") end
            a.slot.uniform,a.slot.nextTick=on,0
            return finish(row.label)
        end
        if row.roles then return roles() end
        if row.hand~=nil and not row.item then return items(row.hand) end
        if row.item and not row.n then return quantity(row) end
        if row.confirm then
            if row.item then return handoff(row) end
            local ok,msg=biz.act(a.k,row.action,row.arg)
            return finish(msg or (ok and "Concluído" or "Indisponível"))
        end
        local request=table.clone(row)
        request.confirm=true
        request.arg=a.w.id
        if row.item then
            local name=p.itemName[row.item]
            request.label=(row.hand and "Entregar à boca" or "Retirar da boca").." • "..name.." • "..p.qty(row.n,name)
        elseif row.action=="surplus" then
            local free=biz.available(biz.get(a.k))
            if free<=0 then return finish("Sem excedente após reservar a folha") end
            request.arg=free
            request.label="Recolher $"..free.." de excedente"
        elseif row.action=="role" or row.action=="promote" then
            local role=row.role or "Gerente"
            local wage=row.wage or biz.roleWage(a.w,role)
            request.arg={id=a.w.id,role=role,wage=wage}
            request.label=roleName(role).." • $"..wage.."/dia"
        end
        push("Confirmar",{request})
    end
    function field.step(tick,blocked,slots,key,near)
        if not a then return false end
        clock=tick
        local s=biz.get(a.k)
        if blocked or tick>=a.deadline or slots[a.i]~=a.slot or a.slot.id~=a.w.id
            or not a.w.active or a.w.role~=a.role or not s or not s.open or s.losing
            or not table.find(s.staff,a.w) then field.clear();return true end
        local press
        for _,vk in ipairs(buttons) do
            local down=key(vk)
            if down and not a.held[vk] and not press then press=vk end
            a.held[vk]=down
        end
        if press or tick>=a.check then
            if not near(a) then field.clear();return true end
            a.check=tick+12
        end
        if #a.stack>0 or press then
            for _,hash in ipairs(controls) do
                pcall(host.native.call,"PAD::DISABLE_CONTROL_ACTION","i32,u32,b->",0,hash,true)
            end
        end
        if not press or a.pending then return true end
        if press==BACK then
            if #a.stack==0 then field.clear() else table.remove(a.stack);render() end
        elseif press==ENTER then
            choose()
        elseif #a.stack>0 then
            local page=a.stack[#a.stack]
            if #page.rows>1 then
                local delta=(press==37 or press==38) and -1 or 1
                page.index=(page.index-1+delta)%#page.rows+1
                render()
            end
        end
        return true
    end
    return field
end
return M

