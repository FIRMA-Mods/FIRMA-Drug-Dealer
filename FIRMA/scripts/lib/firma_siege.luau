-- Share VDT's single rival crew with wars and drive-bys. Only take its turn
-- when no other encounter is active. Property ownership belongs to the ledger.
local M={}
function M.new(host,gangs,standing,io)
    local due,running,done,last={},nil,{},-1000
    local api={}
    -- Import ambushes and the protected contact also use the shared rival pool.
    local reserved={{x=-7241.46,y=3421.12},{x=384.45,y=-387.78}}
    local function reservedArea(p)
        for _,spot in ipairs(reserved) do
            if (p.x-spot.x)^2+(p.y-spot.y)^2<270^2 then return true end
        end
        return false
    end
    host.events.on("firma_threats",function(data)
        if type(data)~="string" then return end
        local incoming={}
        for row in data:gmatch("[^;]+") do
            local f=string.split(row,"|")
            local x,y,z=tonumber(f[2]),tonumber(f[3]),tonumber(f[4])
            if f[1]:match("^[a-w]$") and x and y and z and math.abs(x)<10000 and math.abs(y)<10000 and math.abs(z)<2000 then
                incoming[f[1]]={x=x,y=y,z=z}
            end
        end
        due,last=incoming,io.time()
        for k in pairs(done) do if not due[k] then done[k]=nil end end
    end)
    local function send(k,kind)
        pcall(host.events.emit,"firma_siege",k.."|"..kind)
    end
    local function eligible(g)
        local s=standing[g]
        return gangs[g] and s and not (s.t>0 or s.p==1 or s.sp>0)
    end
    local function opponent(area)
        if area and area.gang~=0 then
            if eligible(area.gang) then return area.gang end
            return
        end
        local best,anger
        for g in ipairs(gangs) do
            if eligible(g) and (not best or standing[g].a>anger) then best,anger=g,standing[g].a end
        end
        return best
    end
    local function distance(t,p)
        if not t or math.abs(t.z-p.z)>12 then return math.huge end
        return (t.x-p.x)^2+(t.y-p.y)^2
    end
    -- The business script checks ownership and grants the deed. Turf owns the
    -- one rival crew, including the death counter shared with street conflicts.
    local houses={
        b={x=-1453.07,y=-1291.68,z=2.62,g=3},
        c={x=-980.80,y=1487.21,z=6.54,g=5},
        f={x=1805.97,y=24.03,z=5.06,g=7},
    }
    local visible,expires={},0
    local function decode(row)
        local f=string.split(row,"|")
        local k=f[1]
        local x,y,z,n=tonumber(f[2]),tonumber(f[3]),tonumber(f[4]),tonumber(f[5])
        if #f~=5 or not k:match("^[a-w]$") or not x or not y or not z or not n or
            not (math.abs(x)<10000 and math.abs(y)<10000 and math.abs(z)<2000 and n>=3 and n<=5 and n%1==0) then return end
        local base=houses[k]
        if base and ((base.x-x)^2+(base.y-y)^2>400 or math.abs(base.z-z)>8) then return end
        local h={k=k,x=x,y=y,z=z,n=n,g=base and base.g or (k:byte()-97)%#gangs+1}
        houses[k]=h
        return h
    end
    host.events.on("firma_rival_site",function(row)
        if type(row)=="string" then decode(row) end
    end)
    local function localGang(k)
        local h=houses[k]
        local block=io.area(h.x,h.y)
        if block and block.gang~=0 and gangs[block.gang] then return block.gang,block end
        return h.g,nil
    end
    local function info()
        local rows={}
        for k in ("abcdefghijklmnopqrstuvw"):gmatch(".") do
            if not houses[k] then continue end
            local g=localGang(k)
            if gangs[g] then table.insert(rows,k.."|"..gangs[g].name) end
        end
        pcall(host.events.emit,"firma_takeover_info",table.concat(rows,";"))
    end
    host.events.on("firma_takeover_ask",info)
    host.events.on("firma_rival_posts",function(data)
        if type(data)~="string" then return end
        local list={}
        for row in data:gmatch("[^;]+") do
            local h=decode(row)
            if h then list[h.k]=h end
        end
        visible,expires=list,io.time()+12
        info()
    end)
    local attack,street,after=nil,nil,0
    local function dismiss()
        if street then
            io.log("drug_dealer: CUST Z 1")
            street=nil
            after=io.time()+8
        end
    end
    local function notify(a,phase,why)
        local value=table.concat({a.k,phase,a.kills or 0,a.n or 3,why or gangs[a.g].name},"|")
        if value~=a.last then
            io.log("Firma takeover "..value)
            a.last=value
        end
        pcall(host.events.emit,"firma_takeover_status",value)
    end
    local function finish(why)
        local a=attack
        if not a then return end
        attack=nil
        if a.sent then io.log("drug_dealer: CUST Z 1") end
        if not why then io.reward(a.area,a.g,a.n,true) end
        notify(a,why and "cancel" or "win",why)
    end
    function api.abort(why) dismiss();finish(why or "Confronto interrompido") end
    host.events.on("firma_takeover_request",function(data)
        if type(data)~="string" or #data>128 then return end
        local v=string.split(data,"|")
        local k=v[1]
        local h=houses[k]
        if not h then return end
        if attack and attack.k==k then return end
        local x,y,z=tonumber(v[2]),tonumber(v[3]),tonumber(v[4])
        if #v~=4 or not x or not y or not z or not ((x-h.x)^2+(y-h.y)^2<=20^2 and math.abs(z-h.z)<=8) then
            notify({k=k},"cancel","Entrada inválida");return
        end
        if running or attack then
            notify({k=k},"cancel","Outro confronto ativo");return
        end
        local g,area=localGang(k)
        local now=io.time()
        attack={k=k,x=x,y=y,z=z,n=h.n or 3,g=g,area=area,start=now,keep=now,points={},kills=0}
    end)
    host.events.on("firma_takeover_keep",function(k)
        if attack and k==attack.k then attack.keep=io.time() end
    end)
    host.events.on("firma_takeover_cancel",function(k)
        if attack and attack.k==k then attack.cancel=true end
    end)
    local function place(points,t,player,x,y,z)
        if not z or not x or not y or math.abs(z-t.z)>5 or (x-t.x)^2+(y-t.y)^2>23^2 or (x-t.x)^2+(y-t.y)^2<7^2 then return end
        if (x-player.x)^2+(y-player.y)^2<36 then return end
        for _,p in ipairs(points) do if (x-p.x)^2+(y-p.y)^2<9 then return end end
        table.insert(points,{x=x,y=y,z=z})
    end
    local function wave(t,g,points)
        local models=gangs[g].models
        local commands={}
        for j,p in ipairs(points) do
            commands[j]=string.format("drug_dealer: CUST Y %d %.2f %.2f %.2f %d %s 0 0",j,p.x,p.y,p.z+1,
                math.floor(math.deg(math.atan2(p.x-t.x,t.y-p.y)))%360,models[(j-1)%#models+1])
        end
        return commands
    end
    local function deploy(commands)
        for _,cmd in ipairs(commands) do io.log(cmd) end
        io.log("drug_dealer: CUST B")
    end
    local function assault(player,busy,ped)
        local a,now=attack,io.time()
        if a.cancel or now-a.keep>6 or io.owned(a.k) then finish("Disputa cancelada");return false end
        if busy or reservedArea(player) then finish("Outro confronto ou missão");return false end
        if now-a.start>150 then finish("Tempo encerrado");return false end
        if not eligible(a.g) then finish("Acordo com a facção");return false end
        if distance(a,player)>(a.ready and 65 or 45)^2 then finish("Fora da área");return false end
        local reason=io.checkPlayer(ped,not a.ready)
        if reason then finish(reason);return false end
        if not a.ready then
            if io.key(0xD4) or io.key(0xE6) then finish("Outro combate");return false end
            a.ready=true
            io.prepare()
            notify(a,"start")
            return true
        end
        if not a.sent then
            if now-a.start>12 then finish("Sem espaço livre. Tente outra entrada");return true end
            if io.key(0xD4) or io.key(0xE6) then finish("Outro combate");return true end
            if io.key(0xD5) or io.dead()>0 then
                if now-a.start>4 then finish("Aguarde o fim da disputa anterior") end
                return true
            end
            -- Spread ground probes across ticks in neighbourhoods without a navmesh.
            local points={}
            for _,p in ipairs(a.points) do place(points,a,player,p.x,p.y,p.z) end
            a.points=points
            for i=0,7 do
                if #points==a.n then break end
                local angle=i*math.pi/4+(a.round or 0)*0.37
                local r=({12,16,9,19})[(a.round or 0)%4+1]
                local x,y,z=io.approach(a.x+r*math.cos(angle),a.y+r*math.sin(angle),a.z,ped)
                place(points,a,player,x,y,z)
            end
            a.round=(a.round or 0)+1
            if #points<a.n then notify(a,"start");return true end
            deploy(wave(a,a.g,points))
            a.sent=now
        else
            local dead=io.dead()
            if dead>a.n or dead<a.kills then finish("Contagem de rivais perdida");return true end
            a.kills=dead
            if dead==a.n and io.key(0xD5) then finish();return true end
            if dead<a.n and io.key(0xD5) and now-a.sent>15 then finish("Rivais dispersos");return true end
        end
        notify(a,"fight")
        return true
    end
    function api.clear(win)
        api.abort()
        local a=running
        if not a then return end
        running=nil
        if a.sent then io.log("drug_dealer: CUST Z 1") end
        send(a.k,win and "win" or "clear")
        if win then
            io.say("Defesa bem-sucedida contra "..gangs[a.g].name..".")
            io.reward(a.area,a.g,a.n)
        end
    end
    -- A discovered rival shop borrows the same CUST Y crew as the block.
    -- Do not freeze the territory clock or the rest of the simulation while
    -- the player is watching a transaction. The house is never sold here.
    function api.scene() return street end
    local function ambient(player,ped,now)
        if now>expires or not io.customer or io.checkPlayer(ped,false) then dismiss();return end
        if street then
            local p=visible[street.k]
            if not p or p.n~=street.n or distance(p,player)>78^2 or io.owned(p.k) or localGang(p.k)~=street.g then
                dismiss();return
            end
            io.prepare()
            if io.key(0xD4) or io.key(0xE6) or io.dead()>0 then
                if io.key(0xD5) then dismiss() end
                return
            end
            if now>=street.next then
                local seller=street.points[1]
                local angle=now%6
                local x,y,z=io.approach(seller.x+math.cos(angle)*9,seller.y+math.sin(angle)*9,seller.z,ped)
                local ok=x and (x-player.x)^2+(y-player.y)^2>5^2 and io.customer(seller,x,y,z)
                street.next=now+(ok and 28 or 3)
            end
            return
        end
        if now<after or io.key(0xD4) or io.key(0xE6) then return end
        local nearest,dist=nil,65^2
        for k,t in pairs(visible) do
            local d=distance(t,player)
            if d<dist and not io.owned(k) then nearest,dist=t,d end
        end
        if not nearest then return end
        after=now+3
        local points={}
        for i=0,9 do
            local angle=i*2.4+now*0.15
            local r=i%2==0 and 8 or 11
            local x,y,z=io.approach(nearest.x+math.cos(angle)*r,nearest.y+math.sin(angle)*r,nearest.z,ped)
            place(points,nearest,player,x,y,z)
            if #points==nearest.n then break end
        end
        if #points<2 then return end
        local g=localGang(nearest.k)
        local commands=wave(nearest,g,points)
        io.prepare()
        for j,cmd in ipairs(commands) do
            if j==1 then cmd=cmd:gsub(" 0 0$"," 2 0")
            else
                local pt=points[j]
                cmd=cmd:gsub(" 0 0$",string.format(" 0 1 %.2f %.2f %.2f 4",pt.x,pt.y,pt.z+1))
            end
            io.log(cmd)
        end
        street={k=nearest.k,n=nearest.n,g=g,points=points,next=now+5}
    end
    function api.step(player,busy,ped)
        if attack then dismiss();return assault(player,busy,ped) end
        local now=io.time()
        if busy or reservedArea(player) then api.clear();return false end
        if now-last>6 and running then api.clear();return false end
        if not running and (now-last>6 or not next(due)) then
            ambient(player,ped,now)
            return false
        end
        dismiss()
        if running then
            local a=running
            if distance(due[a.k],player)>65^2 or not eligible(a.g) or now-a.start>90 then
                api.clear();return true
            end
            if not a.sent then
                if io.key(0xD4) or io.key(0xD5) or io.dead()>0 then api.clear();return true end
                deploy(a.commands)
                a.sent=true
                io.say(gangs[a.g].name.." atacou a entrada. Proteja sua equipe!")
            elseif io.key(0xD5) and io.dead()>=a.n then
                api.clear(true);return true
            end
            send(a.k,"fight")
            return true
        end
        if not next(due) or io.key(0xD4) or io.key(0xE6) then return false end
        local k,d=nil,45^2
        for id,t in pairs(due) do
            local dist=distance(t,player)
            if not done[id] and dist<d and io.owned(id) then k,d=id,dist end
        end
        if not k then return false end
        local t=due[k]
        local area=io.area(t.x,t.y)
        local g=opponent(area)
        if not g then return false end
        local points={}
        local n=area and area.gang~=0 and 3 or 2
        for i=0,11 do
            local angle=i*math.pi/6
            local tx,ty=t.x+math.cos(angle)*14,t.y+math.sin(angle)*14
            local x,y,z
            if io.approach then x,y,z=io.approach(tx,ty,t.z,ped)
            else x,y,z=io.ground(tx,ty,t.z,3) end
            if not z or math.abs(z-t.z)>3 or (x-t.x)^2+(y-t.y)^2>19^2 or (x-t.x)^2+(y-t.y)^2<8^2 then continue end
            if io.approach or io.outside(x,y,z) then place(points,t,player,x,y,z) end
            if #points==n then break end
        end
        if #points~=n then return false end
        local commands=wave(t,g,points)
        io.prepare()
        running={k=k,area=area,g=g,commands=commands,n=n,start=now}
        done[k]=true
        send(k,"fight")
        return true
    end
    return api
end
return M
