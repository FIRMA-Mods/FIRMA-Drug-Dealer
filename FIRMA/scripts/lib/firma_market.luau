-- Sales pressure is actual throughput, not a warehouse's unsold inventory.
-- Base quality affects individual prices in firma_ops before this modifier.
local M={}
function M.new(host)
    local fronts={}
    pcall(host.events.on,"firma_fronts",function(raw)
        if type(raw)~="string" then return end
        fronts={}
        for row in raw:gmatch("[^;]+") do
            local x,y,r=row:match("^([%d%.%-]+)|([%d%.%-]+)|([%d%.]+)$")
            if tonumber(x) and tonumber(y) and tonumber(r) then
                table.insert(fronts,{tonumber(x),tonumber(y),tonumber(r)})
            end
        end
    end)
    return function(s,pos,pressure,competition,area)
        local conflict=s.zone=="war" or (s.alert or 0)>0
        if pos then
            for _,f in ipairs(fronts) do
                if math.abs(pos[1]-f[1])<=f[3]+65 and math.abs(pos[2]-f[2])<=f[3]+65 then conflict=true end
            end
        end
        local police=(s.policeRaid or 0)>0 and 50 or math.floor((s.investigation or 0)*0.28+(s.heat or 0)*0.10)
        -- The next buyer can be affected by a conflict or a raid, never by
        -- the player's other sites. No local price or shortage modifier.
        local demand=(area==5 and 6 or 0)-police-(conflict and 30 or 0)
        return {demand=demand,price=0,conflict=conflict,police=police}
    end
end
return M
