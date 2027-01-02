local plow = require("../scripts/lib/traffic_plow_core")
local font = require("../scripts/lib/traffic_plow_font")
assert(plow.preset_level('paper') == 3 and plow.preset_level('bulldozer') == 6 and plow.preset_level('mayhem') == 10)
assert(plow.combo_after_timeout(3, 1, 2.9) == 3 and plow.combo_after_timeout(3, 1, 3) == 0)
local last, lastKick = 0, 0
local legacy = {
    {5, 0.8, 9, 3}, {10, 1.35, 22, 9}, {17, 1.98, 46, 21},
    {25, 2.15, 68, 30}, {36, 2.5, 95, 40},
}
for level=1,10 do
    local push, kick, lift = plow.impulse(level, 25, 4.5, 0.1, 0, -10, 0, 1)
    assert(push > 0 and kick > lastKick and lift > last and lift <= 80)
    if legacy[level] then
        local floor, rebound, sideways, upward = unpack(legacy[level])
        local minimum = plow.impulse(level, 25, 4.5, 0.1, 0, 0, 0, 1)
        local fast = plow.impulse(level, 25, 4.5, 0.1, 0, -100, 0, 1)
        assert(minimum == floor and fast == 100 * rebound and kick == sideways and lift == upward)
    end
    if level == 3 then assert(kick >= 40 and lift >= 18 and lift <= 26) end
    if level == 5 then assert(kick >= 85 and lift >= 36) end
    if level == 10 then assert(kick >= 170 and lift >= 65) end
    last,lastKick = lift,kick
