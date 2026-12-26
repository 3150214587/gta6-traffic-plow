local plow = require("../scripts/lib/traffic_plow_core")
local last, lastKick = 0, 0
for level=1,5 do
    local push, kick, lift = plow.impulse(level, 25, 4.5, 0.1, 0, -10, 0, 1)
    assert(push > 0 and kick > lastKick and lift > last and lift <= 42)
    if level == 3 then assert(kick >= 40 and lift >= 18 and lift <= 26) end
    if level == 5 then assert(kick >= 85 and lift >= 36) end
    last,lastKick = lift,kick
end
assert(not plow.impulse(0,25,4,0,0,-10,0,1))
local tests = 0
local function run(s, expected)
    local tick, hud, key, velocity, texts, errors = nil,nil,nil,{},0,0
    local own,frame,queries,logs,labels = {},0,0,{},{}
    local calls,reads,wakes=0,0,0
    local storage = {level=s.level,enabled=s.enabled}
    local function handle(id) return id..string.rep('\0',16-#id) end
    local function call(n,sig,h,a,b,c)
        calls+=1
        if type(h)=='string' then h=string.gsub(h,'%z','') end
        if n == 'MISC::GET_GAME_TIMER' then return if s.paused then 0 else frame*17 end
        if n == 'CAMERA::IS_SCREEN_FADED_OUT' then return s.fade == true end
        if n == 'PLAYER::PLAYER_PED_ID' then return handle('me') end
        if n == 'PLAYER::GET_PLAYERS_LAST_VEHICLE' then return handle(if s.lastMine then 'target' else 'ours') end
        if n == 'PHYSICS::ACTIVATE_PHYSICS' then assert(h=='target');wakes+=1;return end
        if n == 'ENTITY::DOES_ENTITY_EXIST' then return not (s.despawn and h=='target' and frame>1) end
        if n == 'PED::GET_VEHICLE_PED_IS_USING' then return if s.foot then '' else handle('ours') end
        if n == 'VEHICLE::GET_PED_IN_VEHICLE_SEAT' then
            assert(a == -1)
            if h == 'ours' then return handle(if s.passenger then 'other' else 'me') end
            return if s.empty then string.rep('\0',16) else handle('npc')
        end
        if n == 'ENTITY::GET_ENTITY_SPEED_VECTOR' then
            if h=='ours' and s.acceptRecovery and #own>0 then return unpack(own[#own]) end
            if h == 'ours' then return s.vx or 0,if frame>(s.dropAt or 1) then s.after or s.speed or 25 else s.speed or 25,s.vz or 0 end
            if s.readback and #velocity>0 then return unpack(velocity[1]) end
            return s.cross or 0,s.other or 12,0
        end
        if n == 'ENTITY::GET_ENTITY_FORWARD_VECTOR' then return 0,1,0 end
        if n == 'ENTITY::GET_ENTITY_COORDS' then
            if h == 'ours' then return 0,0,0 end
            if s.approach and frame==1 then return 0,13,0 end
            return s.left or 0,s.y or 4.5,s.z or 0
        end
        if n == 'PED::GET_PED_NEARBY_VEHICLES' then
            assert(sig=='h,buf->' and h=='me')
            queries+=1
            if not s.none and not (s.delay and frame==1) then buffer.writeu32(a,0,0x12340000) end
            return
        end
        if n == 'ENTITY::IS_ENTITY_A_VEHICLE' then return true end
        if n == 'VEHICLE::IS_VEHICLE_ON_ALL_WHEELS' then return not s.offroad and not (s.bump and h=='ours') end
        if n == 'ENTITY::GET_ENTITY_MODEL' then assert(sig=='h->u64'); return '0xFFFF000000001234' end
        if n:find('VEHICLE::IS_THIS_MODEL_A_',1,true) then
            assert(sig=='u64->b' and h=='0xFFFF000000001234')
            return s.bike and n=='VEHICLE::IS_THIS_MODEL_A_BIKE' or false
        end
        if n == 'ENTITY::IS_ENTITY_IN_AIR' then return h==s.air end
        if n == 'ENTITY::IS_ENTITY_ATTACHED' then return s.attached == true end
        if n == 'ENTITY::IS_ENTITY_A_MISSION_ENTITY' then return true end -- ordinary traffic too
        if n == 'ENTITY::GET_ENTITY_POPULATION_TYPE' then return if h=='protected' or h==s.mission then 7 elseif h=='npc' and s.driverPop then s.driverPop else s.pop or 5 end
        if n == 'PED::IS_PED_A_PLAYER' then return s.player == true end
        if n == 'ENTITY::SET_ENTITY_VELOCITY' then
            assert(sig=='h,v3->' and c <= 42)
            if h == 'target' then assert(a*a+b*b<=22500.001 and c>0) end
            assert(h=='ours' or h=='target')
            table.insert(if h=='ours' then own else velocity,{a,b,c}); return
        end
        error(n)
    end
    local function read(addr,size)
        reads+=1
        local offset=tonumber(addr)-0x12340000
        local data=buffer.create(40+24*16)
        buffer.writeu32(data,16,if s.corrupt then 700 elseif s.dense then 24 else 3)
        if s.dense then for i=0,23 do buffer.writestring(data,40+16*i,handle('traffic'..i)) end end
        buffer.writestring(data,40,handle('ours'))
        buffer.writestring(data,56,handle(if s.fallback then 'protected' else 'ours'))
        buffer.writestring(data,72,handle(if s.self then 'ours' else 'target'))
        local part=buffer.create(size)
        buffer.copy(part,0,data,offset,size)
        return part
    end
    plow.start({time={clock=os.clock},memory={read=read},native={available=function() return true end, handle_valid=function(h) return #h==16 and h~=string.rep('\0',16) end,call=call},
        storage={get=function(k) return storage[k] end,set=function(k,v) storage[k]=v end},
        input={just_pressed=function(k) return key==k end,is_down=function(k) return k==s.modifier or (s.gas and k=='W') or (s.brake and k=='S') end},on_tick=function(f) tick=f end,
        ui={on_hud=function(f) hud=f end,viewport_size=function() return 1920,1080 end,
            draw_rect=function() end,draw_text=function(_,_,text) assert(not text:find('[^ -~]'));texts+=1;table.insert(labels,text) end},
        log=function(t) table.insert(logs,t); if t:find('error') or t:find('failed') then errors+=1;print(t) end end})
    for i=1,(s.frames or 2) do
        key=if i==1 then s.key else nil
        frame=i
        tick(if i==2 then s.dt or 1/60 else 1/60); hud()
    end
    if s.bench then print(s.bench,'ticks',frame,'scans',queries,'native',calls,'reads',reads);return end
    assert(errors==0 and #velocity==expected and #own==(s.own or 0), 'case '..tostring(tests+1)..' npc='..#velocity..' own='..#own)
    assert(queries<=frame*2)
    if s.own then assert(own[1][1]==(s.vx or 0) and math.abs(own[1][2]-(s.speed or 25))<0.001 and own[1][3]==(s.vz or 0)) end
    if s.budget then assert(queries<=s.budget,'nearby scans: '..queries..' > '..s.budget) end
    if s.calls then assert(calls<=s.calls,'native calls: '..calls..' > '..s.calls) end
    if s.wakes then assert(wakes==s.wakes) end
    if s.timing then assert(table.concat(logs):find('peak_ms=')) end
    if s.readback then assert(table.concat(logs):find('verified') and labels[2]:find('LIFT')) end
    if s.label then assert(labels[#labels]:find(s.label,1,true)) end
    if s.kick then assert(velocity[1][1]>=s.kick and velocity[1][3]>=s.lift) end
    if s.none then assert(#logs<=6 and table.concat(logs):find('no candidate')) end
    if s.key then assert(texts>0 and storage.level==s.saved) end
    tests+=1
end
for _,s in ipairs({{bench='disabled',enabled=false},{bench='on foot',foot=true},{bench='parked',speed=0},
    {bench='empty',none=true},{bench='24 cars',dense=true,y=24}}) do s.frames=600; run(s,0) end
if ... == 'bench' then return end
for _,s in ipairs({{foot=true},{passenger=true},{mission='target'},{mission='npc'},{self=true},{empty=true,pop=7},
    {attached=true},{bike=true},{speed=-18},{speed=0},{other=35},{player=true},{air='target'},{air='ours'},
    {fade=true},{offroad=true},{left=3},{y=12},{z=4},{level=0},{enabled=false},{key=220,saved=3},
    {level=1,key=219,saved=0}}) do run(s,0) end
run({frames=60},1);run({frames=85},2);run({other=-50},1)
run({level=0,key=220,saved=3},1);run({key=221,saved=4},1);run({key=219,saved=2},1)
run({key=113,saved=3,label='OFF'},0)
run({key=220,saved=3,label='OFF'},0)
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
run({after=19,vx=2,vz=-1,gas=true,own=1},1)
run({after=19,vx=2,vz=-1,gas=true,delay=true,own=1,frames=6},1)
run({after=19,gas=true,brake=true},1);run({after=19,gas=true,dt=0.2},1)
for _,k in ipairs({'A','D'}) do run({after=19,gas=true,modifier=k,own=1},1) end
run({after=19,gas=true,modifier='SPACE'},1)
run({after=19},1);run({after=28,gas=true},1);run({after=19,gas=true,mission='target'},0)
run({left=4.1,y=7.3,other=0,cross=-25,level=5},1)
run({left=4.1,y=7.3,other=0,cross=25,level=5},0)
run({after=5,gas=true,own=1},1)
run({after=0,gas=true,own=1},1)
run({after=5,gas=true,brake=true},1)
run({pop=6,driverPop=5},1)
run({pop=0,driverPop=5},1)
run({pop=7,driverPop=5},0)
run({pop=8,driverPop=5},0)
run({pop=6,driverPop=7},0)
run({frames=600,none=true,budget=150},0)
run({frames=600,speed=0,budget=0},0)
run({frames=600,foot=true,budget=0},0)
run({frames=600,enabled=false,budget=0},0)
run({after=0,gas=true,delay=true,own=1,frames=6},1)
run({after=0,gas=true,delay=true,y=8,frames=6},0)
run({after=5,gas=true,dropAt=4,own=2,frames=9},1)
run({after=5,gas=true,dropAt=11,frames=14},1)
-- Observed in the 16:34 run: matched road traffic was repeatedly 6/6.
run({pop=6,driverPop=6,level=5,speed=41.67,other=12,y=8,after=24.17,gas=true,own=1,readback=true},1)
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
run({pop=6,approach=true,frames=6,budget=1,despawn=true},0)
run({pop=6,empty=true,other=0,speed=41.4,after=19.72,gas=true,own=1},1)
run({pop=6,empty=true,other=0,speed=41.4,after=19.72,gas=true,brake=true},1)
run({pop=6,driverPop=6,y=10,other=-15,speed=40,level=3,readback=true},1)
run({pop=6,driverPop=6,left=4.1,y=7.3,other=0,cross=-25},1)
run({pop=6,driverPop=6,left=4.1,y=7.3,other=0,cross=25},0)
run({pop=6,driverPop=6,after=0,speed=41.67,gas=true,own=1,delay=true,frames=5,acceptRecovery=true},1)
run({pop=6,driverPop=6,after=0,speed=41.67,gas=true,own=2,delay=true,frames=12},1)
run({frames=600,dense=true,y=24,budget=55,calls=3250,timing=true},0)
local boost=plow.impulse(3,25,4.2,0,0,-25,0,1)
assert(boost>=49 and boost<=50)
print('PASS: 0-5 strength and '..tests..' simulated tick/HUD cases')
