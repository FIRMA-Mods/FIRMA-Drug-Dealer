-- A single world simulation owned by drug_turf. Player territory and influence
-- remain in the existing terr / terr_c records. Days come from gs_day only.
local M={}
local names={"Vega","Sol","Mar","Lobo","Rosa","Nico","Paz","Cruz"}
local key="firma_factions_v1"
function M.new(io)
    local factions=io.gangs
    local day,records,history,locked=0,{}, {},false
    local first=table.clone(io.names)
    for i in ipairs(factions) do records[i]={0,0,0,0,0,0} end
    -- generation, defeats, proposed days, expiry, next negotiation, defensive alliance expiry
    local ok,data=pcall(io.load,key)
    if not ok then locked=true
    elseif data~=nil and data~="" then
        locked=not pcall(function()
            local parts=string.split(data,";")
            assert(#parts>=#factions+1 and #parts<=#factions+9)
            day=tonumber(parts[1]:match("^1:(%d+)$"))
            assert(day and day<1e8)
            local decoded={}
            for i in ipairs(factions) do
                local fields=string.split(parts[i+1],",")
                assert(#fields==5 or #fields==6)
                fields[6]=fields[6] or "0"
                for j,v in ipairs(fields) do
                    fields[j]=tonumber(v:match("^%d+$"))
                    assert(fields[j] and fields[j]<1e8)
                end
                assert(fields[3]<=5)
                decoded[i]=fields
            end
            for j=#factions+2,#parts do
                assert(not parts[j]:find("[|\n]"))
                table.insert(history,parts[j])
            end
            records=decoded
        end)
    end
    local function leader(i)
        local n=records[i][1]
        io.names[i]=n==0 and first[i] or names[(i+n-2)%#names+1].." "..(n+1)
    end
    for i in ipairs(factions) do leader(i) end
    local notices,undo={},nil
    local function checkpoint()
        local copy={}
        for i,r in ipairs(records) do copy[i]=table.clone(r) end
        local d,old=day,table.clone(history)
        return function()
            day,records,history=d,copy,old
            for i in ipairs(records) do leader(i) end
        end
    end
    local rollback=checkpoint()
    local function failed()
        locked=true
        rollback()
        if undo then undo();undo=nil end
        table.clear(notices)
        io.say("Falha ao salvar. Faccoes em modo protegido.")
        return false
    end
    local function log(s)
        local text="D"..day.." "..s:gsub("[;|\n]"," ")
        table.insert(history,1,text)
        history[9]=nil
        table.insert(notices,s)
    end
    local function save()
        if locked then return end
        local parts={"1:"..day}
        for _,r in ipairs(records) do table.insert(parts,table.concat(r,",")) end
        for _,v in ipairs(history) do table.insert(parts,v) end
        local encoded=table.concat(parts,";")
        local success,result=pcall(io.save,key,encoded)
        local read,value=pcall(io.load,key)
        if not success or result==false or not read or value~=encoded then return failed() end
        rollback=checkpoint()
        undo=nil
        for _,msg in ipairs(notices) do io.say(msg) end
        table.clear(notices)
        return true
    end
    local function partner(i,at)
        -- Pairs rotate every six days. Allies never take blocks from each other.
        local j=(i-1+math.floor((at or day)/6))%#factions
        return ((j%2==0 and i or i-2)%#factions)+1
    end
    local function count(i)
        local n=0
        for _,t in ipairs(io.blocks) do if not t.void and t.gang==i then n+=1 end end
        return n
    end
    local api={}
    function api.ally(i) return partner(i) end
    -- One negotiated defensive alliance. A ceasefire remains the only
    -- non-aggression timer; its expiration/breach also ends all support.
    function api.allied(i)
        local s=io.states[i]
        return not locked and s and s.t>0 and records[i][6]>day
    end
    function api.support()
        for i in ipairs(records) do if api.allied(i) then return i end end
    end
    function api.breach(i)
        if locked or not records[i] or records[i][6]<=day then return end
        records[i][6]=0
        log("Aliança rompida com "..factions[i].name)
        save()
    end
    local function front(resolution)
            local winner,victim,best
            local strength={}
            for i in ipairs(factions) do strength[i]=count(i) end
            for _,a in ipairs(io.blocks) do
                if a.void or a.gang==0  then continue end
                for _,b in ipairs(io.blocks) do
                    if b.void or b.gang==0 or a.gang==b.gang or partner(a.gang,resolution-1)==b.gang  then continue end
                    local dx,dy=math.max(0,math.abs(a.x-b.x)-a.r-b.r),math.max(0,math.abs(a.y-b.y)-a.r-b.r)
                    if dx*dx+dy*dy>900^2 then continue end
                    local score=(a.i*17+b.i*29+resolution*a.i*3)%101+(b.home==a.gang and 24 or 0)+math.min(6,strength[partner(a.gang,resolution-1)])-strength[a.gang]
                    if not best or score>best then best,winner,victim=score,a,b end
                end
            end
        return winner,victim
    end
    function api.front()
        if locked or day%2==0 then return end
        return front(day+1)
    end
    local function publish()
        local winner,victim=api.front()
        if io.front then io.front(winner,victim) end
        local lines={}
        for i,g in ipairs(factions) do
            local s,r=io.states[i],records[i]
            local relation=api.allied(i) and "Alianca "..s.t.."d" or s.t>0 and "Pacto "..s.t.."d" or s.sp>0 and "Fornecedor" or s.p==1 and "Acordo" or s.a>=io.angry and "Hostil" or "Neutra"
            local action=locked and "Protegido" or s.t>0 and "Em vigor" or r[3]>0 and "Oferta" or r[5]>day and "Aguarde "..(r[5]-day).."d" or "Propor"
            if api.allied(i) then action="Apoio"
            elseif not locked and s.t>0 and s.a==0 and s.h==1 and not api.support() then action="Aliar" end
            table.insert(lines,table.concat({g.name,io.names[i],count(i),relation,factions[partner(i)].name,action,r[3],math.max(0,r[4]-day),day,s.a},"|"))
        end
        io.emit("firma_diplomacy_state",table.concat(lines,";").."\n"..table.concat(history,";"))
    end
    function api.defeat(i,independent)
        if locked or not records[i] then return end
        local r=records[i]
        r[2]+=1
        if r[2]>=2 or count(i)==0 then
            r[1],r[2],r[3]=r[1]+1,0,0
            leader(i)
            log(io.names[i].." assume "..factions[i].name)
        end
        if save() and not independent then
            pcall(io.emit,"firma_defeated",table.concat({i,r[1],r[2]},"|"))
        end
    end
    function api.day()
        if locked then return end
        day+=1
        for i,r in ipairs(records) do
            if r[6]>0 and not api.allied(i) then
                r[6]=0
                log("Fim da aliança com "..factions[i].name)
            end
            if r[3]>0 and r[4]<=day then r[3]=0;log("Proposta expirada: "..factions[i].name) end
        end
        if day%2==1 then
            local a,b=api.front()
            if b then log(factions[a.gang].name.." disputa "..b.name.." com "..factions[b.gang].name) end
        end
        if day%2==0 and not io.busy() then
            local winner,victim=front(day)
            if victim and (not io.available(victim) or not io.available(winner)) then
                log("Defesa manteve "..victim.name)
                victim=nil
            end
            if victim then
                local loser,men=victim.gang,victim.men
                victim.gang,victim.men=winner.gang,nil
                undo=function()
                    victim.gang,victim.men=loser,men
                    pcall(io.changed,victim)
                end
                local ok,status=pcall(io.changed,victim)
                if not ok or status==false then failed();publish();return end
                log(factions[winner.gang].name.." tomou "..victim.name.." de "..factions[loser].name)
                api.defeat(loser,true)
            end
        end
        if locked then return end
        if day%3==1 then
            for j=1,#factions do
                local i=(day+j-2)%#factions+1
                local r,s=records[i],io.states[i]
                if s.h==1 and s.a<io.angry and s.t==0 and r[3]==0 and r[5]<=day then
                    r[3],r[4]=2,day+2
                    log(factions[i].name.." oferece pacto de 2 dias")
                    break
                end
            end
        end
        save()
        publish()
    end
    local pending
    io.on("firma_diplomacy_action",function(msg)
        if type(msg)=="string" and #msg<48 and not pending then pending=msg end
    end)
    function api.step(refresh)
        if pending then
            local id,action,stamp,offer=pending:match("^(%d+):(%a+):(%d+):(%d+)$")
            pending=nil
            local i=tonumber(id)
            local r,s=records[i],io.states[i]
            if locked or not r or io.busy() or tonumber(stamp)~=day or tonumber(offer)~=r[3] then
                io.say("Negociacao indisponivel. Confira o painel.")
            elseif action=="ally" and s.t>0 and s.a==0 and s.h==1 and not api.support() then
                r[6]=day+s.t
                log("Aliança defensiva com "..factions[i].name.." por "..s.t.."d")
                save()
            elseif s.t>0 or r[5]>day then
                io.say("Negociação indisponível. Confira o painel.")
            elseif action=="offer" and r[3]==0 then
                if s.a>=io.angry or s.h~=1 then io.say("Conheca a faccao e resolva a hostilidade primeiro.")
                else
                    r[3],r[4]=s.a==0 and 3 or 1,day+2
                    log(factions[i].name.." responde: "..r[3].."d de pacto")
                    save()
                end
            elseif r[3]>0 then
                if action=="counter" and r[3]<4 and s.a==0 then
                    r[3]=4
                    log(factions[i].name.." aceita negociar 4 dias")
                elseif action=="agree" and s.a<io.angry then
                    local previous=s.t
                    undo=function() s.t=previous;pcall(io.commit) end
                    s.t=r[3]
                    r[5],r[3]=day+s.t+3,0
                    local ok,status=pcall(io.commit)
                    if not ok or status==false then failed();publish();return end
                    log("Pacto com "..factions[i].name.." por "..s.t.."d")
                elseif action=="reject" then
                    r[3],r[5]=0,day+2
                    log("Recusado: "..factions[i].name)
                else io.say("Proposta recusada. Confira a hostilidade.") end
                save()
            end
            refresh=true
        end
        if refresh then publish() end
    end
    return api
end
-- Maintain a neutral strip on weakened edges, never extend a territory
-- through its neighbours. Keep occupied corner crews inside the same block.
function M.side(base,owner,control,extent)
    local weakness=owner==0 and (100-control) or control
    local band=math.clamp(math.floor(weakness/20),0,4)
    local size=math.floor(base*(100-3*band)/100+0.5)
    return math.min(base,math.max(size,math.ceil((extent or 0)*2)))
end
return M
