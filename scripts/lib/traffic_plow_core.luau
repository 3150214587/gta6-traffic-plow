-- Traffic Plow: clear occupied and parked road vehicles without global physics changes.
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
local forward = {5, 10, 17, 25, 36}
local rebound = {0.8, 1.35, 1.98, 2.15, 2.5}
local sideways = {9, 22, 46, 68, 95}
local upward = {3, 9, 21, 30, 40}

-- Project onto the car's horizontal forward/right axes. Only react to a
-- short, closing trajectory, not a permanent radius around the player.
function Plow.impulse(level, speed, along, lateral, height, relativeF, relativeR, side)
    if level < 1 or level > 5 or speed < 2.0 or speed > 145 then return end
    if along < 0.25 or abs(height) > 1.75 or abs(lateral) > 7 then return end
    local closing = -relativeF
    if closing < -2 or closing > 240 then return end
    local reach = 5.25 + min(9.75, max(0, closing) * 0.125)
    if along > reach or (closing < 0 and along > 5) then return end
    local predicted = lateral + relativeR * clamp((along - 4.15) / max(1, closing), 0, 0.15)
    if abs(predicted) > 2.35 then return end
    local direction = if abs(predicted) < 0.16 then side elseif predicted > 0 then 1 else -1
    -- Distinct tiers even in a low-speed queue; keep headroom for oncoming cars.
    local gain = clamp(0.95 + max(0, closing) * 0.005, 0.95, 1.05)
    -- Infinite-mass limit: v_target' = v_target + 2*(v_player - v_target).
    return max(forward[level], closing * rebound[level]), direction * sideways[level] * gain, upward[level] * gain
end

function Plow.start(api)
    local level = tonumber(api.storage.get("level")) or 3
    level = math.floor(clamp(level, 0, 5))
    local enabled = api.storage.get("enabled")
    if enabled == nil then enabled = true end
    local last, notice, hits, flash = 0, 2.5, 0, 0
    local feedback, summary, reportAt = '', {}, 4
    local physics = nil
    local clock=api.time and api.time.clock
    local peak,total,samples,slow=0,0,0,0
    local function save()
        notice = 2.5
        flash = 0
        api.log(string.format('[TrafficPlow] switch=%s level=%d',tostring(enabled),level))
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
        flash = max(0, flash-step)
        local down = api.input.is_down
        local plain = not (down('CTRL') or down('SHIFT') or down('ALT'))
        if plain and api.input.just_pressed(0xDB) then level = max(0, level - 1); enabled = level > 0; save()
        elseif plain and api.input.just_pressed(0xDD) then level = min(5, level + 1); enabled = true; save()
        elseif plain and (api.input.just_pressed(0xDC) or api.input.just_pressed(0x71)) then
            if level == 0 then level = 3; enabled = true else enabled = not enabled end
            if enabled and not physics then build() end
            save()
        end
        if not physics then return end
        local startTime=if clock and enabled and level>0 then clock() else nil
        local ok, pushed, result, recovered = pcall(physics, last, if enabled then level else 0, step)
        if startTime and pushed then
            local ms=(clock()-startTime)*1000
            peak,total,samples=max(peak,ms),total+ms,samples+1
            if ms>=1 then slow+=1 end
        end
        if not ok then
            api.log("[TrafficPlow] tick error: " .. tostring(pushed))
            physics = nil; enabled = false; notice = 5; flash = 0
            return
        end
        if not pushed then return end
        summary[pushed] = (summary[pushed] or 0)+1
        if pushed=='sent' then
            hits += 1
            flash, feedback = 0.65, 'SENT'
            if hits<=3 then api.log('[TrafficPlow] impulse requested, level='..level) end
        end
        if result then
            summary[result]=(summary[result] or 0)+1
            flash, feedback = 0.85, if result=='verified' then 'LIFT' else 'CHECK'
            if hits<=3 then api.log('[TrafficPlow] readback='..result) end
        end
        if recovered then summary.recoil=(summary.recoil or 0)+1 end
        if last>=reportAt then
            local parts={}
            if samples>0 then
                table.insert(parts,string.format('active=%d avg_ms=%.3f peak_ms=%.3f over1ms=%d',samples,total/samples,peak,slow))
                peak,total,samples,slow=0,0,0,0
            end
            for name,count in pairs(summary) do table.insert(parts,name..'='..count) end
            api.log('[TrafficPlow] '..table.concat(parts,', '))
            summary,reportAt={},last+8
        end
    end)
    api.ui.on_hud(function()
        if notice <= 0 and flash <= 0 then return end
        local w, h = api.ui.viewport_size()
        if not w or w <= 0 or not h or h <= 0 then return end
        -- VISE's default overlay atlas has no CJK glyphs; ASCII avoids mojibake.
        local state = if not physics then "ERROR" elseif enabled and level > 0 then "ON" else "OFF"
        local x, y = w * 0.5 - 168, h * 0.13
        api.ui.draw_rect(x, y, 336, 48, 0.07, 0.04, 0.05, 0.90, 7)
        api.ui.draw_text(x+12, y+6, string.format('TRAFFIC PLOW  %s  %d/5  %s',state,level,if flash>0 then feedback else 'F2'), 1, 0.92, 0.85, 1)
        for i=1,5 do
            local lit = physics and enabled and i <= level
            api.ui.draw_rect(x+12+(i-1)*63, y+32, 59, 6, if lit then 1 else 0.3, 0.19, 0.18, 1, 2)
        end
    end)
    api.log(string.format('[TrafficPlow] 0.3.1-alpha ready; enabled=%s level=%d',tostring(enabled),level))
