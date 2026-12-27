-- Individual purchase state for each recorded property.
local M={}
function M.inside(x,y,z,interior,reference,onFoot,property)
    local at=property.at
    local bounds=property.lot or {}
    if not onFoot or not interior or interior<=0 or math.abs(z-at[3])>5 then return false end
    if reference and reference~=0 and reference~=interior then return false end
    if (x-at[1])^2+(y-at[2])^2>12^2 then return false end
    if #bounds==0 then return (x-at[1])^2+(y-at[2])^2<=8^2 end
    local inside=false
    for i,a in ipairs(bounds) do
        local b=bounds[i%#bounds+1]
        if (a[2]>y)~=(b[2]>y) and x<(b[1]-a[1])*(y-a[2])/(b[2]-a[2])+a[1] then inside=not inside end
    end
    return inside
end

function M.new(storage,property,standalone)
    local key=property.saveKey or "firma_home_"..property.id.."_v1"
    local name=property.name
    local state={age=5,ask=0,dirty=standalone}
    local function load()
        local ok,raw=pcall(storage.get,key)
        if not ok then return false end
        if raw==nil or raw=="" then return true end
        if type(raw)~="string" then return false end
        local mode,stamp=raw:match("^(%a+)|([1-9]%d*)$")
        if mode~="active" and mode~="closed" and mode~="residential" and mode~="sold" then return false end
        state.mode,state.bound=mode,stamp
        return true
    end
    state.ready=load()
    if standalone and state.ready then
        state.stamp=state.bound
        if state.mode=="sold" then state.mode,state.bound,state.stamp=nil,nil,nil end
        state.absent=not state.stamp
    end
    local function write(mode)
        local raw=mode and mode.."|"..state.stamp or ""
        local ok,result=pcall(storage.set,key,raw)
        local read,value=pcall(storage.get,key)
        if not ok or result==false or not read or value~=raw then return false end
        state.mode,state.bound=mode,mode and state.stamp or nil
        return true
    end
    function state.acquire()
        if not standalone or not state.ready or state.stamp then return false end
        state.stamp="1"
        if not write("residential") then state.stamp=nil; return false end
        state.absent,state.dirty=false,true
        return true
    end
    function state.retire()
        if not standalone or state.status()~="active" or not write("residential") then return false end
        state.ask,state.offer,state.dirty=0,nil,true
        return true
    end
    function state.sell()
        if not standalone or state.mode~="residential" or not write("sold") then return false end
        state.absent,state.dirty,state.stamp,state.bound,state.mode,state.ask=true,true,nil,nil,nil,0
        return true
    end
    function state.signal(message)
        if standalone then return end
        local stamp=type(message)=="string" and message:match("^owned|([1-9]%d*)$") or nil
        if stamp and #stamp>20 then stamp=nil end
        if state.stamp~=stamp then state.ask=0 end
        state.stamp,state.absent,state.age=stamp,message=="absent",0
        state.dirty=true
    end
    function state.elapsed(dt)
        dt=if type(dt)=="number" and dt>0 and dt<math.huge then dt else 1/60
        if not standalone and state.age<4 and state.age+dt>=4 then
            state.stamp,state.absent,state.ask,state.dirty=nil,false,0,true
        end
        state.age+=dt
        state.ask=math.max(0,state.ask-dt)
    end
    function state.status()
        if not state.ready then return "unknown" end
        if state.bound and state.bound~=state.stamp then return "paused" end
        if state.absent then return "absent" end
        if not state.stamp then return "unknown" end
        return state.ask>0 and "confirm" or state.mode or "residential"
    end
    function state.update(inside,action)
        state.dirty=false
        if not state.ready then return false,"Registro do imovel indisponivel." end
        if state.bound and (state.absent or (state.stamp and state.stamp~=state.bound)) then
            if not write(nil) then return false,"Nao foi possivel encerrar a posse anterior." end
            state.ask=0
            return true
        end
        if not inside or action=="cancel" then state.ask=0 end
        if action~="activate" and action~="confirm" then return false end
        if not state.stamp or (state.mode and state.mode~="residential") then return false end
        if not inside then return false,"Entre a pe em "..name.." para ativar." end
        if action=="activate" then state.ask=12; return false end
        if state.ask<=0 then return false,"Confirme novamente dentro da casa." end
        state.ask=0
        if not write("active") then return false,"Nao foi possivel salvar a ativacao." end
        return false,name.." vinculada. Abra a boca pelo Firma."
    end
    function state.recover()
        if not standalone or state.status()~="closed" or not write("active") then return false end
        state.dirty=true
        return true
    end
    function state.lose()
        return state.status()=="active" and write("closed")
    end
    return state
end
return M
