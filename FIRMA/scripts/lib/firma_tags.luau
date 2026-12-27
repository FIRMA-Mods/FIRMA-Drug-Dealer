-- World-anchored tags. Only render on a traced static wall facing the viewer.
local M={}
local colors={{0.14,1,0.57},{0.2,0.68,1},{1,0.75,0.1},{0.92,0.15,0.25},{0.77,0.36,1},{1,0.52,0.13},{0.24,0.95,0.9},{0.96,0.94,0.87},{1,0.29,0.68}}
-- Continuous stencil strokes for F K G P F S L K M.
local paths={"060040021232","060003400346","400006464323","0600404303","0600500323","400003434606","000646","0040034606","0600234046"}
function M.new(host)
    local ui=host.ui
    if not ui or not ui.on_hud or not ui.draw_line or not ui.viewport_size then return function() end end
    local live,cache,nextProbe={}, {},0
    local bx,by=buffer.create(16),buffer.create(16)
    local hit,at,norm,ent=buffer.create(16),buffer.create(32),buffer.create(32),buffer.create(32)
    local function call(...)
        local ok,v=pcall(host.native.call,...)
        if ok then return v end
    end
    local function ray(ped,x,y,z,u,v,w)
        local id=call("0x5CE1AA79C886F927","v3,v3,i32,h,i32->i32",x,y,z,u,v,w,1,ped,0)
        if not id or call("0xAEF704E212175383","i32,buf,buf,buf,buf,b->i32",id,hit,at,norm,ent,false)~=2 then return end
        if buffer.readi32(hit,0)==0 then return false end
        return {x=buffer.readf32(at,0),y=buffer.readf32(at,4),z=buffer.readf32(at,8),nx=buffer.readf32(norm,0),ny=buffer.readf32(norm,4)}
    end
    ui.on_hud(function()
        if not live.color then return end
        local w,h=ui.viewport_size()
        local c=live.color
        for i=3,#live,2 do
            local x,y,u,v=live[i-2]*w,live[i-1]*h,live[i]*w,live[i+1]*h
            ui.draw_line(x,y,u,v,0.05,0.04,0.04,0.8,live.width+2)
            ui.draw_line(x,y,u,v,c[1],c[2],c[3],0.95,live.width)
        end
    end)
    return function(tick,t,p)
        table.clear(live)
        if not t or not t.hx or not t.hy or not t.hz or not p or not p.x or (p.x-t.hx)^2+(p.y-t.hy)^2>45^2 then return end
        local ped=call("PLAYER::PLAYER_PED_ID","->h")
        if not ped then return end
        local a=cache[t.i]
        if not a and tick>=nextProbe then
            nextProbe=tick+11
            local angle=math.floor(tick/11)*math.pi/6
            local target=ray(ped,t.hx,t.hy,t.hz+1.5,t.hx+math.cos(angle)*13,t.hy+math.sin(angle)*13,t.hz+1.5)
            if target and target.nx^2+target.ny^2>0.98 then
                a=target
                cache[t.i]=target
            end
        end
        if not a then return end
        local d=math.sqrt((a.x-p.x)^2+(a.y-p.y)^2+(a.z-p.z)^2)
        if d>30 or (p.x-a.x)*a.nx+(p.y-a.y)*a.ny<1 then return end
        if not a.check or tick>=a.check then
            a.check=tick+8
            a.visible=ray(ped,p.x,p.y,p.z+0.5,a.x+a.nx*0.1,a.y+a.ny*0.1,a.z)==false
        end
        if not a.visible then return end
        local path=paths[t.gang+1]
        if not path then return end
        for i=1,#path,2 do
            local side=(tonumber(path:sub(i,i))-2)*0.23
            local lift=(3-tonumber(path:sub(i+1,i+1)))*0.23
            if call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD","v3,buf,buf->b",a.x-side*a.ny,a.y+side*a.nx,a.z+lift,bx,by)~=true then return end
            table.insert(live,buffer.readf32(bx,0));table.insert(live,buffer.readf32(by,0))
        end
        live.width=math.clamp(65/d,2,22)
        live.color=colors[t.gang+1]
    end
end
return M
