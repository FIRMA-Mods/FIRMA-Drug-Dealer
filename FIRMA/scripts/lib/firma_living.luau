-- Existing household fixtures are bound to an owned home by standing beside them.
-- Placed furniture supplies its own position and never requires a second purchase.
local M={}
local types={
    bed={name="Cama",cost=1200,action="Dormir 8 h"},
    fridge={name="Geladeira",cost=900,action="Comer  +25 vida"},
}
local order={"bed","fridge"}
local null="0x0000000000000000"
local function valid(x,y,z)
    return type(x)=="number" and type(y)=="number" and type(z)=="number"
        and math.abs(x)<20000 and math.abs(y)<20000 and math.abs(z)<4000
end
function M.new(host,p,biz)
    local api,anchors={},{}
    local serial,tick,lastUse=0,0,-300
    local marker="room"..math.random(1,99999999).."_"
    local payment,near,ask,message,held,nextScan
    local function native(...)
        local ok,a,b,c=pcall(host.native.call,...)
        if ok then return a,b,c end
        return nil
    end
    local function avatar()
        local ped=native("PLAYER::PLAYER_PED_ID","->h")
        if not ped or native("PED::IS_PED_ON_FOOT","h->b",ped)~=true then return end
        local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",ped,true)
        if valid(x,y,z) then return {x=x,y=y,z=z,ped=ped} end
        return nil
    end
    local function safe(ped)
        if not host.gameui or not host.gameui.mission_flag then return false end
        local ok,busy=pcall(host.gameui.mission_flag)
        return ok and busy==false and native("ENTITY::IS_ENTITY_DEAD","h->b",ped)==false
            and native("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",ped)==0
    end
    local function owned(k)
        local h=p.estateInfo(k)
        if h and (h.state=="residential" or h.state=="active") then return h end
        return nil
    end
    local function key(k,kind) return "firma_living1_"..k.."_"..kind end
    local function read(k,kind)
        local id=key(k,kind)
        if anchors[id]~=nil then return anchors[id] end
        local ok,value=pcall(host.storage.get,id)
        if not ok then return "locked" end
        if value==nil or value=="" then anchors[id]=false;return false end
        if type(value)~="string" then return "locked" end
        local a,b,c=value:match("^1|([^|]+)|([^|]+)|([^|]+)$")
        local x,y,z=tonumber(a),tonumber(b),tonumber(c)
        if not valid(x,y,z) then return "locked" end
        anchors[id]={x=x,y=y,z=z}
        return anchors[id]
    end
    local function save(k,kind,spot,pending)
        local id=key(k,kind)
        local raw=spot and string.format("%d|%.3f|%.3f|%.3f",pending and 0 or 1,spot.x,spot.y,spot.z) or ""
        local ok,result=pcall(host.storage.set,id,raw)
        anchors[id]=nil
        local got,value=pcall(host.storage.get,id)
        return ok and result~=false and got and value==raw
    end
    local function clear(k,kind)
        if host.storage.remove then
            local ok,res=pcall(host.storage.remove,key(k,kind))
            if ok and res~=false then anchors[key(k,kind)]=nil;return end
        end
        save(k,kind,nil)
    end
    function api.status(payload)
        local k=type(payload)=="string" and payload:match("^([g-w])|absent|")
        if not k then return end
        if payment and payment.k==k then payment.sold=true end
        for _,kind in order do
            if read(k,kind) then clear(k,kind) end
        end
    end
    local function installed(k,kind)
        return biz.roomPosition and biz.get(k) and biz.roomPosition(k,kind)
    end
    function api.rows(k,add)
        local h=owned(k)
        if not h then return end
        for _,kind in order do
            local spec=types[kind]
            local mark=read(k,kind)
            if installed(k,kind) then add(spec.name,"Instalada / K")
            elseif payment and payment.k==k and payment.kind==kind then add(spec.name,"Pagando...")
            elseif mark=="locked" then add(spec.name,"Verificar registro")
            else
                add((mark and "Remarcar " or "Ativar ")..spec.name,mark and "Gratis" or "$"..spec.cost,"salton|living"..kind)
            end
        end
    end
    function api.response(payload)
        if not payment or type(payload)~="string" then return end
        local id,paid=payload:match("^([^|]+)|([01])$")
        if id~=payment.id then return end
        local q=payment
        payment=nil
        if paid=="0" then clear(q.k,q.kind);p.notice("Pagamento recusado",tick);return end
        if q.sold or not owned(q.k) or not save(q.k,q.kind,q.spot) then
            clear(q.k,q.kind)
            local ok,n=pcall(host.events.emit,"drug_aside",tostring(q.cost))
            p.notice(ok and n and n>0 and "Compra cancelada. Estorno na carteira" or "Falha no estorno. Confira a carteira",tick)
            return
        end
        pcall(host.events.emit,"firma_entry","upgrade|"..q.cost.."|"..types[q.kind].name)
        p.notice("Ativado. Feche o painel e use K",tick)
    end
    function api.act(k,action,now)
        tick=now
        local kind=action:match("^living(%a+)$")
        local spec=types[kind]
        local h=owned(k)
        if not h or not spec or installed(k,kind) then return end
        if payment then p.notice("Aguarde o pagamento",now);return end
        local spot=avatar()
        if not h.inside or not spot then p.notice("Fique ao lado da "..spec.name.." existente",now);return end
        local mark=read(k,kind)
        if mark=="locked" then p.notice("Verifique o registro antes de pagar",now);return end
        local other=kind=="bed" and "fridge" or "bed"
        local pos=installed(k,other) or read(k,other)
        if type(pos)=="table" and (spot.x-pos.x)^2+(spot.y-pos.y)^2<1 and math.abs(spot.z-pos.z)<1.8 then
            p.notice("Separe os pontos em pelo menos 1 m",now);return
        end
        local label=spec.name.." aqui / "..(mark and "Gratis" or "$"..spec.cost)
        if not p.confirm("living|"..k.."|"..kind,label,now) then return end
        if mark then
            p.notice(save(k,kind,spot) and "Novo ponto salvo. Use K" or "Falha ao salvar",now)
            return
        end
        -- Reserve the exact record before dispatching the ordinary wallet transaction.
        if not save(k,kind,spot,true) then p.notice("Sem espaco para salvar",now);return end
        serial+=1
        local q={id=marker..serial,k=k,kind=kind,spot=spot,cost=spec.cost}
        payment=q
        local ok,n=pcall(host.events.emit,"firma_biz_request",q.id.."|charge|0|"..spec.cost)
        if payment==q and (not ok or n==0) then
            payment=nil;clear(k,kind);p.notice("BuckMe indisponivel",now)
        end
    end
    local function closest()
        local unit,_,active=p.here()
        if unit and active then
            local s=biz.get(unit)
            if not s or s.losing or not s.inside then return end
        elseif unit and not owned(unit) then return end
        if not unit then return end
        local spot=avatar()
        if not spot then return end
        local best,distance
        for _,kind in order do
            local placed=active and installed(unit,kind)
            local obj=placed or (unit>="g" and read(unit,kind))
            if type(obj)~="table" then continue end
            local d=(spot.x-obj.x)^2+(spot.y-obj.y)^2
            if d<=(kind=="bed" and 2.1 or 1.8)^2 and math.abs(spot.z-obj.z-(placed and 0.85 or 0))<1.45
                and (not distance or d<distance) then
                best,distance={k=unit,kind=kind,ped=spot.ped,x=obj.x,y=obj.y,z=obj.z},d
            end
        end
        return best
    end
    local function use(a)
        if not safe(a.ped) then return "Indisponivel em missao ou perseguicao" end
        local s=biz.get(a.k)
        if s and ((s.policeRaid or 0)>0 or (s.alert or 0)>0) then return "Imovel em alerta" end
        if a.kind=="bed" then
            local old=native("CLOCK::GET_CLOCK_HOURS","->i32")
            if type(old)~="number" then return "Relogio indisponivel" end
            -- Advance the actual calendar once, including midnight. drug_trap owns
            -- clock sampling and accounts for the resulting hours and stock sales.
            local ok=pcall(host.native.call,"CLOCK::ADD_TO_CLOCK_TIME","i32,i32,i32->",8,0,0)
            if not ok or native("CLOCK::GET_CLOCK_HOURS","->i32")~=(old+8)%24 then return "Avanco do relogio nao confirmado" end
            return "Descansou por 8 h"
        end
        local hp=native("ENTITY::GET_ENTITY_HEALTH","h->i32",a.ped)
        local max=native("ENTITY::GET_ENTITY_MAX_HEALTH","h,b->i32",a.ped,false)
        if type(hp)~="number" or type(max)~="number" or hp<=0 or max<=0 then return "Vida indisponivel" end
        if hp>=max then return "Vida completa" end
        local target=if hp+25>max then max else hp+25
        native("ENTITY::SET_ENTITY_HEALTH","h,i32,u64,u64,b,b->",a.ped,target,null,null,false,false)
        local after=native("ENTITY::GET_ENTITY_HEALTH","h->i32",a.ped)
        if type(after)~="number" or after<=hp then return "Recuperacao nao confirmada" end
        return "Refeicao   +"..(after-hp).." vida"
    end
    function api.step(now,busy,down)
        tick=now
        local key=down(0x4B)
        local pressed=key and not held
        held=key
        if busy then near,ask,message,nextScan=nil,nil,nil,nil;return end
        if message and tick>=message.untilTick then message=nil end
        if pressed or not nextScan or tick>=nextScan then
            near=closest()
            nextScan=tick+(near and 6 or 15)
            if ask and (tick>=ask.untilTick or not near or near.k~=ask.k or near.kind~=ask.kind or near.ped~=ask.ped
                or near.x~=ask.x or near.y~=ask.y or near.z~=ask.z) then ask=nil end
        end
        if not near or not pressed or tick-lastUse<120 then return end
        if not ask then
            message=nil;ask=near;ask.untilTick=tick+180;return
        end
        ask=nil;lastUse=tick
        message={text=use(near),untilTick=tick+120}
    end
    function api.draw(w,h)
        if not near and not message then return end
        if host.ui.viewport_size then
            local ok,x,y=pcall(host.ui.viewport_size)
            if ok and type(x)=="number" and type(y)=="number" and x>=480 and y>=320 then w,h=x,y end
        end
        if not w or not h or w<480 or h<320 then return end
        local label=message and message.text or ("[K]   "..(ask and "Confirmar   " or types[near.kind].name.."   ")..types[near.kind].action)
        local x,y=w/2-200,h*0.75
        host.ui.draw_rect(x,y,400,38,0.03,0.07,0.1,0.96,5)
        host.ui.draw_rect(x,y,4,38,0.18,0.84,0.63,1,2)
        host.ui.draw_text(x+14,y+10,p.tr and p.tr(label) or label,0.87,0.99,0.95,1)
    end
    return api
end
return M
