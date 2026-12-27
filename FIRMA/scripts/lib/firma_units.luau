-- Firma: canonical inventory counts never pass through display rounding.
local U = {us=false}
local counted={Acid=true,Percocets=true,["THC Vapes"]=true}
local function decimal(n,places)
    local s=string.format("%."..places.."f",n):gsub("0+$",""):gsub("%.$","")
    return (s:gsub("%.",","))
end
function U.mass(n,us)
    if us==nil then us=U.us end
    if us then
        if n>=907184.74 then return decimal(n/907184.74,4).." short ton" end
        if n>=453.59237 then return decimal(n/453.59237,3).." lb" end
        return decimal(n/28.349523125,3).." oz"
    end
    if n>=1000000 then return decimal(n/1000000,6).." t" end
    if n>=1000 then return decimal(n/1000,3).." kg" end
    return n.." g"
end
function U.qty(n,name)
    if name=="Purple Drank" then return n..(n==1 and " dose" or " doses") end
    if counted[name] then return n.." un." end
    return U.mass(n)
end
function U.text(s)
    if type(s)~="string" or not s:find(" g",1,true) then return s end
    for _,name in {"Purple Drank","Acid","THC Vapes","Percocets"} do
        if s:find(name,1,true) then
            s=s:gsub("(%d+) g de "..name.."%f[%W]",function(n) return U.qty(tonumber(n),name).." de "..name end)
            s=s:gsub("(%d+) g restantes",function(n) return U.qty(tonumber(n),name).." restantes" end)
        end
    end
    return (s:gsub("(%d+) g%f[%W]",function(n) return U.mass(tonumber(n)) end))
end
function U.start(host,listen)
    if host.storage then
        local ok,val=pcall(host.storage.get,"firma_mass_us")
        if ok then U.us=val=="1" end
    end
    if listen then
        pcall(host.events.on,"firma_units",function(val)
            if val=="0" or val=="1" then
                U.us=val=="1"
                if host.storage then pcall(host.storage.set,"firma_mass_us",val) end
            end
        end)
    end
end
function U.toggle(host)
    U.us=not U.us
    local v=U.us and "1" or "0"
    if host.storage then pcall(host.storage.set,"firma_mass_us",v) end
    pcall(host.events.emit,"firma_units",v)
end
return U
