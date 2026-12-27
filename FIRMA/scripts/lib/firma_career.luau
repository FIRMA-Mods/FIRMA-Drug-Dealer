-- FIRMA - shared career. Change pace to 0.5 for half speed, 2 for double.
local C = {
    pace=1,
    network={corner=2,home=3}, -- points per completed sale, not per gram
    names={"Novato","Vendedor","Conhecido","Distribuidor","Gerente","Empresário","Chefe","Magnata","Barão","Lenda"},
    points={0,100,350,800,1500,3000,6000,12000,25000,50000},
    -- Approximate completed orders per rank, 300 total at pace=1.
    orders={5,10,15,20,30,40,50,60,70},
    gates={1,3,5,7},
    loss=0.5,
}
function C.rank(score)
    for i=#C.points,1,-1 do if score>=C.points[i] then return i end end
    return 1
end
function C.gate(score)
    for i=#C.gates,1,-1 do if score>=C.points[C.gates[i]] then return i end end
    return 1
end
function C.load(get,set,legacy)
    C.set=set
    local ok,v=pcall(get,"firma_career_v1")

    local r,t,g=tostring(v):match("^(%d+),(%d+),([1-4])$")
    C.readonly=not ok or (v~=nil and v~="" and not r)
    C.score=tonumber(r) or C.points[C.gates[legacy]]
    C.trust=tonumber(t) or 20
    C.unlocked=math.max(tonumber(g) or legacy,C.gate(C.score))
    if not r then C.save() end
end
function C.save()
    if C.readonly then return end
    C.set("firma_career_v1",C.score..","..C.trust..","..C.unlocked)
end
function C.open(g)
    C.unlocked=math.max(C.unlocked,g)
    C.save()
end
function C.admin(g)
    C.score=C.points[C.gates[g]]
    C.unlocked=g
    C.save()
end
function C.networkSale(source)
    local delta=C.network[source]
    if C.readonly or not delta or delta<=0 then return end
    local old=C.rank(C.score)
    C.score=math.min(C.points[#C.points],C.score+math.max(1,math.floor(delta*C.pace+0.5)))
    C.unlocked=math.max(C.unlocked,C.gate(C.score))
    C.save()
    local rank=C.rank(C.score)
    if rank>old then return C.names[rank] end
end
function C.result(success)
    local i=C.rank(C.score)
    local j=math.min(i,#C.orders)
    if not success and i>1 and C.score==C.points[i] then j=i-1 end
    local step=(C.points[j+1]-C.points[j])/C.orders[j]*C.pace
    local delta=math.max(1,math.ceil(step*(success and 1 or C.loss)))
    C.score=math.clamp(C.score+(success and delta or -delta),0,C.points[#C.points])
    C.trust=math.clamp(C.trust+(success and 1 or -3),0,100)
    C.unlocked=math.max(C.unlocked,C.gate(C.score))
    C.save()
    local rank=C.rank(C.score)
    if rank~=i then return C.names[rank] end
end
function C.tail()
    local r=C.rank(C.score)
    return "|"..r.."|"..C.names[r].."|"..C.score.."|"..C.points[r].."|"..(C.points[r+1] or 0).."|"..C.trust
end
return C
