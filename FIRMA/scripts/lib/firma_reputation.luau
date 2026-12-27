-- FIRMA. One save per faction, independent of the original gangs/gorders strings.
-- Scores move on outcomes only, never from time spent offline or menu requests.
local defaults = { 5, 0, 70 }
-- Respect, fear, vulnerability. Event names are private to drug_turf.
local effects = {
    war_won       = { 10, 25, -20 },
    war_lost      = { -4, -15, 14 },
    block_won     = { 8, 8, -10 },
    block_lost    = { -3, -6, 8 },
    defended      = { 5, 12, -9 },
    held_up       = { -2, -5, 10 },
    kept_word     = { 3, 0, -3 },
    fulfilled     = { 12, 0, -10 },
    missed        = { -8, 0, 8 },
    broke_truce   = { -10, 3, 5 },
}
local function clamp(v) return math.clamp(v,0,100) end
local function key(g) return "firma_rep_v1_"..g end

return function(api,events,config,states)
    local R,profiles={},{}
    local last,asked=nil,true
    for g in ipairs(config.rival.gangs) do
        local ok,v=pcall(api.load,key(g))
        local a,b,c=tostring(v):match("^(%d+),(%d+),(%d+)$")
        local readonly=not ok or (v~=nil and v~="" and not a)
        profiles[g]={
            respect=clamp(tonumber(a) or defaults[1]),
            fear=clamp(tonumber(b) or defaults[2]),
            vulnerability=clamp(tonumber(c) or defaults[3]),
            readonly=readonly,
        }
        if readonly then api.log("Firma: preserving unreadable gang record "..g) end
    end
    function R.record(g,event)
        local p,e=profiles[g],effects[event]
        if not p or not e then return end
        p.respect=clamp(p.respect+e[1])
        p.fear=clamp(p.fear+e[2])
        p.vulnerability=clamp(p.vulnerability+e[3])
        if not p.readonly then
            local ok=pcall(api.save,key(g),table.concat({p.respect,p.fear,p.vulnerability},","))
            if not ok then api.log("Firma: could not save gang record "..g) end
        end
    end
    -- Only changes the existing roll after all hostility/cooldown checks.
    function R.chance(g,base)
        local p=profiles[g]
        if not p or base<=0 then return base end
        local scale=math.clamp(1+(p.vulnerability-defaults[3])*0.01-p.fear*0.004,0.4,1.3)
        return math.clamp(math.floor(base*scale+0.5),1,100)
    end
    -- One fewer introduction with a known, respected name; one extra for intimidation.
    function R.asks(g,base)
        local p=profiles[g]
        if not p then return base end
        return math.max(1,base+(p.fear>=65 and 1 or 0)-(p.respect>=35 and 1 or 0))
    end
    function R.cool(g,base)
        local p=profiles[g]
        return base+((p and p.respect>=35 and p.fear<65 and base>0) and 1 or 0)
    end
    function R.sync(war,force)
        local rows={}
        for g,gang in ipairs(config.rival.gangs) do
            local s,p=states[g],profiles[g]
            if s and s.h==1 then
                local status=war==g and "Guerra" or s.t>0 and "Tregua" or s.a>=config.gang.angry and "Hostil"
                    or s.sp>0 and "Parceira" or s.p==1 and "Acordo"
                    or (s.w>0 or p.vulnerability>=85) and "Desconfiada" or "Neutra"
                rows[#rows+1]=table.concat({g,gang.short or gang.name,p.respect,p.fear,p.vulnerability,status},"|")
            end
        end
        local value=table.concat(rows,";")
        if force or asked or value~=last then
            local ok=pcall(events.emit,"firma_reputation",value)
            if ok then last,asked=value,false end
        end
    end
    pcall(events.on,"firma_reputation_ask",function() asked=true end)
    return R
end
