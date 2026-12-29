-- Only store references to models in the player's game. Independent of Homestead.
local M={limit=16}
local CAMERA=24
local categories={"Moveis","Organizacao","Decoracao","Parede"}
-- Local offsets were measured from the in-game bounding boxes. Store the
-- center at floor level so rotating a cabinet does not move its footprint.
local pivot={[3]={0.016,0.001},[5]={0.271,0},[6]={0.273,0},[11]={0,0.003},[13]={0,0.002},[14]={0,0.003},[21]={0.34,0}}
local wall={[18]=0.84,[19]=1.46,[20]=0.32,[CAMERA]=2.1}
local sizes={"170 x 100","66 x 68","193 x 93","150 x 70","131 x 54","88 x 55","150 x 55","99 x 63","45 x 37","45 x 37","102 x 16","41 x 42","39 x 39","150 x 150","46 x 43","21 x 23","","92 x 138","40 x 40","60 x 170","157 x 69","45 x 45","42 x 31"}
local catalog={
    {"Mesa","25d23b111e4a4a28",1},{"Cadeira","ffb72287fa6589fe",1},
    {"Sofa","928e86bfb4af3e09",1},{"Escrivaninha","18f6d98900c908a5",1},
    {"Banco","fe1720d0be660cc7",1},{"Armario","0fd3c8a6afbd7fa5",2},
    {"Estante","e737130a61f02705",2},{"Caixote","4f45acf9028aae59",2},
    {"Caixa","734c2a82f359b552",2},{"Lixeira","6b7732648d1f7166",2},
    {"Televisao","43b64b295d4236e7",3},{"Caixa de som","4f453166fa41d17e",3},
    {"Luminaria","1c91e465089c42c3",3},{"Tapete","1cd0b5cc1fd9918f",3},
    {"Planta","7f210257f05dee44",3},{"Vaso","ebc4195178b88696",3},
    {"","",-1}, -- retired slot 17
    {"Quadro","00050cdbf009fed5",4},{"Relogio","a9c6098480fb826e",4},
    {"Espelho","36b0287b191630e9",4},{"Mesa lateral","002ebaaed8e1c07f",1},
    {"Banqueta","ad45304fdb687cf6",1},{"Maleta","6b318b06fa040809",2},
    -- prop_am_cctv_camera_01a, game build 1.0.2.1. Keep earlier save IDs stable.
    {"Camera de seguranca","0dbb54b0e7cb4895",5,"Cameras"},
    {"Alarme","efa48e087555f2f0",5,"Alarme"}, -- prop_am_alarm_sounder_01a
    {"Cofre","2801ce58677fbca4",5,"Cofre"}, -- prop_am_rob_safe_reinforced_medium_01a
    {"Controle da porta","b7cf00aa35c2846c",5,"Porta"}, -- prop_am_keypad_01a
    {"Estante de estoque","e737130a61f02705",5,"Estante"},
    {"Computador","b621ef5ef13bdf76",5,"Computador"}, -- prop_am_pc_01a
    {"Sofa da equipe","928e86bfb4af3e09",5,"Sofa"},
    {"Ar condicionado","ce3c6eabf3681a16",5,"ArCondicionado"},
    {"Cofre industrial","2801ce58677fbca4",6},
    {"Estante industrial","e737130a61f02705",6},
    {"Mesa de atendimento","25d23b111e4a4a28",6},
    {"Armario de armas","4eb07cd250e139a7",6},
    {"Bancada de producao","18f6d98900c908a5",6},
    {"Gerador","0fd3c8a6afbd7fa5",6},
    {"Luz de trabalho","1c91e465089c42c3",6},
    {"Porta blindada","282240104f130b51",6},
    {"Placa do estabelecimento","00050cdbf009fed5",6},
    {"Divisoria de armarios","0fd3c8a6afbd7fa5",6},
    {"Mesa de embalagem","25d23b111e4a4a28",6},
    {"Luminaria de controle","1c91e465089c42c3",6},
    {"Cama","d7e65d98bd764316",6},
    {"Geladeira","132342c7eeb5d4e3",6}
}
-- ID, purchase price, per-property ownership limit, description.
local premium={
    [32]={"IndustrialSafe",6500,1,"Protege caixa e reforca seguranca"},
    [33]={"IndustrialRack",3500,2,"+5000 un. por estante, max. 25000"},
    [34]={"Balcao",2400,2,"Posto do vendedor e +5% vendas"},
    [35]={"Armas",4200,1,"+8 de seguranca com guarda"},
    [36]={"Bancada",3200,2,"+5% ritmo no laboratorio e volume"},
    [37]={"Gerador",4800,1,"Reduz paradas por pane"},
    [38]={"Luz",550,3,"Ilumina o interior e eleva conforto"},
    [39]={"Blindagem",7200,1,"+14 de seguranca"},
    [40]={"Placa",450,1,"Exibe o nome na parede"},
    [41]={"Divisoria",680,4,"Separa circulacao e postos"},
    [42]={"Embalagem",2100,1,"+2 qualidade e posto de trabalho"},
    [43]={"Controle",850,1,"+1 qualidade e luz ajustavel"},
    [44]={"bed",1800,1,"Dormir e avancar o relogio"},
    [45]={"fridge",1200,1,"Comer e recuperar saude"}
}
local function installed(items,model)
    local n=0
    for _,a in pairs(items) do if a.model==model then n+=1 end end
    return n
end
wall[25],wall[27],wall[31]=2.1,1.4,2.2
pivot[30]=pivot[3]
local function equipment(a) return catalog[a.model][4] end
local function slot(items,key)
    for i,a in pairs(items) do if equipment(a)==key then return i end end
end
local function unpaid(items,s)
    for _,a in pairs(items) do
        local key=equipment(a)
        if key and (s.upgrades[key] or 0)==0 then return key end
    end
end
-- Project rotated footprints onto both pairs of axes. Wall objects have
-- separate height bands and a carpet may share the floor with furniture.
local dimensions={
    [24]={0.3,0.3,0.35},[25]={0.3,0.2,0.35},[26]={0.8,0.7,1.1},
    [27]={0.2,0.12,0.3},[28]={1.5,0.55,1.9},[29]={0.6,0.45,0.5},
    [30]={1.93,0.93,0.95},[31]={1.15,0.35,0.4}
}
-- prop_am_storage_shelf_03a uses the same estimated footprint for both IDs.
dimensions[7]=dimensions[28]
dimensions[32],dimensions[33]=dimensions[26],dimensions[28]
dimensions[34],dimensions[35],dimensions[36]={1.7,1,0.8},{1,0.6,1.85},{1.5,0.7,0.85}
dimensions[37],dimensions[38],dimensions[39]={0.88,0.55,1.2},{0.39,0.39,0.9},{1.1,0.2,2.2}
pivot[37]=pivot[6]
pivot[41]=pivot[6]
wall[40]=1.54
dimensions[40],dimensions[41]={0.92,0.12,1.38},{0.88,0.55,1.8}
dimensions[42],dimensions[43]=dimensions[34],dimensions[38]
dimensions[44],dimensions[45]={1.15,2.2,1.1},{0.95,0.9,2.1}
local function box(a)
    local m=a.model
    local w,d,h
    if dimensions[m] then w,d,h=unpack(dimensions[m])
    else
        local x,y=sizes[m]:match("(%d+) x (%d+)")
        w,d,h=tonumber(x)/100,tonumber(y)/100,0.8
        if wall[m] then h,d=d,0.12 elseif m==6 or m==7 then h=1.8 end
    end
    local angle=math.rad(a.h)
    return {x=math.cos(angle),y=math.sin(angle),w=w/2,d=d/2,h=h,z=a.z+(wall[m] and 0 or h/2)}
