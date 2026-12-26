-- Traffic Plow. No handling edits, player velocity writes or persistent entity flags.
local Plow = {}
local abs, min, max, sqrt = math.abs, math.min, math.max, math.sqrt
local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end
local function sane(a, b, c, bound)
    return abs(a) < bound and abs(b) < bound and abs(c) < bound
end
local bindPhysics

-- Project onto the car's horizontal forward/right axes. Only react to a
-- short, closing trajectory, not a permanent radius around the player.
function Plow.impulse(level, speed, along, lateral, height, relativeF, relativeR, side)
    if level < 1 or level > 5 or speed < 3.5 or speed > 125 then return end
    if along < 0.45 or abs(height) > 1.45 or abs(lateral) > 2.05 then return end
    local closing = -relativeF
    if closing < 1.2 or closing > 210 then return end
    local reach = 4.55 + min(2.65, closing * 0.065)
    if along > reach then return end
    local predicted = lateral + relativeR * clamp((along - 4.15) / closing, 0, 0.10)
    if abs(predicted) > 1.72 then return end
    local direction = if abs(predicted) < 0.16 then side elseif predicted > 0 then 1 else -1
    local strength = (0.4 + 0.2 * level) * clamp((speed + closing) / 32, 0.45, 1.24)
    -- Prefer a sideways deflection for oncoming cars. Limit the change in
    -- forward speed so an oncoming truck doesn't reverse at highway speed.
    local push = min(38, closing * 0.7 + 6 * strength)
    local kick = direction * (10 + level * 2.5) * strength
    local lift = (1.6 + 1.85 * level) * strength
    return push, kick, lift
end

function Plow.start(api)
    local level = tonumber(api.storage.get("level")) or 3
    level = math.floor(clamp(level, 0, 5))
    local enabled = api.storage.get("enabled")
    if enabled == nil then enabled = true end
    local last, notice, hits = 0, 0, 0
    local physics = nil
    local function save()
        notice = 2.5
        api.storage.set("level", level)
        api.storage.set("enabled", enabled)
    end
    local function build()
        local ok, fn = pcall(bindPhysics, api)
        physics = if ok then fn else nil
        if not ok then api.log("[TrafficPlow] native binding failed: " .. tostring(fn)) end
    end
    build()
    api.on_tick(function(dt)
        local step = clamp(tonumber(dt) or 0.016, 0.001, 0.25)
        notice = max(0, notice - step)
        last += step
        if api.input.just_pressed(0xDB) then level = max(0, level - 1); enabled = level > 0; save() end
        if api.input.just_pressed(0xDD) then level = min(5, level + 1); enabled = true; save() end
        if api.input.just_pressed(0xDC) then
            if level == 0 then level = 3; enabled = true else enabled = not enabled end
            if enabled and not physics then build() end
            save()
        end
        if not enabled or level == 0 or not physics then return end
        local ok, pushed = pcall(physics, last, level)
        if not ok then
            api.log("[TrafficPlow] tick error: " .. tostring(pushed))
            physics = nil; enabled = false; notice = 5
        elseif pushed then
            hits += 1
            if hits <= 3 then api.log("[TrafficPlow] impulse requested, level=" .. tostring(level)) end
        end
    end)
    api.ui.on_hud(function()
        if notice <= 0 then return end
        local w, h = api.ui.viewport_size()
        if not w or w <= 0 or not h or h <= 0 then return end
        local state = if not physics then "异常 ERR" elseif enabled and level > 0 then "开启 ON" else "关闭 OFF"
        local x, y = w * 0.5 - 123, h * 0.13
        api.ui.draw_rect(x, y, 246, 48, 0.07, 0.04, 0.05, 0.90, 7)
        api.ui.draw_text(x+12, y+6, string.format("开路先锋  %s   %d/5", state, level), 1, 0.92, 0.85, 1)
        for i=1,5 do
            local lit = physics and enabled and i <= level
            api.ui.draw_rect(x+12+(i-1)*45, y+32, 41, 6, if lit then 1 else 0.3, 0.19, 0.18, 1, 2)
        end
    end)
    api.log("[TrafficPlow] 0.1.1-alpha ready; [ ] level, \\ toggle")
