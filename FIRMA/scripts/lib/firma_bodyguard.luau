-- Contract escort. Never recruit a nearby civilian or consume one of the crew slots.
local M={}
-- Models verified in the running game, including outfit 0.
local high,tie,agent="416be529f9324d33","338c29cb996d7d58","1db6838691f188b1"
local roster={{tie},{high,tie},{high,high,tie,agent}}
local offsets={{-1.35,-1.65},{1.35,-1.65},{-1.8,1.6},{1.8,1.6}}
local function member(host,team,slot,primary)
    local suits={primary,primary==high and tie or high}
    local off=offsets[slot]
    local api={}
    local unit,nextPoll,attempt,state=nil,0,0,"Fora de serviço"
    local seen={}
    local function trace(key,msg)
        if host.log and seen[key]~=msg then host.log("FIRMA escort "..msg);seen[key]=msg end
    end
    local function call(...)
        local ok,a,b,c=pcall(host.native.call,...)
        if ok then return a,b,c end
        trace((...),tostring((...)).." "..tostring(a))
        return nil
    end
    local function invoke(...)
        local ok,v=pcall(host.native.call,...)
        return ok and v~=false
    end
    local function valid(h)
        if type(h)~="string" or #h~=16 then return false end
        local ok,v=pcall(host.native.handle_valid,h)
        return ok and v==true
    end
    local function owned(u)
        return valid(u.h) and u.h~=u.owner and u.h~=call("PLAYER::PLAYER_PED_ID","->h")
            and tostring(call("ENTITY::GET_ENTITY_MODEL","h->u64",u.h)):lower():gsub("^0x","")==u.model
    end
    local function resolve(u)
        local result,h=call("VISE::_CREATE_RESULT","u32->i32,h",u.id)
        if result==2 then u.h=h end
        return result
    end
    local function release(u)
        call("VISE::_CREATE_RELEASE","u32->",u.id)
        u.id=nil
    end
    function api.clear()
        local u=unit
        unit,nextPoll,state=nil,0,"Fora de serviço"
        if not u then return end
        if u.h and team[u.h]==slot then team[u.h]=nil end
        if u.id then resolve(u);release(u) end
        if owned(u) then
            if u.group then
                call("PED::SET_PED_CONFIG_FLAG","h,i32,b->",u.h,222,false)
                call("PED::REMOVE_PED_FROM_GROUP","h->",u.h)
            end
            if not invoke("PED::DELETE_PED","buf->",buffer.fromstring(u.h)) then
                call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(u.h))
            end
        end
    end
    function api.status() return state end
    function api.recall(now)
        if unit and unit.id then return "Aguarde a chegada" end
        if state=="Reposição em 1 min" and now<nextPoll then return state end
        local me=call("PLAYER::PLAYER_PED_ID","->h")
        if not valid(me) or call("PED::IS_PED_ON_FOOT","h->b",me)~=true then return "Fique a pe" end
        if unit and unit.enemy then return "Escolta em combate" end
        api.clear()
        api.step(now,true)
        return state
    end
    function api.handle()
        if unit and owned(unit) and unit.equipped and not unit.hidden then return unit.h end
    end
    function api.cooling(now) return state=="Reposição em 1 min" and now<nextPoll end
    local function spawn(now,me,x,y,z)
        nextPoll=now+2
        if call("PED::IS_PED_ON_FOOT","h->b",me)~=true then state="Aguarda desembarque";return end
        local heading=call("ENTITY::GET_ENTITY_HEADING","h->f32",me) or 0
        local px,py
        for i=0,7 do
            local a=heading+math.atan2(-off[1],off[2])+i*math.pi/4
            local xx,yy=x-2.8*math.sin(a),y+2.8*math.cos(a)
            if call("MISC::IS_POSITION_OCCUPIED","v3,f32,b,b,b,b,b,h,b->b",xx,yy,z,0.68,false,true,true,true,true,me,false)==false then
                px,py=xx,yy;break
            end
        end
        if not px then state="Sem espaço";return end
        local model=suits[attempt%2+1]
        attempt+=1
        local id=call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32","0x"..model,px,py,z+0.35,heading+math.pi)
        if type(id)~="number" or id<=0 then state="Falha ao chamar";return end
        unit={id=id,model=model,owner=me,untilTime=now+12,follow=0,rejoin=0}
        nextPoll,state=now+0.1,"A caminho"
    end
    local function reveal(u,now)
        local h=u.h
        if not u.show then
            invoke("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",h,true,true)
            u.show=now
        end
        local ready=call("PED::IS_PED_READY_TO_RENDER","h->b",h)
        local visible=call("ENTITY::IS_ENTITY_VISIBLE","h->b",h)
        if not u.dressed or ready==false and now-u.show>=2 and not u.retried then
            if u.dressed then u.retried=true end
            invoke("PED::_SET_PRESET_OUTFIT_FOR_PED","h,u32->b",h,0)
            u.dressed=true
        end
        invoke("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,true)
        invoke("ENTITY::SET_ENTITY_ALPHA","h,i32,b->",h,255,false)
        u.redraw=now+(now-u.show<4 and 0.5 or 3)
        trace("render","modelo="..u.model.." pronto="..tostring(ready).." visivel="..tostring(visible))
        u.hidden=ready==false or visible==false
    end
    local function protect(u)
        team[u.h]=slot
        call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",u.h,true)
        invoke("PED::SET_PED_CAN_ATTACK_FRIENDLY","h,b,b->",u.h,false,false)
    end
    local function equip(u)
        protect(u)
        local h=u.h
        local group=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",u.owner)
        if group and group~=0 then call("PED::SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,group) end
        -- Same verified loadout as the upgraded corner kit. Apply protection once per recruit.
        local ok=invoke("WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED","h,u32,u32->",h,0xADBC0C67,0x066532DD)
        for zone=0,5 do
            ok=invoke("PED::_FORCE_SET_PED_ARMOUR_ON_BODY_PART","h,f32,i32,b->",h,100/6,zone,false) and ok
        end
        call("PED::SET_PED_ACCURACY","h,i32->",h,85)
        call("WEAPON::SET_PED_CURRENT_WEAPON_VISIBLE","h,b,b,b->",h,true,false,false)
        return ok
    end
    local function attacker(u,h)
        return valid(h) and not team[h] and h~=u.h and h~=u.owner and call("ENTITY::IS_ENTITY_A_PED","h->b",h)==true
            and call("PED::IS_PED_A_PLAYER","h->b",h)==false
            and call("ENTITY::IS_ENTITY_DEAD","h->b",h)==false
            and call("PED::IS_PED_IN_COMBAT","h,h->b",h,u.owner)==true
    end
    local function defend(u,x,y,z)
        if attacker(u,u.enemy) then return true end
        u.enemy=nil
        local out=buffer.create(16)
        for i=1,2 do
            local found
            if i==1 then found=call("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY","i32,buf,i32,b->b",0,out,0,true)
            else found=call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",x,y,z,30,true,true,out,false,true,true,true) end
            local h=found and buffer.tostring(out)
            if attacker(u,h) and invoke("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",u.h,h,0,16,0,0) then
                u.enemy=h;return true
            end
        end
        return false
    end
    function api.step(now,enabled)
        if not enabled then api.clear();return end
        if now<nextPoll then return end
        nextPoll=now+0.5
        if not host.native or not host.native.call then state="VISE indisponível";return end
        local me=team.frame==now and team.player or call("PLAYER::PLAYER_PED_ID","->h")
        if not team.checked or team.frame~=now then
            team.alive=valid(me) and call("ENTITY::IS_ENTITY_DEAD","h->b",me)==false
            if team.alive then team.x,team.y,team.z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",me,false) end
            team.checked=true
        end
        if not team.alive then
            api.clear();nextPoll,state=now+2,"Aguardando jogador";return
        end
        local x,y,z=team.x,team.y,team.z
        if not z then return end
        local u=unit
        if not u then
            if team.inside then state="Na entrada";return end
            spawn(now,me,x,y,z);return
        end
        if me~=u.owner then api.clear();return end
        if u.id then
            if resolve(u)==1 and now<u.untilTime then return end
            release(u)
            if not owned(u) then
                trace("invalid","Falha ao validar escolta "..tostring(u.model))
                api.clear();nextPoll,state=now+5,"Reenviando equipe";return
            end
            reveal(u,now)
            u.equipped=equip(u)
            trace("spawn","Criado "..u.model.." equipamento="..tostring(u.equipped))
        end
        if not owned(u) then api.clear();nextPoll,state=now+2,"Reagrupando";return end
        if call("ENTITY::IS_ENTITY_DEAD","h->b",u.h)==true then
            api.clear();nextPoll,state=now+60,"Reposição em 1 min";return
        end
        if call("PED::IS_PED_IN_COMBAT","h,h->b",u.h,me)==true then
            call("TASK::CLEAR_PED_TASKS","h,b,b->",u.h,true,false)
            api.clear();nextPoll,state=now+4,"Reagrupando";return
        end
        if now>=(u.redraw or 0) then reveal(u,now);protect(u) end
        if u.hidden and now-u.show>=10 and call("PED::IS_PED_ON_FOOT","h->b",me)==true then
            api.clear();nextPoll,state=now+3,"Trocando modelo";return
        end
        local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",u.h,false)
        if not c then return end
        local d=(a-x)^2+(b-y)^2+(c-z)^2
        if team.inside then
            if not u.waiting then
                u.waiting=true
                if call("PED::IS_PED_ON_FOOT","h->b",u.h) then
                    call("TASK::TASK_STAND_STILL","h,i32->",u.h,-1)
                end
            end
            state="Na entrada";return
        end
        if u.waiting then u.waiting=nil;u.follow=0;call("TASK::CLEAR_PED_TASKS","h,b,b->",u.h,true,false) end
        local riding=call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",u.h,true,false,false)
        if team.vehicle then
            local target,seat=team.vehicle,slot-1
            if riding then
                local ride=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",u.h,false)
                if ride~=target then
                    if now>=(u.exit or 0) and (call("ENTITY::GET_ENTITY_SPEED","h->f32",ride) or 99)<1 then
                        call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",u.h,0,0);u.exit=now+3
                    end
                end
                state="Em veiculo";return
            end
            if call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32,b->h",target,-1,false)~=me
                or valid(call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32,b->h",target,seat,false)) then
                if u.board then
                    call("TASK::CLEAR_PED_TASKS","h,b,b->",u.h,true,false)
                    u.board=nil
                end
                state="Aguardando vaga";return
            end
            if now>=(u.board or 0) and call("VEHICLE::IS_VEHICLE_SEAT_FREE","h,i32->b",target,seat) then
                invoke("TASK::TASK_ENTER_VEHICLE","h,h,i32,i32,f32,i32->",u.h,target,9000,seat,2.0,1)
                u.board=now+9
            end
            state="Embarcando";return
        elseif riding then
            if now>=(u.exit or 0) then
                call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",u.h,0,0);u.exit=now+3
            end
            state="Desembarcando";return
        elseif u.board then
            u.board=nil;u.follow=0
            call("TASK::CLEAR_PED_TASKS","h,b,b->",u.h,true,false)
        end
        if d>45^2 and call("PED::IS_PED_ON_FOOT","h->b",me)==true then api.clear();nextPoll,state=now+2,"Reagrupando";return end
        if defend(u,x,y,z) then state="Em defesa";return end
        if not u.equipped and now>=(u.retry or 0) and (u.tries or 0)<2 then
            u.tries=(u.tries or 0)+1;u.retry=now+3;u.equipped=equip(u)
        end
        state=u.equipped and "Em formacao" or "Kit parcial"
        if now>=u.follow and not call("PED::IS_PED_SHOOTING","h->b",u.h) then
            local h=call("ENTITY::GET_ENTITY_HEADING","h->f32",me) or 0
            local tx=x+math.cos(h)*off[1]-math.sin(h)*off[2]
            local ty=y+math.sin(h)*off[1]+math.cos(h)*off[2]
            if (tx-a)^2+(ty-b)^2>1.35^2 then
                local ok=invoke("TASK::TASK_FOLLOW_TO_OFFSET_OF_ENTITY","h,h,v3,f32,i32,f32,b,b,b,b,b->",u.h,me,off[1],off[2],0,2.0,-1,0.8,true,false,false,false,false)
                if not ok then call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",u.h,me,4500,1.7,2.0) end
            end
            u.follow=now+2
        end
    end
    return api
end
function M.new(host)
    local api,team,members={},{},{}
    local active,nextUpdate=0,0
    local function call(...)
        local ok,h=pcall(host.native.call,...)
        if ok then return h end
    end
    function api.clear()
        for _,m in ipairs(members) do m.clear() end
        members={};team={};active=0;nextUpdate=0
    end
    function api.status()
        if active==0 then return "Em espera" end
        local count=0
        local text=team.inside and "Na entrada" or team.vehicle and "Em deslocamento" or "Em formacao"
        for _,m in ipairs(members) do
            if m.handle() then count+=1 end
            if m.status()=="Em defesa" or m.status()=="Reposição em 1 min" then text=m.status() end
        end
        return count.."/"..#members.."  "..text
    end
    function api.recall(now)
        if team.inside or team.vehicle then return "Fique a pe na rua" end
        for _,m in ipairs(members) do if m.cooling(now) or m.status()=="Em defesa" then return m.status() end end
        for _,m in ipairs(members) do m.recall(now) end
        return "Equipe convocada"
    end
    function api.handles()
        local list={}
        for i,m in ipairs(members) do list[i]=m.handle() end
        return list
    end
    function api.step(now,enabled,level)
        if not enabled then if active~=0 then api.clear() end;return end
        level=level or 1
        if active~=level then
            api.clear();active=level
            for i,hash in ipairs(roster[level]) do members[i]=member(host,team,i,hash) end
        end
        if now<nextUpdate then return end
        nextUpdate=now+0.25
        local me=call("PLAYER::PLAYER_PED_ID","->h")
        if not me or not host.native.handle_valid(me) then return end
        team.inside=(call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",me) or 0)>0
        local veh=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",me,false)
        team.vehicle=veh and host.native.handle_valid(veh) and call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",me,false,false,false) and veh or nil
        team.player,team.frame,team.checked=me,now,false
        for _,m in ipairs(members) do m.step(now,true) end
    end
    return api
end
return M
