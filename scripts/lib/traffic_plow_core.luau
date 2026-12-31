-- Traffic Plow: clear occupied and parked road vehicles without global physics changes.
local Plow = {VERSION='0.6.4-alpha'}
local abs, min, max, sqrt = math.abs, math.min, math.max, math.sqrt
local MAX_LEVEL, DEFAULT_LEVEL = 10, 3
local CHAIN_TIME, PASS_TIME, BANK_TIME = 2, 4, 1.6
local TARGETS_PER_SCAN, MAX_INTERCEPT_CHECKS = 8, 3
local CUSTOM = {id='custom', zh='自定义', en='CUSTOM'}
local EMPTY_SEAT = string.rep('\0', 16)
local BUDGET_SAMPLES = 8
local PRESETS = {
    {id='paper', level=3, zh='纸片', en='PAPER'},
    {id='bulldozer', level=6, zh='推土机', en='BULLDOZER'},
    {id='mayhem', level=10, zh='狂暴', en='MAYHEM'},
}
local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end
local function sane(a, b, c, bound)
    return abs(a) < bound and abs(b) < bound and abs(c) < bound
end
local bindPhysics
-- Levels 1-5 keep the 0.3.1-alpha feel. Levels 6-10 add finer headroom
-- without changing the old presets, so existing users do not get a sudden
-- physics change after updating.
local forward = {5, 10, 17, 25, 36, 44, 53, 63, 74, 87}
local rebound = {0.8, 1.35, 1.98, 2.15, 2.5, 2.7, 2.9, 3.1, 3.3, 3.5}
local sideways = {9, 22, 46, 68, 95, 110, 128, 148, 170, 195}
local upward = {3, 9, 21, 30, 40, 46, 53, 60, 68, 76}

function Plow.combo_after_timeout(combo, lastHitAt, now)
    if combo > 0 and now - lastHitAt + 0.000001 >= 2 then return 0 end
    return combo
end

function Plow.preset_level(id)
    for _, preset in ipairs(PRESETS) do
        if preset.id == id then return preset.level end
    end
    return DEFAULT_LEVEL
end

-- Project onto the car's horizontal forward/right axes. Only react to a
-- short, closing trajectory, not a permanent radius around the player.
function Plow.impulse(level, speed, along, lateral, height, relativeF, relativeR, side)
    if level < 1 or level > MAX_LEVEL or level % 1 ~= 0 or speed < 2.0 or speed > 145 then return end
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

local function initialPreset(level, saved)
    -- Preserve an explicit custom selection. Older installs only saved a level.
    if saved == 0 then return 0 end
    for index, preset in ipairs(PRESETS) do
        if preset.level == level then return index end
    end
    return 0
end

-- Settings are separate from the per-drive score. No player vehicle parameters are stored.
local MODES = {'classic','rocket','bowling','split','heavy','spring','random'}
local POSITIONS = {'center','left','right'}
local DRIVES = {'arcade','smart','horn','pass'}
local NAMES = {
    auto={'跟随游戏','AUTO'}, zh={'简体中文','CHINESE'}, en={'英文','ENGLISH'},
    normal={'标准','NORMAL'}, large={'大','LARGE'}, extra={'特大','XL'},
    arcade={'街机','ARCADE'}, smart={'智能让路','SMART'}, horn={'鸣笛开路','HORN'}, pass={'高速穿车','PASS'},
    classic={'经典','CLASSIC'}, rocket={'火箭','ROCKET'}, bowling={'保龄球','BOWLING'},
    split={'分海','SPLIT'}, heavy={'写实重车','HEAVY'}, spring={'弹簧','SPRING'}, random={'随机','RANDOM'},
    center={'顶部居中','CENTER'}, left={'左上','LEFT'}, right={'右上','RIGHT'},
    [true]={'开启','ON'}, [false]={'关闭','OFF'},
}
local PAGES = {
    {'街机','ARCADE', {
    {'mode','弹飞方式','MODE',MODES}, {'challenge','60 秒挑战','60s BOWLING'},
    {'rewards','技巧提示','REWARDS'}, {'frenzy','连击狂热','FRENZY'},
    {'events','随机事件','EVENTS'}}},
    {'驾驶','DRIVING',{
    {'drive','工作模式','DRIVE',DRIVES}, {'brake','刹车暂停','BRAKE'},
    {'parked','停放空车','PARKED'}, {'strict','严格筛选','STRICT'},
    {'performance','性能优先','PERFORMANCE'}}},
    {'界面','HUD',{{'compact','极简界面','COMPACT'}, {'position','界面位置','POSITION',POSITIONS},
    {'textSize','字号','TEXT SIZE',{'normal','large','extra'}}, {'language','语言','LANGUAGE',{'auto','zh','en'}},
    {'hitHud','碰撞提示','HIT HUD'}}},
    {'生涯','CAREER',{
    {'points','累计积分','POINTS'}, {'lifts','累计抬升','LIFTS'}, {'best','保龄球最高分','BOWLING'},
    {'chain','最长连锁','CHAIN'}, {'clears','确认让路','CLEARS'}, {'honks','鸣笛让路','HONKS'},
    {'passes','高速超车','PASSES'}, {'run','穿车最高分','PASS BEST'}}},
    {'成就','BADGES',{
    {'lifts','城市清道夫','SWEEPER',100}, {'chain','横扫长街','STREAK',10},
    {'best','保龄高手','STRIKE',1000}, {'honks','有急事，借过','BEEP',1},
    {'clears','畅通无阻','OPEN ROAD',25}, {'passes','穿梭高手','WEAVER',10}}},
}
-- Explain the selected value, including what to expect when it is enabled.
local HELP = {
    classic={'把前车向侧上方弹开','TOSS CARS UP AND TO THE SIDE'},
    rocket={'大幅增加抬升高度','LAUNCH CARS HIGHER'},
    bowling={'沿车道向前推车','PUSH CARS FORWARD IN A LINE'},
    split={'向道路两侧分开车流','PART TRAFFIC TO BOTH SIDES'},
    heavy={'压低抬升，保留前推','PUSH FORWARD WITH LESS LIFT'},
    spring={'原地弹起，减少前冲','BOUNCE UP WITH LESS PUSH'},
    random={'每次随机选择弹飞方式','PICK A STYLE FOR EACH HIT'},
    challenge={'首次腾空开始计时，切回街机','FIRST LIFT STARTS ARCADE ROUND'},
    rewards={'隐藏技巧条也会计分','HIDE SKILL BAR AND KEEP SCORING'},
    frenzy={'连续得分提高下一击力度','CHAINS BOOST THE NEXT HIT'},
    events={'得分时触发限时效果','SCORE TO TRIGGER SHORT EVENTS'},
    arcade={'接近前车时自动弹开','LAUNCH CARS AS YOU APPROACH'},
    smart={'靠近慢车时轻推让路','NUDGE SLOW TRAFFIC ASIDE'},
    horn={'按喇叭才会推车让路','HONK TO NUDGE TRAFFIC ASIDE'},
    pass={'高速近距离超车得分，不推车','PASS CLOSE AT 72+ KM/H  NO PUSH'},
    brake={'刹车或拉手刹时暂停推车','STOP PUSHING WHILE BRAKING'},
    parked={'允许推开无司机的车辆','INCLUDE CARS WITHOUT DRIVERS'},
    strict={'只推常规车流，跳过可疑目标','ONLY PUSH REGULAR TRAFFIC'},
    performance={'减少车流扫描，可能漏掉快车','FEWER SCANS MAY MISS FAST CARS'},
    compact={'缩短提示，隐藏下档预告','HIDE EXTRA SCORE DETAILS'},
    position={'把提示移到顶部左侧，中央或右侧','MOVE THE HUD ACROSS THE TOP'},
    textSize={'调整菜单和得分提示的大小','RESIZE MENU AND SCORE TEXT'},
    language={'自动识别游戏语言，也可手动选择','FOLLOW GAME OR CHOOSE A LANGUAGE'},
    hitHud={'关闭碰撞和得分动画，仍计分','HIDE HIT AND SCORE FX  KEEP POINTS'},
    points={'历次驾驶的得分总和','TOTAL POINTS ACROSS DRIVES'},
    lifts={'成功弹起车辆的总次数','TOTAL CONFIRMED LIFTS'},
    best={'单局挑战的最高得分','BEST SCORE IN ONE TIMED ROUND'},
    chain={'连续得分的最多车辆数','MOST CARS IN ONE CHAIN'},
    clears={'成功推离车道的车辆总数','TOTAL CARS MOVED ASIDE'},
    honks={'鸣笛后成功让路的车辆数','CARS MOVED ASIDE BY HONKING'},
    passes={'高速穿车模式的有效超车次数','CLOSE PASSES IN PASS MODE'},
    run={'一次连续超车的最高得分','BEST PASS CHAIN SCORE'},
}
local function pageRows(s) return PAGES[s.page][3] end
local DEFAULTS = {mode='classic',challenge=false,rewards=true,frenzy=false,events=false,
    textSize='large',language='auto',hitHud=true,
    parked=true,strict=false,compact=false,position='center',performance=false,drive='arcade',brake=true}
local KEYS = {toggle=0x71, backslash=0xDC, menu=0x60, preset=0x72, lower=0xDB, raise=0xDD, horn=0x4E}

-- One versioned snapshot. Never save handles or live rounds.
local function career(storage)
    local c={}
    local raw=storage.get('career_v1')
    local fields=if type(raw)=='string' then string.split(raw,',') else {}
    for i,row in ipairs(PAGES[4][3]) do
        local v=tonumber(fields[i])
        c[row[1]]=if v and v>=0 and v<1e15 and v%1==0 then v else 0
    end
    return c
end
local function record(s,now)
    for i,row in ipairs(PAGES[5][3]) do
        if not s.badges[i] and s.career[row[1]]>=row[4] then
            s.badges[i]=true
            s.badge,s.badgeUntil=row,now+2.5
        end
    end
    s.redraw=true
    -- Coalesce a burst of hits. Use wall time even if gameplay has paused.
    if s.unsaved and s.saveAt then return end
    s.dirtySince=s.dirtySince or s.wall
    s.saveAt=min(s.wall+0.45,s.dirtySince+3)
end
local function settings(storage, options)
    local c=career(storage)
    local s = {keys={}, menu=0, page=1, points=0, score=0, best=c.best, unique=0, roundBest=0,
        storage=storage,career=c,badges={},badgeUntil=0,passScore=0,passChain=0,passUntil=0,
        hornLeft=0,hornUntil=0,lastHorn=-1,wall=0,autoLanguage='zh',quietUntil=0,leanUntil=0,impactUntil=0,
        chain=0, chainPoints=0, topChain=0, expires=0, seen={}, roundSeen={}, awards={},
        slowStreak=0, oncoming=0, lastSide=0, alternating=0, total=0, moving=0, empty=0, fastest=0,
        scored=0, scoredEmpty=0,
        eventUntil=0, nextEvent=0, resultsUntil=0, bankUntil=0, seed=0, roundId=0}
    for i,row in ipairs(PAGES[5][3]) do s.badges[i]=c[row[1]]>=row[4] end
    for page=1,3 do
    for _, row in ipairs(PAGES[page][3]) do
        local key, choices = row[1], row[4]
        local value = options[key]
        if value == nil and key ~= 'challenge' then value = storage.get(key) end
        if choices then s[key] = if table.find(choices, value) then value else DEFAULTS[key]
        else s[key] = if type(value)=='boolean' then value else DEFAULTS[key] end
    end
    end
    if s.drive~='arcade' then s.challenge=false end
    for name, default in pairs(KEYS) do
        local k = options.keys and options.keys[name]
        s.keys[name] = if type(k)=='number' and k>=0 and k<=255 and k%1==0 then k else default
    end
    return s
end

local WORDS = {
    sweep={'道路清道夫','ROAD SWEEPER'}, quick={'接二连三','DOUBLE TAKE'},
    slalom={'左右穿针','SLALOM'}, slow={'低速霸王','LOW GEAR HERO'}, fast={'极速清场','FAST LANE'},
    headon={'逆流而上','UPSTREAM'}, against={'逆流先锋','COUNTERFLOW'},
    parked={'车位腾空','SPACE MAKER'}, lot={'停车场奇迹','LOT LEGEND'},
    triple={'一举三得','TRIPLE PLAY'}, five={'精准开路','PRECISION RUN'},
    ten={'横扫长街','STREET SWEEP'}, twenty={'不可阻挡','UNSTOPPABLE'},
    city={'城市清道夫','CITY LEGEND'}, high={'直冲云霄','SKYWARD'}, pins={'一球开路','PIN STRIKE'},
    bank={'技巧入账','CHAIN BANKED'}, record={'刷新纪录','NEW BEST'},
}
local EVENTS = {
    {'失重街道','LOW GRAVITY',15}, {'超级保龄球','POWER BOWL',20},
    {'左右横扫','SIDE SWEEP',10}, {'幸运一击','LUCKY HIT',15}, {'双倍积分','DOUBLE POINTS',15},
}
-- Each threshold has one source for both scoring and the next-reward hint.
local BONUSES = {
    {count=3, points=100, word='triple'},
    {count=5, points=250, word='five'},
    {count=10, points=500, word='ten'},
}
-- Session-local stream. Avoid reseeding the RNG used by other scripts.
local function choose(s, n, now)
    if s.seed==0 then s.seed=1+math.floor(now*1000000)%2147483646 end
    s.seed=(s.seed*48271)%2147483647
    return 1+s.seed%n