end

function bindPhysics(api)
    local call = api.native.call
    local function exists(h)
        return api.native.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    end
    local function driver(car)
        return call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", car, -1)
    end
    local function roadCar(car)
        -- The 1.0.2.1 correction table and the name map disagree on CAR/BUS.
        -- Use wheel contact and exclude known non-road categories instead.
        if not call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", car) then return false end
        local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
        return not call("VEHICLE::IS_THIS_MODEL_A_BIKE", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_BICYCLE", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_PLANE", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_BOAT", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_TRAIN", "u64->b", model)
    end
    local function mission(h)
        return call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", h)
    end
    local function position(h)
        return call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    end
    local function velocity(h)
        return call("ENTITY::GET_ENTITY_SPEED_VECTOR", "h,b->v3", h, false)
    end
    local cooldown, nextCleanup, side = {}, 0, 1
    return function(now, level)
        if now >= nextCleanup then
            for h, expiry in pairs(cooldown) do
                if now >= expiry then cooldown[h] = nil end
            end
            nextCleanup = now + 2
        end
        if not api.native.available() or call("CAMERA::IS_SCREEN_FADED_OUT", "->b") then return end
        local me = call("PLAYER::PLAYER_PED_ID", "->h")
        if not exists(me) then return end
        local car = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", me, false)
        if not exists(car) or driver(car) ~= me then return end
        local vx, vy, vz = velocity(car)
        if not sane(vx, vy, vz, 130) or vx*vx + vy*vy < 12.25 then return end
        local fx, fy, fz = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", car)
        if not sane(fx, fy, fz, 1.1) then return end
        local len = sqrt(fx*fx + fy*fy)
        if len < 0.7 then return end
        fx, fy = fx / len, fy / len
        local speed = vx*fx + vy*fy
        if speed < 3.5 then return end
        local x, y, z = position(car)
        if not sane(x, y, z, 100000) then return end
        -- One query centred ahead, radius smaller than the offset to avoid self.
        local target = call("VEHICLE::GET_CLOSEST_VEHICLE", "v3,f32,u64,i32->h",
            x + 4.6*fx, y + 4.6*fy, z, 4.35, 0, 70)
        if target == car or not exists(target) or (cooldown[target] or 0) > now then return end
        local tx, ty, tz = position(target)
        if not sane(tx, ty, tz, 100000) then return end
        local dx, dy = tx - x, ty - y
        local along, lateral = dx*fx + dy*fy, dx*fy - dy*fx
        if along < 0.45 or along > 7.2 or abs(lateral) > 2.05 or abs(tz-z) > 1.45 then return end
        if not roadCar(car) or call("ENTITY::IS_ENTITY_IN_AIR", "h->b", car) then return end
        if not roadCar(target) or mission(target) or call("ENTITY::IS_ENTITY_ATTACHED", "h->b", target)
            or call("ENTITY::IS_ENTITY_IN_AIR", "h->b", target) then return end
        local npc = driver(target)
        if npc == me or not exists(npc) or call("PED::IS_PED_A_PLAYER", "h->b", npc) or mission(npc) then return end
        local ux, uy, uz = velocity(target)
        if not sane(ux, uy, uz, 130) or abs(uz) > 6 then return end
        local df, dr = (ux-vx)*fx + (uy-vy)*fy, (ux-vx)*fy - (uy-vy)*fx
        local push, kick, lift = Plow.impulse(level, speed, along, lateral, tz-z, df, dr, side)
        if not push then return end
        local ox, oy = ux + fx*push + fy*kick, uy + fy*push - fx*kick
        local scale = min(1, 78 / max(1, sqrt(ox*ox + oy*oy)))
        if not exists(target) or driver(target) ~= npc or driver(car) ~= me then return end
        call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", target, ox*scale, oy*scale, min(17, max(0, uz) + lift))
        cooldown[target] = now + 1.25
        side = -side
        return true
    end
end

return Plow