end
assert(not plow.impulse(0,25,4,0,0,-10,0,1))
assert(not plow.impulse(11,25,4,0,0,-10,0,1))
assert(not plow.impulse(1.5,25,4,0,0,-10,0,1))
local tests = 0
local preferences = {
    drive=true,brake=true,career_v1=true,textSize=true,language=true,hitHud=true,
    level=true,enabled=true,presetIndex=true,mode=true,parked=true,compact=true,
    performance=true,strict=true,position=true,rewards=true,events=true,frenzy=true,
}
local function run(s, expected)
    local tick, hud, key, velocity, errors = nil,nil,nil,{},0
    local frame,queries,logs,labels = 0,0,{},{}
    local calls,reads,wakes=0,0,0
    local checks, models, started, elapsed = 0,0,false,0
    local candidates, details, writes = 0,0,0
    local countdownColor
    local storage = s.storage or {level=s.level,enabled=s.enabled,presetIndex=s.presetIndex}
    local function isDown(k)
        local modifier=if s.modifiers then s.modifiers[frame] else s.modifier
        return k==modifier or (s.gas and k=='W') or (s.brake and k=='S')
    end
    local function handle(id) return id..string.rep('\0',16-#id) end
    local function nativeReady()
        return frame > (s.unavailableUntil or 0) and not (s.outage and s.outage(frame))
    end
    local function available()
        checks+=1
        return nativeReady()
    end
    local function clock()
        if s.bench then return os.clock() end
        started=not started
        if not started then
            elapsed += (if s.cost then s.cost(frame) else 0.25) / 1000
        end
        return elapsed
    end
    local function call(n,sig,h,a,b,c)
        assert(nativeReady(), 'native called while unavailable')
        if n=='LOCALIZATION::GET_CURRENT_LANGUAGE' then
            assert(sig=='->u32')
            s.languageCalls=(s.languageCalls or 0)+1
            if s.languageError then error('language missing') end
            return if s.gameLanguage then s.gameLanguage(frame) else 12
        end
        calls+=1
        if type(h)=='string' then h=string.gsub(h,'%z','') end
        if n == 'MISC::GET_GAME_TIMER' then
            if s.gameTimer then return s.gameTimer(frame) end
            return if s.paused then 0 else frame*17
        end
        if n == 'CAMERA::IS_SCREEN_FADED_OUT' then return s.fade==true or (s.fadeAt and frame>=s.fadeAt) end
        if n == 'PLAYER::PLAYER_PED_ID' then return if s.noPlayer then '' else handle('me') end
        if n == 'PLAYER::GET_PLAYERS_LAST_VEHICLE' then return handle(if s.lastMine then 'target' else 'ours') end
        if n == 'PHYSICS::ACTIVATE_PHYSICS' then
            assert(h=='target' or (s.fleet and h:match('^target%d+$')))
            wakes+=1;return
        end
        if n == 'ENTITY::DOES_ENTITY_EXIST' then
            if h=='target' and s.despawn and frame>s.despawn then return s.respawn and frame>=s.respawn or false end
            return true
        end
        if n == 'PED::GET_VEHICLE_PED_IS_USING' then return if s.foot then '' else handle('ours') end
        if n == 'VEHICLE::GET_PED_IN_VEHICLE_SEAT' then
            assert(a == -1)
            if h == 'ours' then return handle(if s.passenger then 'other' else 'me') end
            if s.stale then return handle('stale') end
            return if s.empty then string.rep('\0',16) else handle('npc')
        end
        if n == 'ENTITY::GET_ENTITY_SPEED_VECTOR' then
            if h == 'ours' then return s.vx or 0,if frame>(s.dropAt or 1) then s.after or s.speed or 25 else s.speed or 25,s.vz or 0 end
            local previous=velocity[#velocity]
            if s.readback and previous and frame==previous[4]+1 and h==previous[5] then
                return unpack(previous,1,3)
            end
            return s.cross or 0,s.other or 12,s.rise or 0
        end
        if n == 'ENTITY::GET_ENTITY_FORWARD_VECTOR' then return 0,1,0 end
        if n == 'ENTITY::GET_ENTITY_COORDS' then
            local origin = if s.moving then (s.speed or 25)*frame/60 else 0
            if h == 'ours' then return 0,origin,0 end
            candidates+=1
            if s.track then return s.track(frame,h,origin,velocity) end
            if s.fleet then
                local offset=s.fleet[tonumber(h:match('^target(%d+)$'))]
                return offset,origin+(s.y or 4.5),0
            end
            if s.tail and h~='target' then return 0,origin+30,0 end
            if s.approach and frame==1 then return 0,13,0 end
            return s.left or 0,origin+(s.y or 4.5),s.z or 0
        end
        if n == 'PED::GET_PED_NEARBY_VEHICLES' then
            assert(sig=='h,buf->' and h=='me')
            queries+=1
            if not s.none and not (s.delay and frame==1) then buffer.writeu32(a,0,0x12340000) end
            return
        end
        if n == 'ENTITY::IS_ENTITY_A_VEHICLE' then details+=1;return true end
        if n == 'VEHICLE::IS_VEHICLE_ON_ALL_WHEELS' then return not s.offroad and not (s.bump and h=='ours') and not (s.tilt and frame==1) end
        if n == 'ENTITY::GET_ENTITY_MODEL' then
            if h=='target' then models+=1 end
            assert(sig=='h->u64'); return if h=='ours' then '0xFFFF000000001235' else '0xFFFF000000001234'
        end
        if n:find('VEHICLE::IS_THIS_MODEL_A_',1,true) then
            assert(sig=='u64->b' and (h=='0xFFFF000000001234' or h=='0xFFFF000000001235'))
            if h=='0xFFFF000000001234' then s.classChecks=(s.classChecks or 0)+1 end
            return (s.bike or (s.targetBike and h=='0xFFFF000000001234')) and n=='VEHICLE::IS_THIS_MODEL_A_BIKE' or false
        end
        if n == 'ENTITY::IS_ENTITY_IN_AIR' then return h==s.air end
        if n == 'ENTITY::IS_ENTITY_ATTACHED' then return s.attached == true end
        if n == 'ENTITY::IS_ENTITY_A_MISSION_ENTITY' then return true end -- ordinary traffic too
        if n == 'ENTITY::GET_ENTITY_POPULATION_TYPE' then return if h:sub(1,9)=='protected' or h==s.mission then 7 elseif h=='npc' and s.driverPop then s.driverPop else s.pop or 5 end
        if n == 'PED::IS_PED_A_PLAYER' then return s.player == true end
        if n == 'ENTITY::SET_ENTITY_VELOCITY' then
            writes+=1
            assert(h=='target' or (s.fleet and h:match('^target%d+$')), 'unexpected velocity write to '..h)
            local level = math.clamp(storage.level or 3,1,10)
            local cap = 150 + math.max(0,level-5)*18
            local mode = storage.mode or (s.options and s.options.mode) or 'classic'
            local boosted = s.options and (s.options.frenzy or s.options.events)
            local legacy = mode=='classic' and level<=5 and not boosted
            local drive=storage.drive or (s.options and s.options.drive) or 'arcade'
            assert(drive~='pass' and sig=='h,v3->', 'PASS must never change velocity')
            if drive=='arcade' then assert(c>0 and c <= (if legacy then 42 else 80))
            else
                assert(b==(s.other or 12) and c==(s.rise or 0) and math.abs(a)<=8,'assist changed forward/lift')
            end
            assert(a*a+b*b<=cap*cap+0.001)
            table.insert(velocity,{a,b,c,frame,h}); return
        end
        error(n)
    end
    local function read(addr,size)
        reads+=1
        local offset=tonumber(addr)-0x12340000
        local data=buffer.create(40+24*16)
        buffer.writeu32(data,16,if s.corrupt then 700 elseif s.dense then 24 else 3)
        if s.highList and size>40 then buffer.writeu32(data,20,1) end
        if s.dense then for i=0,23 do buffer.writestring(data,40+16*i,handle('traffic'..i)) end end
        buffer.writestring(data,40,handle('ours'))
        buffer.writestring(data,56,handle(if s.fallback then 'protected' else 'ours'))
        buffer.writestring(data,if s.tail then 40+23*16 else 72,handle(if s.self then 'ours' else 'target'))
        if s.blocked then
            buffer.writeu32(data,16,4)
            for i=0,2 do buffer.writestring(data,40+i*16,handle('protected'..(if s.repeated then 0 else i))) end
            buffer.writestring(data,88,handle('target'))
        end
        if s.fleet then
            buffer.writeu32(data,16,#s.fleet)
            for i=1,#s.fleet do buffer.writestring(data,40+(i-1)*16,handle('target'..i)) end
        end
        local part=buffer.create(size)
        buffer.copy(part,0,data,offset,size)
        return part
    end
    local memory={read=read}
    local config=table.clone(s.options or {})
    if s.atlas and s.atlas.canvas_create then config.font=s.font or font end
    -- Exercise the English captions in legacy cases and the actual shipped default separately.
    if not s.zh and not config.language and not storage.language then config.language='en' end
    local unload
    local session=plow.start({time=if s.noTimer then nil else {clock=clock,now=function() return 1234 end},
        on_unload=function(f) unload=f end,perf=s.perf,joaat=function(tag) return if tag=='zh-cn' then 123456 else 654321 end,
        memory=if s.noMemory then nil else memory,native={available=available,
        handle_valid=function(h) return #h==16 and h~=handle('') and h~=handle('stale') end,call=call},
        storage={get=function(k) return storage[k] end,set=function(k,v)
            if s.reject and s.reject(k,frame) then return false end
            if k=='career_v1' then
                s.careerWrites=(s.careerWrites or 0)+1
                if s.storageError then return false end
            end
            assert(preferences[k] and type(v)~='table', 'unexpected persisted setting '..k)
            storage[k]=v
            return true
        end},
        input={just_pressed=function(k) return key==k end,is_down=isDown},on_tick=function(f) tick=f end,
        ui={on_hud=function(f) hud=f end,viewport_size=function() return s.width or 1920,s.height or 1080 end,
            canvas_create=s.atlas and s.atlas.canvas_create,canvas_update=s.atlas and s.atlas.canvas_update,
            canvas_draw=s.atlas and s.atlas.canvas_draw,canvas_destroy=s.atlas and s.atlas.canvas_destroy,
            draw_image=s.atlas and s.atlas.draw_image,
            draw_text_px=s.atlas and s.atlas.draw_text_px,
            push_clip_rect=s.atlas and s.atlas.push_clip_rect,
            pop_clip_rect=s.atlas and s.atlas.pop_clip_rect,
            draw_rect=if s.atlas then s.atlas.draw_rect else function() end,draw_text=function(_,_,text,r,g,b)
                assert(type(text)=='string' and #text>0)
                if s.countdown and text:find('s BOWLING',1,true) then
                    countdownColor=if r==1 and g==0.77 and b==0.25 then 'amber' else 'normal'
                end
                table.insert(labels,text)
                return true
            end},
        log=function(t)
            if s.checkLog then s.checkLog(t,frame) end
            table.insert(logs,t)
            if t:find('error') or t:find('failed') then errors+=1;print(t) end
        end},config)
    for i=1,(s.frames or 2) do
        key=if s.keys then s.keys[i] elseif i==1 then s.key else nil
        frame=i
        if s.memoryUntil then memory.read=if i<=s.memoryUntil then nil else read end
        if s.loseReaderAt and i==s.loseReaderAt then memory.read=nil end
        candidates,details,writes=0,0,0
        local firstLabel=#labels+1
        countdownColor=nil
        tick(if s.steps and s.steps[i] then s.steps[i] elseif i==(s.gapAt or 2) then s.dt or 1/60 else 1/60)
        if s.atlas then s.atlas.beginFrame(i) end
        if not s.hidden or not s.hidden(frame) then hud() end
        if s.atlas then
            s.atlas.endFrame(i)
            if not s.fallbackText then assert(#labels<firstLabel, 'unexpected native text fallback: '..tostring(labels[firstLabel])) end
        end
        if s.countdown and s.countdown[i] then assert(countdownColor==s.countdown[i],'countdown at frame '..i) end
        assert(candidates<=8 and details<=3 and writes<=1, 'scan budget exceeded')
        if (s.hud and s.hud[i]) or (s.inspect and s.inspect[i]) then
            local current=table.concat(labels,' ',firstLabel)
            if s.hud and s.hud[i] then
                assert(current:find(s.hud[i],1,true), 'frame '..i..' expected '..s.hud[i]..' in '..current)
            end
            if s.inspect and s.inspect[i] then s.inspect[i](current,session) end
        end
    end
    if s.unload then unload('reload') end
    assert(errors==0 and #velocity==expected, 'case '..tostring(tests+1)..' npc='..#velocity..' errors='..errors)
    if s.bench then print(s.bench,'ticks',frame,'scans',queries,'native',calls,'reads',reads,'availability',checks);return end
    assert(queries<=frame)
    if s.models then assert(models==s.models,'target classifications: '..models) end
    if s.checks then assert(checks==s.checks,'availability checks: '..checks) end
    if s.budget then assert(queries<=s.budget,'nearby scans: '..queries..' > '..s.budget) end
    if s.calls then assert(calls<=s.calls,'native calls: '..calls..' > '..s.calls) end
    if s.wakes then assert(wakes==s.wakes) end
    if s.timing then
        local log=table.concat(logs)
        for _,field in ipairs({'avg_ms=', 'peak_ms=', 'over1ms=', 'sent=', 'verified=', 'recoil=0'}) do
            assert(log:find(field,1,true),'missing timing field '..field)
        end
    end
    if s.log then assert(table.concat(logs):find(s.log,1,true),table.concat(logs)) end
    if s.restoreCadence then
        local log=table.concat(logs)
        local slow=log:find('scan_scale=2.00',1,true)
        assert(slow and log:find('scan_scale=1.00',slow,true),log)
    end
    if s.noGap then assert(not table.concat(logs):find('paused/gap',1,true),'scheduled sleep counted as a gap') end
    if s.readback then
        assert(session.total>0, 'missing verified lift')
    end
    if s.label then
        local found=false
        for _,label in ipairs(labels) do if label:find(s.label,1,true) then found=true;break end end
        assert(found,'label not found: '..s.label)
    end
    if s.kick then assert(velocity[1][1]>=s.kick and velocity[1][3]>=s.lift) end
    if s.none then assert(#logs<=6 and table.concat(logs):find('no candidate')) end
    if s.key then assert(#labels>0 and storage.level==s.saved) end
    if s.presetSaved then assert(storage.presetIndex==s.presetSaved and storage.level==s.saved) end
    if s.savedMode then assert(storage.mode==s.savedMode,'menu did not persist the selected mode') end
    if s.session then
        for field,value in pairs(s.session) do
            assert(session[field]==value, 'case '..(tests+1)..' '..field..' expected '..tostring(value)..' got '..tostring(session[field]))
        end
    end
    if s.absent then
        local all=table.concat(labels,' ')
        for _,word in ipairs(s.absent) do assert(not all:find(word,1,true),'unexpected HUD label '..word) end
    end
    tests+=1
    return queries,calls,velocity,session
end
for _,s in ipairs({{bench='disabled',enabled=false},{bench='on foot',foot=true},{bench='parked',speed=0},
    {bench='empty',none=true},{bench='24 cars',dense=true,y=24}}) do s.frames=600; run(s,0) end
if ... == 'bench' then return end
-- Exercise real writes at every level, including sideways saturation in the old build.
for level=1,10 do
    local _,_,writes=run({level=level,speed=55,other=-35,readback=true},1)
    local _,_,lift=plow.impulse(level,55,4.5,0,0,-90,0,1)
    assert(writes[1][3]==lift)
end
local _,_,legacyCap=run({level=5,speed=55,other=-35,cross=30,left=0.5},1)
assert(legacyCap[1][1]==110, 'level 5 lateral limit changed: '..legacyCap[1][1])
run({level=-3,calls=0,checks=0,label='OFF'},0)
run({level=15,label='LEVEL 10/10'},1)
run({level=10,key=221,saved=10},1)
run({level=0,key=219,saved=0,calls=0},0)
run({level=0,key=221,saved=1},1)
run({level=5,label='CUSTOM'},1)
-- A five-level install saved the level, not a percentage. The first manual
-- step above its old maximum stays custom, including after a restart.
for _,lang in ipairs({'en','zh'}) do
    local saved={level=5,enabled=true}
    local prefix=if lang=='zh' then '档位 ' else 'LEVEL '
    run({storage=saved,speed=0,options={language=lang},keys={[2]=221},
        hud={prefix..'5/10',prefix..'6/10'},saved=6,presetSaved=0},0)
    run({storage=saved,speed=0,options={language=lang},keys={[2]=114},
        hud={prefix..'6/10',prefix..'3/10'},saved=3,presetSaved=1},0)
end
run({level=5,presetIndex=3,key=114,saved=3,presetSaved=1},1)
run({zh=true,level=6,key=114,saved=10,presetSaved=3,label='狂暴'},1)
run({level=6,presetIndex=2,label='BULLDOZER'},1)
run({level=3,presetIndex=0,key=114,saved=3,presetSaved=1,label='PAPER'},1)
run({level=0,key=113,saved=3,presetSaved=1,label='PAPER'},1)
run({level=0,log=plow.VERSION..' ready; enabled=false level=0 preset=custom',calls=0},0)
run({level=10,hud={'MAYHEM','ROAD SWEEPER'},session={total=1},readback=true},1)
run({noTimer=true,keys={220,114,114},modifier='CTRL',frames=3,label='AVG --',readback=true},1)
run({level=3,keys={114,114,114},frames=3,saved=3,presetSaved=1,
    hud={'BULLDOZER','MAYHEM','PAPER'}},1)
run({zh=true,level=3,keys={114,114,114},frames=3,
    hud={'推土机','狂暴','纸片'},absent={'BULLDOZER','MAYHEM','PAPER'}},1)
run({frames=135,keys={[135]=221},readback=true,despawn=2,
    hud={[2]='100 x1',[135]='CHAIN BANKED'}},1)
run({frames=3,dt=2.1,gapAt=3,readback=true,hud={[2]='100 x1',[3]='CHAIN BANKED'}},1)
run({frames=165,readback=true,hud={[2]='100 x1',[84]='COMBO x2',[165]='COMBO x3'}},3)
run({frames=170,readback=true,keys={[165]=113},hud={[165]='MAX x3',[166]='HITS 3',[167]='LIFTS 3',[168]='COMBO x0'}},3)
run({frames=90,hud={[84]='CHECK'}},2)
run({frames=20,keys={[2]=220},hud={[2]='OFF',[10]='LIFTS 0'}},1)
run({frames=20,level=1,keys={[2]=219},hud={[2]='OFF',[10]='LIFTS 0'}},1)
run({frames=10,keys={[2]=113,[5]=113},hud={[5]='ON',[10]='LEVEL 3/10'}},1)
run({frames=250,readback=true,despawn=2,log='sent=1 verified=1 recoil=0',timing=true},1)
run({frames=60,key=113,saved=3,mission='target',calls=0,checks=0},0)
run({frames=25,unavailableUntil=25,checks=1,calls=0},0)
run({frames=35,unavailableUntil=25,checks=3},1) -- retry, then verify readiness on readback
-- Without a list reader there is no reason to poll the car and its driver at
-- full speed. A restored binding must work without restarting the script.
run({frames=600,noMemory=true,budget=0,checks=20,calls=40,log='list unavailable'},0)
run({frames=35,memoryUntil=25,budget=1,readback=true,checks=3,session={points=100}},1)
run({frames=65,memoryUntil=55,budget=1,readback=true,checks=4,session={points=100}},1)
run({frames=90,loseReaderAt=2,budget=1,readback=true,checks=4,session={points=100,total=1}},1)
-- An outage immediately after sending must discard the old sample, then recover.
run({frames=35,outage=function(f) return f>=2 and f<30 end,checks=3,
    absent={'ROAD SWEEPER'},session={total=0,points=0}},1)
-- Recovery must respect the rest of the target's 1.25s of active play, even
-- when the first readback was lost. A fresh launch can then score normally.
run({frames=90,outage=function(f) return f>=2 and f<30 end,
    session={total=0,points=0}},1)
run({frames=120,outage=function(f) return f>=2 and f<30 end,readback=true,
    session={total=1,points=100}},2)
run({stale=true,wakes=0},0)
run({tilt=true,frames=10},1)
run({player=true,frames=50,models=1},0)
run({player=true,frames=85,models=2},0)
run({speed=10,other=0,y=24,frames=260,log='avg_ms=0.250',timing=true,noGap=true},0)
run({dense=true,tail=true,moving=true,frames=13,budget=1,readback=true},1)
run({blocked=true,frames=8,budget=1,readback=true},1)
-- Three different protected cars consume the detail budget. Three copies of
-- one protected handle must leave room for the eligible car in slot four.
run({blocked=true,frames=1},0)
run({blocked=true,repeated=true,frames=2,readback=true,hud={[1]='SENT',[2]='ROAD SWEEPER'}},1)
run({blocked=true,repeated=true,frames=90,readback=true,session={total=2,points=100}},2)
run({blocked=true,repeated=true,mission='target',frames=1,calls=30},0)
run({dense=true,player=true,frames=60},0)
local function expensive() return 1.5 end
run({frames=800,dense=true,y=24,cost=function(f) return if f<=280 then 1.5 else 0.25 end,restoreCadence=true},0)
local normalScans,normalCalls=run({frames=600,dense=true,y=24},0)
local slowScans,slowCalls=run({frames=600,dense=true,moving=true,y=24,cost=expensive,log='scan_scale=2.00',noGap=true},0)
assert(slowScans<normalScans and slowCalls<normalCalls,'backoff failed')
print('1.5ms simulated cost','scans',slowScans,'native',slowCalls)
local _,_,full=run({frames=90,level=10},2)
local _,_,throttled=run({frames=100,level=10,cost=expensive},2)
for axis=1,3 do assert(full[2][axis]==throttled[2][axis]) end
for _,s in ipairs({{foot=true},{passenger=true},{mission='target'},{mission='npc'},{self=true},{empty=true,pop=7},
    {attached=true},{bike=true},{speed=-18},{speed=0},{other=35},{player=true},{air='target'},{air='ours'},
    {fade=true},{offroad=true},{left=3},{y=12},{z=4},{level=0},{enabled=false},{key=220,saved=3},
    {level=1,key=219,saved=0}}) do run(s,0) end
run({frames=60},1);run({frames=85},2);run({other=-50},1)
run({level=0,key=220,saved=3},1);run({key=221,saved=4},1);run({key=219,saved=2},1)
run({key=113,saved=3,label='OFF'},0)
run({zh=true,key=113,saved=3,label='开路先锋'},0)
run({key=220,saved=3,label='OFF'},0)
run({zh=true,key=114,level=3,speed=0,saved=6,presetIndex=1,presetSaved=2,label='推土机'},0)
run({key=114,level=3,speed=0,saved=6,presetIndex=1,presetSaved=2,label='TRAFFIC PLOW'},0)
run({key=113,saved=3,enabled=false,label='CHECK'},1)
run({key=220,saved=3,enabled=false,label='SENT',frames=1},1)
run({speed=5,other=5,level=3,kick=43,lift=19},1)
run({speed=5,other=5,level=5,kick=90,lift=38},1)
run({speed=55,other=-35,level=5,kick=99,lift=42,y=10.5},1)
run({speed=6,other=0,y=10.5},0)
for _,k in ipairs({'CTRL','ALT','SHIFT'}) do run({key=113,modifier=k,level=3,saved=3},1) end
run({speed=2,other=0},1);run({other=25},1);run({fallback=true,frames=1},1)
run({none=true,frames=600},0);run({readback=true},1)
run({pop=8},0);run({pop=0},0);run({corrupt=true},0);run({paused=true,delay=true},0)
run({highList=true,frames=5},0)
run({after=19,vx=2,vz=-1,gas=true},1)
run({after=19,vx=2,vz=-1,gas=true,delay=true,frames=6},1)
run({after=19,gas=true,brake=true},0);run({after=19,gas=true,dt=0.2},1)
for _,k in ipairs({'A','D'}) do run({after=19,gas=true,modifier=k},1) end
run({after=19,gas=true,modifier='SPACE'},0)
run({after=19},1);run({after=28,gas=true},1);run({after=19,gas=true,mission='target'},0)
run({left=4.1,y=7.3,other=0,cross=-25,level=5},1)
run({left=4.1,y=7.3,other=0,cross=25,level=5},0)
run({after=5,gas=true},1)
run({after=0,gas=true},1)
run({after=5,gas=true,brake=true},0)
run({pop=6,driverPop=5},1)
run({pop=0,driverPop=5},1)
run({pop=7,driverPop=5},0)
run({pop=8,driverPop=5},0)
run({pop=6,driverPop=7},0)
run({frames=600,none=true,budget=80,calls=1150},0)
run({frames=600,speed=0,budget=0},0)
run({frames=600,foot=true,budget=0},0)
run({frames=600,enabled=false,budget=0},0)
-- A missing player ped is a loading-state condition, not a reason to poll
-- native functions every frame. It should retry on the 200 ms cadence.
run({frames=600,noPlayer=true,calls=150},0)
run({after=0,gas=true,delay=true,frames=6},1)
run({after=0,gas=true,delay=true,y=8,frames=6},0)
run({after=5,gas=true,dropAt=4,frames=9},1)
run({after=5,gas=true,dropAt=11,frames=14},1)
-- Observed in the 16:34 run: matched road traffic was repeatedly 6/6.
run({pop=6,driverPop=6,level=5,speed=41.67,other=12,y=8,after=24.17,gas=true,readback=true},1)
run({pop=6,driverPop=6,level=3,other=0,kick=40,lift=19},1)
run({pop=6,empty=true,other=0,level=5,speed=41.4,y=10,wakes=1,readback=true},1)
run({pop=2,empty=true,other=0,wakes=1},1)
run({pop=2,empty=true,other=0,lastMine=true,wakes=0},0)
run({pop=8,empty=true,other=0,wakes=0},0)
run({pop=0,empty=true,other=0,wakes=0},0)
run({pop=6,driverPop=8},0)
run({pop=6,player=true},0)
run({pop=6,driverPop=6,bump=true},1)
run({pop=6,approach=true,frames=6,budget=1},1)
run({pop=6,approach=true,frames=6,budget=1,despawn=1},0)
run({pop=6,empty=true,other=0,speed=41.4,after=19.72,gas=true},1)
run({pop=6,empty=true,other=0,speed=41.4,after=19.72,gas=true,brake=true},0)
run({pop=6,driverPop=6,y=10,other=-15,speed=40,level=3,readback=true},1)
run({pop=6,driverPop=6,left=4.1,y=7.3,other=0,cross=-25},1)
run({pop=6,driverPop=6,left=4.1,y=7.3,other=0,cross=25},0)
run({pop=6,driverPop=6,after=0,speed=41.67,gas=true,delay=true,frames=5},1)
run({pop=6,driverPop=6,after=0,speed=41.67,gas=true,delay=true,frames=12},1)
run({frames=600,dense=true,y=24,budget=32,calls=2750,timing=true,noGap=true},0)
-- Compare the velocity actually sent to the game, not just a mode label.
local modes={'classic','rocket','bowling','split','heavy','random','spring'}
local motion={}
for _,mode in ipairs(modes) do
    local options={mode=mode}
    local _,_,writes=run({options=options,level=3,readback=true,session={mode=mode}},1)
    motion[mode]=writes[1]
    for _,level in ipairs({1,5,10}) do
        run({options=options,level=level,speed=85,other=-75,left=0.5,cross=30,readback=true},1)
    end
    run({options=options,level=10,mission='target',wakes=0},0)
    run({options=options,level=0,calls=0},0)
end
local base=motion.classic
assert(motion.rocket[3]>base[3] and motion.heavy[3]<base[3])
assert(motion.bowling[2]>base[2] and math.abs(motion.bowling[1])<math.abs(base[1]))
assert(motion.spring[2]<base[2] and motion.spring[3]>base[3])
for _,offset in ipairs({-1,1}) do
    local _,_,split=run({options={mode='split'},left=offset},1)
    assert(split[1][1]*offset>0,'split pushed a car across the player path')
end
run({options={parked=false},empty=true,pop=2,wakes=0},0)
run({options={parked=false},pop=2},1)
for _,pop in ipairs({0,6}) do
    run({options={strict=true},pop=pop,driverPop=5},0)
    run({options={strict=true},pop=5,driverPop=pop},0)
end
run({options={strict=true},pop=5,driverPop=5},1)

-- A command is not a score. Only verified lifts can earn rewards or start the timer.
local noAward={'ROAD SWEEPER','+100','RESULTS'}
run({frames=1,absent=noAward,session={points=0,chain=0}},1)
run({frames=4,label='CHECK',absent=noAward,session={points=0,chain=0}},1)
run({frames=3,keys={[2]=113},absent=noAward,session={points=0,chain=0}},1)
run({zh=true,readback=true,label='道路清道夫',hud={[2]='+100'},absent={'ROAD SWEEPER','TRAFFIC PLOW','LIFT','AVG'},session={points=100,chain=1}},1)
run({readback=true,label='ROAD SWEEPER',hud={[2]='+100'},session={points=100}},1)
run({readback=true,other=-12,session={points=150}},1)
run({readback=true,options={rewards=false},absent={'ROAD SWEEPER','+100'}},1)
run({frames=90,readback=true,session={points=100,chain=1},hud={[84]='COMBO x2'}},2)
-- Repeats count for driving stats, but cannot prolong the skill chain or score again.
run({frames=165,readback=true,session={points=100,chain=0},hud={[122]='CHAIN BANKED',[165]='COMBO x3'}},3)
run({frames=165,readback=true,options={challenge=true},session={points=100,score=100,unique=1,chain=0},
    hud={[122]='CHAIN BANKED',[165]='COMBO x3'}},3)
run({frames=135,readback=true,despawn=2,session={chain=0}},1)
local _,_,distinct,streak=run({frames=15,fleet={0,0,0},readback=true,session={chain=3}},3)
assert(distinct[1][5]~=distinct[2][5] and distinct[2][5]~=distinct[3][5])
assert(streak.points>=300,'distinct targets should all score')
local _,_,hot=run({frames=20,fleet={0,0,0,0},readback=true,options={frenzy=true}},4)
assert(hot[4][3]>hot[1][3],'frenzy should strengthen the next launch after three verified lifts')
run({frames=25,fleet={0,0,0,0,0},readback=true,session={chain=5},
    inspect={[25]=function(_,state) assert(next(state.awards)~=nil,'no achievement after five lifts') end}},5)

-- Test a full round without skipping the exact deadline in the game clock.
run({options={challenge=true},frames=3605,despawn=2,session={score=0,unique=0,best=0},absent=noAward},1)
run({options={challenge=true},readback=true,frames=3605,despawn=100,
    hud={[2]='60s BOWLING',[3500]='BOWLING',[3605]='RESULTS'},
    inspect={[100]=function(_,state) assert(state.score==100 and state.unique==1,'repeat scored twice') end},
    session={score=100,unique=1,points=100,best=100,challenge=false}},2)
local _,_,_,round=run({options={challenge=true},readback=true,frames=15,fleet={0,0,0},
    session={unique=3,challenge=true}},3)
assert(round.score>=300 and round.points==round.score)
run({options={challenge=true},readback=true,frames=20,keys={[4]=113},
    hud={[4]='OFF'},session={best=0,challenge=false}},1)
run({options={challenge=true},readback=true,frames=3605,despawn=2,
    label='RESULTS',session={best=100,challenge=false}},1)

-- Ctrl+backslash opens the menu without touching the physical toggle.
run({frames=3,enabled=false,keys={220,114,220},modifiers={'CTRL','SHIFT','CTRL'},
    hud={'MODE','ROCKET'},savedMode='rocket',session={mode='rocket'},calls=0},0)
run({frames=4,speed=0,keys={220,114,114,220},modifiers={[1]='CTRL',[3]='SHIFT',[4]='CTRL'},
    hud={[2]='BOWLING',[3]='BOWLING  READY',[4]='BOWLING  READY'},session={challenge=true}},0)
-- Menu and road share the same clock, color threshold and current score.
run({frames=3603,keys={[3]=220},modifiers={[3]='CTRL'},options={challenge=true},
    readback=true,despawn=2,countdown={[3001]='normal',[3002]='amber',[3601]='amber'},
    hud={[3]='SCORE 100',[3001]='11s BOWLING',[3002]='10s BOWLING',[3601]='1s BOWLING',
        [3602]='FINISHED',[3603]='100 PTS'},session={best=100,challenge=false}},1)
run({frames=15,keys={[3]=220},modifiers={[3]='CTRL'},options={challenge=true,compact=true},
    readback=true,fleet={0,0,0},hud={[3]='SCORE 100',[15]='SCORE 400'},session={unique=3}},3)
run({frames=4,keys={220,114,114,114},modifiers={[1]='CTRL',[3]='SHIFT',[4]='SHIFT'},
    speed=0,inspect={[4]=function(text,s) assert(not s.challenge and not text:find('READY',1,true)) end}},0)
run({frames=4,keys={220,114,114},modifiers={[1]='CTRL',[3]='SHIFT'},
    enabled=false,hud={[3]='ENABLE MOD TO START'},calls=0},0)
run({frames=5,keys={220,114,114,220,220},modifiers={'CTRL','SHIFT','SHIFT','CTRL','CTRL'},
    speed=0,hud={[2]='ROCKET',[3]='BOWLING',[5]='BOWLING'},savedMode='bowling'},0)
run({frames=3,speed=0,keys={220,113},modifiers={'CTRL'},hud={[2]='OFF'},session={chain=0}},0)

-- Rewards, timers and presentation must not add vehicle queries or change the launch.
local basicScans,basicCalls,plain=run({frames=90,readback=true,options={rewards=false}},2)
local extraScans,extraCalls,extra=run({frames=90,readback=true,options={challenge=true,position='left'}},2)
assert(extraScans==basicScans and extraCalls==basicCalls,'reward logic added native calls')
for axis=1,3 do assert(plain[1][axis]==extra[1][axis]) end
run({frames=600,dense=true,y=24,budget=normalScans,calls=normalCalls,
    options={performance=true,events=true,frenzy=true,compact=true,position='right'}},0)
run({frames=600,enabled=false,budget=0,calls=0,options={events=true,frenzy=true}},0)
-- Direction comes from the pre-launch side, never from alternating launch kicks.
run({zh=true,frames=15,fleet={-1,1,-1},readback=true,label='左右穿针',session={chain=3,points=400,word='slalom'}},3)
run({frames=65,fleet={-1,1,-1},readback=true,options={frenzy=true},label='FRENZY x1.10'},3)
run({frames=15,fleet={-1,1,-1},readback=true,options={frenzy=true},label='SLALOM'},3)
run({frames=15,fleet={0,0,0},readback=true,absent={'SLALOM'},session={points=400,word='triple'}},3)
run({frames=24,fleet={0,0,0},speed=7,other=1,readback=true,label='LOW GEAR HERO'},3)
run({zh=true,speed=45,readback=true,label='极速清场'},1)
run({zh=true,readback=true,other=-10,label='逆流而上'},1)
run({empty=true,readback=true,other=0,label='SPACE MAKER',session={empty=1,moving=0}},1)
run({level=1,options={mode='heavy'},rise=2,label='CHECK',session={points=0}},1)
run({frames=124,despawn=2,readback=true,hud={[124]='CHAIN BANKED'},session={chain=0,points=100}},1)
run({frames=124,despawn=2,readback=true,options={rewards=false},absent={'CHAIN BANKED','ROAD SWEEPER'}},1)
run({frames=25,fleet={0,0,0,0,0},readback=true,session={points=850,word='five'}},5)
run({frames=53,fleet=table.create(10,0),readback=true,session={points=1850,word='ten'}},10)
run({frames=3,keys={[3]=113},options={compact=true},readback=true,hud={[3]='SCORE 100'}},1)
run({frames=3,keys={219,221,113},options={keys={lower=0,raise=0,toggle=115}},session={mode='classic'},hud={[3]='LEVEL 3/10'}},1)
run({key=115,saved=3,options={keys={toggle=115}},calls=0,label='OFF'},0)
run({frames=260,dense=true,y=24,options={performance=true},log='scan_scale=1.50'},0)
run({frames=10,readback=true,options={events=true},inspect={[2]=function(_,s) assert(s.event and s.eventUntil>0) end}},1)
run({frames=12,readback=true,options={events=true},keys={[3]=113},inspect={[4]=function(_,s) assert(not s.event) end}},1)
run({frames=3603,readback=true,despawn=2,options={challenge=true},inspect={
    [3601]=function(_,s) assert(s.challenge) end,
    [3602]=function(text,s) assert(not s.challenge and text:find('RESULTS',1,true)) end}},1)
-- The menu may cover the end of a round for longer than the entire result duration.
run({frames=4330,readback=true,despawn=2,options={challenge=true},
    keys={[3590]=220,[4020]=220},modifiers={[3590]='CTRL',[4020]='CTRL'},
    hud={[3603]='MODE',[4019]='FINISHED',[4020]='RESULTS',[4310]='BEST 100'},
    inspect={[4330]=function(text) assert(not text:find('RESULTS',1,true)) end}},1)
run({frames=170,enabled=false,keys={220,114,114,220},modifiers={[1]='CTRL',[3]='SHIFT',[4]='CTRL'},
    hud={[170]='ENABLE MOD TO START'},absent={'BOWLING  READY'},calls=0,checks=0},0)
run({frames=172,enabled=false,keys={220,114,114,220,[171]=113},modifiers={[1]='CTRL',[3]='SHIFT',[4]='CTRL'},
    hud={[170]='ENABLE MOD TO START',[171]='BOWLING  READY',[172]='SCORE 100'},readback=true},1)
-- Freeze the game clock for over a minute, then let the same round finish.
local function pausedClock(f)
    return (math.min(f,2)+math.max(0,f-3722))*17
end
run({frames=7330,readback=true,despawn=2,gameTimer=pausedClock,options={challenge=true,events=true},
    inspect={[3700]=function(text,s)
        assert(s.challenge and s.event and s.chain==1 and text:find('60s BOWLING',1,true))
    end},hud={[3900]='BOWLING',[7330]='RESULTS'},session={best=100}},1)
run({frames=165,readback=true,despawn=2,outage=function(f) return f>2 and f<=153 end,
    options={challenge=true},session={chain=1,score=100},hud={[165]='60s BOWLING'}},1)
run({frames=165,empty=true,other=0,readback=true,session={empty=3,scoredEmpty=1,scored=1}},3)
run({frames=53,empty=true,other=0,readback=true,fleet=table.create(10,0),
    session={scoredEmpty=10,word='lot'},label='LOT LEGEND'},10)
run({empty=true,other=6,readback=true,session={moving=1,empty=1,scoredEmpty=0},absent={'SPACE MAKER'}},1)
for count,bonus in pairs({[1]='NEXT x3 +100',[3]='NEXT x5 +250',[5]='NEXT x10 +500'}) do
    run({frames=75,readback=true,fleet=table.create(count,0),options={frenzy=true},
        inspect={[30]=function(text) assert(not text:find('NEXT',1,true)) end},hud={[75]=bonus}},count)
end
run({frames=96,readback=true,fleet=table.create(10,0),track=function(f) return 0,if f<=53 then 4.5 else 70,0 end,inspect={
    [96]=function(text) assert(not text:find('NEXT',1,true)) end}},10)
run({frames=60,readback=true,options={compact=true},label='ROAD SWEEPER',absent={'NEXT x','PTS'}},1)
run({frames=65,speed=60,readback=true,fleet=table.create(20,0),
    session={chain=20,points=2850,word='twenty'},label='UNSTOPPABLE'},20)
-- A new combo can score the same car again outside a round, never within it.
run({frames=165,readback=true,despawn=2,respawn=145,session={chain=1,scored=2,points=200}},2)
run({frames=165,readback=true,despawn=2,respawn=145,options={challenge=true},
    session={chain=0,scored=1,score=100,unique=1}},2)
run({frames=165,readback=true,despawn=2,fadeAt=3,options={challenge=true,events=true},
    session={chain=1,score=100},hud={[165]='60s BOWLING'}},1)
local shortPausedClock=function(f) return (math.min(f,2)+math.max(0,f-100))*17 end
run({frames=105,readback=true,gameTimer=shortPausedClock,
    inspect={[102]=function(_,state) assert(state.scored==1,'cooldown expired during pause') end}},1)
-- The same car stays nearby throughout an outage. Timer, cooldown and scoring
-- must resume together, with no extra launch on the recovery frame.
local function longOutage(f) return f>2 and f<=153 end
run({frames=165,readback=true,outage=longOutage,options={challenge=true},
    session={total=1,chain=1,score=100},hud={[165]='60s BOWLING'}},1)
run({frames=245,readback=true,outage=longOutage,options={challenge=true},
    session={total=2,chain=1,score=100,unique=1}},2)
-- Toggling after a pause must not put existing cooldowns on a new time base.
run({frames=110,readback=true,gameTimer=shortPausedClock,
    keys={[104]=113,[105]=113},session={total=1,points=100}},1)
run({frames=180,readback=true,keys={[3]=113,[155]=113},
    session={total=1,points=100}},1)
run({frames=240,readback=true,keys={[3]=113,[155]=113},
    session={total=2,points=200}},2)
run({frames=3650,readback=true,despawn=2,respawn=3630,options={challenge=true},
    countdown={[3001]='normal',[3002]='amber',[3601]='amber'},
    hud={[3001]='11s BOWLING',[3002]='10s BOWLING',[3601]='1s BOWLING'},
    inspect={[3650]=function(text,s)
        assert(text:find('RESULTS',1,true) and text:find('ROAD SWEEPER',1,true))
        assert(s.score==100 and s.points==200 and s.best==100)
    end}},2)

-- Vary the first tick by microseconds to exercise all five event draws through
-- the regular tick path. The first launch is the control for the next two.
local eventNames={'LOW GRAVITY','POWER BOWL','SIDE SWEEP','LUCKY HIT','DOUBLE POINTS'}
local durations={15,20,10,15,15}
local exercised={}
for offset=0,4 do
    local firstStep=(10000.5+offset)/1000000
    local event
    local _,_,throws,state=run({frames=13,readback=true,fleet={0.5,0.5,0.5},
        options={events=true,challenge=true},dt=firstStep,gapAt=1,
        inspect={[2]=function(text,s)
            event=s.event
            assert(event and text:find(eventNames[event],1,true))
            assert(math.abs(s.eventUntil-(firstStep+1/60)-durations[event])<0.000001)
        end}},3)
    exercised[event]=true
    local first,second,third=throws[1],throws[2],throws[3]
    if event==1 then assert(second[3]>first[3] and second[2]==first[2])
    elseif event==2 then assert(second[2]>first[2] and second[1]<first[1])
    elseif event==3 then assert(first[1]>0 and second[1]<0 and third[1]>0)
    elseif event==4 then assert(second[3]>first[3] and third[3]==first[3] and not state.event)
    elseif event==5 then
        for axis=1,3 do assert(second[axis]==first[axis]) end
    end
    local expected=if event==5 then 700 else 400
    assert(state.score==expected and state.chainPoints==expected and state.points==expected)
end
for i,name in ipairs(eventNames) do assert(exercised[i],'untested event: '..name) end
run({frames=1250,despawn=2,readback=true,options={events=true},inspect={
    [1250]=function(_,s) assert(not s.event and s.points==100) end}},1)
run({frames=90,options={events=true,challenge=true},inspect={
    [90]=function(_,s) assert(not s.event and not s.deadline and s.score==0) end}},2)
local boost=plow.impulse(3,25,4.2,0,0,-25,0,1)
assert(boost>=49 and boost<=50)
-- Keyboard simulation, real mode transitions, and strict target-only velocity writes.
local smart={drive='smart'}
local horn={drive='horn'}
local pass={drive='pass'}
local function cleared(frame)
    return if frame>3 then 3 else 0.5,4.5,0
end
run({options=smart,speed=5,other=5},0)
run({options=smart,speed=5,other=6},0)
run({options=smart,speed=25,other=10,y=19},0)
run({options=smart,speed=40,other=10,y=25},1)
run({options=smart,other=0,brake=true},0)
run({options={drive='smart',brake=false},other=0,brake=true},1)
run({options=smart,frames=20,track=cleared,hud={[8]='CLEAR'},
    inspect={[20]=function(_,s) assert(s.career.clears==1 and s.career.lifts==0 and s.points==0) end}},1)
run({options=smart,frames=62,other=0,absent={'CLEAR  ','LIFT'},session={total=0}},1)
run({options=smart,fleet={0.8,3.7}},0)
run({options=smart,fleet={0,-3.5,3.5}},0)
run({options=smart,empty=true,other=0,level=10,rise=0.2,wakes=1},1)
run({options=horn,speed=0,other=0,frames=60},0)
run({options=horn,speed=0,other=0,keys={78},frames=60,track=cleared,label='BEEP',
    inspect={[30]=function(_,s) assert(s.career.honks==1 and s.career.clears==1) end}},1)
run({options=horn,speed=0,other=0,keys={78},frames=40,brake=true},0)
run({options=horn,speed=0,other=0,keys={78},frames=30,modifier='SPACE'},0)
run({options=horn,speed=-4,other=0,keys={78}},0)
run({options=horn,speed=0,other=0,keys={78},frames=32,fleet={-1.2,1.2}},1)
run({options=horn,speed=0,other=0,keys={78,[5]=78},frames=32,fleet={-1.2,1.2}},2)
run({options={drive='horn',keys={horn=72}},speed=0,other=0,keys={78,72},frames=4},1)
run({options=horn,speed=0,other=0,keys={78},frames=16,mission='target'},0)
run({options=horn,speed=0,other=0,keys={78},frames=16,passenger=true},0)
run({options=smart,frames=12,keys={[2]=113},track=cleared,absent={'BEEP'},session={total=0}},1)
local function overtaking(frame)
    return 2.8,3-(frame-1)*0.5,0
end
local profile={}
run({options=pass,storage=profile,speed=40,other=10,frames=35,track=overtaking,unload=true,
    label='+100',hud={[35]='100 x1'},session={passChain=1,passScore=100,points=0}},0)
run({options=pass,storage=profile,speed=0,inspect={[1]=function(_,s)
    assert(s.career.passes==1 and s.career.run==100 and s.career.points==100 and s.passChain==0)
end}},0)
for _,case in ipairs({{speed=19},{empty=true},{other=-3},{mission='target'},{player=true},
    {passenger=true},{lastMine=true},{other=39},{other=0},{attached=true},{air='target'}}) do
    case.speed,case.other=case.speed or 40,case.other or 10
    case.options,case.frames,case.track,case.session=pass,35,overtaking,{passScore=0}
    run(case,0)
end
run({options=pass,speed=40,other=10,track=function(f) return 0.3,3-(f-1)*0.5,0 end,
    frames=30,session={passScore=0}},0)
run({options=pass,speed=40,other=10,track=function(f) return if f<=6 then 2.8 else -2.8,3-(f-1)*0.5,0 end,
    frames=30,session={passScore=0}},0)
run({options=pass,speed=40,other=10,track=overtaking,frames=370,hud={[265]='PASS BANKED'},inspect={[370]=function(t) assert(t=='') end}},0)
local progress={}
run({storage=progress,frames=3605,despawn=2,readback=true,options={challenge=true},unload=true},1)
run({storage=progress,enabled=false,keys={220,114,114,114,114,114},frames=6,
    modifiers={'CTRL','CTRL','CTRL','CTRL','CTRL','CTRL'},speed=0,
    hud={[1]='ARCADE',[2]='DRIVING',[3]='HUD',[4]='CAREER',[5]='BADGES',[6]='ARCADE'},
    inspect={[4]=function(_,s) assert(s.best==100 and s.career.points==100 and s.career.lifts==1 and s.career.chain==1) end}},0)
run({storage={career_v1='oops,-10,3.5'},speed=0,inspect={[1]=function(_,s)
    assert(s.career.lifts==0 and s.career.best==0 and s.career.points==0) end}},0)
run({storageError=true,readback=true,frames=4,keys={[3]=220},modifiers={[3]='CTRL'},label='SAVE ERROR'},1)
run({storage={career_v1='0,99,0,0,0,0,0,0'},readback=true,frames=3,
    inspect={[2]=function(_,s) assert(s.badges[1] and s.career.lifts==100) end}},1)
run({options={challenge=true,events=true},readback=true,frames=5,keys={[3]=220,[4]=114,[5]=114},
    modifiers={[3]='CTRL',[4]='CTRL',[5]='SHIFT'},session={drive='smart',challenge=false,best=0},
    inspect={[5]=function(_,s) assert(not s.event and not s.deadline) end}},1)
run({options=pass,keys={220,114,114},modifiers={[1]='CTRL',[3]='SHIFT'},frames=3,
    speed=0,session={drive='arcade',challenge=true}},0)
-- Exercise the production image path. A text API that accepts unsupported
-- characters must never get any labels on a complete install.
local function capture(width,height,fail,canvas,nativeText)
    local clip,draws,rects,lastFrame={}, {}, {}, 0
    local messages={}
    local atlas={frames={},png=0,created=0,uploads=0,canvas=0,destroyed=0,clips=0,bytes=0}
    function atlas.beginFrame(i)
        lastFrame=i
        draws,rects,messages={},{},{}
        clip=nil
    end
    if nativeText then
        function atlas.draw_text_px(x,y,value: string,px,r,g,b,a,weight,align)
            if fail=='nativeError' then error('lost overlay') end
            if fail=='nativeFalse' then return false end
            assert(not clip and value:match('^[ -~]+$') and #value>0 and px>0 and weight==2 and align==1)
            assert(x>=0 and x<=width and y>=0 and y+px<=height and a>=0 and a<=1)
            table.insert(messages,value)
            return true
        end
    end
    function atlas.draw_rect(x,y,w,h,r,g,b,a,radius)
        assert(x>=0 and x+w<=width and y>=0 and y+h<=height and a>=0 and a<=1,'panel outside viewport')
        table.insert(rects,{x,y,w,h,r,g,b,a,radius})
    end
    function atlas.push_clip_rect(x,y,w,h)
        atlas.clips+=1
        assert(not clip and w>0 and h>0,'nested or empty clip')
        assert(x>=0 and x+w<=width and y>=0 and y+h<=height,'sprite outside viewport')
        clip={x,y,w,h}
    end
    function atlas.draw_image(path,x,y,w,h,r,g,b,a)
        atlas.png+=1
        assert(clip and path=='traffic_plow/hud.png' and w==h and a>=0 and a<=1)
        if (fail=='throw' or fail=='false') and lastFrame==1 then
            if fail=='throw' then error('texture not resident') end
            return false
        end
        local k=w/2048
        local u,v=math.round((clip[1]-x)/k),math.round((clip[2]-y)/k)
        local sw,sh=math.round(clip[3]/k),math.round(clip[4]/k)
        assert(u>=0 and v>=0 and u+sw<=2048 and v+sh<=2048)
        table.insert(draws,{u,v,sw,sh,clip[1],clip[2],clip[3],clip[4],r,g,b,a})
        return true
    end
    if canvas then
        local cw,ch
        function atlas.canvas_create(w,h)
            atlas.created+=1
            assert(w<=1024 and h<=1024 and w>0 and h>0)
            cw,ch=w,h
            if fail=='create' then return nil end
            return 7
        end
        function atlas.canvas_update(id,pixels)
            atlas.uploads+=1
            atlas.bytes+=buffer.len(pixels)
            assert(id==7 and buffer.len(pixels)==cw*ch*4 and not clip)
            if fail=='update' or (fail=='cold' and atlas.uploads==1) then return false end
            atlas.pixels=pixels
            return true
        end
        function atlas.canvas_draw(id,x,y,w,h,r,g,b,a)
            assert(id==7 and atlas.pixels and clip and a>=0 and a<=1 and atlas.destroyed<atlas.created)
            atlas.canvas+=1
            if fail=='draw' and atlas.canvas==2 then error('lost canvas') end
            local u,v=math.round((clip[1]-x)*cw/w),math.round((clip[2]-y)*ch/h)
            local sw,sh=math.round(clip[3]*cw/w),math.round(clip[4]*ch/h)
            assert(u>=1 and v>=1 and u+sw<=cw-1 and v+sh<=ch-1)
            table.insert(draws,{u,v,sw,sh,clip[1],clip[2],clip[3],clip[4],r,g,b,a})
            return true
        end
        function atlas.canvas_destroy(id)
            assert(id==7 and atlas.destroyed<atlas.created)
            atlas.pixels=nil
            atlas.destroyed+=1
            return true
        end
    end
    function atlas.pop_clip_rect() assert(clip); clip=nil end
    function atlas.endFrame(i)
        assert(not clip,'unbalanced clip stack')
        atlas.frames[i]={draws=draws,rects=rects,messages=messages,bytes=atlas.bytes}
    end
    return atlas
end
local function empty(text) assert(text=='','stale HUD: '..text) end
-- The production fast path is distinct from older hosts without draw_text_px.
-- Warm up the startup card and then drive through three targets.
local function afterStartup(frame)
    return 0,if frame>=381 and frame<=396 then 4.5 else 18,0
end
for _,lang in ipairs({'zh','en'}) do
    local screen=capture(2560,1440,nil,true,true)
    local burst={width=2560,height=1440,atlas=screen,frames=640,level=5,options={language=lang},
        fleet={0,0,0},readback=true,track=afterStartup,session={points=400,total=3,topChain=3},
        checkLog=function(_,frame) assert(frame<381 or frame>398,'synchronous log during lift') end,
        unload=true,log='impact_uploads=0'}
    local _,_,throws=run(burst,3)
    assert(burst.classChecks==5 and burst.careerWrites==1)
    local thirdLift=throws[3][4]+1
    assert(screen.frames[380].bytes==2097152 and screen.bytes==2097152 and screen.png==0)
    for f=throws[1][4],thirdLift+12 do
        assert(#screen.frames[f].draws==0,'texture drawn inside burst')
    end
    assert(screen.frames[thirdLift].messages[1]=='400  x3.0   +200')
    assert(#screen.frames[thirdLift+22].draws==1 and #screen.frames[thirdLift+50].draws==2)
    assert(screen.frames[thirdLift+135].messages[1]=='400  x3.0')
    assert(#screen.frames[640].messages==0 and #screen.frames[640].draws==0)
    local hidden=capture(1920,1080,nil,true,true)
    run({atlas=hidden,options={language=lang,hitHud=false},keys={96,96},frames=640,
        fleet={0,0,0},readback=true,track=afterStartup,session={points=400,total=3}},3)
    for f=380,640 do
        local view=hidden.frames[f]
        assert(#view.messages+#view.rects+#view.draws==0)
    end
    local crowded=capture(1920,1080,nil,true,true)
    local ten={level=5,atlas=crowded,frames=680,options={language=lang,challenge=true,events=true},
        fleet=table.create(10,0),readback=true,session={total=10,unique=10,topChain=10},
        track=function(f) return 0,if f>=381 and f<=431 then 4.5 else 18,0 end}
    local _,_,_,roundState=run(ten,10)
    assert(roundState.badges[2] and roundState.points==roundState.score and ten.careerWrites==1)
    assert(crowded.bytes==crowded.frames[380].bytes and crowded.png==0,'timer, event or badge upload')
    local badge=crowded.frames[430].messages
    assert(badge[1]:find('PTS    x10',1,true) and badge[3]:find('x10.0',1,true))
    local menu=capture(1920,1080,nil,true,true)
    run({atlas=menu,speed=0,enabled=false,frames=3610,keys={96,[3610]=96},
        options={language=lang},steps={[5]=0.22,[6]=0.4},unload=true},0)
    assert(menu.uploads==1 and menu.destroyed==1 and menu.png==0)
    assert(#menu.frames[3609].draws==14 and #menu.frames[3610].draws==0)
end
for _,failure in ipairs({'create','cold','draw'}) do
    local lost=capture(1920,1080,failure,true,true)
    run({atlas=lost,frames=640,fleet={0,0,0},track=afterStartup,readback=true,session={points=400},
        checkLog=function(_,i) assert(i<381 or i>398) end},3)
    assert(lost.frames[401].messages[1]=='400  x3.0   +200')
    assert(lost.frames[380].bytes==lost.bytes and #lost.frames[401].draws==0)
end
local immediate=capture(1920,1080,nil,true,true)
run({atlas=immediate,fleet={0,0,0},readback=true,frames=60,session={points=400}},3)
assert(immediate.uploads==0 and immediate.png==0 and immediate.frames[20].messages[1]=='400  x3.0   +200')
local peakOnly=capture(1920,1080,nil,true,true)
run({atlas=peakOnly,options={performance=true},speed=25,readback=true,despawn=2,frames=240},1)
assert(peakOnly.frames[65].messages[1]=='100  x1.0   +100' and #peakOnly.frames[65].draws==0)
local longGap=capture(1920,1080,nil,true,true)
run({atlas=longGap,frames=640,readback=true,track=afterStartup,fleet={0,0,0},steps={[416]=0.06},
    session={points=400},log='impact_uploads=0',unload=true},3)
assert(#longGap.frames[423].messages==1 and #longGap.frames[423].draws==0 and #longGap.frames[478].draws>0)
local switchView=capture(1920,1080,nil,true,true)
local switchKeys={96,105,105,104,104}
for i=6,40 do switchKeys[i]=102 end
switchKeys[41]=96
run({zh=true,atlas=switchView,frames=640,keys=switchKeys,fleet={0,0,0},track=afterStartup,
    readback=true,session={points=400,language='en',menu=0}},3)
assert(switchView.uploads<=10 and switchView.png==0,'switching languages evicted menu text')
assert(switchView.frames[380].bytes==switchView.bytes and #switchView.frames[445].draws==2)
local live=capture(1920,1080,nil,true,true)
run({atlas=live,frames=700,options={challenge=true},keys={96,105,105},fleet={0,0,0},
    track=afterStartup,readback=true,session={points=400,score=400,menu=1}},3)
assert(live.frames[380].bytes==live.bytes and live.png==0)
assert(live.frames[610].messages[3]:find('400 PTS    x3',1,true))
for _,size in ipairs({{800,600},{1920,1080},{3840,2160}}) do
    local w,h=unpack(size)
    for _,pos in ipairs({'center','left','right'}) do
        local screen=capture(w,h,nil,true,true)
        run({width=w,height=h,zh=true,atlas=screen,frames=640,options={textSize='extra',position=pos},
            fleet={0,0,0},track=afterStartup,readback=true,session={points=400},keys={[455]=113}},3)
        assert(screen.frames[410].messages[1]=='400  x3.0   +200')
        assert(#screen.frames[456].draws==7 and #screen.frames[456].messages==0)
    end
end
run({targetBike=true,frames=120},0)
for _,fail in ipairs({'nativeError','nativeFalse'}) do
    local broken=capture(1920,1080,fail,true,true)
    run({atlas=broken,frames=10,readback=true,despawn=2,fallbackText=true,hud={[2]='100  x1.0   +100'}},1)
end
local profileCalls=0
local perf={stats=function()
    profileCalls+=1
    return {total_avg_ms=0.4,total_max_ms=12,scripts={
        {name='other.luau',avg_ms=0.3,max_ms=10},
        {name='scripts\\traffic_plow.luau',avg_ms=0.1,max_ms=2}}}
end}
local paused=capture(1920,1080,nil,true,true)
local post=false
run({atlas=paused,perf=perf,frames=265,readback=true,despawn=2,steps={[3]=0.17},
    log='self_avg_ms=0.100 self_max_ms=2.000 all_avg_ms=0.400 all_max_ms=12.000',
    checkLog=function(t) if t:find('post50=1 post_max_ms=170.0',1,true) then post=true end end},1)
assert(post and profileCalls==1 and #paused.frames[4].messages==1 and #paused.frames[4].draws==0)
run({perf={stats=function() error('not available') end},frames=260,readback=true,despawn=2,
    log='sent=1 verified=1',session={points=100}},1)
local failing={readback=true,frames=325,storageError=true}
run(failing,5)
assert(failing.careerWrites==1,'an extra hit bypassed retry backoff')
-- A status notice never owns input. Only an explicit menu command opens settings.
local savedOff={enabled=false,level=5}
run({frames=3610,storage=savedOff,keys={96,105,98,[3603]=102,[3604]=96,[3605]=102,[3606]=40,[3607]=13},
    steps={[5]=0.19,[6]=0.3},hud={[1]='1/5',[6]='BRAKE',[3602]='STOP PUSHING',[3603]='OFF'},
    inspect={[3604]=empty,[3607]=empty},log='menu=closed page=2 row=2 enabled=false',
    session={menu=0,brake=false,drive='arcade'},checks=0,calls=0},0)
assert(savedOff.enabled==false and savedOff.level==5 and savedOff.brake==false)
run({storage=savedOff,keys={96},hud={'MODE'},session={menu=1,brake=false},log='menu=open'},0)
run({speed=0,keys={96,105,98,113,220,96},frames=6,hud={[4]='OFF',[5]='ON'},
    inspect={[4]=function(_,s) assert(s.menu==2 and s.page==2) end,[6]=empty}},0)
run({speed=0,keys={96,220,96},frames=3,modifiers={[2]='CTRL'},hud={[1]='MODE',[3]='MODE'},inspect={[2]=empty}},0)
run({speed=0,keys={96,96,96,45,8},frames=5,modifiers={'ALT','CTRL','SHIFT'},session={menu=0}},0)
run({speed=0,keys={96,118,8},options={keys={menu=118}},frames=3,
    hud={[1]='CTRL+\\',[2]='BACKSPACE'},inspect={[3]=empty}},0)
run({speed=0,options={keys={menu=0,backslash=0}},keys={96,220},absent={'MENU','CTRL'},session={menu=0}},0)
run({speed=0,keys={113},frames=500,hidden=function(i) return i<80 end,steps={[1]=9,[82]=0.4,[83]=0.8},
    hud={[80]='NUM 0  MENU',[83]='OFF',[410]='OFF'},inspect={[470]=empty}},0)
run({zh=true,speed=0,keys={221},frames=390,hud={[320]='小键盘0 设置'},inspect={[390]=empty}},0)
run({readback=true,frames=500,keys={[3]=113},hud={[460]='HITS 1'},inspect={[495]=empty}},1)
local retryOption={enabled=false}
run({frames=310,storage=retryOption,keys={96,102},reject=function(k,i) return k=='mode' and i<100 end,
    hud={[2]='SAVE ERROR'},inspect={[309]=function(t) assert(not t:find('SAVE ERROR',1,true)) end}},0)
assert(retryOption.mode=='rocket')
run({speed=0,frames=310,keys={96,102,102},storage=retryOption,
    reject=function(k,i) if k=='mode' and i==2 then error('storage down') end end,
    hud={[2]='SAVE ERROR',[3]='PART TRAFFIC'},session={settingError=false}},0)
assert(retryOption.mode=='split')
local unchanged={level=5,enabled=true,presetIndex=0}
local writes={}
run({storage=unchanged,frames=315,keys={113},reject=function(k,f)
    table.insert(writes,k)
    return f<200
end,hud={[1]='SAVE ERROR',[310]='NUM 0  MENU'},session={settingError=false}},0)
assert(table.concat(writes,',')=='enabled,enabled' and unchanged.enabled==false)
run({zh=true,keys={96,105,105,104,104,102,102,96},frames=8,speed=0,storage={language='en'},
    hud={[5]='ENGLISH',[6]='跟随游戏',[7]='简体中文'},inspect={[8]=empty},session={menu=0}},0)
run({zh=true,keys={96},frames=12,steps=table.create(12,0.5),options={hitHud=false},
    enabled=false,hud={[1]='弹飞方式',[12]='弹飞方式'},session={menu=1}},0)
-- Num Lock on and off, arrow cluster, page wrap in both directions, and read-only rows.
local padSettings={}
run({speed=0,storage=padSettings,frames=12,keys={220,104,98,100,102,105,101,105,104,102,103,96},
    modifiers={'CTRL'},hud={'TOSS CARS','SHORT EVENTS','TO THE SIDE','PICK A STYLE','TOSS CARS','ARCADE',
        'NUDGE SLOW','HUD','HIDE HIT','HIT HUD','DRIVING'},session={menu=0,drive='smart',hitHud=false}},0)
assert(padSettings.hitHud==false and padSettings.drive=='smart' and padSettings.mode=='classic')
run({speed=0,frames=11,keys={220,37,39,40,13,38,33,34,36,12,8},modifiers={'CTRL'},
    hud={'ARCADE','PICK A STYLE','TOSS CARS','FIRST LIFT','BOWLING','TOSS CARS','BADGES','ARCADE','READ ONLY','BADGES'},
    session={page=5,menu=0,challenge=true,mode='classic'}},0)
run({speed=0,frames=5,keys={220,103,103,98,101},modifiers={'CTRL'},session={page=4,menu=2},
    hud={[4]='TOTAL CONFIRMED LIFTS',[5]='READ ONLY'}},0)
run({speed=0,frames=4,keys={220,40,12,45},modifiers={'CTRL'},session={challenge=true,menu=0}},0)
run({speed=0,frames=6,keys={104,98,100,102,105,101},session={menu=0,page=1,mode='classic'}},0)
-- Auto follows game IDs and locale hashes. Explicit choices must not poll the game.
for _,id in ipairs({0,9,12,123456,4}) do
    local zh=id==9 or id==12 or id==123456
    local auto={zh=true,speed=0,frames=30,gameLanguage=function() return id end,
        session={language='auto',autoLanguage=if zh then 'zh' else 'en'},label=if zh then '开路先锋' else 'TRAFFIC PLOW'}
    run(auto,0)
    assert(auto.languageCalls==1)
end
local manual={zh=true,speed=0,storage={language='en'},label='TRAFFIC PLOW'}
run(manual,0)
assert(not manual.languageCalls)
run({zh=true,languageError=true,speed=0,frames=3,label='开路先锋'},0)
run({zh=true,unavailableUntil=30,gameLanguage=function() return 0 end,frames=80,speed=0,hud={[75]='TRAFFIC PLOW'}},0)
run({zh=true,speed=0,frames=310,keys={220},modifiers={'CTRL'},
    gameLanguage=function(f) return if f<100 then 0 else 12 end,hud={[1]='ARCADE',[309]='街机'}},0)
run({zh=true,speed=0,frames=7,keys={220,105,105,104,104,102,102},modifiers={'CTRL'},
    storage={language='en'},hud={[5]='ENGLISH',[6]='跟随游戏',[7]='简体中文'},session={language='zh'}},0)
-- Batch persistence, including reload, failures and retries. No writes on the impact frame.
local burst={frames=60,fleet={0,0,0},readback=true,storage={},inspect={
    [14]=function(_,s) assert(s.saveAt and not s.storage.get('career_v1') and s.career.points==400) end}}
run(burst,3)
assert(burst.careerWrites==1 and burst.storage.career_v1:find('400,3,0,3',1,true)==1)
local leave={frames=2,storage={},readback=true,unload=true}
run(leave,1)
assert(leave.careerWrites==1 and leave.storage.career_v1)
local retrySave={readback=true,frames=350,despawn=2,storageError=true,storage={}}
retrySave.inspect={[80]=function(_,state) assert(state.unsaved);retrySave.storageError=false end}
run(retrySave,1)
assert(retrySave.careerWrites==2 and retrySave.storage.career_v1)
local quiet=capture(1920,1080)
run({atlas=quiet,frames=230,readback=true,despawn=2,keys={[3]=96,[4]=96},options={hitHud=false},session={points=100},
    unload=true,log='sent=1 verified=1'},1)
for i=4,230 do assert(#quiet.frames[i].draws==0 and #quiet.frames[i].rects==0) end
run({readback=true,despawn=2,frames=250,steps={[5]=0.18,[6]=0.15},hud={[4]='ROAD SWEEPER',[70]='ROAD SWEEPER'},
    inspect={[6]=empty,[30]=empty},log='writes=1 gap120=2 hit_hud=true utc=1234'},1)
run({readback=true,despawn=2,frames=15,steps={[5]=0.18,[6]=0.15},keys={[8]=220},modifiers={[8]='CTRL'},
    hud={[8]='ARCADE'},session={points=100}},1)
run({zh=true,speed=0,frames=375,hud={[1]='开路先锋',[330]='档位'},inspect={[375]=empty},
    absent={'PLOW','LEVEL','AVG','PEAK','CLASSIC','CUSTOM'},session={textSize='large',language='auto',autoLanguage='zh'}},0)
run({zh=true,readback=true,despawn=2,frames=230,hud={[2]='道路清道夫',[121]='道路清道夫',[122]='技巧入账',[208]='技巧入账'},
    inspect={[225]=empty},absent={'PLOW','CLASSIC','COMBO','NEXT','CHAIN','LIFT','AVG','??'}},1)
local storedHud={}
local pageKeys={220,114,114,114,114,114,114,114,220}
local pageMods={'CTRL','CTRL','CTRL',nil,nil,'SHIFT',nil,'SHIFT','CTRL'}
run({zh=true,speed=0,storage=storedHud,frames=9,keys=pageKeys,modifiers=pageMods,
    hud={'弹飞方式','工作模式','界面位置','字号','大','特大','语言','简体中文'},inspect={[9]=empty}},0)
assert(storedHud.language=='zh' and storedHud.textSize=='extra')
run({zh=true,speed=0,storage=storedHud,frames=9,keys=pageKeys,modifiers=pageMods,
    hud={'弹飞方式','工作模式','界面位置','字号','特大','标准','语言','ENGLISH'},
    inspect={[8]=function(t) assert(not t:find('界面',1,true)) end,[9]=empty}},0)
assert(storedHud.language=='en' and storedHud.textSize=='normal')
for _,fault in ipairs({'false','throw'}) do
    local retry=capture(1920,1080,fault)
    run({zh=true,atlas=retry,frames=3,speed=0,session={language='auto',autoLanguage='zh'}},0)
    assert(#retry.frames[1].draws==0 and #retry.frames[2].draws>0)
end
local sizes={}
for _,size in ipairs({'normal','large','extra'}) do
    local sheet=capture(1920,1080)
    run({zh=true,atlas=sheet,frames=230,despawn=2,readback=true,options={textSize=size}},1)
    local frame=sheet.frames[35]
    assert(#frame.draws==4,'first hit must use four cached sprites')
    table.insert(sizes,frame.draws[1][8])
    assert(sheet.frames[2].draws[1][8]<sizes[#sizes] and sheet.frames[8].draws[1][8]>sizes[#sizes])
    assert(sheet.frames[205].draws[1][12]<1 and #sheet.frames[225].draws==0)
end
assert(sizes[1]<sizes[2] and sizes[2]<sizes[3])
for _,lang in ipairs({'zh','en'}) do
    -- Render every help line and enum with the shipped sheet, including read-only rows.
    local keys={220}
    for page,n in ipairs({5,5,5,8,6}) do
        if page>1 then table.insert(keys,105) end
        for row=1,n do
            if row>1 then table.insert(keys,98) end
            local count=if page==1 and row==1 then 7 elseif page==2 and row==1 then 4 else 0
            for _=1,count do table.insert(keys,102) end
        end
    end
    run({atlas=capture(1280,720),width=1280,height=720,frames=#keys,speed=0,options={language=lang,textSize='extra'},
        keys=keys,modifiers={'CTRL'}},0)
    local fast=capture(1280,720,nil,true)
    run({atlas=fast,width=1280,height=720,frames=#keys,speed=0,options={language=lang,textSize='extra'},
        keys=keys,modifiers={'CTRL'},unload=true},0)
    assert(fast.created==1 and fast.destroyed==1 and fast.png==0 and fast.canvas==fast.clips and fast.uploads<#keys)
    for _,f in ipairs(fast.frames) do assert(#f.draws>=14 and #f.draws<=21) end
    local idle=capture(1920,1080,nil,true)
    run({atlas=idle,enabled=false,frames=3605,keys={96},options={language=lang},unload=true,
        log='HUD canvas accepted'},0)
    assert(idle.png==0 and idle.uploads==1 and idle.destroyed==1 and idle.canvas==14*3605)
    local large=capture(1920,1080,nil,true)
    run({atlas=large,storage={career_v1=string.rep('999999999999999,',8)},speed=0,
        options={language=lang},frames=5,keys={96,103,103,98,104}},0)
    assert(large.png==0 and #large.frames[5].draws==20)
    local active=capture(1920,1080,nil,true)
    run({atlas=active,frames=240,fleet={0,0,0},readback=true,options={language=lang},
        track=function(f) return 0,if f<=14 then 4.5 else 70,0 end,session={points=400}},3)
    assert(active.png==0 and active.canvas<=1050 and active.uploads<=8 and active.clips==active.canvas)
    assert(#active.frames[35].draws==5 and #active.frames[240].draws==0)
    local long=capture(1920,1080,nil,true)
    run({atlas=long,frames=3970,despawn=2,readback=true,options={language=lang,challenge=true,events=true},
        keys={[12]=96,[13]=105,[14]=105,[3610]=96},session={points=100,best=100},unload=true},1)
    assert(long.png==0 and long.uploads<80 and long.destroyed==1)
    local sheet=capture(1920,1080)
    run({atlas=sheet,frames=18,fleet={0,0,0},readback=true,options={language=lang},
        session={chainPoints=400,chain=3}},3)
    local found=false
    for _,cut in ipairs(sheet.frames[18].draws) do if cut[1]==1920 and cut[2]==16 then found=true end end
    assert(found,'missing bonus mark')
    run({atlas=sheet,frames=370,speed=40,other=10,track=overtaking,options={language=lang,drive='pass'}},0)
    assert(#sheet.frames[265].draws>0 and #sheet.frames[370].draws==0)
    run({atlas=sheet,frames=5,keys={[3]=113},readback=true,options={language=lang}},1)
end
for _,failure in ipairs({'create','update','draw','font'}) do
    local fallback=capture(1920,1080,failure,true)
    run({atlas=fallback,zh=true,speed=0,keys={96},frames=3,unload=true,
        font=if failure=='font' then {} else nil,log='using PNG'},0)
    assert(fallback.png>0 and fallback.created==1 and fallback.destroyed==(if failure=='create' then 0 else 1))
    assert(#fallback.frames[1].draws>=14 and #fallback.frames[2].draws>0)
end
local cold=capture(1920,1080,'cold',true)
run({atlas=cold,speed=0,frames=270,keys={96},unload=true,log='canvas_batch_ms='},0)
assert(cold.uploads==2 and cold.created==2 and cold.destroyed==2 and cold.png>0 and cold.canvas>0)
assert(#cold.frames[270].draws==14)
local noSlot=capture(1920,1080,'update',true)
run({atlas=noSlot,speed=0,frames=450,keys={96},unload=true},0)
assert(noSlot.created==3 and noSlot.destroyed==3 and noSlot.canvas==0 and #noSlot.frames[450].draws>0)
for _,screen in ipairs({{800,600},{1280,720},{1920,1080},{2560,1440},{3440,1440},{3840,2160}}) do
    local w,h=screen[1],screen[2]
    for _,lang in ipairs({'zh','en'}) do
        for _,pos in ipairs({'center','left','right'}) do
            for _,canvas in ipairs({false,true}) do
                local sheet=capture(w,h,nil,canvas)
                run({atlas=sheet,width=w,height=h,frames=9,readback=true,options={textSize='extra',language=lang,
                    challenge=true,events=true,position=pos},keys={[3]=220,[4]=114,[5]=114,[6]=114,[7]=114,[8]=220},
                    modifier='CTRL'},1)
                for i=1,9 do assert(#sheet.frames[i].draws>0) end
                local first=sheet.frames[1].rects[1]
                if pos=='center' then assert(math.abs(first[1]+first[3]/2-w/2)<1) end
                if canvas then assert(sheet.png==0 and sheet.created==1) end
            end
        end
    end
end

print('PASS: driving protections, language switching, HUD clips, timing, challenges and '..tests..' simulated tick/HUD cases')
