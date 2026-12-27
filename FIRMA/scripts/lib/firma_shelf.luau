-- Physical stock access. The inventory script owns both balances and the FIFO lots.
local M={}
function M.new(host,p,office,bag)
    local api={active=false}
    local biz=office.biz
    local prev,session,pending={},nil,nil
    local function request()
        pcall(host.events.emit,"drug_stash_ask","")
        pcall(host.events.emit,"firma_home_stock_ask","")
    end
    local function close()
        api.active=false
        session=nil
    end
    local function near(k)
        local s=k and biz.get(k)
        if not s or not s.inside or s.losing or s.zone=="war" or (s.policeRaid or 0)>0
            then return end
        local a=biz.equipmentInstalled(k,"Estante") and biz.equipmentPosition(k,"Estante")
        local ok,ped=pcall(host.native.call,"PLAYER::PLAYER_PED_ID","->h")
        if not ok or not ped then return end
        local good,x,y,z=pcall(host.native.call,"ENTITY::GET_ENTITY_COORDS","h,b->v3",ped,true)
        if not good or not z then return end
        local function closeTo(r)
            return r and math.abs(z-r.z-0.98)<=1.25 and (x-r.x)^2+(y-r.y)^2<=1.8^2
        end
        if closeTo(a) or (biz.roomPosition and closeTo(biz.roomPosition(k,"IndustrialRack",{x,y,z}))) then return s end
    end
    local function snapshot(q,s)
        q.used=nil
        for _,h in ipairs(p.homes) do
            if h[1]~=s.k or not h[14] or h[14]=="" then continue end
            local items,total={},0
            for i,v in ipairs(string.split(h[14],",")) do
                local n=tonumber(v)
                if not n or n<0 or n%1~=0 then return end
                items[i]=n
                total+=n
            end
            q.used,q.stock,q.capacity=total,items,s.capacity
            return true
        end
    end
    local function available(q,i)
        if not q.used then return 0 end
        if q.give then return math.max(0,math.min(bag[i] or 0,q.capacity-q.used)) end
        return q.stock[i] or 0
    end
    local function list(q)
        local rows={}
        for i in ipairs(p.itemName) do
            if (bag[i] or 0)>0 or (q.stock[i] or 0)>0 then table.insert(rows,i) end
        end
        return rows
    end
    local function send(q,s)
        if pending or s.busy then q.message="Aguarde a operacao atual";return end
        if q.amount<1 or q.amount>available(q,q.item) then
            q.phase=1;q.message="Saldo alterado. Escolha novamente";return
        end
        pending=q
        q.message="Transferindo..."
        local item,n,give=q.item,q.amount,q.give
        local function done(ok)
            if pending~=q then return end
            pending=nil
            request()
            local msg=ok and ((give and "Depositado: " or "Retirado: ")..p.itemName[item].."  "..p.qty(n,p.itemName[item]))
                or "Transferencia recusada. Confira o estoque."
            if session==q then
                q.message,q.phase,q.item,q.index=msg,1,nil,1
            elseif host.gameui then pcall(host.gameui.notice,"tip","",msg,nil,4) end
        end
        local ok,res=pcall(office.handoff,q.k,item,n,give,done)
        if not ok or res==false then done(false) end
    end
    function api.step(k,blocked,down)
        local pressed
        for _,vk in ipairs({117,8,27,13,37,39,38,40,33,34,35,36}) do
            local v=down(vk)
            if v and not prev[vk] and not pressed then pressed=vk end
            prev[vk]=v
            if not session and vk==117 and not pressed then return false end
        end
        if blocked then close();return false end
        if not session then
            if pressed~=117 or not k or pending then return false end
            local s=near(k)
            if not s then return false end
            session={k=k,name=s.name or k,phase=1,stock={},give=true,index=1}
            api.active=true
            request()
            snapshot(session,s)
            return true
        end
        local q=session
        local s=near(q.k)
        if not s or pressed==117 or pressed==27 then close();return true end
        pcall(host.native.call,"PAD::DISABLE_CONTROL_ACTION","i32,u32,b->",0,0x4CF871D0,true)
        local ready=snapshot(q,s)
        if not pressed or pending then return true end
        q.message=nil
        if pressed==8 then
            if q.phase==1 then close() else q.phase-=1 end
            return true
        end
        if not ready then request();return true end
        if q.phase==1 then
            local rows=list(q)
            local n=#rows
            q.index=math.clamp(q.index,1,math.max(1,n))
            if pressed==37 or pressed==39 then q.give=not q.give
            elseif n>0 and (pressed==38 or pressed==40) then q.index=(q.index-1+(pressed==38 and -1 or 1))%n+1
            elseif pressed==13 and n>0 then
                local item=rows[q.index]
                if available(q,item)>0 then
                    q.item,q.amount,q.phase=item,1,2
                elseif q.give and q.used>=q.capacity then q.message="Estante cheia"
                else q.message=q.give and "Sem esse item na mochila" or "Sem esse item na boca" end
            end
        elseif q.phase==2 then
            local max=available(q,q.item)
            if max<1 then q.phase=1;q.message="Sem saldo ou espaco";return true end
            local delta=({[37]=-1,[39]=1,[38]=10,[40]=-10,[33]=100,[34]=-100})[pressed]
            if pressed==35 then q.amount=max
            elseif pressed==36 then q.amount=1
            elseif pressed==13 and q.amount<=max then q.phase=3
            else q.amount=math.clamp(q.amount+(delta or 0),1,max) end
        elseif pressed==13 then send(q,s) end
        return true
    end
    function api.draw()
        local q,ui=session,host.ui
        if not q or not ui then return end
        local w,h=ui.viewport_size()
        local width=math.min(550,w-24)
        local x,y=math.floor((w-width)/2),math.floor((h-376)/2)
        local function rect(dx,dy,b,c,r,g,t)
            ui.draw_rect(x+dx,y+dy,b,c,r,g,t,0.98,4)
        end
        local function text(dx,dy,msg,accent)
            ui.draw_text(x+dx,y+dy,p.tr and p.tr(tostring(msg)) or tostring(msg),accent and 0.32 or 0.93,0.94,accent and 0.70 or 0.98,1)
        end
        rect(0,0,width,376,0.035,0.055,0.09)
        rect(0,0,width,4,0.29,0.91,0.68)
        text(20,18,"ESTANTE    /    "..q.name,true)
        text(20,48,q.used and (q.used.." / "..q.capacity.." un.     Livre: "..math.max(0,q.capacity-q.used)) or "Atualizando estoque...")
        text(20,82,q.give and "<  DEPOSITAR   >     Mochila para boca" or "<  RETIRAR   >     Boca para mochila",true)
        if q.used and q.phase==1 then
            local rows=list(q)
            local idx=math.min(#rows,q.index)
            text(20,117,"Produto");text(221,117,"Mochila");text(370,117,"Estoque")
            if #rows==0 then text(20,159,"Mochila e estoque vazios") end
            local offset=math.max(0,idx-5)
            for j=1,5 do
                local i=rows[offset+j]
                if not i then break end
                local name=p.itemName[i]
                local top=143+(j-1)*29
                if offset+j==idx then rect(12,top,width-24,27,0.13,0.23,0.30) end
                text(20,top+4,name);text(221,top+4,p.qty(bag[i] or 0,name));text(370,top+4,p.qty(q.stock[i] or 0,name))
            end
        elseif q.used then
            local i=q.item
            local name=p.itemName[i]
            text(20,135,name.."    "..p.qty(q.amount,name),true)
            text(20,170,"Maximo disponivel: "..p.qty(available(q,i),name))
            local delta=q.amount*(q.give and 1 or -1)
            text(20,199,"Estoque apos: "..p.qty((q.stock[i] or 0)+delta,name))
            text(20,239,q.phase==3 and "Enter para confirmar a transferencia" or "< >  1     Cima/baixo  10     PgUp/PgDn  100")
            if q.phase==2 then text(20,266,"Home  minimo      End  maximo") end
        end
        text(20,305,q.message or (q.phase==1 and "Setas: produto e direcao   Enter: quantidade" or "Enter: avancar"),true)
        text(20,340,"Backspace: voltar      F6: fechar")
    end
    return api
end
return M
