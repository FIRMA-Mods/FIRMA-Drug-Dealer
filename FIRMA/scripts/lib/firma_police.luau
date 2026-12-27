-- VDT 2: one local investigation per business. Financial settlement belongs to
-- firma_business. No drug_bust / drug_raids events or changes to wanted stars.
local M={}
local function stage(s)
    if (s.policeRaid or 0)>0 then return 4 end
    return math.min(3,math.floor((s.investigation or 0)/25))
end
local names={"Sem investigacao","Apuracao","Vigilancia","Operacao","Batida"}
local models={"0bb9fdefc4bde3db","95b5ea049863cc93","c3710a826b814ad4"}
function M.new(host)
    local api={}
    local targets,scene={},nil
    local nextTick,retry=0,0
    local function call(...)
        local ok,x,y,z=pcall(host.native.call,...)
        if ok then return x,y,z end
    end
    local function free()
        local ok,mission=pcall(function() return host.gameui.mission_flag() end)
        return ok and mission==false
    end
    local intel,threats,wins,engaged={},{},{},{}
    local pulse,hadThreats,mapTick=0,false,0
    host.events.on("firma_influence",function(data)
        if type(data)~="string" then return end
        local incoming={}
        for row in data:gmatch("[^;]+") do
            local k,owner,pct,zone=row:match("^([a-w])|([^|]+)|(%d+)|(%a+)$")
            if k and tonumber(pct)<=100 then incoming[k]={owner=owner,pct=tonumber(pct),zone=zone} end
        end
        intel=incoming
    end)
    host.events.on("firma_siege",function(data)
        if type(data)~="string" then return end
        local k,status=data:match("^([a-w])|(%a+)$")
        if not k or not threats[k] then return end
        if status=="win" and engaged[k] then wins[k]=threats[k] end
        engaged[k]=status=="fight" or nil
    end)
    function api.defended(s,onlyWins)
        if not s then return false end
        local k=s.k
        local success=wins[k]==s
        if onlyWins and not success then return false end
        wins[k],engaged[k],threats[k]=nil,nil,nil
        return success
    end
    function api.intel(s,add)
        local f=intel[s.k]
        if f then
            local border=f.zone:find("Border",1,true)
            add(border and "Na divisa" or "Dominio",f.owner)
            add(border and "Influencia vizinha" or "Sua influencia",f.pct.."%")
        end
        if wins[s.k]==s then add("Invasao","Repelida")
        elseif engaged[s.k] then add("Defesa","Em combate")
        elseif threats[s.k] then add("Ameaca","Va ate a entrada") end
    end
    -- Map rings use drug_ui's existing cleanup and colours. Each property gets
    -- one ring, changing radius in discrete influence bands to limit churn.
    local function update(tick,get)
        if tick<pulse then return end
        pulse=tick+42
        local draw=tick>=mapTick
        if draw then mapTick=tick+210 end
        local rows={}
        for k,t in pairs(targets) do
            local s=get(k)
            local threat=s and s.open and not s.losing and s.alert>0 and s.alert<=2 and s.policeRaid==0
            if not threat or threats[k]~=s then wins[k],engaged[k]=nil,nil end
            threats[k]=threat and s or nil
            if threat and not wins[k] then
                table.insert(rows,table.concat({k,t.x,t.y,t.z},"|"))
            end
            if draw and s and not s.losing then
                local f=intel[k]
                local pct=f and f.pct or 0
                local hot=(s.alert>0 and not wins[k]) or s.policeRaid>0 or (f and f.zone=="war")
                local kind=hot and 4 or 1
                do
                    local rival=f and (f.zone=="rival" or f.zone=="rivalBorder")
                    local band=math.floor((rival and 100-pct or pct)/25)
                    local id=950000+string.byte(k)*10+band
                    pcall(host.events.emit,"drug_map",table.concat({"r",id,t.x,t.y,t.z,kind,hot and 46 or 18+band*6},"|"))
                end
            end
        end
        if #rows>0 or hadThreats then
            pcall(host.events.emit,"firma_threats",table.concat(rows,";"))
            hadThreats=#rows>0
        end
    end
    function api.label(s)
        if (s.policeWait or 0)>0 then return "Trégua "..s.policeWait.."h" end
        return names[stage(s)+1]
    end
    -- A sting uses the actual visitor and a settled counter receipt. It must
    -- not request a second customer, a second debit or an extra search.
    local function stingRisk(s)
        if not s.open or s.outage>0 or s.alert>0 or s.policeWait>0 or s.policeRaid>0
            or s.investigation<50 or s.investigation>=99 or s.heat<15 then return 0 end
        return s.investigation>=75 and 12 or 6
    end
    function api.receipt(s,visit,chance,history)
        if visit.checkedByPolice or not visit.submitted or not visit.h then return end
        visit.checkedByPolice=true
        local risk=stingRisk(s)
        if risk==0 or not free() or not chance(risk) then return end
        local rise=math.min(99-s.investigation,12)
        s.investigation+=rise
        history(s,"Agente disfarçado comprou no balcão. +"..rise.."% de investigação.",true,"police","Gerente","Flagrante")
    end
    -- Only question once, at the first hour in custody. A lawyer shortens the
    -- sentence to six hours. Do not re-roll a statement on save/load.
    function api.statement(s,w,sites,get,chance,history,discipline)
        if w.detained~=24 or s.counsel==1 or not free() then return end
        local risk=math.clamp(math.floor((100-w.loyalty)/2),0,50)
        if discipline and discipline>=70 then risk=math.floor(risk/2) end
        if risk==0 then return 0 end
        local target
        for k in pairs(sites) do
            local b=get(k)
            if not b or b==s or not b.open or b.losing or b.busy or b.alert>0 or b.outage>0
                or b.policeWait>0 or b.policeRaid>0 or b.investigation>=99 then continue end
            if not target or b.heat>target.heat or (b.heat==target.heat and k<target.k) then target=b end
        end
        if not chance(risk) then return 0 end
        if not target then
            history(s,w.name.." contou 1 detalhe sobre a equipe.",true,"police","Gerente","Depoimento")
            return 1,"Equipe local"
        end
        local rise=math.min(99-target.investigation,15)
        target.investigation+=rise
        local count=w.loyalty<25 and 3 or w.loyalty<50 and 2 or 1
        local info=(target.name or target.k)..(count>=2 and ", equipe" or "")..(count>=3 and ", horarios" or "")
        history(s,w.name.." contou "..count.." detalhe(s) sobre voce: "..info..".",true,"police","Gerente","Depoimento")
        history(target,"Depoimento em "..(s.name or s.k)..". +"..rise.."% de investigação.",true,"police","Gerente","Depoimento")
        return count,info
    end
    function api.brief(s,add)
        local progress=math.clamp(math.floor(s.investigation/10),0,10)
        add("Progresso",string.rep("#",progress)..string.rep("-",10-progress))
        local phases={"Apuracao","Vigilancia","Operacao","Mandado"}
        for i,label in ipairs(phases) do
            local threshold=i*25
            add(label,s.investigation>=threshold and "Atingida" or threshold.."%")
        end
        local risk=stingRisk(s)
        add("Risco de infiltrado",risk>0 and risk.."% por cliente" or "Nenhum")
        if scene and scene.k==s.k and scene.up and not scene.finished then
            add("Viatura na área",scene.raid and "Batida" or "Vigilância")
        end
        if s.policeRaid==0 and s.investigation>0 and s.policeWait==0 then
            add("Sem operar",math.ceil(s.investigation/4).." h até zerar")
            if s.open then add("Suspender atividade","Confirmar","toggle") end
        end
        add("Risco de delação",s.counsel==1 and "Protegido" or "Ver lealdade")
    end
    function api.hour(s,chance,history,allowWarrant)
        if s.busy or s.losing or (s.alert or 0)>0 or not free() then return false end
        if s.policeWait>0 then s.policeWait-=1;return true end
        if s.policeRaid>0 then return false end
        local before=stage(s)
        if not s.open or s.outage>0 or s.heat<15 then
            s.investigation=math.max(0,s.investigation-4)
            if s.investigation==0 then s.policeReport=0 end
        else
            local client=s.sales>0 and chance(math.min(12,2+math.floor(s.heat/10)))
            local neighbor=not client and chance(math.floor(s.heat/12))
            if client or neighbor then
                s.policeReport=client and 1 or 2
                history(s,client and "Um cliente denunciou o ponto." or "Um morador denunciou o movimento.",true,"security","Gerente","Denuncia")
            end
            local rise=(s.heat>=60 and 4 or s.heat>=35 and 2 or 0)
            s.investigation=math.min(allowWarrant==false and 99 or 100,s.investigation+rise+((client or neighbor) and 12 or 0))
            if s.investigation==100 then
                s.policeRaid=1
                history(s,"Mandado de busca expedido.",true,"police","Gerente","Mandado")
            end
        end
        if stage(s)~=before then
            history(s,"Policia: "..api.label(s),true,"security","Gerente","Investigacao")
        end
        return true
    end
    host.events.on("firma_home_locations",function(data)
        if type(data)~="string" then return end
        local list={}
        for row in data:gmatch("[^;]+") do
            local f=string.split(row,"|")
            local i=tonumber(f[8]) and 8 or 2
            local x,y,z=tonumber(f[i]),tonumber(f[i+1]),tonumber(f[i+2])
            if f[1]:match("^[a-w]$") and x and y and z and math.abs(x)<10000 and math.abs(y)<10000 and math.abs(z)<2000 then
                list[f[1]]={x=x,y=y,z=z}
            end
        end
        for k in pairs(targets) do
            if not list[k] then threats[k],wins[k],engaged[k]=nil,nil,nil end
        end
        targets=list
    end)
    local function valid(h)
        if not h then return false end
        local ok,present=pcall(host.native.handle_valid,h)
        return ok and present==true and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)==true
    end
    local function near(a,x,y,r)
        return (a.x-x)^2+(a.y-y)^2<=r*r
    end
    local function matches(item,h)
        if not valid(h) then return false end
        local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        return type(m)=="string" and m:lower():gsub("^0x",""):gsub("^0+","")==item.model:gsub("^0+","")
    end
    local function closest(a)
        if a.car then
            return call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",a.x,a.y,a.z,6,"0x"..a.model,70)
        end
        local out=buffer.create(16)
        local ok=call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",a.x,a.y,a.z+1,3,true,true,out,false,true,true,true)
        if ok==true then return buffer.tostring(out) end
    end
    local function acquire(a)
        local h=closest(a)
        if not matches(a,h) then return end
        local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,false)
        if not z or math.abs(z-a.z)>2 or not near(a,x,y,1.8) then return end
        -- VISE acknowledges a request without returning an ownership token.
        -- Nearby matches are observations only. Never modify, release or delete them.
        a.h=h
    end
    local function emptyCar(h)
        local driver=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32,b->h",h,-1,false)
        return type(driver)=="string" and #driver==16 and driver==string.rep("\0",16)
            and call("VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS","h->i32",h)==0
    end
    local retired={}
    function api.clear()
        if not scene then return end
        if scene.sent then retired[scene.k]={actors=scene.actors,watch=not scene.raid and scene.up~=nil,untilTick=nextTick+600} end
        for _,a in ipairs(scene.actors) do
            call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->","0x"..a.model)
        end
        scene=nil
    end
    host.events.on("firma_home_lost",function(k)
        if scene and scene.k==k then scene.cancel=true end
        targets[k],wins[k],threats[k],engaged[k],intel[k]=nil,nil,nil,nil,nil
    end)
    -- Some doorways have no nearby navmesh. Only accept level, unobstructed
    -- ground outdoors. Reject traffic lanes and nearby occupied spaces.
    local function ground(tx,ty,t,car)
        local me=call("PLAYER::PLAYER_PED_ID","->h")
        if not valid(me) then return end
        local function ray(x,y,z,u,v,w)
            local id=call("0x5CE1AA79C886F927","v3,v3,i32,h,i32->i32",x,y,z,u,v,w,1,me,0)
            if not id or id==0 then return end
            local hit,at,norm=buffer.create(16),buffer.create(32),buffer.create(32)
            if call("0xAEF704E212175383","i32,buf,buf,buf,buf,b->i32",id,hit,at,norm,buffer.create(32),false)~=2 then return end
            return buffer.readi32(hit,0)~=0,buffer.readf32(at,8),buffer.readf32(norm,8)
        end
        local hit,z,nz=ray(tx,ty,t.z+1.7,tx,ty,t.z-3.5)
        if not hit or nz<0.97 then return end
        local radius=car and 2.6 or 0.6
        if ray(tx,ty,z+0.1,tx,ty,z+2.3)~=false or ray(tx-radius,ty,z+0.8,tx+radius,ty,z+0.8)~=false
            or ray(tx,ty-radius,z+0.8,tx,ty+radius,z+0.8)~=false then return end
        return tx,ty,z
    end
    local function plan(k,t,raid,px,py,tick)
        local old=retired[k]
        if old then
            if raid and old.watch then
                local available=true
                for _,a in ipairs(old.actors) do
                    if not a.h or not matches(a,a.h) or (a.car and not emptyCar(a.h)) then available=false;break end
                    local ax,ay,az=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",a.h,false)
                    if not az or not near(a,ax,ay,5) or math.abs(az-a.z)>3 then available=false;break end
                end
                if available then
                    scene={actors=old.actors,k=k,t=t,raid=true,start=tick,sent=true}
                    retired[k]=nil
                    return
                end
            end
            if tick<old.untilTick then return end
            for _,a in ipairs(old.actors) do
                if a.sent and not a.h then acquire(a) end
                if a.h and matches(a,a.h) then return end
            end
            retired[k]=nil
        end
        local actors={}
        for i=1,(raid and 3 or 2) do
            local radius=i==1 and 19 or raid and 4 or 15
            for j=0,7 do
                local angle=(j+(i==3 and 4 or 0))*math.pi/4
                local x,y,z=call("PATH::_FIND_CLOSEST_NAVMESH_POINT","v3,f32,i32->v3",t.x+radius*math.cos(angle),t.y+radius*math.sin(angle),t.z,3,3)
                if not z or (x==0 and y==0) then
                    x,y,z=ground(t.x+radius*math.cos(angle),t.y+radius*math.sin(angle),t,i==1)
                end
                if not z or math.abs(z-t.z)>4 or math.abs(x-t.x)>30 or math.abs(y-t.y)>30 then continue end
                local a={model=(not raid and i==2) and "13bb5f7616899f6d" or models[i],car=i==1,x=x,y=y,z=z}
                if near(a,px,py,5) or near(a,t.x,t.y,2) or call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,z)~=false then continue end
                if call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,z+1)~=0 then continue end
                local clear=true
                for _,b in ipairs(actors) do if near(b,x,y,b.car and 4 or 2) then clear=false end end
                if not clear or valid(closest(a)) then continue end
                if a.car and valid(call("VEHICLE::GET_CLOSEST_VEHICLE","v3,f32,u64,i32->h",x,y,z,5,"0x0",70)) then continue end
                actors[i]=a
                break
            end
            if not actors[i] then return end
        end
        scene={actors=actors,k=k,t=t,raid=raid,start=tick}
        for _,a in ipairs(actors) do call("STREAMING::REQUEST_MODEL","u64->","0x"..a.model) end
    end
    function api.step(tick,get,resolve)
        if tick>=pulse then
            local player=call("PLAYER::PLAYER_PED_ID","->h")
            if free() and valid(player) and call("ENTITY::IS_ENTITY_DEAD","h->b",player)==false
                and call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",player)==0
                and call("CAMERA::IS_SCREEN_FADED_OUT","->b")==false then update(tick,get)
            else
                if hadThreats then pcall(host.events.emit,"firma_threats","");hadThreats=false end
                pulse=tick+42
            end
        end
        if not scene and tick<retry then return end
        if tick<nextTick then return end
        nextTick=tick+6
        if not free() then api.clear();return end
        local ped=call("PLAYER::PLAYER_PED_ID","->h")
        if not valid(ped) or call("ENTITY::IS_ENTITY_DEAD","h->b",ped)~=false
            or call("CAMERA::IS_SCREEN_FADED_OUT","->b")~=false
            or call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",ped)~=0 then api.clear();return end
        local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",ped,false)
        if not z then api.clear();return end
        if not scene then
            local candidates={}
            for k,t in pairs(targets) do
                local s=get(k)
                if s and not s.losing and s.alert==0 and stage(s)>=2 and near(t,x,y,70) and math.abs(z-t.z)<24 then
                    table.insert(candidates,{k=k,t=t,raid=s.policeRaid>0,score=stage(s)*5000-(x-t.x)^2-(y-t.y)^2})
                end
            end
            -- A nearby watch with an occupied vehicle must not starve another property's raid.
            if #candidates>0 then
                retry=tick+180
                table.sort(candidates,function(a,b)return a.score>b.score end)
                for _,c in ipairs(candidates) do
                    plan(c.k,c.t,c.raid,x,y,tick)
                    if scene then break end
                end
            end
            return
        end
        local p=scene
        local s=get(p.k)
        if p.cancel or not s or not targets[p.k] or s.losing or s.alert>0 or not near(p.t,x,y,85) or math.abs(z-p.t.z)>28 then api.clear();return end
        local car=p.actors[1]
        if car.h and (not matches(car,car.h) or not emptyCar(car.h)) then api.clear();return end
        if p.finished then if tick>=p.finished then api.clear() end;return end
        -- Escalate a live stakeout without abandoning its observed car and
        -- waiting forever for it to disappear before a raid can take place.
        if not p.raid and s.policeRaid>0 then
            p.raid,p.up,p.start=true,nil,tick
        end
        if p.raid~=(s.policeRaid>0) or stage(s)<2 then api.clear();return end
        if not p.up and tick-p.start>480 then
            api.clear();retry=tick+300;return
        end
        if not p.sent then
            for _,a in ipairs(p.actors) do
                if call("STREAMING::HAS_MODEL_LOADED","u64->b","0x"..a.model)~=true then return end
                if near(a,x,y,4) or valid(closest(a)) then api.clear();return end
            end
            for _,a in ipairs(p.actors) do
                a.sent=call(a.car and "VISE::_CREATE_VEHICLE" or "VISE::_CREATE_PED","u64,v3,f32->i32","0x"..a.model,a.x,a.y,a.z,math.atan2(a.x-p.t.x,p.t.y-a.y))==1
            end
            p.sent=true
            -- VISE sometimes fulfills the request synchronously. Keep those
            -- handles before any possible unload or transition to a mission.
            for _,a in ipairs(p.actors) do if a.sent then acquire(a) end end
            return
        end
        local ready=true
        for _,a in ipairs(p.actors) do
            if a.sent and not a.h then acquire(a) end
            if a.h then
                if not matches(a,a.h) or (a.car and not emptyCar(a.h)) or (not a.car and call("ENTITY::IS_ENTITY_DEAD","h->b",a.h)~=false) then api.clear();return end
                local ax,ay=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",a.h,false)
                if not ay or not near(a,ax,ay,5) then api.clear();return end
            else ready=false end
        end
        if not ready then return end
        if not p.up then
            p.up=tick
            host.events.emit("drug_state","M|"..(s.name or p.k)..(p.raid and " - Batida policial na entrada!" or " - Viatura e agente a paisana."))
        end
        if p.raid and tick-p.up>=300 and not s.busy then
            if resolve(s) then p.finished=tick+240 else api.clear();retry=tick+300 end
        elseif not p.raid and tick-p.up>=1200 then
            api.clear();retry=tick+1800
        end
    end
    return api
end
return M