end
local function streakBoost(n)
    if n>=20 then return 1.5 elseif n>=10 then return 1.35 elseif n>=5 then return 1.2
    elseif n>=3 then return 1.1 end
    return 1
end
-- Called once for the winning target. Classic keeps the original impulse and caps.
local function launch(s, hit, now, side, level)
    local mode, gain = s.mode, 1
    if mode=='random' then
        mode=MODES[choose(s,#MODES-1,now)]
        gain=0.90+choose(s,20,now)*0.01
    end
    local push, kick, lift = hit.push, hit.kick, hit.lift
    if mode=='rocket' then push,kick,lift=push*0.6,kick*0.35,lift*2.2
    elseif mode=='bowling' then push,kick,lift=push*1.65,kick*0.15,lift*0.48
    elseif mode=='split' then
        local direction=if abs(hit.lateral)<0.16 then side elseif hit.lateral>0 then 1 else -1
        push,kick,lift=push*0.65,direction*abs(kick)*1.45,lift*0.75
    elseif mode=='heavy' then push,kick,lift=push*1.22,kick*0.55,lift*0.28
    elseif mode=='spring' then push,kick,lift=push*0.28,kick*0.18,lift*1.55 end
    if s.frenzy then gain*=streakBoost(s.chain) end
    if s.event==1 then lift*=1.6
    elseif s.event==2 then push*=1.6; kick*=0.35
    elseif s.event==3 then kick=side*abs(kick)*1.35
    elseif s.event==4 then gain*=1.5 end
    local cap=150+max(0,level-5)*18
    local lateralCap=if level<=5 then 110 else cap*0.72
    local outR=(if kick>0 then max(0,hit.right) else min(0,hit.right))+kick*gain
    outR=clamp(outR,-lateralCap,lateralCap)
    local room=sqrt(max(0,cap^2-outR^2))
    hit.mode,hit.double=mode,s.event==5
    if s.event==4 then s.event=nil; s.redraw=true end
    return clamp(hit.forward+push*gain,-room,room),outR,min(80,lift*gain)
end

local function clearChain(s)
    s.chain,s.chainPoints,s.lastSide,s.alternating,s.slowStreak,s.oncoming=0,0,0,0,0,0
    s.expires=0
end
local function setChallenge(s, active)
    clearChain(s)
    table.clear(s.seen)
    table.clear(s.roundSeen)
    s.challenge,s.deadline,s.resultsUntil,s.bankUntil=active,nil,0,0
    s.roundId+=1
    if active then s.unique,s.score,s.roundBest=0,0,0 end
end
local function updateSkills(s, now)
    if s.event and now>=s.eventUntil then s.event=nil end
    if s.deadline and now+0.000001>=s.deadline then
        setChallenge(s,false)
        s.record=s.score>s.best
        s.best=max(s.best,s.score)
        if s.record then
            s.career.best=s.best
            record(s,now)
        end
        s.resultsUntil=now+5
    elseif s.chain>0 and now+0.000001>=s.expires then
        s.bankPoints,s.bankCount,s.bankUntil=s.chainPoints,s.chain,now+BANK_TIME
        clearChain(s)
    end
end
local function confirm(s, hit, now)
    s.total+=1
    if hit.empty then s.empty+=1 end
    if hit.moving then s.moving+=1 end
    s.fastest=max(s.fastest,hit.speed*3.6)
    -- A readback sent before switching challenge cannot open or score a new round.
    if hit.roundId~=s.roundId then return end
    -- Repeats count as physical lifts only. Keep the handle until COMBO ends,
    -- even if the scoring chain already banked in the meantime.
    if s.seen[hit.car] then return end
    if s.challenge and s.roundSeen[hit.car] then return end
    if s.challenge then
        if not s.deadline then s.deadline=now+60 end
        s.roundSeen[hit.car]=true
        s.unique+=1
    end
    s.seen[hit.car]=true
    s.scored+=1
    local parked=hit.empty and not hit.moving
    if parked then s.scoredEmpty+=1 end
    s.chain+=1
    s.topChain=max(s.topChain,s.chain)
    local n=s.chain
    local lane=if abs(hit.lateral)<0.16 then 0 elseif hit.lateral>0 then 1 else -1
    if lane==0 then s.alternating=0
    elseif lane==-s.lastSide then s.alternating+=1 else s.alternating=1 end
    s.lastSide=lane
    s.slowStreak=if hit.speed*3.6<30 then s.slowStreak+1 else 0
    local headon=hit.forward < -2
    s.oncoming=if headon then s.oncoming+1 else 0
    local gain=if headon then 150 else 100
    local word='sweep'
    if parked then word='parked' elseif hit.mode=='rocket' then word='high'
    elseif hit.mode=='bowling' then word='pins' elseif n==2 then word='quick' end
    if hit.speed*3.6>150 then word='fast' end
    if headon then word='headon' end
    for _,bonus in ipairs(BONUSES) do
        if n==bonus.count then
            gain+=bonus.points
            word=bonus.word
            s.awards[word]=true
            break
        end
    end
    if s.alternating>=3 then word='slalom' end
    if s.slowStreak==3 then word='slow' end
    if s.oncoming==3 then word='against' end
    if parked and s.scoredEmpty>=10 and not s.awards.lot then word='lot' end
    if n==20 then word='twenty' end
    if s.scored>=100 and not s.awards.city then word='city' end
    if hit.double then gain*=2 end
    s.awards[word]=true
    s.points+=gain
    s.chainPoints+=gain
    if s.challenge then s.score+=gain; s.roundBest=max(s.roundBest,n) end
    s.word,s.gain,s.expires,s.bankUntil=word,gain,now+CHAIN_TIME,0
    if s.events and not s.event and now>=s.nextEvent then
        s.event=choose(s,#EVENTS,now)
        s.eventUntil=now+EVENTS[s.event][3]
        s.nextEvent=s.eventUntil+8
    end
end

local function passScore(s,now)
    if now>=s.passUntil then s.passChain,s.passScore=0,0 end
    s.passChain+=1
    s.passGain=100*min(5,s.passChain)
    s.passScore+=s.passGain
    s.passUntil=now+PASS_TIME
    s.career.passes+=1
    s.career.points+=s.passGain
    s.career.run=max(s.career.run,s.passScore)
    record(s,now)
end

-- BEGIN HUD CUTS
local GLYPHS = {
    ['#x1.0']={0,0,165}, ['#x2.0']={201,0,165}, ['#x3.0']={402,0,165}, ['#x4.0']={603,0,165},
    ['#x5.0']={804,0,165}, ['#100']={1005,0,139}, ['#200']={1180,0,139}, ['#300']={1355,0,139},
    ['#400']={1530,0,139}, ['#500']={1705,0,139}, ['#0']={0,136,46}, ['#1']={82,136,46},
    ['#2']={164,136,46}, ['#3']={246,136,46}, ['#4']={328,136,46}, ['#5']={410,136,46},
    ['#6']={492,136,46}, ['#7']={574,136,46}, ['#8']={656,136,46}, ['#9']={738,136,46},
    ['#x']={820,136,46}, ['#.']={902,136,27}, ['#,']={965,136,26}, ['FOLLOW GAME OR CHOOSE A LANGUAGE']={0,272,717},
    ['HIDE HIT AND SCORE FX  KEEP POINTS']={731,272,677}, ['HIDE SKILL BAR AND KEEP SCORING']={0,324,635}, ['FEWER SCANS MAY MISS FAST CARS']={649,324,633}, ['PASS CLOSE AT 72+ KM/H  NO PUSH']={1296,324,631},
    ['SCORE TO TRIGGER SHORT EVENTS']={0,376,630}, ['FIRST LIFT STARTS ARCADE ROUND']={644,376,629}, ['BEST SCORE IN ONE TIMED ROUND']={1287,376,617}, ['INCLUDE CARS WITHOUT DRIVERS']={1422,272,607},
    ['LAUNCH CARS AS YOU APPROACH']={0,428,597}, ['MOVE THE HUD ACROSS THE TOP']={611,428,589}, ['CARS MOVED ASIDE BY HONKING']={1214,428,581}, ['PUSH FORWARD WITH LESS LIFT']={0,480,575},
    ['HONK TO NUDGE TRAFFIC ASIDE']={589,480,573}, ['TOSS CARS UP AND TO THE SIDE']={1176,480,573}, ['STOP PUSHING WHILE BRAKING']={0,532,565}, ['PUSH CARS FORWARD IN A LINE']={579,532,561},
    ['TOTAL POINTS ACROSS DRIVES']={1154,532,556}, ['RESIZE MENU AND SCORE TEXT']={0,584,553}, ['ONLY PUSH REGULAR TRAFFIC']={567,584,541}, ['把提示移到顶部左侧，中央或右侧']={1122,584,540},
    ['自动识别游戏语言，也可手动选择']={0,636,540}, ['PART TRAFFIC TO BOTH SIDES']={554,636,535}, ['CLOSE PASSES IN PASS MODE']={1103,636,527}, ['CHAINS BOOST THE NEXT HIT']={0,688,523},
    ['BOUNCE UP WITH LESS PUSH']={537,688,520}, ['NUDGE SLOW TRAFFIC ASIDE']={1071,688,512}, ['HIDE EXTRA SCORE DETAILS']={0,740,499}, ['PICK A STYLE FOR EACH HIT']={513,740,491},
    ['TOTAL CARS MOVED ASIDE']={1018,740,473}, ['关闭碰撞和得分动画，仍计分']={1505,740,468}, ['减少车流扫描，可能漏掉快车']={0,792,468}, ['只推常规车流，跳过可疑目标']={482,792,468},
    ['首次腾空开始计时，切回街机']={964,792,468}, ['高速穿车模式的有效超车次数']={1446,792,468}, ['高速近距离超车得分，不推车']={0,844,468}, ['MOST CARS IN ONE CHAIN']={482,844,461},
    ['TOTAL CONFIRMED LIFTS']={957,844,450}, ['BEST PASS CHAIN SCORE']={1421,844,444}, ['调整菜单和得分提示的大小']={1597,688,432}, ['LAUNCH CARS HIGHER']={0,896,399},
    ['一次连续超车的最高得分']={413,896,396}, ['刹车或拉手刹时暂停推车']={823,896,396}, ['成功推离车道的车辆总数']={1233,896,396}, ['缩短提示，隐藏下档预告']={0,948,396},
    ['连续得分提高下一击力度']={410,948,396}, ['鸣笛后成功让路的车辆数']={820,948,396}, ['允许推开无司机的车辆']={1644,636,360}, ['成功弹起车辆的总次数']={1643,896,360},
    ['每次随机选择弹飞方式']={1230,948,360}, ['连续得分的最多车辆数']={1604,948,360}, ['单局挑战的最高得分']={1676,584,324}, ['历次驾驶的得分总和']={0,1000,324},
    ['压低抬升，保留前推']={338,1000,324}, ['原地弹起，减少前冲']={676,1000,324}, ['向道路两侧分开车流']={1014,1000,324}, ['得分时触发限时效果']={1352,1000,324},
    ['把前车向侧上方弹开']={1690,1000,324}, ['按喇叭才会推车让路']={0,1052,324}, ['接近前车时自动弹开']={338,1052,324}, ['隐藏技巧条也会计分']={676,1052,324},
    ['靠近慢车时轻推让路']={1014,1052,324}, ['大幅增加抬升高度']={1724,532,288}, ['首次抬升开始计时']={1352,1052,288}, ['COUNTERFLOW']={1654,1052,279},
    ['PERFORMANCE']={0,1104,272}, ['UNSTOPPABLE']={1763,480,266}, ['NEXT x10 +500']={286,1104,263}, ['沿车道向前推车']={563,1104,252},
    ['NEXT x3 +100']={829,1104,241}, ['NEXT x5 +250']={1084,1104,241}, ['下档 x10 +500']={1339,1104,240}, ['NUM 0  MENU']={1593,1104,238},
    ['下档 x3 +100']={1809,428,218}, ['下档 x5 +250']={0,1156,218}, ['保龄球最高分']={232,1156,216}, ['有急事，借过']={462,1156,216},
    ['请先开启模组']={692,1156,216}, ['BULLDOZER']={922,1156,215}, ['BACKSPACE']={1151,1156,212}, ['小键盘0 设置']={1377,1156,210},
    ['UPSTREAM']={1601,1156,198}, ['PRECISION']={1813,1156,197}, ['LANGUAGE']={0,1208,195}, ['Ctrl+\\ 设置']={1845,1104,184},
    ['保龄球挑战']={209,1208,180}, ['停车场奇迹']={403,1208,180}, ['城市清道夫']={597,1208,180}, ['按喇叭开路']={791,1208,180},
    ['穿车最高分']={985,1208,180}, ['超级保龄球']={1179,1208,180}, ['道路清道夫']={1373,1208,180}, ['COMPACT']={1567,1208,177},
    ['POSITION']={1758,1208,177}, ['REWARDS']={0,1260,177}, ['SKYWARD']={191,1260,177}, ['BOWLING']={382,1260,171},
    ['SWEEPER']={567,1260,171}, ['FINISHED']={752,1260,170}, ['RESULTS']={936,1260,164}, ['RANDOM']={1114,1260,160},
    ['ENGLISH']={1288,1260,158}, ['CHINESE']={1460,1260,157}, ['CUSTOM']={1631,1260,156}, ['MAYHEM']={1801,1260,156},
    ['NORMAL']={1879,844,155}, ['GRAVITY']={0,1312,154}, ['DRIVING']={168,1312,151}, ['CLASSIC']={333,1312,150},
    ['TRAFFIC']={497,1312,149}, ['DOUBLE']={660,1312,148}, ['WEAVER']={822,1312,148}, ['BANKED']={984,1312,147},
    ['MOVING']={1145,1312,147}, ['ROCKET']={1306,1312,147}, ['SLALOM']={1467,1312,147}, ['PARKED']={1628,1312,145},
    ['BADGES']={1787,1312,144}, ['LEGEND']={0,1364,144}, ['一举三得']={158,1364,144}, ['一球开路']={316,1364,144},
    ['不可阻挡']={474,1364,144}, ['严格筛选']={632,1364,144}, ['低速霸王']={790,1364,144}, ['保存失败']={948,1364,144},
    ['保龄高手']={1106,1364,144}, ['停放空车']={1264,1364,144}, ['写实重车']={1422,1364,144}, ['刷新纪录']={1580,1364,144},
    ['刹车暂停']={1738,1364,144}, ['双倍积分']={0,1416,144}, ['失重街道']={158,1416,144}, ['工作模式']={316,1416,144},
    ['左右横扫']={474,1416,144}, ['左右穿针']={632,1416,144}, ['幸运一击']={790,1416,144}, ['开始计分']={948,1416,144},
    ['开路先锋']={1106,1416,144}, ['弹飞方式']={1264,1416,144}, ['性能优先']={1422,1416,144}, ['成就解锁']={1580,1416,144},
    ['技巧入账']={1738,1416,144}, ['技巧提示']={0,1468,144}, ['挑战结算']={158,1468,144}, ['接二连三']={316,1468,144},
    ['时速达到']={474,1468,144}, ['智能让路']={632,1468,144}, ['最长连锁']={790,1468,144}, ['本局结束']={948,1468,144},
    ['极简界面']={1106,1468,144}, ['极速清场']={1264,1468,144}, ['横扫长街']={1422,1468,144}, ['畅通无阻']={1580,1468,144},
    ['界面位置']={1738,1468,144}, ['直冲云霄']={0,1520,144}, ['确认让路']={158,1520,144}, ['碰撞提示']={316,1520,144},
    ['穿梭高手']={474,1520,144}, ['穿车入账']={632,1520,144}, ['简体中文']={790,1520,144}, ['精准开路']={948,1520,144},
    ['累计抬升']={1106,1520,144}, ['累计积分']={1264,1520,144}, ['跟随游戏']={1422,1520,144}, ['车位腾空']={1580,1520,144},
    ['连击狂热']={1738,1520,144}, ['退格收起']={0,1572,144}, ['逆流先锋']={158,1572,144}, ['逆流而上']={316,1572,144},
    ['随机事件']={474,1572,144}, ['顶部居中']={632,1572,144}, ['高速穿车']={790,1572,144}, ['高速超车']={948,1572,144},
    ['鸣笛开路']={1106,1572,144}, ['鸣笛让路']={1264,1572,144}, ['ARCADE']={1422,1572,143}, ['CENTER']={1579,1572,143},
    ['CAREER']={1736,1572,141}, ['STREAK']={1891,1572,141}, ['EVENTS']={0,1624,140}, ['ENABLE']={154,1624,139},
    ['CLEARS']={1896,1364,138}, ['FRENZY']={1896,1416,138}, ['PASSES']={1896,1468,138}, ['STREET']={1896,1520,138},
    ['POINTS']={307,1624,137}, ['SPRING']={458,1624,137}, ['COMBO']={609,1624,135}, ['POWER']={758,1624,132},
    ['HONKS']={904,1624,130}, ['STRICT']={1048,1624,130}, ['STRIKE']={1192,1624,130}, ['CTRL+\\']={1336,1624,128},
    ['TRIPLE']={1478,1624,127}, ['MAKER']={1619,1624,126}, ['ERROR']={1759,1624,125}, ['SMART']={1898,1624,125},
    ['SWEEP']={0,1676,124}, ['CHECK']={138,1676,122}, ['EMPTY']={274,1676,122}, ['SCORE']={410,1676,122},
    ['BADGE']={546,1676,121}, ['BRAKE']={681,1676,119}, ['LUCKY']={814,1676,119}, ['PAPER']={947,1676,118},
    ['READY']={1079,1676,118}, ['HEAVY']={1211,1676,117}, ['LARGE']={1342,1676,117}, ['START']={1473,1676,117},
    ['SPACE']={1918,376,116}, ['CLEAR']={1604,1676,115}, ['CHAIN']={1733,1676,113}, ['RIGHT']={1860,1676,113},
    ['LEVEL']={0,1728,109}, ['DRIVE']={123,1728,108}, ['保龄球']={245,1728,108}, ['小键盘']={367,1728,108},
    ['已出击']={489,1728,108}, ['已让路']={611,1728,108}, ['已达成']={733,1728,108}, ['推土机']={855,1728,108},
    ['未确认']={977,1728,108}, ['秒挑战']={1099,1728,108}, ['自定义']={1221,1728,108}, ['让路中']={1343,1728,108},
    ['SPLIT']={1928,792,103}, ['LIFTS']={1465,1728,100}, ['+100']={1941,324,87}, ['+150']={1947,1052,87},
    ['+200']={1945,1312,87}, ['+250']={1579,1728,87}, ['+300']={1680,1728,87}, ['+350']={1781,1728,87},
    ['+400']={1882,1728,87}, ['+500']={0,1780,87}, ['下档']={1949,1208,72}, ['关闭']={101,1780,72},
    ['分海']={187,1780,72}, ['只读']={273,1780,72}, ['右上']={359,1780,72}, ['字号']={445,1780,72},
    ['峰值']={531,1780,72}, ['左上']={617,1780,72}, ['平均']={703,1780,72}, ['开启']={789,1780,72},
    ['异常']={875,1780,72}, ['弹簧']={961,1780,72}, ['得分']={1047,1780,72}, ['成就']={1133,1780,72},
    ['抬升']={1219,1780,72}, ['撞击']={1305,1780,72}, ['收起']={1391,1780,72}, ['时速']={1477,1780,72},
    ['更改']={1563,1780,72}, ['最佳']={1649,1780,72}, ['最高']={1735,1780,72}, ['标准']={1821,1780,72},
    ['档位']={1907,1780,72}, ['毫秒']={0,1832,72}, ['火箭']={86,1832,72}, ['特大']={172,1832,72},
    ['狂暴']={258,1832,72}, ['狂热']={344,1832,72}, ['生涯']={430,1832,72}, ['界面']={516,1832,72},
    ['移动']={602,1832,72}, ['空车']={688,1832,72}, ['纪录']={774,1832,72}, ['纸片']={860,1832,72},
    ['经典']={946,1832,72}, ['翻页']={1032,1832,72}, ['腾空']={1118,1832,72}, ['英文']={1204,1832,72},
    ['街机']={1290,1832,72}, ['设置']={1376,1832,72}, ['语言']={1462,1832,72}, ['车辆']={1548,1832,72},
    ['连击']={1634,1832,72}, ['连锁']={1720,1832,72}, ['选行']={1806,1832,72}, ['随机']={1892,1832,72},
    ['驾驶']={0,1884,72}, ['分']={1987,740,36}, ['大']={1978,948,36}, ['秒']={1971,1260,36},
    ['m']={1987,1676,35}, ['W']={1983,1728,33}, ['M']={1993,1780,31}, ['O']={1978,1832,28},
    ['Q']={86,1884,28}, ['H']={128,1884,27}, ['N']={169,1884,27}, ['U']={210,1884,27},
    ['D']={251,1884,26}, ['G']={291,1884,26}, ['K']={331,1884,25}, ['R']={370,1884,25},
    ['B']={409,1884,24}, ['C']={447,1884,24}, ['P']={485,1884,24}, ['A']={523,1884,23},
    ['S']={560,1884,23}, ['T']={597,1884,23}, ['V']={634,1884,23}, ['X']={671,1884,23},
    ['h']={708,1884,23}, ['k']={745,1884,23}, ['0']={782,1884,22}, ['1']={818,1884,22},
    ['2']={854,1884,22}, ['3']={890,1884,22}, ['4']={926,1884,22}, ['5']={962,1884,22},
    ['6']={998,1884,22}, ['7']={1034,1884,22}, ['8']={1070,1884,22}, ['9']={1106,1884,22},
    ['E']={1142,1884,22}, ['Y']={1178,1884,22}, ['+']={1214,1884,21}, ['F']={1249,1884,21},
    ['J']={1284,1884,21}, ['L']={1319,1884,21}, ['Z']={1354,1884,21}, ['x']={1389,1884,21},
    ['s']={2014,584,18}, ['r']={2017,896,17}, ['t']={2018,636,16}, ['-']={2020,1832,14},
    ['/']={1424,1884,14}, ['\\']={1452,1884,14}, [',']={2021,1260,13}, ['.']={1480,1884,13},
    [':']={1507,1884,13}, ['f']={1534,1884,13}, ['I']={1561,1884,12}, ['l']={1587,1884,12},
    ['i']={1613,1884,11},
}
-- END HUD CUTS

local WHITE, GOLD, PINK = {1,1,1}, {1,0.875,0.155}, {1,0.16,0.48}
local PLUM = {0.18,0.045,0.15}
local ICE, AMBER, DARK = {0.57,0.94,1}, {1,0.77,0.25}, {0.035,0.033,0.078}
local SCALES = {normal=0.83,large=1,extra=1.24}
local FEEDBACK = {ON='开启',OFF='关闭',ERROR='异常',SENT='已出击',LIFT='腾空',
    CHECK='未确认',CLEAR='已让路',MOVE='让路中',['CTRL+\\']='Ctrl+\\ 设置',['NUM 0  MENU']='小键盘0 设置',
    ['SAVE ERROR']='保存失败',['']=''}

-- One small canvas per script. Store complete lines, independent of their tint,
-- position and animation. A frame with no new strings only submits draws.
local function lineCanvas(ui,font,log,stats,clock,clipped,s)
    if not (font and ui.canvas_create and ui.canvas_update and ui.canvas_draw and ui.canvas_destroy
        and ui.push_clip_rect and ui.pop_clip_rect) then return end
    local width,height=1024,512
    local id
    local pixels: buffer?=nil
    local lookup,decoded,lines={},{},{}
    local colors={'\0\0\0\0','\0\0\0\165'}
    for i=0,5 do
        local c=i*51
        colors[i+3]=string.char(c,c,c,185+i*14)
    end
    for i=0,63 do lookup[string.char(33+i)]=colors[1+math.floor(i/8)]..colors[1+i%8] end
    for i=2,15 do
        lookup[string.char(95+i)]=string.rep(lookup['!'],i)
        lookup[string.char(109+i)]=string.rep(lookup[string.char(96)],i)
    end
    local function glyph(key)
        local g=decoded[key]
        if g then return g end
        local source=font[key]
        local rgba=string.gsub(source[2],'.',lookup)
        g={source[1],buffer.fromstring(rgba)}
        decoded[key]=g
        return g
    end
    local x,y,rowHeight=0,0,0
    local glyphList={}
    local function compose(key,output: buffer)
        local hero=key:sub(1,1)=='#'
        local mark=key=='mark'
        local h=if mark then 96 elseif hero then 136 else 46
        local pad=if hero then 14 else 0
        local w=pad*2
        table.clear(glyphList)
        if mark then
            glyphList[1],w=glyph(key),96
        else
            -- The host does not expose the utf8 library.
            for ch in string.gmatch(if hero then key:sub(2) else key,'.[\128-\191]*') do
                local g=if ch==' ' then false else glyph(if hero then '#'..ch else ch)
                table.insert(glyphList,g)
                w+=if g then g[1] else 11
            end
        end
        if x+w+2>width then x,y,rowHeight=0,y+rowHeight,0 end
        if w+2>width or y+h+2>height then return false end
        local left=x+1+pad
        for _,g in ipairs(glyphList) do
            if g then
                local stride=g[1]*4
                for i=0,h-1 do
                    local tilt=if hero then math.floor((68-i)*0.185) else 0
                    buffer.copy(output,((y+i+1)*width+left+tilt)*4,g[2],i*stride,stride)
                end
                left+=g[1]
            else left+=11 end
        end
        lines[key]={x+1,y+1,w,h,pad}
        x+=w+2
        rowHeight=max(rowHeight,h+2)
        return true
    end
    -- Pack static driving captions into spare space on an existing upload.
    -- A miss during driving is optional: never repack a menu to make room.
    local primed
    local function wantsCaptions()
        if s.menu>0 or not ui.draw_text_px or not (s.hitHud or s.events) then return false end
        local lang=if s.language=='auto' then s.autoLanguage else s.language
        return not primed or primed.lang~=lang or primed.drive~=s.drive or primed.events~=s.events
    end
    local function prime()
        local lang=if s.language=='auto' then s.autoLanguage else s.language
        primed={lang=lang,drive=s.drive,events=s.events}
        local index=if lang=='zh' then 1 else 2
        local function add(key)
            if not lines[key] then compose(key,pixels) end
        end
        if s.drive=='arcade' then
            if s.events then for _,event in ipairs(EVENTS) do add(event[index]) end end
            for _,word in pairs(WORDS) do add(word[index]) end
            for _,bonus in ipairs(BONUSES) do
                add(string.format(if index==1 then '下档 x%d +%d' else 'NEXT x%d +%d',bonus.count,bonus.points))
            end
            add(if index==1 then FEEDBACK.LIFT else 'LIFT')
            add(if index==1 then FEEDBACK.CHECK else 'CHECK')
        elseif s.drive=='pass' then
            add(if index==1 then '高速超车' else 'PASS')
            add(if index==1 then '穿车入账' else 'PASS BANKED')
        else
            for _,key in ipairs({'MOVE','CLEAR','CHECK'}) do
                add(if index==1 then FEEDBACK[key] else key)
            end
        end
        for i,row in ipairs(PAGES[5][3]) do
            if not s.badges[i] then add((if index==1 then '成就解锁   ' else 'BADGE   ')..row[index+1]) end
        end
    end
    local function release()
        if id then pcall(ui.canvas_destroy,id); id=nil end
        pixels,x,y,rowHeight=nil,0,0,0
        primed=nil
        table.clear(lines)
    end
    local function clearSheet()
        x,y,rowHeight=0,0,0
        primed=nil
        table.clear(lines)
        buffer.fill(pixels,0,0)
    end
    local function prepare(commands,count,restore)
        if not id then
            id=ui.canvas_create(width,height)
            if not id then return false end
            pixels=buffer.create(width*height*4)
        elseif restore then
            clearSheet()
        end
        -- Repack only between frames and before any draw references this sheet.
        for pass=1,2 do
            local full=false
            for i=1,count do
                local key=commands[i].key
                if not lines[key] then
                    if not compose(key,pixels) then full=true; break end
                end
            end
            if not full then
                if wantsCaptions() then prime() end
                stats.uploads+=1
                return ui.canvas_update(id,pixels)
            end
            if pass==2 then return false end
            clearSheet()
        end
        return false
    end
    local accepted=false
    local function submit(commands,count,restore)
        -- Cached lines can be submitted without timing or preparing each cut.
        restore=restore and wantsCaptions()
        local missing=restore
        for i=1,count do
            if not lines[commands[i].key] then missing=true;break end
        end
        if missing then
            local start=clock and clock()
            local ok,ready=pcall(prepare,commands,count,restore)
            if start then stats.prepare=(clock()-start)*1000 end
            if not ok or not ready then
                log('[TrafficPlow] HUD canvas unavailable, using PNG: '..tostring(ready))
                release()
                return 1
            end
        end
        if count==0 then return nil end
        local start=clock and clock()
        for i=1,count do
            local cmd=commands[i]
            local cut=lines[cmd.key]
            local k=cmd.w/(cut[3]-2*cut[5])
            local left,top=cmd.x-cut[5]*k,cmd.y-cut[4]*cmd.k/2
            local c=cmd.color
            local drawn,result=clipped(left,top,cut[3]*k,cut[4]*cmd.k,
                ui.canvas_draw,id,left-cut[1]*k,top-cut[2]*cmd.k,
                width*k,height*cmd.k,c[1],c[2],c[3],cmd.alpha)
            stats.canvas+=1
            if not drawn or result~=true then
                if start then stats.draw=(clock()-start)*1000 end
                log('[TrafficPlow] HUD canvas draw unavailable, using PNG: '..tostring(result))
                return i
            end
        end
        if start then stats.draw=(clock()-start)*1000 end
        if not accepted then log('[TrafficPlow] HUD canvas accepted'); accepted=true end
        return nil
    end
    return submit,release,lines
end

-- Retain the Noto Sans SC PNG for hosts where a live canvas is unavailable.
local function makeHud(ui, s, log, font, clock)
    local sheet='traffic_plow/hud.png'
    local images=ui.draw_image and ui.push_clip_rect and ui.pop_clip_rect
    local counts={canvas=0,png=0,uploads=0,prepare=0,draw=0,numeric=0}
    s.hudStats=counts
    -- One timer around the batch. Always balance the clip on draw errors.
    local function clipped(x,top,w,h,fn,...)
        ui.push_clip_rect(x,top,w,h)
        local ok,result=pcall(fn,...)
        ui.pop_clip_rect()
        return ok,result
    end
    local submit,release,lines=lineCanvas(ui,font,log,counts,clock,clipped,s)
    local retryCanvas,attempts,retryAfter=nil,0,0
    local commands,count={},0
    local ready, warned, failures, logged = false, false, 0, false
    local scale, cx, y, canDraw = 1, 0, 0, false
    local function tr(zh,en)
        return if s.language=='en' or (s.language=='auto' and s.autoLanguage=='en') then en else zh
    end
    local function name(pair) return tr(pair[1],pair[2]) end
    local function feedback(key) return tr(FEEDBACK[key],key) end
    local function rect(x,top,w,h,color,alpha,radius)
        ui.draw_rect(cx+x*scale,y+top*scale,w*scale,h*scale,color[1],color[2],color[3],alpha,(radius or 0)*scale)
    end
    local function sprite(x,top,w,h,k,cut,c,a)
        counts.png+=1
        local ok,accepted=clipped(x,top,w*k,h*k,ui.draw_image,sheet,x-cut[1]*k,top-cut[2]*k,
            2048*k,2048*k,c[1],c[2],c[3],a)
        if ok and accepted~=false then
            if not logged then log('[TrafficPlow] HUD sheet accepted: '..sheet); logged=true end
            ready,failures=true,0
            return true
        end
        canDraw=false
        failures+=1
        if not warned and (not ok or failures>=30) then
            log('[TrafficPlow] HUD sheet unavailable: '..sheet..' ('..tostring(accepted)..')')
            warned=true
        end
        return false
    end
    -- Cache the last shaped runs, bounded even during long scoring sessions.
    local cache, cached = {}, 0
    local function shape(value,hero)
        local key=if hero then '#'..value else value
        local run=cache[key]
        if run then return run end
        run={width=0}
        local i=1
        if GLYPHS[key] then
            local cut=GLYPHS[key]
            run={cut,0,width=cut[3]}
            i=#value+1
        end
        while i<=#value do
            local byte=string.byte(value,i)
            if byte==32 then
                run.width+=11
                i+=1
            else
                local token=value:sub(i,i)
                if byte>=128 then token=string.match(value,'[\128-\255]+',i)
                elseif byte>=65 and byte<=90 then
                    local word=string.match(value,'[A-Z]+',i)
                    if GLYPHS[word] then token=word end
                end
                local cut=GLYPHS[if hero then '#'..token else token]
                if not cut then return nil end
                table.insert(run,cut)
                table.insert(run,run.width)
                run.width+=cut[3]
                i+=#token
            end
        end
        if cached>=128 then table.clear(cache); cached=0 end
        cache[key]=run
        cached+=1
        return run
    end
    local function enqueue(key,run,x,center,k,color,alpha,hero)
        count+=1
        local cmd=commands[count] or {}
        cmd.key,cmd.run,cmd.x,cmd.y,cmd.k=key,run,x,center,k
        cmd.w,cmd.color,cmd.alpha,cmd.hero=(if run then run.width else 96)*k,color,alpha,hero
        cmd.optional=false
        commands[count]=cmd
    end
    local function png(run,start,ay,k,color,a,hero)
        if not run then
            sprite(start,ay-48*k,96,96,k,{1920,16},color,a)
            return
        end
        local pad,h=if hero then 18 else 7, if hero then 136 else 52
        for i=1,#run,2 do
            local cut=run[i]
            if not sprite(start+(run[i+1]-pad)*k,ay-h*k/2,cut[3]+2*pad,h,k,cut,color,a) then break end
        end
    end
    -- x and top are relative to the centre and top of the current group.
    local function text(value,x,top,size,color,alpha,limit,align,hero)
        if value=='' then return end
        local run=if submit or images then shape(value,hero) else nil
        local a=alpha or 1
        local ax,ay=cx+x*scale,y+top*scale
        local anchor=align or 0.5
        if run and canDraw then
            local k=scale*min(size/(if hero then 84 else 36),limit/run.width)
            local start=ax-run.width*k*anchor
            if submit then
                enqueue(if hero then '#'..value else value,run,start,ay,k,color,a,hero)
                return
            end
            png(run,start,ay,k,color,a,hero)
            if canDraw or (not ready and failures<30) then return end
        elseif run and not ready and failures<30 then return end
        -- Legacy or incomplete install. Keep the chosen language and retry the sheet next frame.
        -- VISE's sandbox does not expose the utf8 library.
        local _,chars=string.gsub(value,'[^\128-\191]','')
        local width=chars*8
        pcall(ui.draw_text,ax-width*anchor,ay-8,value,color[1],color[2],color[3],a)
    end
    local function panel(width,height,a)
        rect(-width/2,0,width,height,DARK,0.86*a,8)
        rect(-width/2,7,5,height-14,PINK,a,2)
    end
    local function strip(value,color,a)
        panel(550,43,a or 1)
        text(value,0,21,28,color,a,514)
        y+=49*scale
    end
    local function timer(now,status)
        if status~='ON' then return tr('请先开启模组','ENABLE MOD TO START'),ICE end
        if not s.deadline then return tr('首次抬升开始计时','60s BOWLING  READY'),ICE end
        local seconds=clamp(math.ceil(s.deadline-now-0.000001),1,60)
        return string.format(tr('%d 秒    得分 %d    车辆 %d','%ds BOWLING    SCORE %d    CARS %d'),
            seconds,s.score,s.unique), if seconds<=10 then AMBER else ICE
    end
    -- Keep changing numbers out of the texture shared by menus and captions.
    local function numeric(value,top,size,color,a,offset)
        local px=math.max(1,math.floor(scale*min(size,500/(#value*0.85))+0.5))
        local x,mid=cx+(offset or 0)*scale,y+top*scale
        local ok,shown=pcall(ui.draw_text_px,x,mid-px/2,value,px,color[1],color[2],color[3],a,2,1)
        counts.numeric+=1
        if not ok or not shown then
            pcall(ui.draw_text,x-#value*4,mid-8,value,color[1],color[2],color[3],a)
        end
    end
    local function countdown(now,top)
        local seconds=clamp(math.ceil(s.deadline-now-0.000001),1,60)
        numeric(string.format('%ds    %d PTS    x%d',seconds,s.score,s.unique),
            top,26,if seconds<=10 then AMBER else ICE,1)
    end
    local timing,timingAt=nil,0
    local function menu(now,status,avg,peak)
        local rows=pageRows(s)
        local footer=65+#rows*42
        local extra=(if s.challenge or s.resultsUntil>now then 40 else 0)+(if s.page==3 then 40 else 0)
        panel(660,footer+extra+100,1)
        rect(-330,0,660,54,PINK,0.9,6)
        text(string.format('%d/%d    %s',s.page,#PAGES,name(PAGES[s.page])),-304,27,32,WHITE,1,285,0)
        local mode=feedback(status)..'   '..name(NAMES[s.drive])
        if s.unsaved or s.settingError then mode..=tr('   保存失败','   SAVE ERROR') end
        text(mode,304,27,25,WHITE,1,317,1)
        for i,row in ipairs(rows) do
            local py=65+(i-1)*42
            if i==s.menu then
                rect(-318,py,636,41,WHITE,0.17,3)
                rect(-318,py,5,41,GOLD,1,2)
            end
            text(tr(row[2],row[3]),-296,py+20,28,WHITE,1,320,0)
            local value
            if s.page==4 then value=string.format('%.0f',s.career[row[1]])
            elseif s.page==5 then
                value=if s.badges[i] then tr('已达成','DONE') else string.format('%d / %d',s.career[row[1]],row[4])
            else value=name(NAMES[s[row[1]]]) end
            text(value,296,py+20,28,if i==s.menu then GOLD else ICE,1,260,1)
        end
        local key=rows[s.menu][1]
        local help=HELP[if key=='drive' or key=='mode' then s[key] else key]
        rect(-318,footer+6,636,44,ICE,0.09,4)
        text(name(help),0,footer+28,25,ICE,1,598)
        footer+=52
        if s.page==3 then
            if not timing or s.wall>=timingAt or timing.language~=tr('zh','en') or (avg and not timing.valid) then
                timing={language=tr('zh','en'),valid=avg~=nil}
                if ui.draw_text_px and avg then
                    timing.avg=string.format('%.3f ms',avg)
                    timing.peak=string.format('%.3f ms',peak)
                else
                    timing.value=if avg then string.format(tr('平均 %.3f 毫秒    峰值 %.3f 毫秒','AVG %.3f ms   PEAK %.3f ms'),avg,peak)
                        else tr('平均 --    峰值 --','AVG --  PEAK --')
                end
                timingAt=s.wall+1
            end
            if ui.draw_text_px and avg then
                text(tr('平均','AVG'),-235,footer+20,24,ICE,1,100)
                text(tr('峰值','PEAK'),42,footer+20,24,ICE,1,100)
                numeric(timing.avg,footer+20,22,ICE,1,-99)
                numeric(timing.peak,footer+20,22,ICE,1,190)
            else text(timing.value,0,footer+20,24,ICE,1,600) end
            footer+=40
        end
        if s.challenge then
            if ui.draw_text_px and s.deadline then countdown(now,footer+20)
            else
                local line,color=timer(now,status)
                text(line,0,footer+20,26,color,1,600)
            end
            footer+=40
        elseif s.resultsUntil>now then
            text(string.format(tr('本局结束    %d 分','FINISHED    %d PTS'),s.score),0,footer+20,26,ICE,1,600)
            footer+=40
        end
        local action=if s.page<4 then tr('4/6 更改','4/6 SET') else tr('只读','READ ONLY')
        local exit=if s.keys.menu==0x60 then tr('0 收起','0 EXIT') else tr('退格收起','BACKSPACE')
        text(tr('8/2 选行    ','8/2 ROW    ')..action..tr('    7/9 翻页    ','    7/9 PAGE    ')..exit,
            0,footer+23,23,GOLD,1,604)
    end
    local function results(now)
        local a=min(1,(s.resultsUntil-now)*3)
        panel(550,133,a)
        text(tr('挑战结算','RESULTS')..'    '..(if s.record then name(WORDS.record) else tr('保龄球挑战','60s BOWLING')),0,25,32,GOLD,a,510)
        text(string.format(tr('得分 %d    最佳 %d','SCORE %d    BEST %d'),s.score,s.best),0,68,32,WHITE,a,510)
        text(string.format(tr('车辆 %d    最长连锁 x%d','CARS %d    CHAIN x%d'),s.unique,s.roundBest),0,107,27,ICE,a,510)
        y+=141*scale
    end
    local title, detail, compact, stats, totals, report, speed, nextBonus
    local function rebuild(level,status,preset,hint,hits,lifts,combo,best)
        local style=name(NAMES[if s.drive=='arcade' then s.mode else s.drive])
        title=tr('开路先锋','TRAFFIC PLOW')..'   '..feedback(status)
        detail=string.format(tr('档位 %d/10   %s   %s','LEVEL %d/10   %s   %s'),level,tr(preset.zh,preset.en),style)
        compact=string.format(tr('%s   %d/10   %s   连击 x%d','%s   %d/10   %s   COMBO x%d'),feedback(status),level,style,combo)
        if s.drive~='arcade' and status=='ON' then
            detail=style..'    '..(if s.drive=='pass' then tr('时速达到 72 开始计分','PASS 72+ km/h') else tr('按喇叭开路','HONK TO CLEAR'))
            compact=feedback(status)..'    '..style
        end
        if hint~='' then compact..='    '..feedback(hint) end
        if status=='OFF' then
            stats=string.format(tr('撞击 %d    抬升 %d','HITS %d    LIFTS %d'),hits,lifts)
            totals=string.format(tr('连击 x%d    最高 x%d','COMBO x%d    MAX x%d'),combo,best)
            report=string.format(tr('得分 %d   连锁 x%d   纪录 %d','SCORE %d   CHAIN x%d   BEST %d'),s.points,s.topChain,s.best)
            speed=string.format(tr('移动 %d   空车 %d   时速 %.0f','MOVING %d   EMPTY %d   %.0f km/h'),s.moving,s.empty,s.fastest)
        end
        nextBonus=''
        if s.chain>0 then
            for _,bonus in ipairs(BONUSES) do
                if s.chain<bonus.count then
                    nextBonus=string.format(tr('下档 x%d +%d','NEXT x%d +%d'),bonus.count,bonus.points)
                    break
                end
            end
            if s.frenzy and s.chain>=3 then
                nextBonus..=string.format(tr('   狂热 x%.2f','   FRENZY x%.2f'),streakBoost(s.chain))
            end
        end
        s.redraw=false
    end
    local function noticeCard(level,status,hint,a)
        local off=status=='OFF'
        local height=if off then (if s.total>0 then 236 else 164) else 108
        panel(550,height,a)
        text(title,-248,27,32,WHITE,a,294,0)
        text(feedback(hint),248,27,25,GOLD,a,190,1)
        text(detail,0,68,29,if off then WHITE else GOLD,a,500)
        if off then
            text(stats,0,105,27,ICE,a,500)
            text(totals,0,140,27,ICE,a,500)
            if s.total>0 then
                text(report,0,179,29,GOLD,a,500)
                text(speed,0,214,25,WHITE,a,500)
            end
        else
            for i=1,MAX_LEVEL do
                local lit=status=='ON' and i<=level
                rect(-250+(i-1)*50,92,46,6,if lit then GOLD else WHITE,if lit then a else 0.22*a,2)
            end
        end
        y+=(height+7)*scale
    end
    local function number(n)
        local digits=string.format('%.0f',n)
        return (digits:reverse():gsub('(%d%d%d)','%1,'):reverse():gsub('^,',''))
    end
    local lastPoints,lastCount,lastGain,scoreLine
    local function caption(value,top,color,a,offset)
        if not submit or not lines[value] then return false end
        local before=count
        text(value,offset or 0,top,26,color,a,if offset then 376 else 492)
        if count==before then return false end
        commands[count].optional=true
        return true
    end
    local function drivingScore(points,n,label,gain,more,left,duration,bank)
        if points~=lastPoints or n~=lastCount or gain~=lastGain then
            lastPoints,lastCount,lastGain=points,n,gain
            scoreLine=number(points)..'  x'..n..'.0'..(if gain then '   +'..gain else '')
        end
        local a=if bank then min(1,left/0.28) else 1
        local lean=s.wall<s.leanUntil or s.wall<s.impactUntil or s.performance
        local special=gain and (gain>=200 or n>=5) and not s.compact
        local height,extraLine=56,nil
        if not lean and caption(label,71,if special then GOLD else WHITE,a) then
            height=94
            if not s.compact and more~='' and duration-left>=0.58 then
                height=132
                if not caption(more,109,ICE,a) then
                    -- Dynamic details (best run, repeat combo, frenzy) use ASCII.
                    extraLine=if s.drive=='pass' then 'BEST '..s.career.run
                        else more:gsub('下档','NEXT'):gsub('连击','COMBO'):gsub('狂热','FRENZY')
                end
            end
        end
        rect(-262,0,524,height,if special then PLUM else DARK,0.78*a,6)
        numeric(scoreLine,27,if s.compact then 30 else 38,if bank then WHITE else GOLD,a)
        if extraLine then numeric(extraLine,109,22,ICE,a) end
        if not lean and not bank and left<0.9 then
            local half=104*clamp(left/0.9,0,1)
            rect(-half,height-3,2*half,3,GOLD,a,1)
        end
        y+=(height+9)*scale
    end
    -- One clock drives the pop, receding time bar and fade. The arcade count
    -- describes distinct vehicles. Only Pass actually multiplies the award.
    local function skill(points,count,label,gain,more,left,duration,bank)
        if ui.draw_text_px then
            drivingScore(points,count,label,gain,more,left,duration,bank)
            return
        end
        local age=duration-left
        local enter=clamp(age/0.18,0,1)
        local pop=1-0.14*(1-enter)^3+0.09*math.sin(enter*math.pi)
        -- Never dim or restart the score between consecutive hits and banking.
        local a=if bank then min(1,left/0.28) else 1
        local dy=if bank then -8*(1-a) else 5*(1-enter)^2
        local score=number(points)
        local factor=string.format('x%d.0',count)
        local big=if s.compact then 43 else 52
        local gold=if bank then WHITE else GOLD
        local sw,fw=shape(score,true).width,shape(factor,true).width
        local k=min(big*pop/84,485/(sw+fw+22))
        local mid=(sw-fw)*k/2
        text(score,mid-11*k,dy+33,84*k,gold,a,486,1,true)
        text(factor,mid+11*k,dy+33,84*k,if bank then GOLD else WHITE,a,486,0,true)
        local baseline=dy+94
        local caption=label..(if gain then '  +'..tostring(gain) else '')
        local size=if s.compact then 25 else 30
        -- Measure both colours together to keep the caption centred at every score.
        local run=shape(caption,false)
        local special=gain and (gain>=200 or count>=5) and not s.compact
        if special and run then
            local bw=clamp(shape(label,false).width*0.75+76,206,380)
            local x=-(bw+89)/2
            local reveal=1-(1-enter)^3
            local ty=baseline-21+6*(1-reveal)
            rect(x,ty+3,bw+89,43,DARK,0.42*a,4)
            rect(x,ty,bw+89,43,PLUM,a,4)
            rect(x,ty,bw,43,GOLD,a,3)
            if submit then
                enqueue('mark',nil,cx+(x+8)*scale,y+(ty+21.5)*scale,35*scale/96,PLUM,a,false)
            elseif canDraw then
                sprite(cx+(x+8)*scale,y+(ty+4)*scale,96,96,35*scale/96,{1920,16},PLUM,a)
            end
            text(label,x+(bw+39)/2,ty+21,27,PLUM,a,bw-59)
            text('+'..tostring(gain),x+bw+44,ty+21,28,GOLD,a,75)
        elseif gain and run then
            local advance=shape(label,false).width
            local step=min(size/36,476/run.width)
            local leftX=-run.width*step/2
            text(label,leftX,baseline,step*36,WHITE,a,476,0)
            text('+'..tostring(gain),leftX+(advance+22)*step,baseline,step*36,GOLD,a,476,0)
        else
            text(caption,0,baseline,size,if bank then GOLD else WHITE,a,476)
        end
        if not bank and left<0.9 then
            local half=104*clamp(left/0.9,0,1)
            local opacity=clamp((0.9-left)*7,0,1)
            rect(-105,baseline+29,210,5,DARK,0.36*opacity,2)
            rect(-half,baseline+30,2*half,3,GOLD,opacity,1)
        end
        if not s.compact and more~='' then
            local reveal=if bank then 1 else clamp((age-0.58)/0.18,0,1)
            if reveal>0 then text(more,0,baseline+55,24,WHITE,a*0.9*reveal,500) end
        end
        y+=(if s.compact or more=='' then 136 else 168)*scale
    end
    local function draw(now,level,status,preset,hint,hits,lifts,combo,best,avg,peak,notice,flash)
        local w,h=ui.viewport_size()
        if not w or w<100 or not h or h<80 then return end
        canDraw=submit~=nil or (images~=nil and images~=false)
        scale=min(clamp(h/1080,0.8,2.5)*SCALES[s.textSize],(w-20)/680,h/650)
        local margin=if s.menu>0 then 346 else 292
        cx=if s.position=='left' then margin*scale elseif s.position=='right' then w-margin*scale else w/2
        y=h*0.078
        if s.menu>0 then menu(now,status,avg,peak); return end
        if s.redraw then rebuild(level,status,preset,hint,hits,lifts,combo,best) end
        local showHits=s.hitHud and s.wall>=s.quietUntil
        local pass=showHits and s.drive=='pass' and status=='ON' and s.passUntil>0 and now<s.passUntil+BANK_TIME
        local award=showHits and s.rewards and (s.expires>now or s.bankUntil>now)
        if award or pass then y=max(y,h*0.15-33*scale) end
        if s.resultsUntil>now then
            results(now)
        elseif not award and not pass then
            if ui.draw_text_px and (flash>0 or combo>0) and notice<=0 and not s.settingError then
                -- A SENT message usually lasts just one tick before readback.
                if flash<=0 then
                    numeric('x'..combo,21,26,WHITE,1)
                    y+=49*scale
                elseif hint~='SENT' and s.wall>=s.impactUntil then
                    local a=min(1,flash/0.2)
                    if caption(feedback(hint),21,WHITE,a) then panel(226,43,a)
                    else numeric(hint,21,26,WHITE,a) end
                    y+=49*scale
                end
            elseif notice>0 and (not s.compact or status=='OFF') then noticeCard(level,status,hint,min(1,notice/0.24))
            elseif notice>0 or flash>0 or combo>0 then
                strip(compact,WHITE,if combo>0 then 1 else min(1,max(notice,flash)/0.20))
            end
        end
        if s.challenge then
            if ui.draw_text_px and s.deadline then
                panel(550,43,1)
                countdown(now,21)
                y+=49*scale
            else strip(timer(now,status)) end
        end
        if s.event then
            local event,seconds=EVENTS[s.event],math.ceil(s.eventUntil-now)
            if ui.draw_text_px then
                panel(550,43,1)
                if caption(name(event),21,GOLD,1,-43) then numeric(seconds..'s',21,26,GOLD,1,211)
                else numeric(event[2]..'    '..seconds..'s',21,26,GOLD,1) end
                y+=49*scale
            else strip(name(event)..'    '..seconds..tr(' 秒','s'),GOLD) end
        end
        local card=notice>0 and s.resultsUntil<=now and not award and not pass
        if not showHits then return card end
        if pass and now<s.passUntil then
            skill(s.passScore,min(5,s.passChain),tr('高速超车','PASS'),s.passGain,
                string.format(tr('最佳 %d 分','BEST %d PTS'),s.career.run),s.passUntil-now,PASS_TIME,false)
        elseif pass then
            skill(s.passScore,min(5,s.passChain),tr('穿车入账','PASS BANKED'),nil,'',s.passUntil+BANK_TIME-now,BANK_TIME,true)
        elseif s.rewards and s.expires>now then
            local more=if combo>s.chain then string.format(tr('连击 x%d','COMBO x%d'),combo) else nextBonus
            skill(s.chainPoints,s.chain,name(WORDS[s.word]),s.gain,more,s.expires-now,CHAIN_TIME,false)
        elseif s.rewards and s.bankUntil>now then
            local more=if combo>0 then string.format(tr('连击 x%d','COMBO x%d'),combo) else ''
            skill(s.bankPoints,s.bankCount,name(WORDS.bank),nil,more,s.bankUntil-now,BANK_TIME,true)
        end
        if s.rewards and s.badgeUntil>now then
            local badge=tr('成就解锁   ','BADGE   ')..tr(s.badge[2],s.badge[3])
            local a=min(1,(s.badgeUntil-now)/0.24)
            if ui.draw_text_px then
                panel(550,43,a)
                if not caption(badge,21,GOLD,a) then numeric('BADGE   '..s.badge[3],21,26,GOLD,a) end
            else strip(badge,GOLD,a) end
        end
        return card
    end
    local function render(...)
        if attempts==3 then
            release()
            attempts+=1
        elseif retryCanvas and s.wall>=retryAfter then
            submit,retryCanvas=retryCanvas,nil
        end
        counts.prepare,counts.draw=0,0
        count=0
        local card=draw(...)
        local restore=s.restoreHud and s.wall>=s.impactUntil
        if restore then s.restoreHud=false end
        if submit and (count>0 or restore) then
            local first=submit(commands,count,restore)
            if first then
                attempts+=1
                if attempts<3 then retryCanvas,retryAfter=submit,s.wall+2 end
                submit=nil
                canDraw=images~=nil and images~=false
                for i=first,count do
                    if not canDraw then break end
                    local cmd=commands[i]
                    if cmd.optional then continue end
                    png(cmd.run,cmd.x,cmd.y,cmd.k,cmd.color,cmd.alpha,cmd.hero)
                end
            else attempts=0 end
        end
        return card and (canDraw or not images or ready or failures>=30)
    end
    return render,release
end


function Plow.start(api, options): {[string]: any}
    local s=settings(api.storage,options or {})
    local clock = api.time and api.time.clock
    local render,release=makeHud(api.ui,s,api.log,options and options.font,clock)
    local level = math.floor(clamp(tonumber(api.storage.get('level')) or DEFAULT_LEVEL, 0, MAX_LEVEL))
    local presetIndex = initialPreset(level, tonumber(api.storage.get('presetIndex')))
    local enabled = level > 0 and api.storage.get('enabled') ~= false
    local now, playTime, notice, flash, feedback = 0, 0, 6, 0, ''
    local noticeShown, lastHint, startup = false, nil, true
    local hits, lifts, combo, maxCombo, lastHitAt = 0, 0, 0, 0, 0
    local sessionTotal, sessionSamples, sessionPeak = 0, 0, 0
    local budgetTotal, budgetSamples, scanScale = 0, 0, 1
    local peak, total, samples, slow = 0, 0, 0, 0
    local summary, reportAt = {sent=0, verified=0}, 4
    local hudPeak,savePeak,saves,gaps,lastGap=0,0,0,0,-2
    local prepareMs,drawMs=0,0
    local ticks,over16,over33,over50=0,0,0,0
    local postTicks,post50,postMax,hitPhysics,hitHud=0,0,0,0,0
    local hitUploads=0
    local function flushCareer()
        if not s.saveAt then return end
        local start=clock and clock()
        local values={}
        for i,row in ipairs(PAGES[4][3]) do values[i]=tostring(s.career[row[1]]) end
        local ok,saved=pcall(api.storage.set,'career_v1',table.concat(values,','))
        s.unsaved=not ok or saved~=true
        s.saveAt,s.dirtySince=nil,nil
        if s.unsaved then
            -- Retry without writing on every tick when the storage backend is down.
            s.saveAt=s.wall+5
        end
        saves+=1
        if start then savePeak=max(savePeak,(clock()-start)*1000) end
    end
    -- Keep failed writes separate from career saves. Never retry a stale value
    -- after a later change to the same option.
    local pendingSettings, retryAt = {}, nil
    local function persist(key,value)
        if pendingSettings[key]==nil and api.storage.get(key)==value then return end
        local ok,saved=pcall(api.storage.set,key,value)
        if ok and saved==true then
            pendingSettings[key]=nil
        else
            if pendingSettings[key]==nil then api.log('[TrafficPlow] setting pending='..key) end
            pendingSettings[key]=value
        end
        s.settingError=next(pendingSettings)~=nil
        if s.settingError then retryAt=retryAt or now+5 else retryAt=nil end
    end
    local function retrySettings()
        retryAt=nil
        for key,value in pairs(pendingSettings) do persist(key,value) end
    end
    -- GET_CURRENT_LANGUAGE can be an enum or a locale hash. Never call
    -- game natives from on_hud, and leave explicit language overrides alone.
    local chinese={[9]=true,[12]=true}
    if api.joaat then
        for _,tag in ipairs({'zh','zh-cn','zh_cn','zh-hans','zhs','chs','zh-tw','zh_tw','zh-hant','zht','cht','chinese','chinesesimp'}) do
            chinese[api.joaat(tag)]=true
        end
    end
    local nextLanguage=0
    local function detectLanguage()
        if s.language~='auto' or now<nextLanguage then return end
        nextLanguage=now+1
        if not api.native.available() then return end
        local ok,id=pcall(api.native.call,'LOCALIZATION::GET_CURRENT_LANGUAGE','->u32')
        if not ok or type(id)~='number' then return end
        nextLanguage=now+5
        if id==s.languageId then return end
        s.languageId=id
        s.autoLanguage=if chinese[id] then 'zh' else 'en'
        s.redraw=true
        api.log('[TrafficPlow] game_language='..id..' hud='..s.autoLanguage)
    end
    local physics = nil
    s.redraw=true
    local schedule = {wake=0,paused=false}
    local function resetDrive()
        setChallenge(s,false)
        s.event,s.nextEvent,s.badgeUntil=nil,playTime,0
        s.hornLeft,s.hornUntil,s.lastHorn=0,0,-1
        s.passChain,s.passScore,s.passUntil=0,0,0
        combo,flash,schedule.wake=0,0,0
        if physics then physics(now,0,0,1) end
    end
    -- Wall time drives polling. Skill time stops on a frozen game clock, fades
    -- and native outages. Scheduled sleeps reuse the last observed state.
    local function advanceGameplay(step)
        if s.menu>0 and s.resultsUntil>playTime then s.resultsUntil+=step end
        playTime+=step
        if s.deadline or s.chain>0 or s.event then
            local event,challenge,chain=s.event,s.challenge,s.chain
            updateSkills(s,playTime)
            if event~=s.event or challenge~=s.challenge or chain~=s.chain then s.redraw=true end
        end
        if combo>0 and Plow.combo_after_timeout(combo,lastHitAt,playTime)==0 then
            combo,s.redraw=0,true
            table.clear(s.seen)
        end
        -- Use this same time base for target cooldowns across pauses and toggles.
        return playTime
    end
    local function preset()
        return PRESETS[presetIndex] or CUSTOM
    end
    local function build()
        schedule.wake = 0
        local ok, fn = pcall(bindPhysics, api, schedule, s, advanceGameplay)
        physics = if ok then fn else nil
        if not ok then api.log('[TrafficPlow] native binding failed: ' .. tostring(fn)) end
    end
    local function save()
        startup=false
        if not enabled then flushCareer() end
        notice, noticeShown, flash, s.redraw = if s.menu==0 then 6 else 0, false, 0, true
        if enabled then
            if not physics then build() end
        else
            resetDrive()
            if s.menu==0 and s.total>0 then notice=8 end
        end
        api.log(string.format('[TrafficPlow] switch=%s level=%d preset=%s',tostring(enabled),level,preset().id))
        persist('level', level)
        persist('enabled', enabled)
        persist('presetIndex', presetIndex)
    end
    local function changeSetting(direction)
        if s.page>=4 then return end
        local row=pageRows(s)[s.menu]
        local key,choices=row[1],row[4]
        if key=='challenge' then
            if s.drive~='arcade' then
                resetDrive()
                s.drive='arcade'
                persist('drive',s.drive)
            end
            setChallenge(s,not s.challenge)
        else
            if choices then s[key]=choices[(table.find(choices,s[key])-1+direction)%#choices+1]
            else s[key]=not s[key] end
            if key=='language' then nextLanguage=0 end
            if key=='events' then s.event,s.nextEvent=nil,playTime end
            if key=='drive' then resetDrive() end
            persist(key,s[key])
        end
        s.redraw=true
    end
    local keys=s.keys
    local function pressed(k)
        return k~=0 and api.input.just_pressed(k)
    end
    local function toggleMenu()
        local opening=s.menu==0
        if opening then
            flushCareer()
            s.page=1
        end
        api.log(string.format('[TrafficPlow] menu=%s page=%d row=%d enabled=%s',
            if opening then 'open' else 'closed',s.page,if opening then 1 else s.menu,tostring(enabled)))
        s.menu=if opening then 1 else 0
        -- Leave the cache to the menu while browsing. Restore driving labels
        -- once on close, only if a repack or a settings change requires it.
        s.restoreHud=not opening and enabled and (s.hitHud or s.events) and api.ui.draw_text_px~=nil
        s.hornLeft,notice,noticeShown,s.redraw=0,0,false,true
    end
    local function controls()
        local down=api.input.is_down
        if down('ALT') then return end
        if down('CTRL') then
            if not down('SHIFT') and pressed(keys.backslash) then
                toggleMenu()
            elseif s.menu>0 and pressed(keys.preset) then
                s.page,s.menu,s.redraw=s.page%#PAGES+1,1,true
            end
            return
        end
        if down('SHIFT') then
            if s.menu>0 and pressed(keys.preset) then changeSetting(1) end
            return
        end
        if pressed(keys.menu) or (s.menu>0 and (pressed(0x08) or pressed(0x2D))) then
            toggleMenu()
            return
        elseif pressed(keys.backslash) or pressed(keys.toggle) then
            if level==0 then level,presetIndex,enabled=DEFAULT_LEVEL,1,true
            else enabled=not enabled end
        elseif s.menu>0 then
            -- Numeric keypad, its Num Lock off equivalents, and arrow cluster.
            if pressed(0x67) or pressed(0x24) or pressed(0x21) then
                s.page,s.menu=(s.page-2)%#PAGES+1,1
            elseif pressed(0x69) or pressed(0x22) then
                s.page,s.menu=s.page%#PAGES+1,1
            elseif pressed(0x68) or pressed(0x26) then
                s.menu=(s.menu-2)%#pageRows(s)+1
            elseif pressed(0x62) or pressed(0x28) or pressed(keys.preset) then
                s.menu=s.menu%#pageRows(s)+1
            elseif pressed(0x64) or pressed(0x25) then
                changeSetting(-1)
            elseif pressed(0x66) or pressed(0x27) or pressed(0x65) or pressed(0x0D) or pressed(0x0C) then
                changeSetting(1)
            else return end
            s.redraw=true
            return
        elseif enabled and (s.drive=='smart' or s.drive=='horn') and pressed(keys.horn) then
            s.hornLeft=if now-s.lastHorn<=0.38 then 2 else 1
            s.lastHorn,s.hornUntil,schedule.wake=now,now+0.65,0
            return
        elseif pressed(keys.preset) then
            presetIndex=presetIndex%#PRESETS+1
            level,enabled=PRESETS[presetIndex].level,true
        else
            local lower=pressed(keys.lower)
            if not lower and not pressed(keys.raise) then return end
            level=clamp(level+(if lower then -1 else 1),0,MAX_LEVEL)
            presetIndex,enabled=0,level>0
        end
        save()
    end
    local function recordTime(ms)
        peak, total, samples = max(peak,ms), total+ms, samples+1
        sessionPeak = max(sessionPeak,ms)
        sessionTotal, sessionSamples = sessionTotal+ms, sessionSamples+1
        if ms >= 1 then slow += 1 end
        -- Short windows respond to changes in traffic even after a long session.
        budgetTotal += ms
        budgetSamples += 1
        if budgetSamples == BUDGET_SAMPLES then
            local avg = budgetTotal / budgetSamples
            if avg > 1 then scanScale = min(2,scanScale+0.5)
            elseif avg < 0.8 then scanScale = max(1,scanScale-0.25) end
            budgetTotal, budgetSamples = 0, 0
        end
    end
    local function intervalScale()
        return if s.performance then max(1.5,scanScale) else scanScale
    end
    -- The host profiler is cumulative across all ticks. Read only our entry
    -- and the runtime total, without resetting other scripts' measurements.
    local function profile()
        local snap=api.perf.stats()
        for _,entry in ipairs(snap.scripts) do
            local name=entry.name:lower():gsub('\\','/'):match('[^/]+$')
            if name=='traffic_plow' or name=='traffic_plow.luau' then
                return string.format(' self_avg_ms=%.3f self_max_ms=%.3f all_avg_ms=%.3f all_max_ms=%.3f',
                    entry.avg_ms,entry.max_ms,snap.total_avg_ms,snap.total_max_ms)
            end
        end
        return ''
    end
    local function report(unloading)
        local parts = {}
        if samples > 0 then
            table.insert(parts,string.format('active=%d avg_ms=%.3f peak_ms=%.3f over1ms=%d scan_scale=%.2f',
                samples,total/samples,peak,slow,intervalScale()))
            peak, total, samples, slow = 0, 0, 0, 0
        end
        -- Keep the legacy counter explicit. Player speed is read-only.
        table.insert(parts,string.format('sent=%d verified=%d recoil=0',summary.sent,summary.verified))
        for name,count in pairs(summary) do
            if name ~= 'sent' and name ~= 'verified' then table.insert(parts,name..'='..count) end
        end
        local metrics=''
        if not unloading and summary.sent>0 and api.perf and api.perf.stats then
            local ok,result=pcall(profile)
            if ok then metrics=result end
        end
        table.insert(parts,string.format('enabled=%s ticks=%d gap16=%d gap33=%d gap50=%d post_ticks=%d post50=%d post_max_ms=%.1f impact_physics_ms=%.3f impact_hud_ms=%.3f impact_uploads=%d%s',
            tostring(enabled),ticks,over16,over33,over50,postTicks,post50,postMax,hitPhysics,hitHud,hitUploads,metrics))
        api.log('[TrafficPlow] '..table.concat(parts,', '))
        if clock then
            local h=s.hudStats
            api.log(string.format('[TrafficPlow] hud_peak_ms=%.3f save_peak_ms=%.3f writes=%d gap120=%d hit_hud=%s utc=%s canvas=%d png=%d uploads=%d prepare_ms=%.3f canvas_batch_ms=%.3f numeric=%d',
                hudPeak,savePeak,saves,gaps,tostring(s.hitHud),tostring(if api.time.now then api.time.now() else '-'),
                h.canvas,h.png,h.uploads,prepareMs,drawMs,h.numeric))
            h.canvas,h.png,h.uploads,h.numeric=0,0,0,0
            prepareMs,drawMs=0,0
        end
        ticks,over16,over33,over50=0,0,0,0
        postTicks,post50,postMax,hitPhysics,hitHud,hitUploads=0,0,0,0,0,0
        hudPeak,savePeak,saves,gaps=0,0,0,0
        table.clear(summary)
        summary.sent, summary.verified, reportAt = 0, 0, now+8
    end
    if api.on_unload then api.on_unload(function()
        flushCareer()
        retrySettings()
        if release then release() end
        if ticks>0 and (summary.sent>0 or postTicks>0) then report(true) end
    end) end
    build()
    api.on_tick(function(dt)
        local step = max(0, tonumber(dt) or 0.016)
        -- dt belongs to the preceding interval, even if it spans the entire
        -- post-impact window. Count overlapping windows only once.
        ticks+=1
        if step>0.016 then over16+=1 end
        if step>0.033 then over33+=1 end
        if step>0.050 then
            over50+=1
            s.leanUntil=now+step+0.8
        end
        if now<s.impactUntil then
            postTicks+=1
            postMax=max(postMax,step*1000)
            if step>0.050 then post50+=1 end
        end
        now += step
        s.wall=now
        -- Only count intervals after a visible card. A stalled tick or hidden
        -- overlay must not consume the user's entire reading time.
        if noticeShown then
            notice=max(0,notice-min(step,0.12))
            noticeShown=false
        end
        controls()
        detectLanguage()
        if s.saveAt and now>=s.saveAt then flushCareer() end
        if retryAt and now>=retryAt then retrySettings() end
        if step>0.12 then
            gaps+=1
            -- Do not add animated collision overlays during a long-frame burst.
            if now-lastGap<=1 then s.quietUntil=now+1 end
            lastGap=now
        end
        if flash > 0 then
            flash -= step
            if flash <= 0 then s.redraw = true end
        end
        if now>=reportAt and now>=s.impactUntil and (not physics or not enabled or now+0.00001<schedule.wake) then report(false) end
        if not physics or not enabled then return end
        if now+0.00001 < schedule.wake and step <= 0.12 then
            if not schedule.paused then advanceGameplay(step) end
            return
        end
        local startTime = if clock then clock() else nil
        local ok, reason, result, hit = pcall(physics, now, level, step, intervalScale())
        if not ok then
            api.log('[TrafficPlow] tick error: ' .. tostring(reason))
            physics, enabled, notice, flash, combo, s.redraw = nil, false, 5, 0, 0, true
            setChallenge(s,false)
            s.event=nil
            if s.menu>0 then notice=0 end
            return
        end
        if not reason then return end
        local impact=reason=='sent' or reason=='nudge' or reason=='pass' or result~=nil
        if impact then s.impactUntil=now+0.25 end
        if startTime then
            local ms=(clock()-startTime)*1000
            recordTime(ms)
            if impact then hitPhysics=max(hitPhysics,ms) end
        end
        summary[reason] = (summary[reason] or 0)+1
        if reason == 'sent' then
            hits += 1
            flash, feedback, s.redraw = 0.65, 'SENT', true
        end
        if reason=='pass' then
            passScore(s,playTime)
        elseif reason=='nudge' then
            flash,feedback,s.redraw=0.65,'MOVE',true
        end
        if result then
            summary[result] = (summary[result] or 0)+1
            flash, feedback, s.redraw = 1.15, if result=='verified' then 'LIFT' elseif result=='clear' then 'CLEAR' else 'CHECK', true
            if result == 'verified' then
                local before=s.points
                confirm(s,hit,playTime)
                s.career.points+=s.points-before
                s.career.lifts+=1
                s.career.chain=max(s.career.chain,s.topChain)
                record(s,playTime)
                lifts += 1
                combo += 1
                maxCombo, lastHitAt = max(maxCombo,combo), playTime
            elseif result=='clear' then
                s.career.clears+=1
                if hit.honk then s.career.honks+=1 end
                record(s,playTime)
            end
        end
        if now>=reportAt and not impact and (now>=s.impactUntil or now>=reportAt+2) then report(false) end
    end)

    api.ui.on_hud(function()
        local showHits=s.hitHud and now>=s.quietUntil
        -- Do not redisplay a stale startup message after a scoring sequence.
        if startup and notice>0 and showHits and ((s.rewards and s.chain>0) or s.passUntil>playTime) then
            notice=0
        end
        if api.ui.draw_text_px and s.menu==0 and enabled and now<s.impactUntil and flash>0 and showHits
            and (notice<=0 or startup)
            and not s.challenge and not s.event and s.resultsUntil<=playTime and s.badgeUntil<=playTime
            and (not s.rewards or (s.expires<=playTime and s.bankUntil<=playTime)) then
            return
        end
        if not showHits and s.menu==0 and not s.challenge and not s.event and s.resultsUntil<=playTime then
            if notice<=0 then return end
        end
        if not s.restoreHud and s.menu==0 and notice<=0 and flash<=0 and combo==0 and not s.challenge and not s.event
            and (not enabled or s.drive~='pass' or s.passUntil==0 or playTime>=s.passUntil+BANK_TIME)
            and s.resultsUntil<=playTime and (not s.rewards or (s.badgeUntil<=playTime and s.expires<=playTime and s.bankUntil<=playTime)) then return end
        local status=if not physics then 'ERROR' elseif enabled then 'ON' else 'OFF'
        local hint=if s.settingError then 'SAVE ERROR' elseif showHits and flash>0 and (notice<=0 or not api.ui.draw_text_px) then feedback elseif keys.menu==0x60 then 'NUM 0  MENU'
            elseif keys.backslash==KEYS.backslash then 'CTRL+\\' else ''
        if hint~=lastHint then s.redraw,lastHint=true,hint end
        local start=clock and clock()
        local h=s.hudStats
        local uploads=h.uploads
        local visible=render(playTime,level,status,preset(),hint,hits,lifts,if showHits then combo else 0,maxCombo,
            if sessionSamples>0 then sessionTotal/sessionSamples else nil,sessionPeak,notice,if showHits then flash else 0)
        if visible then noticeShown=true end
        if now<s.impactUntil then hitUploads+=h.uploads-uploads end
        if start then
            local ms=(clock()-start)*1000
            if now<s.impactUntil then hitHud=max(hitHud,ms) end
            if ms>2 then s.leanUntil=now+0.8 end
            if ms>hudPeak then
                hudPeak,prepareMs,drawMs=ms,h.prepare,h.draw
            end
        end
    end)
    api.log(string.format('[TrafficPlow] %s ready; enabled=%s level=%d preset=%s mode=%s',Plow.VERSION,tostring(enabled),level,preset().id,s.mode))
    return s
end

-- 1.0.2.1: GET_PED_NEARBY_VEHICLES returns a managed list through the
-- output slot. Only copy its short list of handles; never keep its address.
-- Layout: https://kerosene.gg/research/world/population-and-traffic/
local function nearby(api, me, slot: buffer, read): (buffer?, number | string)
    buffer.fill(slot,0,0)
    api.native.call('PED::GET_PED_NEARBY_VEHICLES','h,buf->',me,slot)
    local hi,lo = buffer.readu32(slot,4),buffer.readu32(slot,0)
    if hi>=0x8000 or (hi==0 and lo<0x10000) or lo%8~=0 then return nil,'no candidate' end
    local addr=string.format('0x%X%08X',hi,lo)
    local head=read(addr,40)
    if not head or buffer.len(head)<40 then return nil,'list unreadable' end
    local count=buffer.readu32(head,16)
    if count>512 or buffer.readu32(head,20)~=0 then return nil,'list invalid' end
    if count==0 then return nil,'no candidate' end
    local n=min(24,count)
    local data=read(addr,40+n*16)
    if not data or buffer.len(data)<40+n*16 or buffer.readu32(data,16)~=count
        or buffer.readu32(data,20)~=0 then return nil,'list changed' end
    return data,n
end

function bindPhysics(api, schedule, s, advanceGameplay)
    local call = api.native.call
    local function exists(h)
        return api.native.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    end
    local function driver(car)
        return call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", car, -1)
    end
    -- Only the model classification is invariant across different vehicles.
    -- Keep entity, wheel, driver and population checks live.
    local classes,classCount={},0
    local function roadCar(car)
        -- The 1.0.2.1 correction table and the name map disagree on CAR/BUS.
        -- Use wheel contact and exclude known non-road categories instead.
        local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
        local known=classes[model]
        if known~=nil then return known end
        local road=not call("VEHICLE::IS_THIS_MODEL_A_BIKE", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_BICYCLE", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_PLANE", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_BOAT", "u64->b", model)
            and not call("VEHICLE::IS_THIS_MODEL_A_TRAIN", "u64->b", model)
        if classCount>=128 then table.clear(classes);classCount=0 end
        classes[model]=road
        classCount+=1
        return road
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
    local cooldown, roadCache, nextCleanup, side = {}, {}, 0, 1
    local slot=buffer.create(64)
    local previous, timer, sampleAt = nil,nil,0
    local sample = {}
    local scanAt, cursor = 0,0
    local checked = {}
    local passes,neighbors={},{}
    local pending={}
    -- Cache a copy of the list, never its managed address. Recheck live handles
    -- and seats before acting. Only defer distant cars, never near impacts.
    local list,count,refreshAt=nil,0,0
    local sampled,nearSeen,clearRoad=0,false,false
    local wasEmpty=false
    local ownType, typeUntil = nil,0
    local nativeUntil = 0
    local function checkTarget(target,me,lastMine,now)
        if not call('ENTITY::IS_ENTITY_A_VEHICLE','h->b',target) then return nil,'not vehicle' end
        local pop=population(target)
        if pop<0 or pop>=7 or (s.strict and (pop<1 or pop>5)) then return nil,'protected car '..tostring(pop) end
        if target==lastMine then return nil,'last owned' end
        if call('ENTITY::IS_ENTITY_ATTACHED','h->b',target) or call('ENTITY::IS_ENTITY_IN_AIR','h->b',target) then return nil,'attached/air' end
        -- Wheel contact can change between two scans of the same model.
        if not call('VEHICLE::IS_VEHICLE_ON_ALL_WHEELS','h->b',target) then return nil,'wheels/class' end
        local cached=roadCache[target]
        if cached and cached.untilTime>now then
            if not cached.value then return nil,'wheels/class' end
        elseif not roadCar(target) then
            roadCache[target]={value=false,untilTime=now+1.0}
            return nil,'wheels/class'
        else
            roadCache[target]={value=true,untilTime=now+1.0}
        end
        local npc=driver(target)
        -- Empty seats have a null handle. Never treat a stale nonzero handle as empty.
        if not api.native.handle_valid(npc) then
            if npc~=EMPTY_SEAT then return nil,'invalid driver' end
            if not s.parked then return nil,'parked disabled' end
            if pop==0 then return nil,'unknown parked' end
            return npc,nil,true
        end
        if npc==me or not exists(npc) or call('PED::IS_PED_A_PLAYER','h->b',npc) then return nil,'not NPC' end
        local dp=population(npc)
        if dp<0 or dp>=7 or (s.strict and (dp<1 or dp>5)) then return nil,'protected driver '..tostring(dp) end
        -- 1.0.2.1 live log: 6/6, previously rejected on every approach.
        if not ((pop>=1 and pop<=5) or (dp>=1 and dp<=5) or (pop==6 and dp==6)) then
            return nil,'unclassified '..pop..'/'..dp
        end
        return npc
    end
    return function(now, level, step, scanScale)
        schedule.wake=0
        if level==0 then
            previous,timer,list=nil,nil,nil
            table.clear(pending)
            table.clear(passes)
            scanAt,refreshAt,nativeUntil,typeUntil=0,0,0,0
            table.clear(roadCache)
            return
        end
        local prior=previous
        previous=nil -- every early return invalidates the previous driving sample
        local freeRun=s.drive=='pass'
        local assist=s.drive=='smart' or s.drive=='horn'
        local horn=assist and s.hornLeft>0 and now<=s.hornUntil
        if not prior then
            table.clear(pending)
            table.clear(passes)
        end
        -- Never reuse a successful availability probe across physics samples.
        if now+0.00001<nativeUntil or not api.native.available() then
            s.hornLeft=0
            if now+0.00001>=nativeUntil then nativeUntil=now+0.5 end
            schedule.wake,schedule.paused=nativeUntil,true
            timer=nil
            return 'native unavailable'
        end
        if call('CAMERA::IS_SCREEN_FADED_OUT','->b') then
            s.hornLeft=0
            schedule.wake,schedule.paused=now+0.2,true
            timer=nil
            return 'fade'
        end
        local clock=call('MISC::GET_GAME_TIMER','->i32')
        local elapsed=if timer then clock-timer else 1
        -- A scheduled sleep can exceed 120 ms. Reject real stalls and timer jumps.
        local sampleGap=now-sampleAt
        local allowedMs=max(120,sampleGap*1000+40)
        timer,sampleAt=clock,now
        schedule.paused=elapsed==0
        if schedule.paused then
            s.hornLeft=0
            scanAt,schedule.wake=0,now+0.05
            return 'paused/gap'
        end
        local cnow=advanceGameplay(step)
        if elapsed<0 or elapsed>allowedMs or step>0.12 then scanAt=0;return 'paused/gap' end
        -- A missing list reader cannot find targets. Still finish a pending
        -- velocity readback, which only uses natives. Retry transient read
        -- failures at the usual scan rate when the reader itself is present.
        local read=api.memory and api.memory.read
        if type(read)~='function' and not (prior and prior.target) then
            schedule.wake=now+0.5
            return 'list unavailable'
        end
        if now >= nextCleanup then
            for h,seen in pairs(passes) do
                if cnow-seen.at>0.45 then passes[h]=nil end
            end
            for h, expiry in pairs(cooldown) do
                if cnow >= expiry then cooldown[h] = nil end
            end
            for h, cached in pairs(roadCache) do
                if cnow >= cached.untilTime then roadCache[h] = nil end
            end
            nextCleanup = now + 2
        end
        local me = call("PLAYER::PLAYER_PED_ID", "->h")
        if not exists(me) then
            -- Loading screens can briefly expose no player ped. Avoid polling
            -- every frame while keeping recovery responsive after 200 ms.
            schedule.wake=now+0.20
            return 'no player'
        end
        local car = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", me, false)
        if not exists(car) then s.hornLeft=0;schedule.wake=now+0.20;return 'on foot' end
        if driver(car) ~= me then s.hornLeft=0;schedule.wake=now+0.15;return 'not driver' end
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
        if speed<2 and not sudden and not (prior and prior.target) and not horn and #pending==0 then
            schedule.wake=now+0.09;return 'speed'
        end
        local x, y, z = position(car)
        if not sane(x, y, z, 100000) then return 'position' end
        if call('ENTITY::IS_ENTITY_IN_AIR','h->b',car) then schedule.wake=now+0.05;return 'airborne' end
        if car~=ownType or now>=typeUntil then
            if not roadCar(car) then schedule.wake=now+0.18;return 'own class' end
            ownType,typeUntil=car,now+0.5
        end
        local down=api.input.is_down
        local braking=down('S') or down('SPACE')
        local gas=down('W') and not braking
        if prior and (prior.car~=car or prior.me~=me or prior.fx*fx+prior.fy*fy<0.94
            or (prior.x-x)^2+(prior.y-y)^2+(prior.z-z)^2 > (prior.speed*max(0.12,sampleGap)+2)^2) then prior=nil end
        local result,hit=nil,nil
        if not prior then
            table.clear(pending)
            table.clear(passes)
        end
        -- Measure displacement in the original road frame. Player steering or
        -- a vertical bounce alone cannot turn MOVE into a confirmed CLEAR.
        for i=#pending,1,-1 do
            if result then break end
            local p=pending[i]
            if cnow<p.checkAt then continue end
            if not exists(p.car) or p.car==car or driver(p.car)~=p.npc or cnow>p.untilTime then
                table.remove(pending,i)
                result='not clear'
            else
                local tx,ty,tz=position(p.car)
                local off=((tx-p.x)*p.fy-(ty-p.y)*p.fx)*p.side
                if sane(tx,ty,tz,100000) and abs(tz-p.z)<1.75 and off>=2.5 and off-p.start>=0.5 then
                    table.remove(pending,i)
                    result,hit='clear',p
                else
                    p.checkAt=cnow+0.075
                end
            end
        end
        if prior and prior.target and prior.target~=car and exists(prior.target) then
            local _,_,rise=velocity(prior.target)
            -- Weak modes must not score an existing upward bounce as a launch.
            result=if rise>max(prior.lift*0.35,prior.hit.rise) and rise<150 then 'verified' else 'no lift'
            hit=prior.hit
        end
        if type(read)~='function' then
            schedule.wake=now+0.5
            return 'list unavailable',result,hit
        end
        sudden=prior and sudden and gas
        local approach=if sudden then prior.speed else speed
        -- Reuse one sample after consuming the previous target's readback.
        sample.car,sample.me,sample.fx,sample.fy=car,me,fx,fy
        sample.speed,sample.x,sample.y,sample.z,sample.gas=speed,x,y,z,gas
        sample.target,sample.lift,sample.hit=nil,nil,nil
        previous=sample
        if not freeRun and s.brake and braking then
            s.hornLeft=0
            schedule.wake=now+0.05
            return 'braking',result,hit
        end
        if assist and (speed< -0.1 or #pending>=3 or (not horn and (s.drive=='horn' or speed<2))) then
            if speed< -0.1 then s.hornLeft=0 end
            schedule.wake=now+0.05
            return 'assist wait',result,hit
        end
        if freeRun and speed<20 then
            table.clear(passes)
            schedule.wake=now+0.05
            return 'pass speed'
        end
        if ((speed<2 and not horn) or (now+0.00001<scanAt and not (horn and now==s.lastHorn))) and not sudden then
            schedule.wake=scanAt
            return 'sample',result,hit
        end
        scanAt=now+clamp(1.7/max(2,approach),0.035,if assist then 0.1 else 0.15)*scanScale
        schedule.wake=scanAt
        -- On a clear road, finish the sweep before replacing its list. As soon
        -- as an actual vehicle is close again, use the normal refresh interval.
        local swept = not list or sampled>=count
        if not prior or sudden or (horn and now==s.lastHorn) or (now>=refreshAt and (not clearRoad or swept)) then
            if not prior or sudden then clearRoad=false end
            sampled,nearSeen=0,false
            list,count=nearby(api,me,slot,read)
            refreshAt=now+clamp(6/max(2,approach),0.10,0.40)*scanScale
        end
        local data,n=list,count
        if not data or type(n)~='number' then
            -- Confirm an empty list once at normal cadence before backing off.
            -- Treat a failed read as transient, never as proof of a clear road.
            if prior and not sudden and wasEmpty and n=='no candidate' then
                scanAt=now+clamp(3/approach,0.035,0.15)*scanScale
                schedule.wake=scanAt
            end
            wasEmpty=n=='no candidate'
            refreshAt=scanAt
            return n,result,hit
        end
        wasEmpty=false
        local reason,best,score='self/invalid',nil,math.huge
        local start=cursor%n
        cursor=(start+min(TARGETS_PER_SCAN,n))%n
        local lastMine=nil
        local detail=0
        -- A repeated list entry must not spend a second detail slot. Forget
        -- these handles on every scan, even when reusing the same list.
        table.clear(checked)
        table.clear(neighbors)
        for j=0,min(TARGETS_PER_SCAN,n)-1 do
            local i=(start+j)%n
            -- A short list may wrap back to the same protected cars every scan.
            -- Resume at the first unchecked slot when the detail budget runs out.
            if detail>=MAX_INTERCEPT_CHECKS and not assist then cursor=i;break end
            local target=buffer.readstring(data,40+i*16,16)
            if target==car or checked[target] then continue end
            checked[target]=true
            if not assist and (cooldown[target] or 0)>cnow then reason='cooldown';continue end
            if not exists(target) then continue end
            local tx,ty,tz=position(target)
            if not sane(tx,ty,tz,100000) then continue end
            local dx,dy=tx-x,ty-y
            if dx*dx+dy*dy<=22^2 then clearRoad,nearSeen=false,true end
            local along,lateral=dx*fx+dy*fy,dx*fy-dy*fx
            if freeRun then
                -- Observe a close, same-direction pass from ahead to behind.
                -- No physics activation or velocity write is reachable here.
                local old=passes[target]
                if abs(tz-z)>1.5 or abs(along)>15 or abs(lateral)<2.15 or abs(lateral)>4.25 then
                    passes[target]=nil
                    continue
                end
                if not old and along<0.5 then continue end
                local ux,uy,uz=velocity(target)
                local v=ux*fx+uy*fy
                if not sane(ux,uy,uz,150) or v<1 or speed-v<2 or abs(ux*fy-uy*fx)>4 or abs(uz)>3 then
                    passes[target]=nil
                    continue
                end
                detail+=1
                if detail==1 then lastMine=call('PLAYER::GET_PLAYERS_LAST_VEHICLE','->h') end
                local npc,_,empty=checkTarget(target,me,lastMine,cnow)
                if not npc or empty then passes[target]=nil;continue end
                if along>=0.5 then
                    passes[target]={at=cnow,along=along,lateral=lateral,npc=npc,fx=fx,fy=fy}
                elseif old and (old.lateral*lateral<0 or old.npc~=npc or cnow-old.at>0.45) then
                    passes[target]=nil
                elseif old and along<=-0.5 then
                    passes[target]=nil
                    if old.fx*fx+old.fy*fy>0.98 and abs(old.lateral-lateral)<1.2
                        and abs(old.along-along-(speed-v)*(cnow-old.at))<=1.6 then
                        cooldown[target]=cnow+5
                        return 'pass'
                    end
                end
                continue
            end
            if assist and abs(tz-z)<=1.75 and abs(lateral)<7 then
                table.insert(neighbors,{car=target,f=along,r=lateral})
                if (cooldown[target] or 0)>cnow or detail>=MAX_INTERCEPT_CHECKS then continue end
            end
            local distance=along+abs(lateral)*0.6
            if distance>=score or along<0.25 or along>(if assist then 28 else 15) or abs(lateral)>7 or abs(tz-z)>1.75 then
                if reason=='self/invalid' then reason='geometry' end
                continue
            end
            local ux,uy,uz=velocity(target)
            if not sane(ux,uy,uz,150) or abs(uz)>6 then reason='target velocity';continue end
            local df,dr=(ux-vx)*fx+(uy-vy)*fy,(ux-vx)*fy-(uy-vy)*fx
            -- A collision may have resolved between samples. Only use the old
            -- closing speed inside the bumper zone, never on a distant car.
            local impact=if sudden and along<=5.2 and abs(lateral)<=2.2 then approach else speed
            local push,kick,lift
            if assist then
                local closing=-df
                local t=(along-4.15)/max(1,closing)
                local predicted=lateral+dr*clamp(t,0,0.55)
                if along<2 or abs(uz)>2 or abs(lateral)>3.5 or abs(predicted)>2.2
                    or (horn and (along>13 or closing< -1))
                    or (not horn and (closing<1 or t>0.85)) then continue end
                push,kick,lift=0,0,uz
            else
                push,kick,lift=Plow.impulse(level,impact,along,lateral,tz-z,df+speed-impact,dr,side)
            end
            if not push then reason='trajectory';continue end
            detail+=1
            if detail==1 then lastMine=call('PLAYER::GET_PLAYERS_LAST_VEHICLE','->h') end
            local npc,skip,empty=checkTarget(target,me,lastMine,cnow)
            if not npc then
                reason=skip;continue
            end
            score=distance
            best={car=target,npc=npc,empty=empty,along=along,forward=ux*fx+uy*fy,right=ux*fy-uy*fx,
                push=push,kick=kick,lift=lift,lateral=lateral,speed=impact,rise=uz,moving=ux*ux+uy*uy>=1,roundId=s.roundId}
        end
        if not best then
            -- Back off only after an entire sweep without a nearby vehicle.
            -- Include the preceding batches when rotating through a dense list.
            sampled+=min(n,TARGETS_PER_SCAN)
            if sampled>=n and not nearSeen then clearRoad=true end
            if clearRoad then
                scanAt=now+clamp(3/approach,0.035,0.15)*scanScale
                schedule.wake=scanAt
            end
            return reason,result,hit
        end
        local target=best.car
        if target==car or not exists(target) or driver(target)~=best.npc or driver(car)~=me then
            return 'seat changed',result,hit
        end
        if assist then
            -- Prefer the nearest edge. A centered vehicle may use either side.
            local left,right=true,true
            for _,other in ipairs(neighbors) do
                if other.car~=target and abs(other.f-best.along)<5 then
                    if other.r> -5 and other.r<best.lateral then left=false end
                    if other.r<5 and other.r>=best.lateral then right=false end
                end
            end
            local dir=if abs(best.lateral)<0.16 then (if right then 1 else -1)
                elseif best.lateral>0 then 1 else -1
            if (dir>0 and not right) or (dir<0 and not left) then return 'blocked',result,hit end
            local limit=min(8,3.5+level*0.45)
            local desired=clamp((2.8-abs(best.lateral))/0.55,1.5,limit)
            if best.right*dir>=desired then return 'already moving',result,hit end
            if best.empty then call('PHYSICS::ACTIVATE_PHYSICS','h->',target) end
            local lateral=dir*desired
            call('ENTITY::SET_ENTITY_VELOCITY','h,v3->',target,
                fx*best.forward+fy*lateral,fy*best.forward-fx*lateral,best.rise)
            table.insert(pending,{car=target,npc=best.npc,x=x,y=y,z=z,fx=fx,fy=fy,side=dir,start=dir*best.lateral,
                honk=horn,checkAt=cnow+0.075,untilTime=cnow+0.85})
            if horn then s.hornLeft-=1 end
            cooldown[target]=cnow+1.25
            schedule.wake=now+0.05
            return 'nudge',result,hit
        end
        if best.empty then call('PHYSICS::ACTIVATE_PHYSICS','h->',target) end
        local outF,outR,lift=launch(s,best,now,side,level)
        call('ENTITY::SET_ENTITY_VELOCITY','h,v3->',target,fx*outF+fy*outR,fy*outF-fx*outR,lift)
        sample.target,sample.lift,sample.hit=target,lift,best
        schedule.wake=0 -- read back once next tick, even when scans are throttled
        cooldown[target]=cnow+1.25
        side=-side
        return 'sent',result,hit
    end
end

return Plow