end
local function overlaps(a,b)
    if (a.model==14)~=(b.model==14) then return false end
    local u,v=box(a),box(b)
    if math.abs(u.z-v.z)>=(u.h+v.h)/2-0.015 then return false end
    local dx,dy=a.x-b.x,a.y-b.y
    local dot,cross=math.abs(u.x*v.x+u.y*v.y),math.abs(u.x*v.y-u.y*v.x)
    local function separated(p,q)
        return math.abs(dx*p.x+dy*p.y)>=p.w+q.w*dot+q.d*cross or
            math.abs(dy*p.x-dx*p.y)>=p.d+q.d*dot+q.w*cross
    end
    return not separated(u,v) and not separated(v,u)
end
local function blocked(items,i,a)
    for j,b in pairs(items) do if i~=j and overlaps(a,b) then return true end end
end
local function count(items)
    local n=0
    for _ in pairs(items) do n+=1 end
    return n
end
local function distance(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end
local function valid(a)
    return a.x and a.y and a.z and a.h and math.abs(a.x)<100000 and math.abs(a.y)<100000
        and math.abs(a.z)<2000 and a.h>=0 and a.h<360
end
local function unpackHome(raw,tracked)
    local out={}
    if raw==nil or raw=="" then return out end
    if type(raw)~="string" or raw:sub(1,2)~="1;" then return end
    for row in raw:sub(3):gmatch("[^;]+") do
        if row:sub(1,2)=="S:" then
            local m,n=row:match("^S:(%d+):(%d+)$")
            m,n=tonumber(m),tonumber(n)
            if not premium[m] or tracked[m] or n>premium[m][3] then return end
            tracked[m]=n
            continue
        end
        if row:sub(1,2)=="E:" then
            local model=tonumber(row:sub(3))
            if not model or not catalog[model] or not catalog[model][4] then return end
            tracked[catalog[model][4]]=model
            continue
        end
        local f=string.split(row,",")
        local i=tonumber(f[1])
        local a={model=tonumber(f[2]),x=tonumber(f[3]),y=tonumber(f[4]),z=tonumber(f[5]),h=tonumber(f[6])}
        if #f~=6 or not i or i%1~=0 or i<1 or i>M.limit or out[i] or not catalog[a.model] or not valid(a) then return end
        local key=equipment(a)
        if key then
            if slot(out,key) then return end
            tracked[key]=a.model
        end
        if a.model~=17 then out[i]=a end
    end
    for m,offer in pairs(premium) do
        if installed(out,m)+(tracked[m] or 0)>offer[3] then return end
    end
    return out
end
local function encode(items,tracked)
    local list={"1"}
    for m=32,#catalog do
        if (tracked[m] or 0)>0 then table.insert(list,"S:"..m..":"..tracked[m]) end
    end
    for i=CAMERA,31 do
        if tracked[catalog[i][4]] then table.insert(list,"E:"..i) end
    end
    for i=1,M.limit do
        local a=items[i]
        if a then table.insert(list,string.format("%d,%d,%.3f,%.3f,%.3f,%d",i,a.model,a.x,a.y,a.z,a.h)) end
    end
    return table.concat(list,";")..";"
end
function M.new(host,biz,panel,refresh)
    local d,cache,bad,undo,anchors={},{},{},{},{}
    local active,draft,shown,last,clock=nil,nil,{},{},0
    local stride=0.25
    local pending,physical=nil,{}
    local function storageKey(k) return "firma_decor_v1_"..k end
    local function load(k)
        if not cache[k] then
            local ok,raw=pcall(host.storage and host.storage.get,storageKey(k))
            physical[k]={}
            local parsed=ok and unpackHome(raw,physical[k])
            if not parsed then bad[k]=true end
            cache[k]=parsed or {}
        end
        return cache[k]
    end
    -- The business ledger owns the purchase. The layout controls installation
    -- even when the building is unloaded or the player is in another district.
    function biz.roomEffects(s)
        local items=load(s.k)
        local n={}
        for m in pairs(premium) do n[m]=installed(items,m) end
        s.workbench=n[36]
        s.qualityGear=n[42]*2+n[43]
        s.extraGear=0
        for model,qty in pairs(n) do if qty>0 and model<44 and model~=40 and model~=41 then s.extraGear+=1 end end
        s.generator=n[37]>0
        s.capacity=math.min(25000,s.capacity+5000*n[33])
        s.productivity+=5*(n[34]+n[36])
        s.comfort=math.min(100,s.comfort+10*n[38])
        s.security=math.min(100,s.security+6*n[32]+14*n[39]+((s.guards or 0)>0 and 8*n[35] or 0))
        if n[32]>0 then s.effects.Cofre=1 end
    end
    function biz.roomPosition(k,key,origin)
        local best,score=nil,math.huge
        for _,a in pairs(load(k)) do
            local item=premium[a.model]
            if item and item[1]==key then
                local d=origin and (origin[1]-a.x)^2+(origin[2]-a.y)^2+(origin[3]-a.z-1)^2 or 0
                if d<score then best,score=a,d end
            end
        end
        return best and table.clone(best)
    end
    function biz.equipmentPosition(k,key)
        local items=load(k)
        local s=biz.get(k)
        local a=items[slot(items,key)]
        if a and s and (s.upgrades[key] or 0)>0 then return table.clone(a) end
    end
    function biz.equipmentInstalled(k,key)
        local items=load(k)
        local s=biz.get(k)
        if not s or (s.upgrades[key] or 0)==0 then return false end
        -- Old logical upgrades stay active until their first physical placement.
        if not physical[k][key] then return not (k=="g" and key=="Cameras") end
        return slot(items,key)~=nil
    end
    function biz.cameraInstalled(k) return biz.equipmentInstalled(k,"Cameras") end
    local function commit(k,nextItems,inventory)
        if bad[k] then return false end
        local tracked=table.clone(inventory or physical[k])
        for _,a in pairs(nextItems) do
            local key=equipment(a)
            if key then tracked[key]=a.model end
        end
        local key,raw=storageKey(k),encode(nextItems,tracked)
        local ok,status=pcall(host.storage.set,key,raw)
        if not ok or status==false then
            host.log("Firma decor: write failed "..key.." bytes="..#raw.." "..tostring(status))
            return false
        end
        -- Do not charge for a placement the storage layer silently rejected.
        local read,stored=pcall(host.storage.get,key)
        if not read or stored~=raw then
            host.log("Firma decor: unconfirmed write "..key.." bytes="..#raw)
            return false
        end
        physical[k]=tracked
        undo[k],cache[k]=cache[k],nextItems
        biz.refreshEquipment(k)
        refresh()
        return true
    end
    -- Only premium furniture has a cash value. Regular equipment is
    -- accounted for by the business ledger, including items in storage.
    function biz.furnitureValue(k)
        local items=load(k)
        if bad[k] then return nil end
        local total=0
        for m,spec in pairs(premium) do
            total+=(installed(items,m)+(physical[k][m] or 0))*math.floor(spec[2]/2)
        end
        return total
    end
    function biz.liquidateFurniture(k)
        local value=biz.furnitureValue(k)
        if not value or (active==k and draft) or (pending and pending.k==k) then return nil end
        local prev,inv=cache[k],physical[k]
        if not commit(k,{},{}) then return nil end
        undo[k]=nil
        if active==k then d.clear() end
        return value,function() if commit(k,prev,inv) then undo[k]=nil;return true end return false end
    end
    function biz.displayRacks(k)
        local list={}
        for i=1,M.limit do
            local a=load(k)[i]
            if a and (a.model==33 or a.model==28) then table.insert(list,a) end
        end
        return list
    end
    local function native(...)
        if not host.native then return nil end
        local ok,x,y,z=pcall(host.native.call,...)
        if ok then return x,y,z end
        return nil
    end
    local function player()
        local ped=native("PLAYER::PLAYER_PED_ID","->h")
        if not ped then return end
        local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",ped,true)
        local h=native("ENTITY::GET_ENTITY_HEADING","h->f32",ped)
        local fx,fy=native("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",ped)
        if type(fx)=="number" and type(fy)=="number" and fx*fx+fy*fy>0.1 then
            h=math.deg(math.atan2(-fx,fy))
        end
        if not (x and y and z and h) then return end
        local a={x=x,y=y,z=z,h=math.floor(h)%360}
        if valid(a) then return a end
    end
    local function floorAt(x,y,feet)
        local out,normal=buffer.create(8),buffer.create(32)
        if native("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,feet+0.4,out,normal) then
            local z=buffer.readf32(out,0)
            if math.abs(z-feet)<0.35 then return z end
        end
        return feet
    end
    local function front(model,meters,angle)
        local a=player()
        if not a then return end
        local r=math.rad(a.h+(angle or 0))
        meters=meters or 1.8
        return {model=model,x=a.x-meters*math.sin(r),y=a.y+meters*math.cos(r),z=floorAt(a.x-meters*math.sin(r),a.y+meters*math.cos(r),a.z-1)+(wall[model] or 0),h=(a.h+180)%360}
    end
    pcall(host.events.on,"firma_home_locations",function(payload)
        local result={}
        for row in payload:gmatch("[^;]+") do
            local f=string.split(row,"|")
            if tonumber(f[2]) and tonumber(f[3]) and tonumber(f[4]) then
                local r={x=tonumber(f[2]),y=tonumber(f[3]),z=tonumber(f[4])}
                if tonumber(f[8]) and tonumber(f[9]) then r.door={x=tonumber(f[8]),y=tonumber(f[9])} end
                result[f[1]]=r
            end
        end
        anchors=result
    end)
    local function fits(k,a)
        local base=anchors[k]
        if not a then return false,"Posicao indisponivel" end
        if not base or not a or not valid(a) or distance(base,a)>18^2 or math.abs(base.z-a.z)>5 then return false,"Fora do imovel" end
        if base.door and distance(a,base.door)<(a.model==27 and 0.55 or 1.4)^2 then return false,"Porta muito perto" end
        local ref=player() or base
        local own=native("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",ref.x,ref.y,ref.z)
        local target=native("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",a.x,a.y,wall[a.model] and ref.z or a.z+1.0)
        if own and own~=0 and target and target~=own then return false,"Fora do interior" end
        return true
    end
    -- Cast only against the building, ignoring the player and movable props.
    local function wallRay(k,a,angle,w)
        local p=player()
        local ped=native("PLAYER::PLAYER_PED_ID","->h")
        if not p or not ped then return end
        local r=math.rad(p.h+angle)
        local z=a.model==CAMERA and a.z or floorAt(p.x,p.y,p.z-1)+1.3
        local x,y,tx,ty,tz=p.x,p.y,p.x-4*math.sin(r),p.y+4*math.cos(r),z
        if w then
            x,y,z=native("CAMERA::GET_GAMEPLAY_CAM_COORD","->v3")
            local pitch,_,yaw=native("CAMERA::GET_GAMEPLAY_CAM_ROT","i32->v3",2)
            if not (x and y and z and pitch and yaw) then return end
            local length=10*math.cos(pitch)
            tx,ty,tz=x-length*math.sin(yaw),y+length*math.cos(yaw),z+10*math.sin(pitch)
        end
        local id=native("0x5CE1AA79C886F927","v3,v3,i32,h,i32->i32",x,y,z,tx,ty,tz,1,ped,0)
        if not id then return end
        local hit,at,norm,ent=buffer.create(16),buffer.create(32),buffer.create(32),buffer.create(32)
        if native("0xAEF704E212175383","i32,buf,buf,buf,buf,b->i32",id,hit,at,norm,ent,false)~=2 or buffer.readi32(hit,0)==0 then return end
        local nx,ny=buffer.readf32(norm,0),buffer.readf32(norm,4)
        if w and not wall[a.model] then
            if buffer.readf32(norm,8)<0.9 then return end
            local b=table.clone(a)
            local yaw=math.atan2(ty-y,tx-x)
            b.x,b.y=buffer.readf32(at,0)-math.cos(yaw)*w.gap,buffer.readf32(at,4)-math.sin(yaw)*w.gap
            b.z,b.h=buffer.readf32(at,8)+w.height,w.turn
            if math.abs(p.z-b.z)<=3 and fits(k,b) then return b end
            return
        end
        if nx*nx+ny*ny<0.88 or nx*nx+ny*ny>1.1 then return end
        local gap=({[18]=0.06,[19]=0.07,[20]=0.027,[CAMERA]=0.05})[a.model] or 0.05
        local b=table.clone(a)
        if w then
            gap=w.gap
            b.z=buffer.readf32(at,8)+w.height
            if math.abs(p.z-b.z)>3 then return end
        end
        b.x,b.y=buffer.readf32(at,0)+nx*gap,buffer.readf32(at,4)+ny*gap
        b.h=math.round(math.deg(math.atan2(-nx,ny)))%360
        if w then b.h=(b.h+w.turn)%360 end
        if fits(k,b) then return b end
    end
    local function snapWall(k,a)
        for _,angle in ipairs({0,-25,25,-45,45}) do
            local placed=wallRay(k,a,angle)
            if placed then return placed end
        end
    end
    local function initial(k,model)
        if wall[model] then
            local a=front(model,1,0)
            local mounted=a and snapWall(k,a)
            if mounted then return mounted end
            if model==CAMERA then return nil,"Vire para uma parede perto" end
        end
        local why
        for _,offset in ipairs({{1.8,0},{1.2,0},{1.4,45},{1.4,-45},{1.1,90},{1.1,-90},{1.2,180}}) do
            local a=front(model,offset[1],offset[2])
            local ok,msg=fits(k,a)
            if ok then return a end
            why=msg
            if not a then break end
        end
        host.log("Firma decor: preview refused "..k.." "..tostring(why))
        return nil,why
    end
    local function inRange(k,a)
        local base=anchors[k]
        return base and distance(a,base)<=18^2 and math.abs(a.z-base.z)<=5
    end
    function d.obstacles(k)
        local out={}
        local s=k and biz.get(k)
        if not s or not anchors[k] then return out end
        for _,a in pairs(load(k)) do
            if not inRange(k,a) or a.model==14 or wall[a.model] then continue end
            if equipment(a) and (s.upgrades[equipment(a)] or 0)==0 then continue end
            local large=a.model==1 or a.model==3 or a.model==4 or a.model==30 or a.model==34 or a.model==36 or a.model==42 or a.model==44
            table.insert(out,{x=a.x,y=a.y,z=a.z,radius=large and 1.25 or 0.75})
        end
        return out
    end
    -- The persisted point is the floor centre or wall contact, not the model origin.
    -- Read the streamed asset bounds once. Old wall mounts keep their saved anchors.
    local origins,lookAgain={},{}
    local function align(a)
        local m=a.model
        if m~=44 and m~=45 and m~=CAMERA and m~=31 then return a end
        local offset=origins[m]
        if not offset and clock>=(lookAgain[m] or 0) then
            lookAgain[m]=clock+60
            local lo,hi=buffer.create(32),buffer.create(32)
            native("MISC::GET_MODEL_DIMENSIONS","u64,buf,buf->","0x"..catalog[m][2],lo,hi)
            for _,stride in {4,8} do
                local x,y,z=buffer.readf32(lo,0),buffer.readf32(lo,stride),buffer.readf32(lo,stride*2)
                local u,v,w=buffer.readf32(hi,0),buffer.readf32(hi,stride),buffer.readf32(hi,stride*2)
                if u-x>0.05 and v-y>0.04 and w-z>0.05 and u-x<3 and v-y<3 and w-z<3 and math.abs(x)+math.abs(y)+math.abs(z)<5 then
                    offset={-(x+u)/2,wall[m] and -y or -(y+v)/2,wall[m] and -(z+w)/2 or -z}
                    origins[m]=offset
                    break
                end
            end
        end
        if not offset then return a end
        local b=table.clone(a)
        local r=math.rad(a.h)
        b.x+=math.cos(r)*offset[1]-math.sin(r)*offset[2]
        b.y+=math.sin(r)*offset[1]+math.cos(r)*offset[2]
        b.z+=offset[3]
        return b
    end
    local function show(i,a)
        if a then a=align(a) end
        local offset=a and pivot[a.model]
        if offset then
            local r=math.rad(a.h)
            a=table.clone(a)
            a.x-=math.sin(r)*offset[1]
            a.y+=math.cos(r)*offset[1]
            a.z+=offset[2]
        end
        local cmd=a and string.format("drug_dealer: PROP S %d %s %.3f %.3f %.3f %d",31+i,a.hash or catalog[a.model][2],a.x,a.y,a.z,a.h)
        if not a then
            if shown[i] then host.log("drug_dealer: PROP D "..(31+i)) end
            shown[i],last[i]=nil,nil
        elseif cmd~=shown[i] or clock-(last[i] or 0)>=225 then
            host.log(cmd)
            shown[i],last[i]=cmd,clock
        end
    end
    -- A nearby model may have been mistaken for this prop while the room streamed in.
    -- Only reset the editor slot on repeated, explicit empty results. Never delete by proximity.
    local probe={}
    local function recoverMount(i,a)
        if (a.model~=CAMERA and a.model~=31) or draft or not host.native.handle_valid then return end
        local q=probe[i]
        if not q or q.item~=a then
            probe[i]={item=a,next=clock+210,miss=0,retries=0}
            return
        end
        if clock<q.next then return end
        q.next=clock+120
        local ok,h=pcall(host.native.call,"OBJECT::GET_CLOSEST_OBJECT_OF_TYPE","v3,f32,u64,b,b,b->h",
            a.x,a.y,a.z,0.9,"0x"..catalog[a.model][2],false,false,false)
        if not ok or h~=string.rep(string.char(0),16) then q.miss=0;return end
        q.miss+=1
        if q.miss>=2 then
            q.miss,q.retries,q.next=0,q.retries+1,clock+math.min(3000,420*(q.retries+1))
            show(i,nil)
            host.log("Firma: "..equipment(a).." ausente, recarregando slot "..i)
            return true
        end
    end
    local nextShelfCheck={}
    local lamps,fixtures,expires,scanAt,rows={},{},0,0,nil
    function d.clear()
        expires,scanAt=0,0
        table.clear(nextShelfCheck)
        probe={}
        for i=1,M.limit do show(i,nil) end
        active,draft,d.category=nil,nil,nil
    end
    pcall(host.events.on,"firma_home_lost",function(k)
        if k==active then d.clear() end
        if pending and pending.k==k then pending=nil end
        cache[k],undo[k]=nil,nil
        if host.storage then pcall(host.storage.set,storageKey(k),"") end
    end)
    local function solidShelf(a,i)
        if clock<(nextShelfCheck[i] or 0) or not host.native.handle_valid then return end
        nextShelfCheck[i]=clock+30
        local model=catalog[28][2]
        local h=native("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE","v3,f32,u64,b,b,b->h",
            a.x,a.y,a.z,0.35,"0x"..model,false,false,false)
        if type(h)~="string" or #h~=16 then return end
        local ok,valid=pcall(host.native.handle_valid,h)
        if not ok or not valid or tostring(native("ENTITY::GET_ENTITY_MODEL","h->u64",h)):lower():gsub("^0x","")~=model then return end
        local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,false)
        if not z or (x-a.x)^2+(y-a.y)^2+(z-a.z)^2>0.08^2 then return end
        -- The prop helper freezes furniture with collision disabled after spawning.
        if pcall(host.native.call,"ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,true,true,false) then
            nextShelfCheck[i]=clock+180
        end
    end
    local function sync(i)
        local item=draft and draft.i==i and draft.a or load(active)[i]
        if item and equipment(item) and not (draft and draft.i==i) then
            local s=biz.get(active)
            local awaiting=pending and pending.k==active and pending.staged[i]==item
            if not s or not awaiting and (s.upgrades[equipment(item)] or 0)==0 then item=nil end
        end
        if draft and draft.i==i and draft.hidden then item=nil end
        if item and not inRange(active,item) then item=nil end
        if item and recoverMount(i,item) then return end
        show(i,item)
        if item and (item.model==28 or item.model==33) and not (draft and draft.i==i) then solidShelf(item,i) end
    end
    local function cancel()
        if draft then
            local i=draft.i
            draft=nil
            if active then sync(i) end
        end
    end
    local function sound()
        if host.audio and host.audio.play then pcall(host.audio.play,"drug_sounds/text.wav") end
    end
    function d.editing() return draft~=nil end
    function d.world() return draft~=nil and draft.world~=nil end
    -- Write the position before requesting payment. If the game closes in the
    -- middle, never retry a debit when its outcome is unknown.
    local function settle()
        if not pending or pending.state.busy then return end
        local txn=pending
        pending=nil
        if (txn.state.upgrades[txn.key] or 0)==0 and cache[txn.k]==txn.staged then
            if not commit(txn.k,txn.before) then host.log("Firma: equipment rollback failed") end
            undo[txn.k]=nil
        elseif (txn.state.upgrades[txn.key] or 0)>0 then
            sound()
        end
        if active==txn.k then sync(txn.slot) end
        refresh()
    end
    function d.resume()
        if not active or not draft or not draft.inspect then return end
        draft.inspect=nil
        return "biz|"..active.."|view|layout"
    end
    -- Light the actual placed objects only in the occupied interior.
    local lightFailed,alarming=false,nil
    local colors={{255,220,160},{255,150,70},{90,170,255},{80,255,160}}
    local function indicators(k,tick)
        local s=biz.get(k)
        if not s or not s.effects or draft then return end
        local alert=s.alert>0 and s.effects.Alarme>0
        if alert and alarming~=k then sound() end
        alarming=alert and k or nil
        if lightFailed or not host.native or not host.native.call then return end
        if tick>=expires then
            expires=tick+10
            table.clear(lamps)
            table.clear(fixtures)
            for _,a in pairs(load(k)) do
                if a.model==38 or a.model==43 or a.model==37 then table.insert(fixtures,a) end
            end
        end
        local function lamp(key,r,g,b,z,radius,power)
            if s.effects[key]==0 then return end
            local a=lamps[key]
            if not a then
                local pos=biz.equipmentPosition(k,key)
                if not pos then return end
                local h=math.rad(pos.h)
                a={x=pos.x-0.12*math.sin(h),y=pos.y+0.12*math.cos(h),z=pos.z}
                lamps[key]=a
            end
            local ok,result=pcall(host.native.call,"GRAPHICS::DRAW_LIGHT_WITH_RANGE","v3,i32,i32,i32,f32,f32->",
                a.x,a.y,a.z+z,r,g,b,radius,power)
            if not ok or result==false then lightFailed=true end
        end
        local color
        for _,a in ipairs(fixtures) do
            if a.model==38 or a.model==43 or a.model==37 and s.generator then
                local light=a.model~=37
                color=color or colors[biz.space and biz.space(k).light or 1] or colors[1]
                pcall(host.native.call,"GRAPHICS::DRAW_LIGHT_WITH_RANGE","v3,i32,i32,i32,f32,f32->",
                    a.x,a.y,a.z+0.68,light and color[1] or 65,light and color[2] or 220,light and color[3] or 95,light and 3.8 or 0.35,light and 0.7 or 0.17)
            end
        end
        if alert then lamp("Alarme",255,40,20,0,1.3,0.18+0.72*math.sin(tick*0.12)^2) end
        if s.open then
            lamp("Computador",85,174,245,0.38,0.85,0.2+0.04*s.tier+0.035*math.sin(tick*0.07))
            if tick%100<12 then lamp("Cameras",240,48,30,0,0.32,0.22) end
            lamp("Porta",35,225,120,0,0.32,0.16)
        end
    end
    function d.step(tick,visible)
        clock=tick
        settle()
        if not active and not draft and not visible and rows==panel.homes and tick<scanAt then return end
        scanAt,rows=tick+8,panel.homes
        local here
        for _,h in ipairs(panel.homes) do
            local s=biz.get(h[1])
            if s and s.inside and anchors[h[1]] then here=h[1];break end
        end
        if active~=here then
            d.clear();active=here;refresh()
            if active then
                for i in pairs(load(active)) do sync(i) end
            end
        end
        if not here then return end
        if draft then
            local editor=visible and panel.view=="biz|"..here.."|view|layout"
            if draft.inspect and tick>=draft.inspect then draft.inspect=nil end
            if not d.world() and not editor and (visible or not draft.inspect) then cancel() end
        end
        sync(tick%M.limit+1)
        indicators(here,tick)
    end
    function d.back()
        if draft then cancel();return true end
        if d.category then d.category=nil;return true end
        return false
    end
    function d.enter()
        cancel();d.category=nil
        pcall(host.events.emit,"firma_homes_ask","")
        d.step(clock,true)
        host.log("Firma decor: enter active="..tostring(active))
    end
    -- A short fan of rays around the player keeps the search local to the current
    -- room. Reject unknown wall geometry instead of mounting in mid air.
    local function automatic(k,model,items,i)
        local p=player()
        if not p then return end
        local floor=floorAt(p.x,p.y,p.z-1)
        local near=front(model,1,0)
        if not near then return end
        for _,angle in {0,-40,40,-85,85,-130,130,180} do
            local hit=wallRay(k,near,angle)
            if not hit then continue end
            local a=table.clone(hit)
            if wall[model] then
                a.z=floor+wall[model]
            else
                local r=math.rad(a.h)
                local depth=box(a).d+0.12
                a.x-=math.sin(r)*depth
                a.y+=math.cos(r)*depth
                a.z=floorAt(a.x,a.y,floor)
                if distance(a,p)<(box(a).d+0.7)^2 or distance(a,p)>4^2 then continue end
                local angleTo=math.rad(p.h+angle)
                if (a.y-p.y)*math.cos(angleTo)-(a.x-p.x)*math.sin(angleTo)<=0 then continue end
            end
            if fits(k,a) and not blocked(items,i,a) then return a end
        end
    end
    local function modelFor(arg)
        local id=tonumber(arg)
        if id and id>0 and id~=17 and id~=3 and catalog[id] then return id end
        for m=CAMERA,#catalog do
            if arg and (catalog[m][4]==arg or premium[m] and premium[m][1]==arg) then return m end
        end
    end
    function d.act(k,cmd,arg,tick)
        local s=biz.get(k)
        host.log("Firma decor: "..k.." "..cmd.." "..tostring(arg).." active="..tostring(active))
        if not s or not s.inside or active~=k then return nil,"Entre no imovel" end
        local items=load(k)
        if bad[k] then return nil,"Layout protegido" end
        if unpaid(items,s) then
            return nil,pending and "Aguarde o pagamento" or "Verifique o pagamento"
        end
        if cmd=="equip" or cmd=="auto" then
            local model=modelFor(arg)
            if not model or draft then return nil,"Selecao indisponivel" end
            local key=catalog[model][4]
            local i=key and slot(items,key)
            if (model==29 or model==30) and (s.upgrades[key] or 0)==0 then return nil,"Indisponivel" end
            if cmd=="equip" then return d.act(k,i and "edit" or "new",i or model,tick) end
            if s.busy or pending then return nil,"Aguarde o pagamento" end
            if not i and count(items)>=M.limit then return nil,"Limite de 16 pecas" end
            local offer=premium[model]
            if offer and installed(items,model)>=offer[3] then return nil,"Limite por imovel" end
            local moving=i~=nil
            if not moving then
                i=1
                while items[i] do i+=1 end
            end
            local a=automatic(k,model,items,i)
            if moving and a and distance(items[i],a)<0.01 and math.abs(items[i].z-a.z)<0.08 and items[i].h==a.h then
                return nil,"Ja instalado aqui. Vire para outra parede."
            end
            if not a then return nil,"Sem espaco. Aproxime-se de uma parede ou posicione manualmente." end
            local price=0
            if offer and (physical[k][model] or 0)==0 then price=offer[2]
            elseif key and (s.upgrades[key] or 0)==0 then
                price=biz.cost(k,key)
                if not price then return nil,"Melhoria indisponivel" end
            end
            local label=(moving and "Mover " or "")..catalog[model][1]..(price==0 and " gratis" or (offer and " caixa $" or " $")..price)
            if not panel.confirm("auto|"..k.."|"..model.."|"..price,label,tick) then return end
            draft={i=i,a=a,adjusted=true,confirmed=true}
            local ok,msg=d.act(k,"save",nil,tick)
            if draft then cancel() end
            return ok,msg
        end
        if cmd=="category" then d.category=tonumber(arg);return 1 end
        if cmd=="return" then d.back();return 1 end
        if cmd=="cancel" then cancel();return 1,"Alteracoes descartadas" end
        if cmd=="undo" and undo[k] then
            if commit(k,undo[k]) then undo[k]=nil;return 1,"Alteracao desfeita" end
            return nil,"Falha ao salvar"
        end
        if cmd=="reset" then
            if not panel.confirm("reset|"..k,"Retirar todos",tick) then return end
            local inv=table.clone(physical[k])
            for m in pairs(premium) do inv[m]=(inv[m] or 0)+installed(items,m) end
            if not commit(k,{},inv) then return nil,"Falha ao salvar" end
            undo[k]=nil
            for i=1,M.limit do sync(i) end
            return 1,"Layout limpo"
        end
        if cmd=="new" or cmd=="edit" then
            local i=tonumber(arg)
            local a
            if cmd=="new" then
                if i==17 or not catalog[i] then return end
                if premium[i] and installed(items,i)>=premium[i][3] then return nil,"Limite por imovel" end
                if i==29 and (s.upgrades.Computador or 0)==0 then return nil,"Gestao disponivel no celular" end
                if catalog[i][4] and slot(items,catalog[i][4]) then return nil,"Ja instalado" end
                if count(items)>=M.limit then return nil,"Limite de 16 pecas" end
                local why
                a,why=initial(k,i)
                if not a then a=front(i,0,0) end
                if not a then return nil,why end
                i=1
                while items[i] do i+=1 end
                if i>M.limit then return nil,"Limite de 16 pecas" end
            else
                if not items[i] then return nil,"Peca indisponivel" end
                a=table.clone(items[i])
            end
            local ok,why=fits(k,a)
            draft={i=i,a=a,base=(a.h+180)%360,hidden=not ok}
            draft.world={gap=wall[a.model] and 0.05 or 0,turn=wall[a.model] and 0 or a.h,height=0,keys={}}
            panel.ask=nil
            d.category=nil
            sync(i)
            return 1,"Guarde o celular para editar"
        end
        if not draft then return end
        if cmd=="inspect" then
            draft.inspect=tick+3600
            return 1,"Guarde o celular. Reabra o Firma."
        end
        draft.inspect=nil
        local i,a=draft.i,table.clone(draft.a)
        local upgrade=equipment(a)
        if cmd=="save" and not draft.adjusted then
            return nil,"Ajuste a posicao primeiro"
        end
        if cmd=="sell" and (not items[i] or not premium[a.model]) then return nil,"Sem valor de revenda" end
        if cmd=="save" or cmd=="delete" or cmd=="sell" then
            if s.busy then return nil,"Aguarde o pagamento" end
            local updated=table.clone(items)
            if cmd~="save" then
                if not draft.confirmed and not panel.confirm(cmd.."|"..k.."|"..i,cmd=="sell" and "Vender peca" or "Remover peca",tick) then return end
                updated[i]=nil
            else
                local ok,why=fits(k,a)
                if not ok then return nil,why end
                if blocked(items,i,a) then return nil,"Espaco ocupado" end
                updated[i]=a
            end
            local item=premium[a.model]
            if item then
                local before=physical[k]
                local inv=table.clone(before)
                local amount=0
                if cmd=="sell" then amount=-math.floor(item[2]/2)
                elseif cmd=="delete" then inv[a.model]=(inv[a.model] or 0)+1
                elseif not items[i] then
                    if (inv[a.model] or 0)>0 then inv[a.model]-=1
                    else amount=item[2] end
                end
                if amount>0 and not draft.confirmed and not panel.confirm("buy|"..k.."|"..a.model,"Usar caixa $"..amount,tick) then return end
                if amount~=0 and not biz.roomTrade then return nil,"Caixa indisponivel" end
                if amount>0 and (s.cash or 0)<amount then return nil,"Saldo insuficiente no caixa da boca" end
                if not commit(k,updated,inv) then return nil,"Falha ao salvar" end
                undo[k]=nil
                if amount~=0 then
                    local ok,msg=biz.roomTrade(s,amount,catalog[a.model][1])
                    if not ok then
                        if not commit(k,items,before) then bad[k]=true end
                        undo[k]=nil
                        return nil,msg or "Falha no caixa"
                    end
                end
                cancel()
                sound()
                return 1,cmd=="sell" and "Revenda +$"..(-amount) or cmd=="delete" and "Guardado" or "Peca instalada"
            end
            if cmd=="save" and upgrade and (s.upgrades[upgrade] or 0)==0 then
                if pending then return nil,"Aguarde o pagamento" end
                local price=biz.cost(k,upgrade)
                if not price then return nil,"Equipamento indisponivel" end
                local key=string.format(upgrade.."|%s|%d|%.3f|%.3f|%.3f|%d",k,price,a.x,a.y,a.z,a.h)
                if not draft.confirmed and not panel.confirm(key,"Instalar $"..price,tick) then return end
                if not commit(k,updated) then return nil,"Falha ao salvar" end
                pending={before=items,staged=updated,state=s,k=k,key=upgrade,slot=i}
                cancel()
                local ok,msg=biz.act(k,"upgrade",upgrade)
                settle()
                return ok and 1 or nil,msg
            end
            if not commit(k,updated) then return nil,"Falha ao salvar" end
            cancel()
            sound()
            return 1,cmd=="save" and "Peca salva" or "Peca removida"
        elseif a.model==CAMERA and cmd=="front" then
            a=initial(k,CAMERA)
            if not a then return nil,"Vire para uma parede perto" end
            draft.base=(a.h+180)%360
        elseif a.model==CAMERA and cmd=="height" then
            a.z+=tonumber(arg)*0.1
        elseif a.model==CAMERA and cmd=="move" then
            local r=math.rad(draft.base+tonumber(arg))
            a.x-=0.05*math.sin(r)
            a.y+=0.05*math.cos(r)
        elseif a.model==CAMERA and cmd~="turn" then return
        elseif cmd=="step" then stride=stride==0.25 and 0.05 or stride==0.05 and 0.5 or 0.25;return
        elseif cmd=="turn" then a.h=(a.h+tonumber(arg))%360
        elseif cmd=="height" then a.z+=tonumber(arg)*stride
        elseif cmd=="move" then
            local r=math.rad(draft.base+tonumber(arg))
            a.x-=stride*math.sin(r)
            a.y+=stride*math.cos(r)
        elseif cmd=="wall" and wall[a.model] then
            a=snapWall(k,a)
            if not a then return nil,"Vire para uma parede perto" end
            draft.base=(a.h+180)%360
        elseif cmd=="floor" then
            local p=player()
            if not p then return nil,"Posicao indisponivel" end
            a.z=floorAt(a.x,a.y,p.z-1)+(wall[a.model] or 0)
        elseif cmd=="front" then
            a=initial(k,a.model)
            if a then draft.base=(a.h+180)%360 end
        end
        local ok,why=fits(k,a)
        if not ok then return nil,why end
        do
            draft.adjusted=true
            panel.ask=nil
        end
        draft.a=a
        sync(i)
    end
    function d.worldStep(tick,down,ready)
        if not d.world() then return end
        local w=draft.world
        local s=active and biz.get(active)
        if not s or not s.inside or not anchors[active] then cancel();return "Edicao cancelada" end
        if not ready then
            if w.started then cancel();return "Edicao cancelada" end
            return "Guarde o celular para editar"
        end
        w.started=true
        local function press(key)
            local held=down(key)==true
            local old=w.keys[key]
            w.keys[key]=held
            return held and old==false
        end
        if press(27) then cancel();return "Edicao cancelada" end
        local enter,remove,sell=press(13),press(46),press(88)
        local function apply(cmd,confirmed)
            draft.confirmed=confirmed
            local ok,msg=d.act(active,cmd,nil,tick)
            if draft then
                draft.confirmed=nil
                if not ok and msg=="Falha ao salvar" then
                    w.failed=cmd
                    return "Falha ao salvar | Enter: tentar novamente | Esc: cancelar"
                end
            end
            return msg
        end
        if w.failed then
            if not enter then return "Falha ao salvar | Enter: tentar novamente | Esc: cancelar" end
            local retry=w.failed
            w.failed=nil
            return apply(retry,true)
        end
        local exists=load(active)[draft.i]~=nil
        local upgrade=equipment(draft.a)
        local item=premium[draft.a.model]
        local price=upgrade and biz.cost(active,upgrade) or item and not exists and (physical[active][draft.a.model] or 0)==0 and item[2]
        if w.confirm and tick>w.deadline then w.confirm=nil end
        if w.confirm then
            if (w.confirm=="save" and enter) or (w.confirm=="delete" and remove) or (w.confirm=="sell" and sell) then
                local cmd=w.confirm
                w.confirm=nil
                return apply(cmd,true)
            end
            return w.prompt
        end
        if sell and exists and item then
            w.confirm,w.deadline,w.prompt="sell",tick+135,"X: vender por $"..math.floor(item[2]/2).." | Esc: cancelar"
            return w.prompt
        end
        if remove and exists then
            w.confirm,w.deadline,w.prompt="delete",tick+135,"Del: guardar | Esc: cancelar"
            return w.prompt
        end
        local function delta(up,dn)
            return (press(up) and 1 or 0)-(press(dn) and 1 or 0)
        end
        local mounted=wall[draft.a.model]~=nil
        w.height=math.clamp(w.height+0.1*delta(38,40),mounted and -1 or 0,1.5)
        w.turn=(w.turn+15*delta(37,39))%360
        w.gap=math.clamp(w.gap+0.05*delta(33,34),mounted and 0.01 or 0,mounted and 0.5 or 1.5)
        local aimed=wallRay(active,draft.a,0,w)
        draft.hidden=not aimed
        if not aimed then
            sync(draft.i)
            return (mounted and "Mire numa parede" or "Mire no piso").." | Esc: cancelar"..(exists and (item and " | Del: guardar | X: vender" or " | Del: guardar") or "")
        end
        if blocked(load(active),draft.i,aimed) then
            draft.hidden=true
            sync(draft.i)
            return "Espaco ocupado | Esc: cancelar"
        end
        draft.a,draft.adjusted=aimed,true
        sync(draft.i)
        if enter then
            if price then
                w.confirm,w.deadline,w.prompt="save",tick+135,(item and "Enter: usar caixa $" or "Enter: confirmar $")..price.." | Esc: cancelar"
                return w.prompt
            end
            return apply("save",false)
        end
        return "Mouse: mirar | Setas: altura/giro | PgUp/Dn: recuo | Enter: "..(price and "$"..price or "salvar").." | Esc: cancelar"..(exists and (item and " | Del: guardar | X: vender" or " | Del: guardar") or "")
    end
    function d.build(k,add)
        local s=biz.get(k)
        local items=load(k)
        if bad[k] then return "Dados protegidos","","Leitura falhou","" end
        if not s or not s.inside then
            for i,obj in ipairs(catalog) do
                if i~=17 and i<24 and not obj[4] then add(obj[1],sizes[i].." cm") end
            end
            return "Catalogo","22 pecas","Entre na boca para editar",""
        end
        if active~=k then return "Decoracao","","Carregando imovel","" end
        if unpaid(items,s) then
            return "Equipamento","","Pagamento",pending and "Aguarde" or "Verificar"
        end
        if draft then
            local a=draft.a
            if a.model==CAMERA then
                local price=biz.cost(k,"Cameras")
                add("Mirar na parede","Reposicionar","decor|front")
                add("Subir","10 cm","decor|height|1")
                add("Descer","10 cm","decor|height|-1")
                add("Esquerda","5 cm","decor|move|90")
                add("Direita","5 cm","decor|move|-90")
                add("Afastar da parede","5 cm","decor|move|180")
                add("Aproximar da parede","5 cm","decor|move|0")
                add("Girar esquerda","15 graus","decor|turn|15")
                add("Girar direita","15 graus","decor|turn|-15")
                add("Ver sem celular","Pausar","decor|inspect")
                if draft.adjusted then
                    add(price and "Comprar e instalar" or "Salvar posicao",price and "$"..price or "Gratis","decor|save")
                else
                    add("Ajuste antes de salvar","")
                end
                if items[draft.i] then add("Guardar camera","Sem bonus","decor|delete") end
                add("Cancelar","<","decor|cancel")
                local projected=math.min(100,s.security+(biz.cameraInstalled(k) and 0 or 12))
                return "Camera","Previa","Seguranca",s.security.."% > "..projected.."%"
            end
            local cm=math.floor(stride*100).." cm"
            local key=equipment(a)
            local cost=key and biz.cost(k,key) or premium[a.model] and not items[draft.i] and (physical[k][a.model] or 0)==0 and premium[a.model][2]
            add(cost and "Comprar e instalar" or "Salvar posicao",cost and "$"..cost or "Enter","decor|save")
            add("Ver sem celular",draft.inspect and "Feche agora" or "Pausar","decor|inspect")
            add("Trazer para frente","Enter","decor|front")
            if wall[a.model] then add("Encostar na parede","Enter","decor|wall") end
            add("Girar direita","15 graus","decor|turn|-15")
            add("Girar esquerda","15 graus","decor|turn|15")
            add("Avancar",cm,"decor|move|0")
            add("Recuar",cm,"decor|move|180")
            add("Esquerda",cm,"decor|move|90")
            add("Direita",cm,"decor|move|-90")
            add("Subir",cm,"decor|height|1")
            add("Descer",cm,"decor|height|-1")
            add("Passo",cm,"decor|step")
            add(wall[a.model] and "Altura padrao" or "Alinhar ao piso","Enter","decor|floor")
            if items[draft.i] then
                add("Remover peca","Enter","decor|delete")
                if premium[a.model] then add("Vender peca","$"..math.floor(premium[a.model][2]/2),"decor|sell") end
            end
            add("Cancelar","<","decor|cancel")
            if draft.inspect then return "Guarde o celular","","Reabra o Firma para editar","" end
            return catalog[a.model][1],"Previa","Passo "..cm,a.h.." graus"
        elseif d.category==7 then
            for m=CAMERA,#catalog do
                local key=catalog[m][4]
                if m==29 or m==30 then continue end
                local spec=premium[m]
                local done=key and slot(items,key) or spec and installed(items,m)>=spec[3]
                local price=key and biz.cost(k,key) or spec and (physical[k][m] or 0)==0 and spec[2]
                local value=done and "Instalado" or price and (spec and "Caixa $" or "$")..price or "Gratis"
                add(catalog[m][1],value,not done and "decor|auto|"..m or nil)
            end
            return "Instalacao automatica",count(items).."/16","Perto da parede","Enter confirma"
        elseif d.category==6 then
            for m=32,#catalog do
                local spec=premium[m]
                local n=installed(items,m)
                local can=n<spec[3] and count(items)<M.limit
                local stock=physical[k][m] or 0
                add(catalog[m][1],can and (stock>0 and "Guardado x"..stock or "$"..spec[2]) or "Limite",can and (panel.personal and panel.personal.auto() and "decor|auto|" or "decor|new|")..m or nil)
                add(spec[4],n.."/"..spec[3])
            end
            return "Instalacoes","Caixa $"..s.cash,"Del: guardar | X: revender","50%"
        elseif d.category==5 then
            for i=CAMERA,31 do
                local obj=catalog[i]
                if (i==29 or i==30) and (s.upgrades[obj[4]] or 0)==0 then continue end
                local idx=slot(items,obj[4])
                local price=biz.cost(k,obj[4])
                if idx then add(obj[1],"Editar","decor|edit|"..idx)
                elseif count(items)>=M.limit then add(obj[1],"Sem espaco")
                else add(obj[1],price and "$"..price or "Instalar",(panel.personal and panel.personal.auto() and "decor|auto|" or "decor|new|")..i) end
            end
            return "Equipamentos",count(items).."/16",panel.personal and panel.personal.auto() and "Enter: automatico" or "Enter: posicionar",""
        elseif d.category then
            for i,obj in ipairs(catalog) do
                if i~=3 and obj[3]==d.category then add(obj[1],sizes[i],(panel.personal and panel.personal.auto() and "decor|auto|" or "decor|new|")..i) end
            end
            return categories[d.category],"cm",d.category==4 and "Largura x altura" or "Largura x fundo",panel.personal and panel.personal.auto() and "Enter: automatico" or "Enter: previa"
        end
        for model=44,45 do
            local placed
            for i,a in pairs(items) do if a.model==model then placed=i;break end end
            local label=placed and "Editar" or (physical[k][model] or 0)>0 and "Guardada" or "Caixa $"..premium[model][2]
            add(catalog[model][1],label,placed and "decor|edit|"..placed or (panel.personal and panel.personal.auto() and "decor|auto|" or "decor|new|")..model)
        end
        add("Instalacoes","14 tipos","decor|category|6")
        add("Instalar automaticamente","Escolher peca","decor|category|7")
        add("Equipamentos","Gerenciar","decor|category|5")
        if count(items)<M.limit then
            for i,group in ipairs(categories) do add(group,({"6 pecas","6 pecas","6 pecas","3 pecas"})[i],"decor|category|"..i) end
        end
        for i=1,M.limit do
            local a=items[i]
            if a then add(i.." "..catalog[a.model][1],"Editar","decor|edit|"..i) end
        end
        if undo[k] then add("Desfazer","Ultima","decor|undo") end
        if next(items) then add("Retirar tudo","Confirmar","decor|reset") end
        return "Decoracao",count(items).."/16","Escolha uma categoria",""
    end
    return d
end
return M