end

-- 1.0.2.1: GET_PED_NEARBY_VEHICLES returns a managed list through the
-- output slot. Only copy its short list of handles; never keep its address.
-- Layout: https://kerosene.gg/research/world/population-and-traffic/
local function nearby(api, me, slot: buffer): (buffer?, number | string)
    if not api.memory or not api.memory.read then return nil,'list unavailable' end
    buffer.fill(slot,0,0)
    api.native.call('PED::GET_PED_NEARBY_VEHICLES','h,buf->',me,slot)
    local hi,lo = buffer.readu32(slot,4),buffer.readu32(slot,0)
    if hi>=0x8000 or (hi==0 and lo<0x10000) or lo%8~=0 then return nil,'no candidate' end
    local addr=string.format('0x%X%08X',hi,lo)
    local head=api.memory.read(addr,40)
    if not head or buffer.len(head)<40 then return nil,'list unreadable' end
    local count=buffer.readu32(head,16)
    if count>512 or buffer.readu32(head,20)~=0 then return nil,'list invalid' end
    if count==0 then return nil,'no candidate' end
    local n=min(24,count)
    local data=api.memory.read(addr,40+n*16)
    if not data or buffer.len(data)<40+n*16 or buffer.readu32(data,16)~=count then return nil,'list changed' end
    return data,n
end

