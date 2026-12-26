local plow = require("../scripts/lib/traffic_plow_core")
local last = 0
for level=1,5 do
    local push, kick, lift = plow.impulse(level, 25, 4.5, 0.1, 0, -10, 0, 1)
    assert(push > 0 and kick > 0 and lift > last)
    last = lift
end
assert(not plow.impulse(0,25,4,0,0,-10,0,1))
local tests = 0
local function run(s, expected)
    local tick, hud, key, velocity, texts, errors = nil,nil,nil,{},0,0
    local storage = {level=s.level,enabled=s.enabled}
    local function call(n,sig,h,a,b,c,d,e)
        if n == 'CAMERA::IS_SCREEN_FADED_OUT' then return s.fade == true end
        if n == 'PLAYER::PLAYER_PED_ID' then return 'me' end
        if n == 'ENTITY::DOES_ENTITY_EXIST' then return true end
        if n == 'PED::GET_VEHICLE_PED_IS_USING' then return if s.foot then '' else 'ours' end
        if n == 'VEHICLE::GET_PED_IN_VEHICLE_SEAT' then
            assert(a == -1)
            if h == 'ours' then return if s.passenger then 'other' else 'me' end
            return if s.empty then '' else 'npc'
        end
        if n == 'ENTITY::GET_ENTITY_SPEED_VECTOR' then
            if h == 'ours' then return 0,s.speed or 25,0 end
            return 0,s.other or 12,0
        end
        if n == 'ENTITY::GET_ENTITY_FORWARD_VECTOR' then return 0,1,0 end
        if n == 'ENTITY::GET_ENTITY_COORDS' then
            if h == 'ours' then return 0,0,0 end
            return s.left or 0,s.y or 4.5,s.z or 0
        end
        if n == 'VEHICLE::GET_CLOSEST_VEHICLE' then
            assert(sig=='v3,f32,u64,i32->h' and d==0 and e==70)
            return if s.self then 'ours' else 'target'
        end
        if n == 'VEHICLE::IS_VEHICLE_ON_ALL_WHEELS' then return not s.offroad end
        if n == 'ENTITY::GET_ENTITY_MODEL' then assert(sig=='h->u64'); return '0xFFFF000000001234' end
        if n:find('VEHICLE::IS_THIS_MODEL_A_',1,true) then
            assert(sig=='u64->b' and h=='0xFFFF000000001234')
            return s.bike and n=='VEHICLE::IS_THIS_MODEL_A_BIKE' or false
        end
        if n == 'ENTITY::IS_ENTITY_IN_AIR' then return h==s.air end
        if n == 'ENTITY::IS_ENTITY_ATTACHED' then return s.attached == true end
        if n == 'ENTITY::IS_ENTITY_A_MISSION_ENTITY' then return h==s.mission end
        if n == 'PED::IS_PED_A_PLAYER' then return s.player == true end
        if n == 'ENTITY::SET_ENTITY_VELOCITY' then
            assert(h=='target' and sig=='h,v3->' and a*a+b*b<=6084.001 and c>0 and c<=17)
            table.insert(velocity,a); return
        end
        error(n)
    end
    plow.start({native={available=function() return true end, handle_valid=function(h) return h~='' end,call=call},
        storage={get=function(k) return storage[k] end,set=function(k,v) storage[k]=v end},
        input={just_pressed=function(k) return key==k end},on_tick=function(f) tick=f end,
        ui={on_hud=function(f) hud=f end,viewport_size=function() return 1920,1080 end,
            draw_rect=function() end,draw_text=function() texts+=1 end},
        log=function(t) if t:find('error') or t:find('failed') then errors+=1;print(t) end end})
    for i=1,(s.frames or 2) do
        key=if i==1 then s.key else nil
        tick(1/60); hud()
    end
    assert(errors==0 and #velocity==expected, 'case '..tostring(tests+1))
    if s.key then assert(texts>0 and storage.level==s.saved) end
    tests+=1
end
for _,s in ipairs({{foot=true},{passenger=true},{mission='target'},{mission='npc'},{self=true},{empty=true},
    {attached=true},{bike=true},{speed=-18},{speed=0},{other=26},{player=true},{air='target'},{air='ours'},
    {fade=true},{offroad=true},{left=3},{y=12},{z=4},{level=0},{enabled=false},{key=220,saved=3},
    {level=1,key=219,saved=0}}) do run(s,0) end
run({frames=60},1);run({frames=85},2);run({other=-50},1)
run({level=0,key=220,saved=3},1);run({key=221,saved=4},1);run({key=219,saved=2},1)
print('PASS: 0-5 strength and '..tests..' simulated tick/HUD cases')
