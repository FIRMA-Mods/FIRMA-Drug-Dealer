-- Cost plus gross markup, before payroll and commissions.
local P={multiple=3,alert=5000}
local reference={["Purple Drank"]=125,["THC Vapes"]=12,Cocaine=858/28,Crystal=195/28,Weed=150/28,Acid=85/28,MDMA=800/28,
    Steroids=560/28,Crack=1000/28,Percocets=500/28,Shrooms=130/28}
function P.base(name,n,cost,price)
    return math.max(price,math.ceil((cost or (reference[name] or 0)*n)*P.multiple-0.00001))
end
function P.push(a,n,cost)
    if n>0 then table.insert(a,{n=n,cost=cost}) end
end
function P.read(raw)
    local a={}
    for q,c in (raw or ""):gmatch("(%d+):([%d.?]+)") do P.push(a,tonumber(q),tonumber(c)) end
    return a
end
function P.write(a)
    local out={}
    for _,r in ipairs(a) do table.insert(out,r.n..":"..(r.cost and string.format("%.6f",r.cost) or "?")) end
    return table.concat(out,",")
end
function P.take(a,n,consume)
    local total,known=0,true
    for _,r in ipairs(a or {}) do
        if n<=0 then break end
        local q=math.min(n,r.n)
        local cost=r.cost and r.cost*q/r.n
        if cost then total+=cost else known=false end
        if consume then
            r.n-=q
            if cost then r.cost-=cost end
        end
        n-=q
    end
    if consume then while a[1] and a[1].n==0 do table.remove(a,1) end end
    if known and n==0 then return total end
    return nil
end
return P