function bindPhysics(api)
    local call = api.native.call
    local function exists(h)
        return api.native.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    end
    local function driver(car)
        return call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", car, -1)
    end
    local function roadCar(car,own)
        -- The 1.0.2.1 correction table and the name map disagree on CAR/BUS.
        -- Use wheel contact and exclude known non-road categories instead.
        if not own and not call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", car) then return false end
        local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
        return not call("VEHICLE::IS_THIS_MODEL_A_BIKE", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_BICYCLE", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_PLANE", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_BOAT", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_TRAIN", "u64->b", model)
    end
    local function population(h)
        return call('ENTITY::GET_ENTITY_POPULATION_TYPE','h->i32',h)
    end
    local function position(h)
        return call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    end
    local function velocity(h)
        return call("ENTITY::GET_ENTITY_SPEED_VECTOR", "h,b->v3", h, false)
    end
    local cooldown, nextCleanup, side = {}, 0, 1
    local slot=buffer.create(64)
    local previous, timer, guard = nil,nil,nil
    local wake, scanAt, cursor, probes = 0,0,0,0
    -- Cache a copy of the list, never its managed address. Recheck live handles
    -- and seats before acting. Only defer distant cars, never near impacts.
    local list,count,refreshAt=nil,0,0
    local sampled,nearSeen,clearRoad=0,false,false
    local ownType, typeUntil = nil,0
    local function checkTarget(target,me)
        if not call('ENTITY::IS_ENTITY_A_VEHICLE','h->b',target) then return nil,'not vehicle' end
        local pop=population(target)
        if pop<0 or pop>=7 then return nil,'protected car '..tostring(pop) end
        if target==call('PLAYER::GET_PLAYERS_LAST_VEHICLE','->h') then return nil,'last owned' end
        if call('ENTITY::IS_ENTITY_ATTACHED','h->b',target) or call('ENTITY::IS_ENTITY_IN_AIR','h->b',target) then return nil,'attached/air' end
        if not roadCar(target) then return nil,'wheels/class' end
        local npc=driver(target)
        -- Empty seats have a null handle. Never treat a stale nonzero handle as empty.
        if not api.native.handle_valid(npc) then
            if pop==0 then return nil,'unknown parked' end
            return npc,nil,true
        end
        if npc==me or not exists(npc) or call('PED::IS_PED_A_PLAYER','h->b',npc) then return nil,'not NPC' end
        local dp=population(npc)
        if dp<0 or dp>=7 then return nil,'protected driver '..tostring(dp) end
        -- 1.0.2.1 live log: 6/6, previously rejected on every approach.
        if not ((pop>=1 and pop<=5) or (dp>=1 and dp<=5) or (pop==6 and dp==6)) then
            return nil,'unclassified '..pop..'/'..dp
        end
        return npc
    end
    return function(now, level, step)
        if level==0 then previous,timer,guard=nil,nil,nil;wake,scanAt=0,0;return end
        if now+0.00001<wake and step<=0.12 then return end
        local prior=previous
        local shield=guard
        guard=nil
        previous=nil -- every early return invalidates the previous driving sample
        if not api.native.available() then return 'native unavailable' end
        if call('CAMERA::IS_SCREEN_FADED_OUT','->b') then wake=now+0.2;timer=nil;return 'fade' end
        local clock=call('MISC::GET_GAME_TIMER','->i32')
        local elapsed=if timer then clock-timer else 1
        timer=clock
        if elapsed<=0 or elapsed>120 or step>0.12 then scanAt=0;return 'paused/gap' end
        if now >= nextCleanup then
            for h, expiry in pairs(cooldown) do
                if now >= expiry then cooldown[h] = nil end
            end
            nextCleanup = now + 2
        end
        local me = call("PLAYER::PLAYER_PED_ID", "->h")
        if not exists(me) then return 'no player' end
        local car = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", me, false)
        if not exists(car) then wake=now+0.20;timer=nil;return 'on foot' end
        if driver(car) ~= me then wake=now+0.15;timer=nil;return 'not driver' end
        local vx, vy, vz = velocity(car)
        if not sane(vx, vy, vz, 150) then return 'velocity' end
        local fx, fy, fz = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", car)
        if not sane(fx, fy, fz, 1.1) then return 'orientation' end
        local len = sqrt(fx*fx + fy*fy)
        if len < 0.7 then return 'orientation' end
        fx, fy = fx / len, fy / len
        local speed = vx*fx + vy*fy
        if speed > 145 then return 'speed' end
        local sudden=prior and prior.car==car and prior.me==me and prior.speed-speed>1.5 and speed>=-1 and prior.gas
        if speed<2 and not shield and not sudden then wake=now+0.09;timer=nil;return 'speed' end
        local x, y, z = position(car)
        if not sane(x, y, z, 100000) then return 'position' end
        if call('ENTITY::IS_ENTITY_IN_AIR','h->b',car) then wake=now+0.05;return 'airborne' end
        if car~=ownType or now>=typeUntil then
            if not roadCar(car,true) then wake=now+0.18;timer=nil;return 'own class' end
            ownType,typeUntil=car,now+0.5
        end
        local down=api.input.is_down
        local gas=down('W') and not (down('S') or down('SPACE'))
        if prior and (prior.car~=car or prior.me~=me or prior.fx*fx+prior.fy*fy<0.94
            or (prior.x-x)^2+(prior.y-y)^2+(prior.z-z)^2 > (prior.speed*0.12+2)^2) then prior=nil end
        previous={car=car,me=me,fx=fx,fy=fy,speed=speed,x=x,y=y,z=z,gas=gas}
        local result, recovered=nil,false
        if prior and prior.target and exists(prior.target) then
            local _,_,rise=velocity(prior.target)
            result=if rise>prior.lift*0.35 then 'verified' else 'no lift'
        end
        local function finish(reason)
            -- Short, non-stacking window. Do not lock throttle or reset drift.
            if not prior or not gas or not prior.gas or abs(vz)>=4 or speed < -1 then shield=nil end
            if shield and now<=shield.untilTime and shield.fx*fx+shield.fy*fy>0.94
                and abs(vx*fy-vy*fx)<max(4,shield.speed*0.35) and exists(shield.target) then
                local loss=shield.speed-speed
                if loss>max(0.45,shield.speed*0.018) and shield.left>0 then
                    local delta=loss * (if level>=3 then 1 else level*0.4)
                    call('ENTITY::SET_ENTITY_VELOCITY','h,v3->',car,vx+fx*delta,vy+fy*delta,vz)
                    shield.left-=1
                    recovered=true
                end
                if shield.left>0 then guard=shield end
            end
            if not guard and not previous.target then wake=scanAt end
            return reason,result,recovered
        end
        if not prior then shield=nil;sudden=false end
        if not gas then sudden=false end
        if (speed<2 or now+0.00001<scanAt) and not sudden then return finish('sample') end
        local approach=if sudden then prior.speed else speed
        scanAt=now+clamp(1.7/max(2,approach),0.035,0.085)
        if not prior or sudden or now>=refreshAt then
            if not prior or sudden then clearRoad=false end
            sampled,nearSeen=0,false
            list,count=nearby(api,me,slot)
            refreshAt=now+clamp(6/max(2,approach),0.10,0.25)
        end
        local data,n=list,count
        if not data or type(n)~='number' then
            refreshAt=scanAt
            return finish(n)
        end
        local reason,best,score='self/invalid',nil,math.huge
        local start=cursor%n
        cursor=(start+min(10,n))%n
        local detail=0
        for j=0,min(10,n)-1 do
            local i=(start+j)%n
            local target=buffer.readstring(data,40+i*16,16)
            if target==car then continue end
            if (cooldown[target] or 0)>now then reason='cooldown';continue end
            if not exists(target) then continue end
            local tx,ty,tz=position(target)
            if not sane(tx,ty,tz,100000) then continue end
            local dx,dy=tx-x,ty-y
            if dx*dx+dy*dy<=22^2 then clearRoad,nearSeen=false,true end
            local along,lateral=dx*fx+dy*fy,dx*fy-dy*fx
            local distance=along+abs(lateral)*0.6
            if distance>=score or along<0.25 or along>15 or abs(lateral)>7 or abs(tz-z)>1.75 then
                if reason=='self/invalid' then reason='geometry' end
                continue
            end
            local ux,uy,uz=velocity(target)
            if not sane(ux,uy,uz,150) or abs(uz)>6 then reason='target velocity';continue end
            local df,dr=(ux-vx)*fx+(uy-vy)*fy,(ux-vx)*fy-(uy-vy)*fx
            -- A collision may have resolved between samples. Only use the old
            -- closing speed inside the bumper zone, never on a distant car.
            local impact=if sudden and along<=5.2 and abs(lateral)<=2.2 then approach else speed
            local push,kick,lift=Plow.impulse(level,impact,along,lateral,tz-z,df+speed-impact,dr,side)
            if not push then reason='trajectory';continue end
            if detail>=3 then break end
            detail+=1
            local npc,skip,empty=checkTarget(target,me)
            if not npc then
                if probes<6 then api.log('[TrafficPlow] intercept skipped: '..skip);probes+=1 end
                reason=skip;continue
            end
            score=distance
            local outF=ux*fx+uy*fy+push
            local outR=if kick>0 then max(0,ux*fy-uy*fx)+kick else min(0,ux*fy-uy*fx)+kick
            -- Preserve the lateral escape route even at the horizontal speed cap.
            outR=clamp(outR,-110,110)
            local room=sqrt(150^2-outR^2)
            outF=clamp(outF,-room,room)
            best={car=target,npc=npc,empty=empty,along=along,lateral=lateral,ox=fx*outF+fy*outR,oy=fy*outF-fx*outR,lift=lift}
        end
        if not best then
            -- Back off only after an entire sweep without a nearby vehicle.
            -- Include the preceding batches when rotating through a dense list.
            sampled+=min(n,10)
            if sampled>=n and not nearSeen then clearRoad=true end
            if clearRoad then scanAt=now+min(0.095,3/approach) end
            return finish(reason)
        end
        local target=best.car
        if not exists(target) or driver(target)~=best.npc or driver(car)~=me then return finish('seat changed') end
        if best.empty then call('PHYSICS::ACTIVATE_PHYSICS','h->',target) end
        local scale=min(1,150/max(1,sqrt(best.ox^2+best.oy^2)))
        call('ENTITY::SET_ENTITY_VELOCITY','h,v3->',target,best.ox*scale,best.oy*scale,best.lift)
        previous.target,previous.lift=target,best.lift
        if gas and (not prior or prior.gas) then
            shield={fx=fx,fy=fy,speed=if sudden and best.along<=5.2 and abs(best.lateral)<=2.2 then approach else speed,
                target=target,untilTime=now+0.16,left=2}
        end
        if not prior then prior=previous end
        cooldown[target]=now+1.25
        side=-side
        return finish('sent')
    end
end

return Plow
