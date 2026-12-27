-- Private intel stays in the ownership script. Publish approximate coordinates
-- for leads only. No location or faction name leaves this module before discovery.
local M={}
function M.new(host,spots,own,lost,claim,say,properties,titles)
    local key="firma_rival_intel_v1"
    local targets={2,3,6}
    local ok,raw=pcall(host.storage.get,key)
    local minutes,levels=0,{[2]=0,[3]=0,[6]=0}
    local readonly=not ok
    if ok and raw~=nil and raw~="" then
        local m,b,c,f=string.match(tostring(raw),"^(%d+)|([012])([012])([012])$")
        if m then minutes=tonumber(m);levels[2],levels[3],levels[6]=tonumber(b),tonumber(c),tonumber(f)
        else readonly=true end
    end
    local api={}
    local gangs,active,last,refresh={},nil,nil,true
    local function emit(...) return pcall(host.events.emit,...) end
    local function save()
        if readonly then return false end
        local data=minutes.."|"..levels[2]..levels[3]..levels[6]
        local wrote,result=pcall(host.storage.set,key,data)
        local read,value=pcall(host.storage.get,key)
        if not wrote or result==false or not read or data~=value then
            readonly=true
            say("Pistas indisponiveis. Verifique os dados do VDT.")
            return false
        end
        return true
    end
    function api.rival(k) return levels[k]~=nil and not own[k] and not lost[k] end
    local function available(k) return api.rival(k) and levels[k]>0 end
    local clock,cred,ages,tips,taken=0,0,{},{},{}
    local request,sequence,message=nil,0,""
    local marker="intel"..math.random(100000,999999).."_"
    local function former(k)
        return lost[k] or (titles and titles[k] and titles[k].status()=="closed")
    end
    local function known(k)
        return former(k) or (available(k) and levels[k]==2)
    end
    local function site(k) return spots[k] or properties and properties[k] end
    local function force(k) return 3+math.min(2,math.floor((ages[k] or 0)/1440)) end
    local function pack()
        local rows={clock.."|"..cred}
        for k=1,23 do
            if ages[k] or tips[k] or taken[k] then
                local tip=tips[k] or {}
                table.insert(rows,table.concat({k,ages[k] or 0,tip.num or 0,tip.actual or 0,taken[k] and 1 or 0},","))
            end
        end
        return table.concat(rows,";")
    end
    local extra="firma_sources_v1"
    local function decode()
        local text=host.storage.get(extra)
        if text==nil or text=="" then return end
        local rows=string.split(text,";")
        local a,b=rows[1]:match("^(%d+)|(%d+)$")
        local t,r=tonumber(a),tonumber(b)
        assert(t and t<15 and (r==0 or r>=50 and r<=95) and #rows<=24)
        local data,claims,notes={},{},{}
        for i=2,#rows do
            local id,d,n,f,w=rows[i]:match("^(%d+),(%d+),([0345]),([0345]),([01])$")
            local k=tonumber(id)
            assert(k and k>0 and k<=23 and not data[k] and tonumber(d)<=2880)
            data[k]=tonumber(d)
            if n~="0" then assert(f~="0");notes[k]={num=tonumber(n),actual=tonumber(f)} end
            if w=="1" then claims[k]=true end
        end
        clock,cred,ages,tips,taken=t,r,data,notes,claims
    end
    if not pcall(decode) then readonly=true end
    local function store()
        if readonly then return false end
        local text=pack()
        local wrote,result=pcall(host.storage.set,extra,text)
        local read,value=pcall(host.storage.get,extra)
        if not wrote or result==false or not read or value~=text then
            readonly=true;refresh=true
            return false
        end
        return true
    end
    local function progress(n)
        if readonly then return end
        local changed=false
        for k=1,23 do
            if (former(k) or api.rival(k)) and (ages[k] or 0)<2880 and not (active and active.k==k) then
                local old=force(k)
                ages[k]=math.min(2880,(ages[k] or 0)+n)
                if force(k)~=old then changed=true;refresh=true end
            end
        end
        clock+=n
        if changed or clock>=15 then clock%=15;store() end
    end
    host.events.on("firma_home_lost",function(id)
        if type(id)~="string" or not id:match("^[a-w]$") then return end
        local k=id:byte()-96
        if taken[k] and not former(k) then
            -- A voluntary retirement ends the vendetta. Reopening or buying
            -- this address later belongs to a new operation.
            taken[k],ages[k],tips[k]=nil,nil,nil
            store()
        end
        refresh=true
    end)
    local function reply(msg)
        message=msg;refresh=true;say(msg)
    end
    local function refund(q)
        emit("drug_aside",tostring(q.cost))
        reply("Consulta cancelada. Estorno de $"..q.cost.." na carteira.")
    end
    host.events.on("firma_biz_response",function(payload)
        if not request or type(payload)~="string" then return end
        local id,paid=payload:match("^([^|]+)|([01])$")
        if id~=request.id then return end
        local q=request
        request=nil
        if paid~="1" then reply("Pagamento recusado.");return end
        if readonly or (q.k and (not known(q.k) or active)) then refund(q);return end
        local k=q.k
        local old=k and tips[k] or nil
        if k then
            local n=force(k)
            local value=math.random(1,100)<=cred and n or (n==5 and 4 or n+1)
            tips[k]={num=value,actual=n}
        else cred=70 end
        if not store() then
            if k then tips[k]=old else cred=0 end
            refund(q);return
        end
        emit("firma_entry","tip|"..q.cost.."|Informante")
        reply(k and "Informe recebido. Pode haver erro." or "Informante contratado. Pistas em até 2h.")
    end)
    local function pay(k)
        if readonly or request or active or (k and (not known(k) or cred==0)) or (not k and cred>0) then return end
        if k and tips[k] and tips[k].actual==force(k) then reply("Você já tem esse informe.");return end
        sequence+=1
        local q={id=marker..sequence,k=k,cost=k and 500 or 2000}
        request=q;refresh=true
        local ok,n=emit("firma_biz_request",q.id.."|charge|0|"..q.cost)
        if request==q and (not ok or n==0) then request=nil;reply("Pagamento indisponível.") end
    end
    local function advance(n)
        if readonly then return end
        local options={}
        for _,k in ipairs(targets) do
            if not api.rival(k) then continue end
            if levels[k]==1 then return end
            if levels[k]==0 then table.insert(options,k) end
        end
        if #options==0 then return end
        local old=minutes
        minutes+=n
        if minutes<(cred>0 and 120 or 240) then
            if math.floor(old/15)~=math.floor(minutes/15) then save() end
            return
        end
        local k=options[math.random(1,#options)]
        levels[k],minutes=1,0
        if not save() then levels[k]=0; return end
        refresh=true
        say("Boato de boca rival. Ctrl J > Mapa. Use G e investigue a pe ou de carro.")
    end
    if host.on_unload then
        pcall(host.on_unload,function() if not readonly then if minutes%15~=0 then save() end;store() end end)
    end
    function api.advance(n) progress(n);advance(n) end
    host.events.on("drug_sold_cash",function() advance(30) end)
    host.events.on("firma_takeover_info",function(s)
        if type(s)~="string" then return end
        for id,name in s:gmatch("([a-w])|([^;|]+)") do
            if gangs[id]~=name then gangs[id]=name;refresh=true end
        end
    end)
    host.events.on("firma_rivals_ask",function() refresh=true;emit("firma_takeover_ask","") end)
    local now=0
    local function finish(msg)
        active,refresh=nil,true
        say(msg)
    end
    host.events.on("firma_takeover_status",function(payload)
        if not active or type(payload)~="string" then return end
        local id,phase,num,total,detail=payload:match("^([a-w])|(%a+)|(%d+)|(%d+)|(.*)$")
        if id~=active.id then return end
        local k=active.k
        if phase~="cancel" and (tonumber(total)~=active.expected or tonumber(num)>active.expected or
            tonumber(num)<(active.kills or 0)) then return end
        if phase=="start" or phase=="fight" then
            if phase=="start" and num~="0" then return end
            active.kills=tonumber(num)
            if phase=="fight" and tips[k] then
                local tip=tips[k]
                if tip.actual==active.expected then
                    local correct=tip.num==active.expected
                    cred=math.clamp(cred+(correct and 5 or -10),50,95)
                    reply((correct and "Informe correto" or "Informe falso")..". Confiança "..cred.."%.")
                end
                tips[k]=nil;store()
            end
            active.confirmed=true
            active.untilTick=now+9000
            local count=num.."/"..total
            if count~=active.count then
                active.count=count
                say("Disputa / "..detail.." / Defensores derrotados "..count)
                refresh=true
            end
        elseif phase=="win" and active.confirmed and tonumber(num)==tonumber(total) and tonumber(total)>0 then
            active=nil
            local reclaim=former(k)
            if known(k) and claim(k) then
                taken[k],tips[k],ages[k]=true,nil,0
                store()
                finish(site(k).name..(reclaim and " recuperada!" or " conquistada!").." Abra Ctrl J > Gestao.")
            else finish("Nao foi possivel registrar a conquista.") end
        elseif phase=="cancel" then finish(detail~="" and detail or "Disputa encerrada.") end
    end)
    local order
    host.events.on("firma_rival_action",function(s)
        local id,action=tostring(s):match("^([a-w])|(%a+)$")
        if s=="hire" then pay(nil)
        elseif id and (available(id:byte()-96) or former(id:byte()-96)) then
            if action=="brief" then pay(id:byte()-96) else order={id:byte()-96,action} end
        end
    end)
    local function point(k)
        local a=site(k).at
        if levels[k]==1 and not former(k) then return a[1]+(k==3 and -29 or 32),a[2]+(k==2 and -24 or 27),a[3] end
        return a[1],a[2],a[3]
    end
    function api.step(tick,x,y,z,foot,exploring)
        now=tick
        if active and tick>=active.untilTick then
            local id=active.id
            finish("Disputa sem resposta. Tente novamente.")
            emit("firma_takeover_cancel",id)
        end
        if active and tick>=active.next then active.next=tick+24;emit("firma_takeover_keep",active.id) end
        local rows,posts,claims,report={},{},{},{}
        for k=1,23 do
            if taken[k] and own[k] then table.insert(claims,string.char(96+k)) end
            local reclaim=former(k)
            if not site(k) or (not reclaim and not available(k)) then continue end
            local id=string.char(96+k)
            local at=site(k).at
            local d=(x-at[1])^2+(y-at[2])^2
            if not reclaim and levels[k]==1 and (exploring or foot) and d<=45^2 and math.abs(z-at[3])<9 and not readonly then
                levels[k]=2
                if not save() then levels[k]=1;continue end
                say(spots[k].name.." identificada. Ctrl J > Gestao para disputar.")
                emit("firma_takeover_ask","")
            end
            local u,v,w=point(k)
            if order and order[1]==k then
                local action=order[2]
                if action=="route" then host.log(string.format("drug_dealer: ROUT 2 %.2f %.2f %.2f",u,v,w))
                elseif action=="cancel" and active and active.k==k then
                    active=nil;emit("firma_takeover_cancel",id);say("Disputa cancelada.")
                elseif action=="attack" and known(k) and not active and not request and not readonly then
                    if not foot or d>45^2 or math.abs(z-w)>8 then say("Aproxime-se a pe, fora de missao.")
                    else
                        active={id=id,k=k,expected=force(k),untilTick=tick+300,next=tick+24}
                        emit("firma_rival_site",table.concat({id,u,v,w,force(k)},"|"))
                        emit("firma_takeover_request",table.concat({id,u,v,w},"|"))
                    end
                end
            end
            if not (former(k) or available(k)) then continue end
            local rumor=not known(k)
            if not rumor then
                table.insert(posts,table.concat({id,u,v,w,force(k)},"|"))
                local tip=tips[k]
                local advice=tip and (tip.actual~=force(k) and "Desatualizado" or tostring(tip.num).." defensores") or "Consultar"
                table.insert(report,table.concat({id,reclaim and 1 or 0,advice,500},"|"))
            end
            local label=rumor and "Boato de boca rival" or site(k).name
            local info=rumor and "Procure em 60 m" or gangs[id] or "Rival"
            local mode=rumor and "lead" or "known"
            if active and active.k==k then mode="fight";info=active.count or "Iniciando" end
            table.insert(rows,table.concat({id,label,info,u,v,w,mode},"|"))
        end
        order=nil
        local payload=table.concat(rows,";")
        local patrol=table.concat(posts,";")
        local allied=table.concat(claims,"")
        if refresh or patrol~=api.patrol or allied~=api.allied or tick>=(api.heartbeat or 0) then
            api.patrol,api.allied,api.heartbeat=patrol,allied,tick+120
            emit("firma_rival_posts",patrol)
            emit("firma_taken_sites",allied)
        end
        local status=readonly and "locked" or request and "busy" or cred==0 and "hire" or "ready"
        local brief=table.concat({status,2000,cred,message},"|").."\n"..table.concat(report,";")
        if refresh or brief~=api.report then api.report=brief;emit("firma_intel_report",brief) end
        if refresh or last~=payload then refresh,last=false,payload;emit("firma_rivals",payload) end
    end
    return api
end
return M