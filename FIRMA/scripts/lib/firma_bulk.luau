-- Plug presets count packages. Display units never affect the transaction.
local B={}
local sizes={1,5,10,25,50,100,250,500,1000}
function B.next(n,stock)
    local max=0
    for _,count in stock do max=math.max(max,count) end
    if n==0 then return 1 end
    for _,size in sizes do
        if size>n and size<max then return size end
    end
    return 0
end
function B.label(n)
    return "Quantidade: "..(n==0 and "máximo" or n.."x").." >"
end
function B.count(n,stock)
    return math.clamp(math.floor(stock),0,n==0 and 1000 or n)
end
function B.qty(units,name,n)
    if name=="Cannabis Vape Oil" then return units.qty(5*n,"THC Vapes") end
    return units.qty(n*(name=="Purple Drank" and 8 or name=="Molly" and 1 or 28),name)
end
return B
