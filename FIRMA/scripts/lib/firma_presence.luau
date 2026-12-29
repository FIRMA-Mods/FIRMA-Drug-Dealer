-- Independent property slots. Neither the territory actors nor corner looks are reused.
local M={key=0x46,range=62,reach=3.2,refreshTicks=160}
-- Door feet observed in the VISE door registry. Live coordinates, when supplied,
-- supersede these hints. Midtown has a three-metre difference between floors.
local doors={c={-983.03,1491.15,3.54},e={-1294.48,-770.15,2.63},f={1804,26.88,5.06}}
local acts={Vendedor=1,Gerente=2,Embalador=3,Motorista=2,Recrutador=1,Seguranca=1}
local function valid(x,y,z)
    return type(x)=="number" and type(y)=="number" and type(z)=="number"
        and math.abs(x)<100000 and math.abs(y)<100000 and math.abs(z)<2000 and (x~=0 or y~=0)
end
local function xyz(parts,i)
    local x,y,z=tonumber(parts[i]),tonumber(parts[i+1]),tonumber(parts[i+2])
    if valid(x,y,z) then return {x,y,z} end
end
local function eligible(w)
    return w.active and w.owed<2*w.wage and type(w.id)=="string" and w.id:match("^[1-9]%d*$")
        and #w.id<=9 and type(w.model)=="string" and #w.model==16 and w.model:match("^%x+$")
        and not w.model:match("^0+$") and acts[w.role]
