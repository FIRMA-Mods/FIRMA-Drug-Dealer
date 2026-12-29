-- Only a verified customer at a confirmed sales post can request one counter sale.
-- The business layer owns the actual inventory and cash transaction.
local M={settings={arrival=180,interval=1300,stay=1100,range=45}}
local clients={"13bb5f7616899f6d","2a183feb65e84a8c","6f4a92e77592f563","2d0764b63ae0cb7e"}
local suppliers={"cb497456903293de","f77e3d519688c722","d224e0da84676162"}
local cachedStock,cachedTotal
local function stock(panel,k)
    for _,row in ipairs(panel.homes or {}) do
        if row[1]~=k then continue end
        local text=row[14]
        if text==cachedStock then return cachedTotal end
        if not text or text=="" then return end
        local total=0
        for v in tostring(text):gmatch("[^,]+") do total+=math.max(0,tonumber(v) or 0) end
        cachedStock,cachedTotal=text,total
        return total
    end
end
local function d2(a,b)
    return (a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2
end
local function recipient(slots,kind,serial)
    local best,index,score=nil,nil,-1
    for i=1,9 do
        local j=(i-1+serial)%9+1
        local a=slots[j]
        if not a or not a.pos or a.roam or (a.mode or 0)~=0 then continue end
        local priorities=kind=="supplier" and {Motorista=5,Embalador=4,Gerente=3,Vendedor=2,Seguranca=1}
            or {Vendedor=4,Gerente=3,Motorista=2,Seguranca=1}
        local weight=priorities[a.role] or 0
        -- Send visitors to a working assistant, never to a guard or a personal escort.
        if weight>1 and weight>score then best,index,score=a,j,weight end
    end
    return best,index
end
function M.new(host,biz,panel)
    local api,cfg={},M.settings
    local current,pending,live,lastStock,lastSales,ready,attempt,serial=nil,{},nil,nil,nil,0,0,0
    -- The native helper owns one visitor. Keep subsequent arrivals virtual until that post is free.
    local line,nextArrival,daytime,showLine={},0,true,false
    local complaints={}
    local function queue(tick)
        if #line>=3 or (#line>0 and tick-line[#line]<150) then return end
        table.insert(line,tick)
    end
    function api.waiting() return #line end
    local function native(...)
        local ok,x,y,z=pcall(host.native.call,...)
        if ok then return x,y,z end
    end
    -- Roadside vignette for a waiting customer. Ownership comes exclusively
    -- from VISE's tracked request, never from the nearest matching entity.
    local arrival,carAfter=nil,0
    local deferred,entryAfter=nil,0
    local function valid(h)
        if type(h)~="string" or #h~=16 then return false end
        local ok,v=pcall(host.native.handle_valid,h)
        return ok and v==true
    end
    local function belongs(a)
        return valid(a.h) and tostring(native("ENTITY::GET_ENTITY_MODEL","h->u64",a.h)):lower():gsub("^0x","")==a.model
    end
    local function poll(a)
        if not a.id then return end
        local state,h=native("VISE::_CREATE_RESULT","u32->i32,h",a.id)
        if state==1 then return end
        native("VISE::_CREATE_RELEASE","u32->",a.id)
        a.id=nil
        if state==2 then a.h=h end
    end
    local function dismiss(unload)
        local scene=arrival
        if not scene then return end
        scene.aborted=true
        for _,a in ipairs({scene.person,scene.car}) do
            poll(a)
            if a.id and unload then native("VISE::_CREATE_RELEASE","u32->",a.id);a.id=nil end
            if belongs(a) then
                native("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(a.h))
            end
            a.h=nil
        end
        if not scene.person.id and not scene.car.id then arrival=nil end
    end
    local function releasePed(a,unload)
        poll(a)
        if a.id and not unload then deferred=a;return end
        if a.id then native("VISE::_CREATE_RELEASE","u32->",a.id);a.id=nil end
        if belongs(a) then native("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(a.h)) end
        if deferred==a then deferred=nil end
        a.h=nil
    end
    function api.drain()
        if deferred then releasePed(deferred,false) end
        if arrival and arrival.aborted then dismiss(false) end
    end
    if host.on_unload then pcall(host.on_unload,function()
        dismiss(true)
        if deferred then releasePed(deferred,true) end
        if live and live.tracked then releasePed(live,true) end
    end) end
    local function safeOutside()
        if not host.gameui or not host.gameui.mission_flag then return end
        local ok,busy=pcall(host.gameui.mission_flag)
        if not ok or busy~=false then return end
        local me=native("PLAYER::PLAYER_PED_ID","->h")
        if valid(me) and native("ENTITY::IS_ENTITY_DEAD","h->b",me)==false
            and native("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",me)==0
            and native("CAMERA::IS_SCREEN_FADED_OUT","->b")==false then return me end
    end
    local function arrive(tick,home,player,model)
        if arrival or tick<carAfter or not host.mm3_64 or not host.native.resolve then return end
        carAfter=tick+600
        for _,n in ipairs({"_CREATE_RESULT","_CREATE_RELEASE","_CREATE_PED_TRACKED","_CREATE_VEHICLE_TRACKED"}) do
            local ok,result=pcall(host.native.resolve,"VISE::"..n)
            if not ok or not result then return end
        end
        local me=safeOutside()
        if not me then return end
        local ok,hash=pcall(host.mm3_64,"caracara4x4")
        if not ok or type(hash)~="string" then return end
        local entry=home.door or home.at
        for i=0,7 do
            local angle=i*math.pi/4
            local tx,ty=entry[1]+12*math.cos(angle),entry[2]+12*math.sin(angle)
            local x,y,z=native("PATH::_FIND_CLOSEST_NAVMESH_POINT","v3,f32,i32->v3",tx,ty,entry[3],3,3)
            if not z or math.abs(z-entry[3])>2 or (x-tx)^2+(y-ty)^2>4 or d2({x,y,z},player)<8^2 then continue end
            if native("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,z+1)~=0
                or native("PATH::IS_POINT_ON_ROAD","v3->b",x,y,z)~=false
                or native("MISC::IS_POSITION_OCCUPIED","v3,f32,b,b,b,b,b,h,b->b",x,y,z+1.5,3.8,false,true,true,true,true,me,false)~=false then continue end
            local h=math.atan2(x-entry[1],entry[2]-y)
            local id=native("VISE::_CREATE_VEHICLE_TRACKED","u64,v3,f32->u32",hash,x,y,z+0.4,h)
            if type(id)=="number" and id>0 then
                arrival={start=tick,car={id=id,model=hash:lower():gsub("^0x","")},person={model=model},
                    at={x,y,z},heading=h,entry=entry}
                carAfter=tick+5400
            end
            break
        end
    end
    local function advance(tick,player)
        local a=arrival
        if not a or tick%6~=0 then return end
        local me=safeOutside()
        if a.aborted or not me or tick-a.start>1050 or d2(a.at,player)<4^2 then dismiss(false);return end
        local car,person=a.car,a.person
        poll(car)
        if car.id then return end
        if not belongs(car) then dismiss(false);return end
        local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",car.h,false)
        local speed=native("ENTITY::GET_ENTITY_SPEED","h->f32",car.h)
        if not z or d2({x,y,z},a.at)>2.5^2 or not speed or speed>0.3
            or native("VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS","h->i32",car.h)~=0 then dismiss(false);return end
        local driver=native("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32,b->h",car.h,-1,false)
        local empty=driver==string.rep("\0",16)
        if not empty and (not person.h or driver~=person.h) then dismiss(false);return end
        if not person.id and not person.h then
            local px,py=x-2.2*math.cos(a.heading),y-2.2*math.sin(a.heading)
            if native("MISC::IS_POSITION_OCCUPIED","v3,f32,b,b,b,b,b,h,b->b",px,py,z+0.7,0.8,true,true,true,true,true,car.h,false)~=false then dismiss(false);return end
            local id=native("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32","0x"..person.model,px,py,a.at[3]+0.98,a.heading)
            if type(id)~="number" or id<=0 then dismiss(false);return end
            person.id=id
            return
        end
        poll(person)
        if person.id then return end
        if not belongs(person) or native("ENTITY::IS_ENTITY_DEAD","h->b",person.h)~=false then dismiss(false);return end
        if not a.seat then
            if not empty then dismiss(false);return end
            native("PED::SET_PED_INTO_VEHICLE","h,h,i32->",person.h,car.h,-1)
            a.seat=tick
        elseif not a.exit then
            if tick-a.seat>120 then dismiss(false);return end
            if not empty and tick-a.seat>=36 then
                native("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",person.h,0,0)
                a.exit=tick
            end
        elseif empty and not a.walk and native("PED::IS_PED_ON_FOOT","h->b",person.h)==true then
            local door=a.entry
            native("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",person.h,
                (door[1]+x)*0.5,(door[2]+y)*0.5,a.at[3],3,1.6,4,false)
            a.walk=true
        end
    end
    -- The helper owns 52 props. Legacy scripts use 0..31, decor uses 32..47.
    -- Reserve the final four only while the corresponding placed equipment exists.
    local display,inspection={},nil
    local function prop(slot,model,a,lateral,z,tick)
        local prev=display[slot]
        if not model or not a then
            if prev then host.log("drug_dealer: PROP D "..slot);display[slot]=nil end
            return
        end
        local r=math.rad(a.h or 0)
        local cmd=string.format("drug_dealer: PROP S %d %s %.3f %.3f %.3f %d",slot,model,
            a.x+lateral*math.cos(r),a.y+lateral*math.sin(r),a.z+z,math.floor(a.h or 0)%360)
        if prev and prev.cmd~=cmd then host.log("drug_dealer: PROP D "..slot) end
        if not prev or prev.cmd~=cmd or tick>=prev.refresh then
            host.log(cmd)
            display[slot]={cmd=cmd,refresh=tick+225}
        end
    end
    local displayBench,displaySign,requestedStage
    local bounds={}
    local function dimensions(model)
        if bounds[model] then return bounds[model] end
        local lo,hi=buffer.create(32),buffer.create(32)
        native("MISC::GET_MODEL_DIMENSIONS","u64,buf,buf->","0x"..model,lo,hi)
        for _,stride in {4,8} do
            local x,y,z=buffer.readf32(lo,0),buffer.readf32(lo,stride),buffer.readf32(lo,2*stride)
            local w,d,t=buffer.readf32(hi,0),buffer.readf32(hi,stride),buffer.readf32(hi,2*stride)
            if w-x>0.1 and w-x<2 and d-y>0.1 and d-y<2 and t-z>0.1 and t-z<2.5 then
                bounds[model]={x=(w+x)/2,y=(d+y)/2,top=t,bottom=z,width=w-x,depth=d-y}
                return bounds[model]
            end
        end
    end
    local boxModel="734c2a82f359b552"
    local requested=false
    local function releaseStage()
        if requestedStage then
            native("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->","0x"..requestedStage)
            requestedStage=nil
        end
    end
    local function release()
        if requested then native("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->","0x"..boxModel) end
        requested=false
    end
    local function boxes(a,qty,capacity,tick,racks,spare)
        if racks and #racks>0 then a=racks[1] else racks={a} end
        local rack=a and qty and qty>0 and dimensions("e737130a61f02705")
        local box=rack and dimensions(boxModel)
        if rack and not box and not requested then
            requested=true
            native("STREAMING::REQUEST_MODEL","u64->","0x"..boxModel)
        elseif not rack or box then release() end
        -- Never guess the height of an unloaded shelf or place a row beyond its edges.
        local n,cols=0,0
        if rack and box then
            cols=math.max(0,math.floor((rack.width+0.02)/(box.width+0.02)))
            local rows=math.max(0,math.floor((rack.depth+0.02)/(box.depth+0.02)))
            local limit=math.min(cols*rows*#racks,spare and 3 or 4)
            n=math.min(limit,math.ceil(qty*limit/capacity))
        end
        for i=1,(spare and 3 or 4) do
            if i>n then prop(47+i,nil);continue end
            -- Share the four available prop handles across installed racks.
            local ix=(i-1)%#racks+1
            local a=racks[ix]
            local j=math.floor((i-1)/#racks)
            local per=math.floor((n-ix)/#racks)+1
            local row=math.floor(j/cols)
            local count=math.min(per-row*cols,cols)
            local dx=rack.x-box.x+(j%cols-(count-1)/2)*(box.width+0.02)
            local dy=rack.y-box.y+(row-(math.ceil(per/cols)-1)/2)*(box.depth+0.02)
            local r=math.rad(a.h or 0)
            local anchor={x=a.x+dx*math.cos(r)-dy*math.sin(r),y=a.y+dx*math.sin(r)+dy*math.cos(r),z=a.z,h=a.h}
            prop(47+i,boxModel,anchor,0,rack.top-box.bottom,tick)
        end
    end
    local function grouped(n)
        local reversed=string.reverse(tostring(math.floor(n)))
        return string.reverse((reversed:gsub("(%d%d%d)","%1.")):gsub("%.$",""))
    end
    -- The safe has a closed, opaque door. Show the stored bills in a cutaway
    -- next to the player rather than placing money on top of the furniture.
    function api.shelfKey()
        return inspection and inspection.shelf
    end
    local held,confirm,feedback=false,nil,nil
    function api.safeStep(tick,blocked,down)
        local pressed=down(117)
        local edge=pressed and not held
        held=pressed
        local v=inspection
        if blocked or not v or not v.safe then confirm,feedback=nil,nil;return false end
        if feedback and (tick>=feedback.untilTick or feedback.k~=v.safe) then feedback=nil end
        local function tell(msg)
            confirm=nil
            feedback={k=v.safe,msg=msg,untilTick=tick+135}
        end
        if confirm and (tick>=confirm.untilTick or confirm.k~=v.safe or down(8) or down(27)) then confirm=nil end
        if confirm and confirm.amount~=v.cash then tell("Saldo mudou. Confira");return true end
        if not edge then return confirm~=nil end
        if v.cash<1 then tell("Caixa vazio");return true end
        if not confirm then
            feedback=nil
            confirm={k=v.safe,amount=v.cash,untilTick=tick+210}
        else
            local _,msg=biz.act(v.safe,"collect",confirm.amount)
            tell(msg or "Verifique o caixa")
        end
        return true
    end
    function api.hud()
        local view,ui=inspection,host.ui
        if (not view and not showLine and not displayBench and not displaySign) or not ui or not ui.viewport_size then return end
        local sw,sh=ui.viewport_size()
        if sw<400 or sh<240 then return end
        local scale=math.clamp(sh/900,0.85,1.6)
        local left,top=sw-322*scale,sh*0.68
        local function rect(x,y,w,h,r,g,b,a,round)
            ui.draw_rect(left+x*scale,top+y*scale,w*scale,h*scale,r,g,b,a,(round or 0)*scale)
        end
        local function label(x,y,msg,size,dim)
            local v=dim and 0.72 or 1
            if panel.tr then msg=panel.tr(msg) end
            if ui.draw_text_px and ui.draw_text_px(left+x*scale,top+y*scale,msg,size*scale,v,v,1,1,1,0) then return end
            ui.draw_text(left+x*scale,top+y*scale,msg,v,v,1,1)
        end
        local function overlay(at,h,txt,pct)
            local bx,by=buffer.create(16),buffer.create(16)
            if native("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD","v3,buf,buf->b",at.x,at.y,at.z+h,bx,by)~=true then return end
            local x,y=buffer.readf32(bx,0)*sw,buffer.readf32(by,0)*sh
            if not (x>124*scale and x<sw-124*scale and y>55*scale and y<sh-40*scale) then return end
            if (view or showLine) and x>left-125*scale and y>top-90*scale then return end
            local ox,oy=left,top
            left,top=x-118*scale,y-19*scale
            rect(0,0,236,pct and 42 or 30,0.02,0.06,0.09,0.91,5)
            label(9,6,txt:sub(1,27),14,false)
            if pct then
                rect(9,30,218,5,0.15,0.23,0.28,1,2)
                if pct>0 then rect(9,30,218*math.clamp(pct/100,0,1),5,0.21,0.9,0.64,1,2) end
            end
            left,top=ox,oy
        end
        if displaySign then overlay(displaySign.at,0,displaySign.name) end
        if displayBench then
            local q=displayBench.batch
            overlay(displayBench.at,1.2,q.drug.." "..q.stage.." "..q.pct.."%",q.pct)
        end
        -- The closed safe is opaque. Project the cash tray onto its front
        -- while inspecting it, instead of spawning loose props above the safe.
        if view and view.safe and view.anchor and view.bundles>0 then
            local a=view.anchor
            local bx,by=buffer.create(16),buffer.create(16)
            if native("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD","v3,buf,buf->b",a.x,a.y,a.z+0.45,bx,by)==true then
                local x,y=buffer.readf32(bx,0)*sw,buffer.readf32(by,0)*sh
                if x>54*scale and x<sw-54*scale and y>48*scale and y<sh-48*scale and (x<left-55*scale or y<top-100*scale) then
                    local ox,oy=left,top
                    left,top=x-49*scale,y-35*scale
                    rect(0,0,98,70,0.02,0.04,0.06,0.80,4)
                    for j=0,view.bundles-1 do
                        local u,v=6+(j%4)*22,52-math.floor(j/4)*15
                        rect(u,v,20,12,0.27,0.62,0.38,1,1)
                        rect(u+2,v+2,16,8,0.11,0.33,0.21,1,1)
                        rect(u+9,v,3,12,0.93,0.82,0.49,1)
                    end
                    left,top=ox,oy
                end
            end
        end
        if showLine then
            rect(0,-47,288,38,0.04,0.06,0.09,0.9,8)
            label(16,-37,live and "Atendendo" or "Aguardando",15,false)
            label(170,-37,"Na fila   "..#line.." / 3",14,true)
        end
        if not view then return end
        rect(0,0,288,110,0.04,0.06,0.09,0.93,10)
        label(16,11,view.safe and (confirm and "[F6] Confirmar   [Back] Cancelar" or "COFRE   [F6] Sacar tudo") or "ESTOQUE   [F6] Abrir",15,false)
        label(16,31,view.amount,19,false)
        rect(16,64,256,31,0.1,0.14,0.17,1,4)
        if view.safe then
            if feedback then label(23,70,feedback.msg,14,false);return end
            for j=0,view.bundles-1 do
                local x,y=21+(j%8)*31,80-math.floor(j/8)*12
                rect(x,y,27,10,0.35,0.7,0.47,1,1)
                rect(x+2,y+1,23,7,0.16,0.44,0.29,1,1)
                rect(x+11,y,5,10,0.97,0.84,0.5,1)
            end
        else
            for j=0,19 do
                local amount=math.clamp(view.fill*20-j,0,1)
                rect(21+j*12.4,69,10,21,0.19,0.23,0.28,1,1)
                if amount>0 then rect(21+j*12.4,69,math.max(1,10*amount),21,0.33,0.84,0.74,1,1) end
            end
        end
    end
    local function worktop(tick,k,s,player,hidden)
        displaySign,displayBench=nil,nil
        if hidden or not s.inside or not biz.roomPosition then releaseStage();return end
        local sign=biz.roomPosition(k,"Placa",player)
        if sign and d2(player,{sign.x,sign.y,sign.z})<9^2 then displaySign={at=sign,name=s.name or k} end
        local items=biz.production and biz.production(k)
        if not items or #items==0 or not s.open then releaseStage();return end
        local bench=biz.roomPosition(k,"Bancada",player) or biz.roomPosition(k,"Embalagem",player)
        if not bench or d2(player,{bench.x,bench.y,bench.z+1})>7^2 then releaseStage();return end
        local q=items[math.floor(tick/270)%#items+1]
        displayBench={at=bench,batch=q}
        if q.stage=="Pausa" or q.stage=="Sem saldo" or q.stage=="Reposicao" then releaseStage();return end
        local model=q.pct<35 and "def3ce73c3797d54" or q.pct<78 and "6298ba34f77fa735" or "62345dc1b7f06d8e"
        local item=dimensions(model)
        if requestedStage~=model then releaseStage() end
        if not item and not requestedStage then
            native("STREAMING::REQUEST_MODEL","u64->","0x"..model)
            requestedStage=model
        end
        local desk=dimensions(bench.model==36 and "18f6d98900c908a5" or "25d23b111e4a4a28")
        if not desk or not item or item.width>desk.width or item.depth>desk.depth then return end
        local h=math.rad(bench.h)
        local dx,dy=desk.x-item.x,desk.y-item.y
        local at={x=bench.x+dx*math.cos(h)-dy*math.sin(h),y=bench.y+dy*math.cos(h)+dx*math.sin(h),z=bench.z,h=bench.h}
        prop(51,model,at,0,desk.top-item.bottom,tick)
        releaseStage()
        return true
    end
    local function dress(tick,k,s,qty,player,blocked,editing)
        inspection=nil
        if not biz.equipmentPosition or not biz.equipmentInstalled then return end
        local safe=biz.equipmentInstalled(k,"Cofre") and biz.equipmentPosition(k,"Cofre")
        local shelf=biz.equipmentInstalled(k,"Estante") and biz.equipmentPosition(k,"Estante")
        local capacity=math.max(1,tonumber(s.capacity) or 10000)
        local spare=worktop(tick,k,s,player,blocked or editing)
        boxes(not editing and (shelf or (biz.roomPosition and biz.roomPosition(k,"IndustrialRack"))),qty,capacity,tick,not editing and biz.displayRacks and biz.displayRacks(k),spare)
        if blocked or s.inside==false then return end
        local function near(a)
            if not a or math.abs(a.z+0.98-player[3])>1.25 then return math.huge end
            return (a.x-player[1])^2+(a.y-player[2])^2
        end
        if biz.roomPosition then
            local safe2=biz.roomPosition(k,"IndustrialSafe",player)
            local shelf2=biz.roomPosition(k,"IndustrialRack",player)
            if near(safe2)<near(safe) then safe=safe2 end
            if near(shelf2)<near(shelf) then shelf=shelf2 end
        end
        local ds,db=near(safe),near(shelf)
        if math.min(ds,db)>1.8^2 then return end
        if ds<=db then
            local cash=math.max(0,tonumber(s.cash) or 0)
            inspection={safe=k,anchor=safe,cash=cash,amount="$ "..grouped(cash),bundles=math.min(16,math.ceil(cash/1000))}
        elseif shelf then
            inspection={shelf=k,amount=qty and grouped(qty).." / "..grouped(capacity).." un." or "Atualizando...",fill=math.clamp((qty or 0)/capacity,0,1)}
        end
    end
    local function stop()
        if not live then return end
        if live.tracked then releasePed(live,false) else host.log("drug_dealer: CUST v 0") end
        pcall(host.events.emit,"firma_post_keep","10")
        live.worker.serving=nil
        live=nil
    end
    function api.clear()
        confirm,feedback=nil,nil
        dismiss(false)
        stop()
        inspection,displayBench,displaySign=nil,nil,nil
        releaseStage()
        release()
        table.clear(line)
        nextArrival,showLine=0,false
        for i=48,51 do prop(i,nil) end
        current,pending,lastStock,lastSales,ready,attempt=nil,{},nil,nil,0,0
    end
    function api.request(k,kind)
        if k~=current or (kind~="customer" and kind~="supplier") then return false end
        pending[kind]=true
        return true
    end
    local function coords(h)
        if not valid(h) or native("ENTITY::IS_ENTITY_DEAD","h->b",h)~=false then return end
        local x,y,z=native("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
        if type(z)=="number" then return {x,y,z} end
    end
    local function cast(x,y,z,u,v,w,ignore)
        if not ignore then return end
        local id=native("0x5CE1AA79C886F927","v3,v3,i32,h,i32->i32",x,y,z,u,v,w,1,ignore,0)
        if not id then return end
        local hit,pos,norm=buffer.create(16),buffer.create(32),buffer.create(32)
        if native("0xAEF704E212175383","i32,buf,buf,buf,buf,b->i32",id,hit,pos,norm,buffer.create(32),false)~=2 then return end
        return buffer.readi32(hit,0)~=0,buffer.readf32(pos,8),buffer.readf32(norm,8)
    end
    local function spawnPoint(home,player,slots,a,obstacles,walked)
        local target=coords(a.handle) or a.pos
        local tx,ty,tz=target[1],target[2],target[3]
        local inside=native("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",tx,ty,tz)
        local forward=math.rad(a.pos[4] or 0)
        local fx,fy=-math.sin(forward),math.cos(forward)
        if a.confirmed and valid(a.handle) then
            local x,y=native("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",a.handle)
            if y and x*x+y*y>0.85 then fx,fy=x,y end
        end
        -- Match the native buyer's final 0.29 right / 0.73 ahead offset.
        local sx,sy=tx+0.73*fx+0.29*fy,ty+0.73*fy-0.29*fx
        local me=native("PLAYER::PLAYER_PED_ID","->h")
        local function clear(p,requireHit)
            local dx,dy=p[1]-sx,p[2]-sy
            local len=math.max(0.0001,dx*dx+dy*dy)
            local function intersects(x,y,z,r)
                if math.abs(z-tz)>1.85 then return false end
                local t=math.clamp(((x-sx)*dx+(y-sy)*dy)/len,0,1)
                return (sx+dx*t-x)^2+(sy+dy*t-y)^2<r*r
            end
            if intersects(player[1],player[2],player[3],0.75) then return false end
            for _,o in ipairs(obstacles or {}) do
                if intersects(o.x,o.y,o.z,o.radius+0.12) then return false end
            end
            for _,w in pairs(slots) do
                if w~=a and w.pos and intersects(w.pos[1],w.pos[2],w.pos[3],0.82) then return false end
            end
            local room=native("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",p[1],p[2],p[3])
            if room~=inside then return false end
            for _,height in ipairs({-0.52,0.22}) do
                local hit=cast(tx,ty,tz+height,p[1],p[2],p[3]+height,me)
                if hit or (requireHit and hit==nil) then return false end
            end
            return true
        end
        local function candidate(p)
            local d=d2(p,target)
            return d>=(attempt%4==0 and 1.18 or 1.85)^2 and d<=3.12^2 and d2(p,player)>=1.6^2 and math.abs(p[3]-tz)<0.55
                and (not home.door or d2(p,home.door)>=1.5^2)
                and (p[1]-tx)*fx+(p[2]-ty)*fy>=-0.15
        end
        local preference=biz.space and biz.space(home.k)
        local service=preference and preference.service
        if service and a.role=="Vendedor" and d2(service,target)>=0.8^2 and d2(service,target)<=1.7^2 and math.abs(service[3]-tz)<0.55
            and d2(service,player)>=1.3^2 and clear(service,false) then return service,"service" end
        local best,score
        for _,p in ipairs(walked or {}) do
            if candidate(p) then
                local dist=(p[1]-sx)^2+(p[2]-sy)^2
                if (not score or dist<score) and clear(p,false) then best,score=p,dist end
            end
        end
        if best then return best,"walked" end
        if inside==nil then return end
        -- Under 3.2 m the native helper uses its direct last-steps command.
        -- Rotate through short front approaches rather than following across rooms.
        local turn=math.rad(({0,30,-30,60,-60,80,-80})[(attempt-1)%7+1])
        local radius=attempt%4==0 and 1.48 or attempt%2==1 and 2.65 or 2.15
        local x=tx+radius*(fx*math.cos(turn)-fy*math.sin(turn))
        local y=ty+radius*(fy*math.cos(turn)+fx*math.sin(turn))
        local gx,gy,gz=native("PATH::_FIND_CLOSEST_NAVMESH_POINT","v3,f32,i32->v3",x,y,tz-0.45,1,3)
        if gz and (x-gx)^2+(y-gy)^2<0.65^2 then
            local p={gx,gy,gz+0.98}
            if candidate(p) and clear(p,false) and (inside~=0 or native("PATH::IS_POINT_ON_ROAD","v3->b",gx,gy,gz)==false) then return p end
        end
        local hit,floor,nz=cast(x,y,tz+0.35,x,y,tz-1.55,me)
        if not hit or nz<0.92 then return end
        local p={x,y,floor+0.98}
        if candidate(p) and clear(p,true) and (inside~=0 or native("PATH::IS_POINT_ON_ROAD","v3->b",x,y,floor)==false) then return p,"floor" end
    end
    local function closestAt(p)
        local out=buffer.create(16)
        if native("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",p[1],p[2],p[3],1.35,true,true,out,false,true,true,true)==true then
            return buffer.tostring(out)
        end
    end
    -- Try an actual entrance when the pavement and the sales post are
    -- streamed. Keep the checked indoor approach for locked/blocked doors.
    local function fromStreet(v,tick,home,player)
        local choice=biz.space and biz.space(home.k) or {}
        if not (choice.entry or home.door) or deferred or tick<entryAfter or not v.worker.confirmed or not valid(v.worker.handle)
            or not host.native.resolve or not biz.counterSale or not safeOutside() then return end
        for _,name in ipairs({"_CREATE_PED_TRACKED","_CREATE_RESULT","_CREATE_RELEASE"}) do
            local ok,found=pcall(host.native.resolve,"VISE::"..name)
            if not ok or not found then return end
        end
        local d=choice.entry or home.door
        local x,y=d[1]-home.at[1],d[2]-home.at[2]
        local len=math.sqrt(x*x+y*y)
        if d2(d,v.worker.pos)>16^2 then return end
        if choice.entry then x,y=d[1],d[2]
        elseif len<0.8 then return
        else x,y=d[1]+x/len*2.3,d[2]+y/len*2.3 end
        local me=native("PLAYER::PLAYER_PED_ID","->h")
        local hit,floor,nz=cast(x,y,d[3]+1.5,x,y,d[3]-2.1,me)
        if not hit or nz<0.92 or math.abs(floor+0.98-v.worker.pos[3])>1.25 then return end
        local pos={x,y,floor+0.98}
        if d2(player,pos)<2.1^2 or native("PATH::IS_POINT_ON_ROAD","v3->b",x,y,floor)~=false
            or native("MISC::IS_POSITION_OCCUPIED","v3,f32,b,b,b,b,b,h,b->b",x,y,pos[3],0.68,true,true,true,true,true,me,false)~=false then return end
        local id=native("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32","0x"..v.model,x,y,pos[3],math.atan2(x-v.worker.pos[1],v.worker.pos[2]-y))
        if type(id)~="number" or id<=0 then return end
        v.id,v.tracked,v.spawn=id,true,pos
        if choice.exit and d2(choice.exit,v.worker.pos)<16^2 and math.abs(choice.exit[3]-v.worker.pos[3])<=1.25 then v.leave=choice.exit end
        v.link=table.concat({10,current,v.model,pos[1],pos[2],pos[3]},"|")
        return true
    end
    local function goToPoint(v,target)
        local anchor=coords(v.worker.handle)
        if not anchor then return end
        local dx,dy=target[1]-anchor[1],target[2]-anchor[2]
        local fx,fy=native("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",v.worker.handle)
        if not fy then return end
        local bits=buffer.create(8)
        buffer.writef32(bits,0,dx*fy-dy*fx)
        buffer.writef32(bits,4,dx*fx+dy*fy)
        local cell=string.format("0x%08x%08x",buffer.readu32(bits,4),buffer.readu32(bits,0))
        local ok,result=pcall(host.native.call,"TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY","h,h,u64,u64,f32,i32,b->",v.h,v.worker.handle,cell,"0x0",1.1,7500,false)
        return ok and result~=false
    end
    local function moveVisitor(tick,v)
        if tick%6~=0 then return end
        poll(v)
        if v.id and tick-v.start<180 then return end
        local pos=belongs(v) and coords(v.h)
        if not pos or not safeOutside() or not v.worker.confirmed or not valid(v.worker.handle) then
            entryAfter=tick+2400;stop();ready=tick+60;return
        end
        if v.depart then
            local dest=v.leave or v.spawn
            if d2(pos,dest)<1.25^2 or tick>=v.depart+440 then stop();return end
            if not v.walking then
                if not goToPoint(v,dest) then stop();return end
                v.walking=true
            end
        elseif v.billed then
            v.depart=tick
        elseif tick-v.start>470 and not v.near then
            entryAfter=tick+3000
            stop()
            queue(tick)
            ready=tick+45
        elseif not v.nextWalk or tick>=v.nextWalk and not v.near then
            if not v.service or v.nextWalk or not goToPoint(v,v.service) then
                native("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",v.h,v.worker.handle,8500,1.0,1.2)
            end
            v.nextWalk=tick+180
        end
    end
    local function counter(tick,s,slots)
        if not biz.counterSale or not live or live.worker.role~="Vendedor" or live.billed or live.worker.serving~="customer" or tick%3~=0 then return end
        if not live.h then
            if live.tracked then return end
            if tick-live.start>360 then return end
            local h=closestAt(live.spawn)
            if not h or h==live.previous or not valid(h) or h==native("PLAYER::PLAYER_PED_ID","->h") then return end
            for _,w in pairs(slots) do if w.handle==h then return end end
            local at=coords(h)
            if not at or d2(at,live.spawn)>1.35^2 or not belongs({h=h,model=live.model}) then return end
            live.h=h
        end
        local customer=belongs(live) and coords(live.h)
        local vendor=live.worker.confirmed and coords(live.worker.handle)
        local ms=native("MISC::GET_GAME_TIMER","->i32")
        if not customer or not vendor or live.worker.handle==live.h or d2(customer,vendor)>1.8^2
            or math.abs(customer[3]-vendor[3])>0.7 or type(ms)~="number" then live.near=nil;return end
        if cast(customer[1],customer[2],customer[3],vendor[1],vendor[2],vendor[3],live.h) then
            live.near=nil
            return
        end
        if not live.near or ms<live.near or ms-live.sample>450 then live.near=ms end
        live.sample=ms
        if ms-live.near>=1000 then
            live.billed=true
            biz.counterSale(s,live)
        end
    end
    local nextDiag=0
    local function diagnostic(tick,reason,s,qty,walked)
        if tick<nextDiag then return end
        nextDiag=tick+600
        host.log(string.format("Firma visits %s: %s mode=%s stock=%s sellers=%s walked=%d",
            tostring(current),reason,tostring(s.mode),tostring(qty),tostring(s.count and s.count.Vendedor),#(walked or {})))
    end
    function api.step(tick,home,player,slots,obstacles,walked,blocked,siege,editing)
        if blocked or editing or siege then inspection,showLine,displayBench,displaySign=nil,false,nil,nil end
        local s=home and biz.get(home.k)
        if not s or (not s.open and not s.inside) or s.losing or not player
            or d2(home.at,player)>cfg.range^2 then
            if current then api.clear() end
            return
        end
        local sales=s.totalSales or 0
        local selling=(s.mode=="Vendas" or s.mode=="Mista") and s.count and (s.count.Vendedor or 0)>0
        if current~=home.k then
            api.clear()
            current,ready,lastSales=home.k,tick+cfg.arrival,sales
        end
        local paused=siege or editing or s.zone=="war" or (s.outage or 0)>0 or (s.policeRaid or 0)>0
        local idle=paused or not s.open or not next(slots)
        if idle then
            dismiss(false)
            stop()
            table.clear(line)
            nextArrival,showLine=0,false
            pending.supplier,pending.customer=nil,nil
            ready=tick+cfg.arrival
        end
        if not idle then advance(tick,player) end
        if live then
            if (live.worker.serving=="customer" and not selling) or tick>=live.untilTick or slots[live.i]~=live.worker or (live.worker.mode or 0)~=0 then
                stop()
            elseif tick>=live.refresh then
                pcall(host.events.emit,"firma_post_keep",live.link)
                live.refresh=tick+150
            end
        end
        if live and live.tracked then moveVisitor(tick,live) end
        counter(tick,s,slots)
        if tick%15~=0 then return end
        local qty=stock(panel,current)
        dress(tick,current,s,qty,player,blocked or paused,editing)
        if idle then
            lastSales,lastStock=sales,qty
            return
        end
        local hour=native("CLOCK::GET_CLOCK_HOURS","->i32")
        daytime=type(hour)~="number" or (hour>=7 and hour<22)
        if qty then
            if lastStock and qty>lastStock then pending.supplier=true
            end
            lastStock=qty
        end
        local sold=sales>lastSales
        lastSales=sales
        while #line>0 and tick-line[1]>3600 do table.remove(line,1) end
        if not selling or not qty or qty<=0 then
            table.clear(line)
            nextArrival=0
        elseif tick>=ready or live or nextArrival>0 then
            if tick>=nextArrival or pending.customer or (sold and not biz.counterSale) then
                queue(tick)
                nextArrival=tick+(daytime and (s.tier and s.tier>=3 and 720 or 960) or 2550)
            end
        end
        pending.customer=nil
        showLine=not blocked and s.inside==true and (#line>0 or (live and live.worker.serving=="customer"))
        if #line>=2 and s.inside and not blocked and tick>=(complaints[current] or 0)
            and ((s.heat or 0)>=35 or (s.investigation or 0)>=30 or not daytime) then
            complaints[current]=tick+10800
            if host.gameui and host.gameui.notice then
                pcall(host.gameui.notice,"tip","","Vizinho: Tem muita gente na porta. Baixem o barulho!",nil,5)
            end
            pcall(host.events.emit,"firma_neighbor",current)
        end
        if daytime and #line>=2 and live and not blocked then arrive(tick,home,player,clients[serial%#clients+1]) end
        if live or tick<ready then return end
        local kind=pending.supplier and "supplier" or #line>0 and "customer"
        if not kind then diagnostic(tick,"no demand",s,qty,walked);return end
        local worker,i=recipient(slots,kind,serial+math.floor(attempt/7))
        if not worker then diagnostic(tick,"no available post",s,qty,walked);return end
        attempt+=1
        local pos,source=spawnPoint(home,player,slots,worker,obstacles,walked)
        if not pos then
            if attempt%5==0 then diagnostic(tick,"no clear position",s,qty,walked) end
            return
        end
        local models=kind=="supplier" and suppliers or clients
        local regular=kind=="customer" and biz.empire and biz.empire.regular and biz.empire.regular(s,serial,#clients)
        local model=models[regular] or models[serial%#models+1]
        serial+=1
        local heading=math.floor(math.deg(math.atan2(pos[1]-worker.pos[1],worker.pos[2]-pos[2])))%360
        local link=table.concat({10,current,model,pos[1],pos[2],pos[3]},"|")
        worker.serving=kind
        live={worker=worker,i=i,start=tick,spawn=pos,model=model,previous=closestAt(pos),untilTick=tick+cfg.stay,refresh=tick+150,link=link}
        if source=="service" then live.service=pos end
        if regular and biz.empire.contact then live.contact=biz.empire.contact(s,regular) end
        if kind=="customer" then fromStreet(live,tick,home,player) end
        pcall(host.events.emit,"firma_post_keep",live.link)
        if live.tracked then
            host.log("Firma visits "..current..": street entrance")
        else host.log(string.format("drug_dealer: CUST v %d %d %s %.2f %.2f %.2f %d %s",
            kind=="supplier" and 2 or 1,i,worker.id,pos[1],pos[2],pos[3],heading,model)) end
        if source then diagnostic(tick,source,s,qty,walked) end
        local tier=math.clamp(tonumber(s.tier) or 1,1,5)
        ready=tick+math.max(cfg.stay+180,cfg.interval+150*(5-tier))
        if kind=="customer" then table.remove(line,1) end
        pending[kind]=nil
    end
    return api
end
return M