end
local function distance(a,b)
    return (a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2
end
function M.matches(host,h,slot,id)
    if type(h)~="string" or #h~=16 or not host.input then return false end
    local raw=buffer.fromstring(h)
    local token=string.format("%d:%s:%08x%08x:%08x%08x",slot,id,
        buffer.readu32(raw,4),buffer.readu32(raw,0),buffer.readu32(raw,12),buffer.readu32(raw,8))
    local ok,n=pcall(host.events.emit,"firma_match",token)
    if not ok then return false end
    local read,yes=pcall(host.input.is_key_down,0x16)
    return read and yes==true
end
local function sight(N)
    local ped=N.call("PLAYER::PLAYER_PED_ID","->h")
    local x,y,z=N.call("CAMERA::GET_GAMEPLAY_CAM_COORD","->v3")
    local pitch,_,yaw=N.call("CAMERA::GET_GAMEPLAY_CAM_ROT","i32->v3",2)
    local r=10*math.cos(pitch)
    local id=N.call("0x5CE1AA79C886F927","v3,v3,i32,h,i32->i32",
        x,y,z,x-r*math.sin(yaw),y+r*math.cos(yaw),z+10*math.sin(pitch),-1,ped,0)
    local hit,ent=buffer.create(16),buffer.create(32)
    local status=N.call("0xAEF704E212175383","i32,buf,buf,buf,buf,b->i32",id,hit,buffer.create(32),buffer.create(32),ent,false)
    if status==2 and buffer.readi32(hit,0)~=0 then
        local h=buffer.readstring(ent,0,16)
        if N.handle_valid(h) then return h end
    end
end
function M.target(host)
    local N=host.native
    if not N or not N.call or not N.handle_valid then return end
    for _,name in ipairs({"GET_ENTITY_PLAYER_IS_FREE_AIMING_AT","GET_PLAYER_INTERACTION_TARGET_ENTITY","GET_PLAYER_TARGET_ENTITY"}) do
        local out=buffer.create(16)
        local ok,found
        if name=="GET_PLAYER_INTERACTION_TARGET_ENTITY" then
            ok,found=pcall(N.call,"PLAYER::"..name,"i32,buf,i32,b->b",0,out,0,true)
        else
            ok,found=pcall(N.call,"PLAYER::"..name,"i32,buf->b",0,out)
        end
        if ok and found==true then
            local h=buffer.tostring(out)
            if N.handle_valid(h) then return h end
        end
    end
    local ok,h=pcall(sight,N)
    if ok then return h end
end
function M.new(host,biz,panel,refresh,allies,field,visits,decor,uniformModel)
    local p,locations,slots={},{},{}
    local held,home,player,scan,nextCheck=false,nil,nil,0,0
    -- IDs are lifetime employment contracts. Extras follow a transfer without changing the wage schema.
    local extras={}
    local Uniform=require(vise and "firma_uniform" or "./firma_uniform")
    local function record(w)
        local id=w.id
        if not extras[id] then
            local e={style=0,untilDay=0}
            local ok,raw=pcall(host.storage and host.storage.get,"firma_person_"..id)
            if ok and type(raw)=="string" then
                local style,day=raw:match("^(%d)|(%d+)$")
                if style then e.style,e.untilDay=tonumber(style),tonumber(day) end
            end
            extras[id]=e
        end
        return extras[id]
    end
    local function store(w,e)
        local key="firma_person_"..w.id
        local value=e.style.."|"..e.untilDay
        local ok,saved=pcall(host.storage and host.storage.set,key,value)
        if not ok or saved==false then return false end
        local got,raw=pcall(host.storage.get,key)
        return got and raw==value
    end
    function biz.recovering(w) return record(w).untilDay>(w.days or 0) end
    function biz.wound(s,w,history)
        if not w or not w.active or w.detained or biz.recovering(w) then return end
        local e=record(w)
        e.untilDay=(w.days or 0)+1
        if not store(w,e) then e.untilDay=0;return end
        history(s,w.name.." ferido, afastado por 1 dia",true,"staff","Gerente","Ferimento")
    end
    local function ability(w)
        local t=biz.profile(w)
        if t.competence then return t.competence end
        local trait=w.role=="Seguranca" and t.courage or (w.role=="Gerente" or w.role=="Motorista") and t.honesty or t.ambition
        return math.clamp(math.floor(0.35*trait+0.25*w.loyalty+8*w.level),1,100)
    end
    function biz.staffDay(s,w,history)
        if w.detained then return end
        local e=record(w)
        if e.untilDay>0 and w.days>=e.untilDay then
            e.untilDay=0
            store(w,e)
            history(s,w.name.." recuperado",true,"staff","Gerente","Recuperacao")
        end
        local t=biz.profile(w)
        if w.loyalty<20 and not t.honest and w.owed>=2*w.wage and w.active then
            w.active=false
            s.heat=math.min(100,(s.heat or 0)+6)
            history(s,w.name.." entregou o ponto e foi afastado",true,"staff","Gerente","Traicao")
        elseif w.owed==0 and ability(w)>=70 and w.level<5 then
            w.xp+=5
            w.level=math.min(5,1+math.floor(w.xp/100))
        end
    end
    function biz.staffRows(s,w,add)
        local e=record(w)
        local score=ability(w)
        add("Competencia",score.."/100")
        add("Experiencia",w.level>=5 and "Maxima" or (w.xp%100).."/100")
        if score>=70 then add("Sem atrasos","+5 XP/dia") end
        if biz.recovering(w) then add("Ferimento","Em recuperacao") end
        if w.loyalty<30 and not biz.profile(w).honest then add("Risco de traicao","Pague a equipe") end
        add("Visual individual",e.style==0 and "Equipe" or Uniform.styles[e.style],"visual|"..w.id)
    end
    function biz.visual(s,id)
        for _,w in ipairs(s.staff) do
            if w.id~=id then continue end
            local e=record(w)
            local old=e.style
            e.style=(old+1)%10
            if not store(w,e) then e.style=old;return "Falha ao salvar visual" end
            refresh()
            return e.style==0 and "Uniforme da equipe" or e.style==4 and "Roupa pessoal" or Uniform.styles[e.style].." se compativel"
        end
        return "Funcionario indisponivel"
    end
    local function native(...)
        if not host.native or not host.native.call then return end
        local ok,x,y,z=pcall(host.native.call,...)
        if ok then return x,y,z end
    end
    local now,siegeUntil=0,0
    local function siege(active)
        local previous=siegeUntil>0
        siegeUntil=active and now+180 or 0
        if active==previous then return end
        for _,a in pairs(slots) do
            if a.role=="Seguranca" and (a.mode or 0)==0 then
                a.nextTick,a.activity,a.roam=0,nil,nil
                a.handle=nil
            end
        end
    end
    pcall(host.events.on,"firma_siege",function(payload)
        if type(payload)~="string" or not home then return end
        local k,action=payload:match("^([a-w])|(%a+)$")
        if k~=home.k then return end
        if action=="fight" then siege(true)
        elseif action=="clear" or action=="win" then siege(false) end
    end)
    local clothes=Uniform.new(host)
    local function clear(i)
        if slots[i] then
            if slots[i].request then native("STREAMING::REMOVE_ANIM_DICT","u32->",slots[i].request) end
            clothes.forget(slots[i].wearHandle)
            host.log("drug_dealer: CUST @ "..i.." 0")
            pcall(host.events.emit,"firma_post_keep",tostring(i))
            pcall(host.events.emit,"firma_staff_link",tostring(i))
            slots[i]=nil
        end
    end
    function p.clear()
        if visits then visits.clear() end
        if allies then allies.clear() end
        if field then field.clear() end
        for i=1,9 do clear(i) end
        home,siegeUntil=nil,0
    end
    pcall(host.events.on,"firma_home_locations",function(payload)
        if type(payload)~="string" then return end
        local nextMap={}
        for row in payload:gmatch("[^;]+") do
            local f=string.split(row,"|")
            local k,at=f[1],xyz(f,2)
            if at and k:match("^[a-w]$") then
                local old=locations[k]
                nextMap[k]=old and old.raw==row and old or {k=k,raw=row,at=at,stove=xyz(f,5),door=xyz(f,8) or doors[k]}
            end
        end
        locations=nextMap
        nextCheck=0
    end)
    pcall(host.events.on,"firma_home_lost",function(k)
        if home and k==home.k then p.clear() end
        locations[k]=nil
    end)
    local function coords()
        local me=native("PLAYER::PLAYER_PED_ID","->h")
        if not me or (host.native.handle_valid and not host.native.handle_valid(me)) then return end
        local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",me,true)
        if valid(x,y,z) then return {x,y,z} end
    end
    -- Observed staff/customer positions use entity height, not terrain height.
    -- Check the property anchor as well as its key in case a catalogue changes.
    local known={
        c={at={-980.80,1487.21,6.54},inside={{-980.38,1487.48,7.54,0},{-980.60,1495.50,7.60,180}},
            outside={{-981.69,1491.99,4.69,120}}},
        e={at={-1297.75,-769.05,2.63},inside={{-1296.09,-768.60,3.66,90},{-1298.19,-769.04,3.62,281},{-1297.16,-766.74,3.62,209}}},
    }
    local manual={}
    local function assigned(k,id)
        local key=k.."_"..id
        if manual[key]==nil then
            manual[key]=false
            if host.storage then
                local ok,raw=pcall(host.storage.get,"firma_post_"..key)
                if ok and type(raw)=="string" then
                    local f=string.split(raw,"|")
                    local pos=xyz(f,1)
                    if pos and tonumber(f[4]) then pos[4]=tonumber(f[4])%360;manual[key]=pos end
                end
            end
        end
        return manual[key]
    end
    local obstacles={}
    local function unobstructed(pos,items)
        for _,obj in ipairs(items) do
            if math.abs(pos[3]-obj.z)<1.85 and (pos[1]-obj.x)^2+(pos[2]-obj.y)^2<obj.radius^2 then return false end
        end
        return true
    end
    function panel.capturePath(k,kind)
        local h=locations[k]
        local pos=coords()
        if not h or not pos or distance(pos,h.at)>22^2 or math.abs(pos[3]-h.at[3])>4 then return nil,"Va ate a boca" end
        local me=native("PLAYER::PLAYER_PED_ID","->h")
        if not me or native("PED::IS_PED_ON_FOOT","h->b",me)~=true or native("ENTITY::IS_ENTITY_IN_AIR","h->b",me) then return nil,"Fique a pe no chao" end
        if native("PATH::IS_POINT_ON_ROAD","v3->b",pos[1],pos[2],pos[3])==true then return nil,"Saia da pista" end
        if decor and not unobstructed(pos,decor.obstacles(k)) then return nil,"Afaste-se dos moveis" end
        if kind=="service" then
            local s=biz.get(k)
            if not s or not s.inside then return nil,"Entre no imovel" end
            if h.door and distance(h.door,pos)<1.35^2 then return nil,"Afaste-se da porta" end
        end
        return pos
    end
    function p.pin(k,id,reset)
        local h=locations[k]
        local here=coords()
        if not h or not host.storage then return "Local indisponivel" end
        local loc=false
        if not reset then
            if not here or distance(here,h.at)>18^2 or math.abs(here[3]-h.at[3])>5 then return "Va ate a boca" end
            if decor and not unobstructed(here,decor.obstacles(k)) then return "Afaste-se dos moveis" end
            local me=native("PLAYER::PLAYER_PED_ID","->h")
            if native("PED::IS_PED_ON_FOOT","h->b",me)~=true then return "Fique a pe" end
            if h.door and distance(h.door,here)<1.6^2 then return "Afaste-se da porta" end
            if native("PATH::IS_POINT_ON_ROAD","v3->b",here[1],here[2],here[3])==true then return "Saia da pista" end
            for _,a in pairs(slots) do
                if a.id~=id and a.pos and distance(here,a.pos)<1.55^2 then return "Posto ocupado" end
            end
            here[4]=math.floor(native("ENTITY::GET_ENTITY_HEADING","h->f32",me) or 0)%360
            loc=here
        end
        local key=k.."_"..id
        local ok,result=pcall(host.storage.set,"firma_post_"..key,loc and table.concat(loc,"|") or "")
        if not ok or result==false then return "Falha ao salvar posto" end
        manual[key]=loc
        if home==h then
            for i,a in pairs(slots) do if a.id==id then clear(i) end end
            nextCheck=0
        end
        return reset and "Posto automatico" or "Posto salvo. Afaste-se 2 m."
    end
    panel.pin=p.pin
    panel.hasPost=function(k,id) return assigned(k,id)~=false end
    local function free(pos)
        if not unobstructed(pos,obstacles) or distance(pos,player)<1.3^2 then return false end
        for _,other in pairs(slots) do
            if other.pos and distance(pos,other.pos)<1.55^2 then return false end
        end
        return true
    end
    -- A manual post always wins. Use only confirmed, installed furniture.
    local preferred={Gerente={"IndustrialSafe","Cofre"},Embalador={"Embalagem","Bancada","Estante","IndustrialRack"},
        Vendedor={"Balcao","Estante","IndustrialRack"},Recrutador={"Sofa"}}
    local function station(w)
        if assigned(home.k,w.id) or not biz.equipmentPosition or not biz.equipmentInstalled then return nil end
        for _,key in ipairs(preferred[w.role] or {}) do
            local obj=biz.roomPosition and biz.roomPosition(home.k,key)
            if not obj and biz.equipmentInstalled(home.k,key) then obj=biz.equipmentPosition(home.k,key) end
            if not obj or not valid(obj.x,obj.y,obj.z) then continue end
            local point={obj.x,obj.y,obj.z}
            if distance(point,home.at)>18^2 or math.abs(obj.z-home.at[3])>2 then continue end
            point.key=key
            point.angle=math.rad(tonumber(obj.h) or 0)
            return point
        end
    end
    local function changed(a,b)
        if not a or not b then return a~=b end
        return a.key~=b.key or distance(a,b)>0.1^2 or math.abs(a.angle-b.angle)>0.01
    end
    local function reconcile()
        local nearest,best,staff=nil,math.huge,nil
        local far=true
        if player then
            for k,h in pairs(locations) do
                local s=biz.get(k)
                local d=distance(h.at,player)
                if d<(M.range+70)^2 then far=false end
                if s and (s.inside or (s.open and #s.staff>0)) and d<(M.range+(h==home and 12 or 0))^2 then
                    -- A closed warehouse can still be inspected even without employees.
                    local score=d-(s.inside and (M.range+13)^2 or 0)
                    if score<best then nearest,best,staff=h,score,s.open and s.staff or {} end
                end
            end
        end
        if player and far and not nearest and not home then nextCheck+=15 end
        if home~=nearest then p.clear();home=nearest end
        if not home then return end
        obstacles=decor and decor.obstacles(home.k) or {}
        local wanted={}
        for _,w in ipairs(staff) do if eligible(w) and not biz.recovering(w) then wanted[w.id]=w end end
        for i=1,9 do
            local a=slots[i]
            if a then
                local w=wanted[a.id]
                if not w or ((a.mode or 0)==0 and changed(a.station,station(w))) or w.role~=a.role or w.model~=a.model or (a.pos and not unobstructed(a.pos,obstacles)) then clear(i)
                else wanted[a.id]=nil end
            end
        end
        for _,w in ipairs(staff) do
            if not wanted[w.id] then continue end
            for i=1,9 do
                if not slots[i] then
                    local uniform=true
                    if host.storage then
                        local ok,v=pcall(host.storage.get,"firma_uniform_"..home.k.."_"..w.id)
                        uniform=not ok or v~="0"
                    end
                    slots[i]={station=station(w),id=w.id,role=w.role,name=w.name,uniform=uniform,model=w.model,attempt=0,nextTick=0}
                    break
                end
            end
        end
    end
    local function interior(x,y,z)
        return native("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,z)
    end
    -- A walked position already uses entity height. Never add the navmesh offset.
    local walked={}
    local function remember()
        if not home or not player or distance(player,home.at)>12^2 or math.abs(player[3]-home.at[3])>3 then return end
        local inside=false
        for _,h in ipairs(panel.homes or {}) do
            if h[1]==home.k and h[6]=="1" then inside=true;break end
        end
        if not inside then return end
        local me=native("PLAYER::PLAYER_PED_ID","->h")
        if not me or native("PED::IS_PED_ON_FOOT","h->b",me)~=true then return end
        if native("ENTITY::IS_ENTITY_IN_AIR","h->b",me)==true then return end
        local x,y,z=player[1],player[2],player[3]
        if native("PATH::IS_POINT_ON_ROAD","v3->b",x,y,z)==true then return end
        if home.door and distance(player,home.door)<1.8^2 then return end
        if home.stove and (x-home.stove[1])^2+(y-home.stove[2])^2<1.2^2 then return end
        if not unobstructed(player,obstacles) then return end
        local list=walked[home.k] or {}
        for _,pos in ipairs(list) do if distance(pos,player)<0.85^2 then return end end
        walked[home.k]=list
        table.insert(list,1,{x,y,z,native("ENTITY::GET_ENTITY_HEADING","h->f32",me) or 0})
        if #list>32 then table.remove(list) end
    end
    -- Some buildings have collision but no pedestrian navmesh. Require a
    -- nearly level floor, headroom and clear space across both axes.
    local function floorPoint(x,y,z)
        local me=native("PLAYER::PLAYER_PED_ID","->h")
        if not me then return end
        local function ray(ax,ay,az,bx,by,bz)
            local id=native("0x5CE1AA79C886F927","v3,v3,i32,h,i32->i32",ax,ay,az,bx,by,bz,1,me,0)
            if not id then return end
            local hit,at,norm=buffer.create(16),buffer.create(32),buffer.create(32)
            if native("0xAEF704E212175383","i32,buf,buf,buf,buf,b->i32",id,hit,at,norm,buffer.create(32),false)~=2 then return end
            return buffer.readi32(hit,0)~=0,buffer.readf32(at,8),buffer.readf32(norm,8)
        end
        local hit,floor,nz=ray(x,y,z+1.1,x,y,z-1.35)
        if not hit or not valid(x,y,floor) or nz<0.92 or floor>z+0.45 or floor<z-1.25 then return end
        if ray(x,y,floor+0.15,x,y,floor+2.0)~=false or
            ray(x-0.45,y,floor+0.85,x+0.45,y,floor+0.85)~=false or
            ray(x,y-0.45,floor+0.85,x,y+0.45,floor+0.85)~=false then return end
        return x,y,floor
    end
    local function locate(a)
        local exterior=a.role=="Seguranca" or a.role=="Motorista"
        local pin=assigned(home.k,a.id)
        if pin then
            if distance(pin,home.at)<=18^2 and free(pin) then return pin end
            return
        end
        -- Try each side before the original interior fallback. Never teleport onto a prop.
        if a.station and a.attempt<4 then
            local t=a.station
            local angle=t.angle+math.pi*0.5*a.attempt
            local tx,ty=t[1]-1.55*math.sin(angle),t[2]+1.55*math.cos(angle)
            local x,y,z=native("PATH::_FIND_CLOSEST_NAVMESH_POINT","v3,f32,i32->v3",tx,ty,home.at[3]+0.4,2.5,3)
            if not valid(x,y,z) or math.abs(z-home.at[3])>1.25 or (x-tx)^2+(y-ty)^2>0.8^2 then
                x,y,z=floorPoint(tx,ty,home.at[3])
            end
            if not valid(x,y,z) or math.abs(z-home.at[3])>1.25 or (x-tx)^2+(y-ty)^2>0.8^2 then return end
            local d=(x-t[1])^2+(y-t[2])^2
            if d<1.28^2 or d>2.2^2 then return end
            local inn=interior(x,y,z+0.9)
            if not inn or inn==0 or inn~=interior(t[1],t[2],z+0.9) then return end
            local pos={x,y,z+0.98,math.floor(math.deg(math.atan2(x-t[1],t[2]-y)))%360}
            if not free(pos) or (home.door and distance(pos,home.door)<1.8^2) then return end
            if a.role=="Vendedor" then pos[4]=(pos[4]+180)%360 end
            a.work=t.key
            return pos
        end
        local observed=known[home.k]
        if a.attempt>=5 and observed and distance(home.at,observed.at)<4 then
            for _,pos in ipairs(if exterior then observed.outside or {} else observed.inside) do
                if free(pos) and (not home.door or distance(pos,home.door)>1.6^2) then
                    host.log("Firma: observed point for employee "..a.id.." at "..home.k)
                    return pos
                end
            end
        end
        if not exterior and (a.attempt>=5 or a.warned) then
            for _,pos in ipairs(walked[home.k] or {}) do
                if free(pos) and math.abs(pos[3]-home.at[3])<2.5 then
                    host.log("Firma: walked position for employee "..a.id.." at "..home.k)
                    return pos
                end
            end
        end
        local base=home.at
        local target=base
        local x,y,z=base[1],base[2],base[3]
        local radius=0.9
        if exterior and home.door then
            local door=home.door
            local dx,dy=door[1]-x,door[2]-y
            local len=math.max(math.sqrt(dx*dx+dy*dy),0.1)
            local offset=a.role=="Motorista" and 4.5 or 1.9
            x,y,z=door[1]+dx/len*offset,door[2]+dy/len*offset,door[3]
            target=door
            radius=0.65
        elseif exterior then
            radius=a.role=="Motorista" and 9 or 5
        elseif home.stove then
            local f=({Vendedor=0.34,Embalador=0.72,Gerente=0.55,Recrutador=0.2})[a.role] or 0.4
            x,y=x+(home.stove[1]-x)*f,y+(home.stove[2]-y)*f
            if a.role=="Embalador" then target=home.stove end
        end
        local n=a.attempt
        local angle=(n*2.4+tonumber(a.id)*1.3)%(2*math.pi)
        local r=radius+math.floor(n/5)*(exterior and 0.75 or 0.55)
        local tx,ty=x+r*math.cos(angle),y+r*math.sin(angle)
        if a.role=="Seguranca" and home.door and n<4 then
            -- Flank the entrance, leaving the centre free for customers.
            local dx,dy=home.door[1]-base[1],home.door[2]-base[2]
            local len=math.sqrt(dx*dx+dy*dy)
            if len>0.2 then
                local side=(tonumber(a.id)+n+(a.flank or 0))%2==0 and 1 or -1
                local gap=n<2 and 1.6 or 2.3
                tx,ty=x-side*dy/len*gap,y+side*dx/len*gap
            end
        end
        -- Downtown's exterior pavement reports a nonzero interior. Sample only
        -- the surveyed strip outside the front door and recheck collision.
        local pavement=exterior and home.k=="e" and distance(base,known.e.at)<4 and n>=4
        local gx,gy,gz
        if pavement then
            tx=(a.role=="Motorista" and -1289.45 or -1291.95)+(n%2)*1.25
            ty=({-769.5,-771,-772.5,-768})[1+math.floor(n/2)%4]
            gx,gy,gz=floorPoint(tx,ty,2.63)
        else
            gx,gy,gz=native("PATH::_FIND_CLOSEST_NAVMESH_POINT","v3,f32,i32->v3",tx,ty,z+0.4,2.5,3)
        end
        if not valid(gx,gy,gz) or (gx-tx)^2+(gy-ty)^2>3.24 or math.abs(gz-z)>1.3 then
            gx,gy,gz=floorPoint(tx,ty,z)
        end
        if not valid(gx,gy,gz) or (gx-tx)^2+(gy-ty)^2>3.24 or math.abs(gz-z)>1.3 then return end
        local inn=interior(gx,gy,gz+0.9)
        if exterior then
            if (inn~=0 and not pavement) or native("PATH::IS_POINT_ON_ROAD","v3->b",gx,gy,gz)==true then return end
        else
            local ref=home.stove or base
            local expected=interior(ref[1],ref[2],ref[3]+(home.stove and 0 or 0.9))
            if not expected or expected==0 or inn~=expected then return end
            if home.stove and (gx-ref[1])^2+(gy-ref[2])^2<1 then return end
        end
        local pos={gx,gy,gz+0.98}
        if not free(pos) then return end
        if home.door and (gx-home.door[1])^2+(gy-home.door[2])^2<1.5^2 then return end

        local heading=math.floor(math.deg(math.atan2(gx-target[1],target[2]-gy)))%360
        pos[4]=exterior and (heading+180)%360 or heading
        return pos
    end
    function panel.presence(k,id)
        if not home or home.k~=k then return "Fora de alcance" end
        for _,a in pairs(slots) do
            if a.id~=id then continue end
            if not a.pos then return a.warned and "Sem local" or "Buscando local" end
            if a.role=="Seguranca" and siegeUntil>0 and (a.mode or 0)==0 then return "Defendendo" end
            if a.serving then return a.serving=="customer" and "Atendendo cliente" or "Recebendo entrega" end
            if a.activity and (a.mode or 0)==0 and now<(a.workingTo or 0) then return a.activity end
            if a.confirmed then return a.work and ("Posto: "..a.work) or "Presente" end
            return (a.probes or 0)>=3 and "Nao confirmado" or "Carregando"
        end
        return "Sem posto"
    end
    local function update(tick)
        -- One placement probe or refresh per tick, including a full nine-person HQ.
        for _=1,9 do
            scan=scan%9+1
            local a=slots[scan]
            if not a or a.nextTick>tick then continue end
            -- CUST @ replaces a ped when its anchor moves. Change watch only
            -- outside the close scene. Do not ask the helper to teleport a visible guard.
            if siegeUntil==0 and a.role=="Seguranca" and a.pos and home.door and (a.mode or 0)==0
                and not assigned(home.k,a.id) and not a.serving then
                a.shift=a.shift or tick+1800+scan*90
                if tick>=a.shift and distance(player,a.pos)>35^2 and distance(player,home.door)>35^2 then
                    a.flank=1-(a.flank or 0)
                    a.attempt=0
                    local old=a.pos
                    a.pos=nil
                    local nextPos=locate(a)
                    if nextPos and distance(old,nextPos)>1.5^2 then
                        a.pos=nextPos
                        a.confirmed=false
                        a.probes=0
                    else
                        a.pos=old
                        a.flank=1-a.flank
                    end
                    a.shift=tick+1800+scan*90
                end
            end
            if not a.pos then
                a.pos=locate(a)
                if not a.pos then
                    a.attempt=(a.attempt+1)%25
                    a.nextTick=tick+(a.attempt==0 and 35 or 3)
                    if a.attempt==0 and not a.warned then
                        host.log("Firma: no safe point for employee "..a.id.." at "..home.k..", retrying")
                        a.warned=true
                        refresh()
                    end
                    return
                end
            end
            pcall(host.events.emit,"firma_staff_link",scan.."|"..a.id)
            local v=a.pos
            local model=a.model
            local mode=a.mode or 0
            if siegeUntil>0 and mode==0 and a.role=="Seguranca" then mode=2 end
            pcall(host.events.emit,"firma_post_keep",table.concat({scan,home.k,model,v[1],v[2],v[3]},"|"))
            host.log(string.format("drug_dealer: CUST @ %d %s %.2f %.2f %.2f %d %s %d %d %d %d",
                scan,a.id,v[1],v[2],v[3],v[4],model,acts[a.role],a.role=="Seguranca" and 1 or 0,mode,0))
            a.probes=(a.probes or 0)+1
            if a.probes==3 and not a.confirmed then refresh() end
            a.nextTick=tick+M.refreshTicks
            return
        end
    end
    -- Borrow only the handle confirmed for this post and employee. Never pick nearby pedestrians.
    local function verified(i,a,dressing)
        local h=a.handle
        if not h or not a.confirmed or (not dressing and (a.mode or 0)~=0) or not a.pos or (not dressing and assigned(home.k,a.id)) then return end
        local ok,alive=pcall(host.native.handle_valid,h)
        if not ok or not alive or not M.matches(host,h,i,a.id) then return end
        if native("ENTITY::IS_ENTITY_DEAD","h->b",h)~=false or native("PED::IS_PED_ON_FOOT","h->b",h)~=true
            or native("PED::IS_PED_SHOOTING","h->b",h) or native("PED::IS_PED_IN_MELEE_COMBAT","h->b",h) then return end
        return h
    end
    local preview
    local function dress(i,a,tick)
        local custom=record(a).style
        local style=custom>0 and custom or a.uniform and uniformModel and uniformModel() or 4
        if preview and tick>=preview.untilTick then preview=nil end
        if preview and preview.a==a then style=preview.style end
        if not a.handle or not a.confirmed or a.wore==style and a.wearHandle==a.handle then return end
        if a.retryHandle~=a.handle or a.retryStyle~=style then
            a.retryHandle,a.retryStyle,a.retryCount,a.retryAt=a.handle,style,0,0
        end
        if tick<a.retryAt then return end
        local h=verified(i,a,true)
        if not h then return end
        if clothes.apply(h,style) then
            a.wore,a.wearHandle=style,h
        else
            -- Outfit collections can be incomplete immediately after a streamed spawn.
            a.retryCount+=1
            a.retryAt=tick+(a.retryCount<=3 and 45 or 430)
        end
    end
    function p.cancelPreview()
        local old=preview
        preview=nil
        if home and old and slots[old.i]==old.a then dress(old.i,old.a,old.untilTick) end
    end
    function p.preview(style,tick)
        p.cancelPreview()
        if not home or not player then return false,"Aproxime-se de um funcionario" end
        local target,nearest=nil,12^2
        for i,a in pairs(slots) do
            local h=a.uniform and verified(i,a,true)
            if not h then continue end
            local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
            if not valid(x,y,z) then continue end
            local d=distance({x,y,z},player)
            if d<nearest then target,nearest={a=a,i=i,h=h,style=style,untilTick=tick+430},d end
        end
        if not target then return false,"Sem funcionario disponivel a 12 m" end
        local ok,msg=clothes.apply(target.h,style)
        if not ok then
            if msg=="Jogo recusou o traje neste modelo" then return false,"Aguarde o NPC carregar e pressione P de novo" end
            return false,msg
        end
        target.a.wore,target.a.wearHandle=style,target.h
        preview=target
        return true,target.a.name or msg
    end
    local function wander(h,a,guard)
        local p=a.pos
        local room=interior(p[1],p[2],p[3])
        if room==nil or (room==0)~=guard then return end
        if not guard and home.door and distance(home.door,p)<3^2 then return end
        local radius=guard and 4.5 or 2.2
        local exits=0
        for _,dir in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
            local x,y=p[1]+dir[1]*radius,p[2]+dir[2]*radius
            local gx,gy,gz=native("PATH::_FIND_CLOSEST_NAVMESH_POINT","v3,f32,i32->v3",x,y,p[3]-0.6,1.3,3)
            if valid(gx,gy,gz) and (gx-x)^2+(gy-y)^2<1.2^2 and math.abs(gz+0.98-p[3])<0.65
                and interior(gx,gy,gz+0.98)==room and free({gx,gy,gz+0.98})
                and (not guard or native("PATH::IS_POINT_ON_ROAD","v3->b",gx,gy,gz)==false) then exits+=1 end
        end
        if exits<2 then return end
        -- Vectors passed to this native span two cells, matching the plugin's area walk.
        local ok,result=pcall(host.native.call,"TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",
            h,p[1],p[2],p[3]-0.98,radius,guard and 2.4 or 1.1,guard and 4 or 6,false)
        return ok and result~=false
    end
    local function actual(h)
        local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
        if valid(x,y,z) then return {x,y,z} end
    end
    local function turn(h,t)
        local ok,result=pcall(host.native.call,"TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",h,t[1],t[2],t[3],2400)
        return ok and result~=false
    end
    local function social(tick,a,h)
        local position=actual(h)
        if not position then return end
        for j,b in pairs(slots) do
            if a==b or b.serving or b.roam or b.role=="Vendedor" or b.role=="Seguranca" or b.role=="Motorista"
                or tick<(b.workingTo or 0) or tick<(b.socialAfter or 0) then continue end
            local friend=verified(j,b)
            local t=friend and actual(friend)
            if not t or distance(t,position)>3.5^2 or distance(t,position)<0.85^2 or math.abs(t[3]-position[3])>0.7
                or interior(t[1],t[2],t[3])~=interior(position[1],position[2],position[3]) then continue end
            if turn(h,t) and turn(friend,position) then
                for _,worker in ipairs({a,b}) do
                    worker.activity,worker.workingTo,worker.nextDuty,worker.socialAfter="Conversando",tick+180,tick+270,tick+1350
                end
                return true
            end
        end
    end
    -- Reuse the two standing hand movements already exercised by drug_pack
    -- on this build. Never attach tasks to an unverified employee.
    local function pack(h,a,tick)
        local t=a.station
        local pos=actual(h)
        if not t or not pos or not a.work or distance(pos,t)>2.55^2 then return end
        local take=a.hand~="take"
        local dict=take and 0x9a819d31 or 0xf2caefc3
        if native("STREAMING::HAS_ANIM_DICT_LOADED","u32->b",dict)~=true then
            if not a.request then
                a.request=dict
                native("STREAMING::REQUEST_ANIM_DICT","u32->",dict)
                native("TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",h,t[1],t[2],t[3]+0.85,1200)
            end
            a.nextDuty=tick+80
            return true
        end
        local clip=buffer.create(0x90)
        buffer.writeu32(clip,8,dict)
        buffer.writeu32(clip,12,0x196657fe)
        buffer.writef32(clip,20,1)
        buffer.writef32(clip,24,1)
        buffer.writef32(clip,32,0.2)
        buffer.writef32(clip,36,0.3)
        buffer.writei32(clip,40,-1)
        local ok,played=pcall(host.native.call,"TASK::PLAY_ENTITY_SCRIPTED_ANIM","h,buf->",h,clip)
        if a.request then
            native("STREAMING::REMOVE_ANIM_DICT","u32->",a.request)
            a.request=nil
        end
        if not ok or played==false then return end
        a.hand,a.activity=take and "take" or "give",take and "Separando itens" or "Embalando"
        a.nextDuty=tick+(take and 85 or 170)
        a.workingTo=a.nextDuty
        return true
    end
    local function routine(tick,editing)
        -- Stagger patrols and checks. A seller remains at the counter for handovers.
        if tick%10~=0 then return end
        local i=math.floor(tick/10)%9+1
        local a=slots[i]
        if not a or not a.pos or not a.handle then return end
        if (a.mode or 0)~=0 or a.serving or siegeUntil>0 then
            a.activity,a.roam=nil,nil
            return
        end
        if tick<(a.nextDuty or 0) and not a.roam then return end
        local s=biz.get(home.k)
        local pause=editing or not s or not s.open or s.zone=="war" or (s.policeRaid or 0)>0 or (s.alert or 0)>0
        local h=verified(i,a)
        if not h then a.roam,a.activity=nil,nil;return end
        if a.roam then
            if a.roam~=h then a.roam,a.activity=nil,nil;return end
            if not pause and tick<a.workingTo then return end
            native("TASK::TASK_STAND_STILL","h,i32->",h,1200)
            a.activity,a.roam=nil,nil
            a.nextDuty=tick+270
            return
        end
        if pause or not player or distance(player,a.pos)>14^2 then return end
        a.nextDuty=tick+270
        if a.role=="Embalador" and a.work then
            if pack(h,a,tick) then return end
        end
        if a.role=="Gerente" and s.localManager and s.auto then
            -- Rotate attention between employees without interrupting their work or charging wages.
            for n=1,9 do
                local j=((a.reviewed or 0)+n-1)%9+1
                local worker=slots[j]
                if j==i or not worker or not worker.pos or not worker.confirmed or (worker.mode or 0)~=0 then continue end
                local t=worker.pos
                if distance(a.pos,t)>7^2 or math.abs(t[3]-a.pos[3])>1.2
                    or interior(t[1],t[2],t[3])~=interior(a.pos[1],a.pos[2],a.pos[3]) then continue end
                local ok,result=pcall(host.native.call,"TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",h,t[1],t[2],t[3],1600)
                if ok and result~=false then
                    a.activity,a.reviewed,a.workingTo="Supervisionando",j,tick+210
                    a.nextDuty=tick+450
                end
                return
            end
        end
        local guard=a.role=="Seguranca"
        if not guard and a.role~="Recrutador" and a.role~="Embalador" and a.role~="Gerente" then return end
        a.round=(a.round or 0)+1
        if guard and home.door and a.round%2==0 and turn(h,home.door) then
            a.activity,a.workingTo="Vigiando a entrada",tick+210
            return
        elseif not guard then
            if a.round%3==1 and biz.equipmentPosition then
                local sofa=biz.equipmentPosition(home.k,"Sofa")
                local at=sofa and actual(h)
                if at and distance(at,{sofa.x,sofa.y,sofa.z+0.98})<2.5^2 and math.abs(at[3]-sofa.z-0.98)<0.75 then
                    local ok,result=pcall(host.native.call,"TASK::TASK_STAND_STILL","h,i32->",h,4500)
                    if ok and result~=false then
                        a.activity,a.workingTo="Pausa junto ao sofa",tick+240
                        return
                    end
                end
            end
            if tick>=(a.socialAfter or 0) and social(tick,a,h) then return end
            if a.round%4==0 then
                native("TASK::TASK_STAND_STILL","h,i32->",h,4000)
                a.activity,a.workingTo="Intervalo",tick+180
                return
            end
        end
        if wander(h,a,guard) then
            a.activity,a.roam,a.workingTo=guard and "Em ronda" or "Circulando",h,tick+(guard and 720 or 360)
        end
    end
    local focus,lastHint,card,hint=nil,-500,nil,nil
    local function key(k)
        if not host.input then return false end
        local ok,value=pcall(host.input.is_key_down,k)
        return ok and value==true
    end
    local function cancel(id)
        if id and host.gameui then pcall(host.gameui.cancel,id) end
    end
    local function notice(kind,title,text,secs)
        if host.gameui then
            local ok,v=pcall(host.gameui.notice,kind,title,text,nil,secs)
            if ok and type(v)=="number" then return v end
        end
    end
    local function leave()
        if hint then cancel(hint);hint=nil end
        focus=nil
    end
    local function aimed()
        local h=M.target(host)
        if not h or native("ENTITY::IS_ENTITY_DEAD","h->b",h)==true then return end
        local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
        if not valid(x,y,z) or distance(player,{x,y,z})>M.reach^2 or math.abs(player[3]-z)>=1.9 then return end
        local s=biz.get(home.k)
        if not s or not s.open then return end
        for i,a in pairs(slots) do
            if a.pos and M.matches(host,h,i,a.id) then
                for _,w in ipairs(s.staff) do
                    if w.id==a.id and eligible(w) then return w,s,a,h,i end
                end
            end
        end
    end
    local function near(a)
        local here=coords()
        if not here or not M.matches(host,a.h,a.i,a.w.id) or not host.native.handle_valid(a.h)
            or native("ENTITY::IS_ENTITY_DEAD","h->b",a.h)~=false then return false end
        local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",a.h,true)
        return valid(x,y,z) and distance(here,{x,y,z})<=M.reach^2 and math.abs(z-here[3])<1.9
    end
    function p.step(tick,blocked)
        now=tick
        if visits and visits.drain then visits.drain() end
        if siegeUntil>0 and tick>=siegeUntil then siege(false) end
        local down=key(M.key)
        local pressed=down and not held and not blocked
        held=down
        if tick>=nextCheck or pressed then
            nextCheck=tick+15
            player=next(locations) and coords() or nil
            reconcile()
            remember()
        end
        if not home or not player then leave();return end
        update(tick)
        local editing=decor and decor.editing and decor.editing()
        if visits then visits.step(tick,home,player,slots,obstacles,walked[home.k],blocked or editing,siegeUntil>0,editing) end
        if allies then allies.step(tick,slots) end
        local i=tick%12+1
        if slots[i] then dress(i,slots[i],tick) end
        routine(tick,editing)
        if field and field.step(tick,blocked,slots,key,near) then leave();return end
        if blocked or not (key(0x02) or key(0xC9) or native("PAD::IS_CONTROL_PRESSED","i32,u32->b",0,0xF84FA74F)==true) then leave();return end
        if not pressed and tick%5~=0 then return end
        local w,s,slot,h,i=aimed()
        if not w then leave();return end
        if not pressed then
            if focus~=w.id or tick-lastHint>150 then
                leave()
                focus,lastHint=w.id,tick
                hint=notice("tip","","Firma  |  Aliado  •  F  Ver ficha",3)
            end
            return
        end
        leave()
        cancel(card)
        local name=(s.name or home.k):gsub("^Boca d[aeo] ","")
        local body=string.format("%s  |  %s\nLealdade %d%%   •   Nível %d   •   $%d/dia",w.role=="Seguranca" and "Segurança" or w.role,name,w.loyalty,w.level,w.wage)
        if biz.profile then
            local info=biz.profile(w)
            body..=string.format("\nAmbição %d   Honestidade %d   Coragem %d",info.ambition,info.honesty,info.courage)
        end
        if field then
            local shown=field.open(home.k,w,slot,h,i,tick,(body:gsub("%c","  |  ")),key)
            host.log("Firma: ficha "..home.k.."/"..w.id.." card="..tostring(shown~=nil))
            return home.k,w.id
        end
        body..="\nAbra o Firma para gerenciar"
        card=notice("card",w.name,(body:gsub("%c","  |  ")),9)
        if not card then pcall(host.events.emit,"drug_state","M|"..w.name.." - "..body:gsub("\n"," / ")) end
        host.log("Firma: ficha "..home.k.."/"..w.id.." card="..tostring(card~=nil))
        return home.k,w.id
    end
    return p
end
return M
