-- Traffic Plow: clear occupied and parked road vehicles without global physics changes.
local Plow = {VERSION='0.6.0-alpha'}
local abs, min, max, sqrt = math.abs, math.min, math.max, math.sqrt
local MAX_LEVEL, DEFAULT_LEVEL = 10, 3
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
    {'界面','HUD',{{'compact','极简界面','COMPACT'}, {'position','界面位置','POSITION',POSITIONS}}},
    {'生涯','CAREER',{
    {'points','累计积分','POINTS'}, {'lifts','累计抬升','LIFTS'}, {'best','保龄球最高分','BOWLING'},
    {'chain','最长连锁','CHAIN'}, {'clears','确认让路','CLEARS'}, {'honks','鸣笛让路','HONKS'},
    {'passes','高速超车','PASSES'}, {'run','穿车最高分','PASS BEST'}}},
    {'成就','BADGES',{
    {'lifts','城市清道夫','SWEEPER',100}, {'chain','横扫长街','STREAK',10},
    {'best','保龄高手','STRIKE',1000}, {'honks','有急事，借过','BEEP',1},
    {'clears','畅通无阻','OPEN ROAD',25}, {'passes','穿梭高手','WEAVER',10}}},
}
local function pageRows(s) return PAGES[s.page][3] end
local DEFAULTS = {mode='classic',challenge=false,rewards=true,frenzy=false,events=false,
    parked=true,strict=false,compact=false,position='center',performance=false,drive='arcade',brake=true}
local KEYS = {toggle=0x71, backslash=0xDC, preset=0x72, lower=0xDB, raise=0xDD, horn=0x4E}

-- A single versioned value per scoring event. Never save handles or live rounds.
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
    local values={}
    for i,row in ipairs(PAGES[4][3]) do values[i]=tostring(s.career[row[1]]) end
    for i,row in ipairs(PAGES[5][3]) do
        if not s.badges[i] and s.career[row[1]]>=row[4] then
            s.badges[i]=true
            s.badge,s.badgeUntil=row,now+2.5
        end
    end
    s.redraw=true
    local ok,saved=pcall(s.storage.set,'career_v1',table.concat(values,','))
    s.unsaved=not ok or saved==false
end
local function settings(storage, options)
    local c=career(storage)
    local s = {keys={}, menu=0, page=1, points=0, score=0, best=c.best, unique=0, roundBest=0,
        storage=storage,career=c,badges={},badgeUntil=0,passScore=0,passChain=0,passUntil=0,
        hornLeft=0,hornUntil=0,lastHorn=-1,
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
        s.bankPoints,s.bankCount,s.bankUntil=s.chainPoints,s.chain,now+1.25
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
    s.word,s.gain,s.expires,s.bankUntil=word,gain,now+2,0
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
    s.passUntil=now+4
    s.career.passes+=1
    s.career.points+=s.passGain
    s.career.run=max(s.career.run,s.passScore)
    record(s,now)
end

-- Five cached text rows for the diagnostic strip, one short reward ribbon in motion.
-- The driver keeps control while the settings card or a result is visible.
local function makeHud(ui, s)
    local lines, menuLines, ribbon, resultLines = {}, {}, {}, {}
    local menuNames, menuEnglish, menuPage = {}, nil, 0
    local english, timingAt, lastSecond, eventSecond = false, 0, -1, -1
    local function label(pair)
        return if english then pair[2] else pair[1]..' / '..pair[2]
    end
    local function both(zh, en)
        return if english then en else zh..' / '..en
    end
    local function rebuild(now, level, status, preset, feedback, hits, lifts, combo, best)
        lastSecond,eventSecond=-1,-1
        if s.menu>0 then
            -- Labels only change on a language fallback. Read the current values
            -- directly so a key press or the end of a round shows up immediately.
            if menuEnglish~=english or menuPage~=s.page then
                for i,row in ipairs(pageRows(s)) do menuLines[i]=both(row[2],row[3]) end
                for key,pair in pairs(NAMES) do menuNames[key]=label(pair) end
                menuLines.footer=if s.customKeys then both('已自定义按键','CUSTOM KEYS')
                    elseif english then 'CTRL+F3 PAGE   F3 NEXT   SHIFT+F3 SET   CTRL+\\ EXIT'
                    else 'Ctrl+F3 翻页   F3 下行   Shift+F3 更改   Ctrl+\\ 关闭'
                menuEnglish,menuPage=english,s.page
            end
            menuLines[0]=string.format('%d/%d   %s   %s   %s',s.page,#PAGES,label(PAGES[s.page]),status,NAMES[s.drive][2])
            if s.unsaved then menuLines[0]..='   SAVE ERROR' end
            if s.page>=4 then
                for i,row in ipairs(pageRows(s)) do
                    local count=s.career[row[1]]
                    menuLines[-i]=if s.page==4 then tostring(count) elseif s.badges[i] then both('已达成','DONE')
                        else string.format('%d / %d',count,row[4])
                end
            end
            if s.resultsUntil>now then
                menuLines.finished=string.format('%s    %d PTS',both('本局结束','FINISHED'),s.score)
            end
            return
        end
        local zh=if status=='ON' then '开启' elseif status=='OFF' then '关闭' else '错误'
        lines[1]=both('开路先锋','TRAFFIC PLOW')..'   '..both(zh,status)..'    '..feedback
        local style=if s.drive=='arcade' then NAMES[s.mode][2] else NAMES[s.drive][2]
        lines[2]=string.format('%s %d/10   %s   %s',both('档位','LEVEL'),level,both(preset.zh,preset.en),style)
        lines[3]=string.format('%s %d   %s %d',both('撞击','HITS'),hits,both('抬升','LIFTS'),lifts)
        lines[4]=string.format('%s x%d   %s x%d',both('连击','COMBO'),combo,both('最大','MAX'),best)
        lines[6]=string.format('%s   %d/10   %s    %s    COMBO x%d',status,level,style,feedback,combo)
        if s.drive~='arcade' and status=='ON' then
            lines[3]=if s.drive=='pass' then both('高速超车 72 km/h 起','PASS 72+ km/h')
                else both('按喇叭开路','HONK TO CLEAR')
            lines[4]=if s.drive=='pass' then both('只计分，不推车','NO PUSH') else
                string.format('%s %d    %s %d',both('开路','CLEARS'),s.career.clears,both('鸣笛','HONKS'),s.career.honks)
            lines[6]=status..'    '..style..'    '..feedback
        end
        if status=='OFF' then
            lines[7]=string.format('%s %d   %s x%d   %s %d',both('得分','SCORE'),s.points,both('连锁','CHAIN'),s.topChain,both('纪录','BEST'),s.best)
            lines[8]=string.format('%s %d    %s %d    %.0f km/h',both('移动','MOVING'),s.moving,both('空车','EMPTY'),s.empty,s.fastest)
        end
        if s.rewards and s.word and s.chain>0 then
            ribbon[1]=label(WORDS[s.word])
            ribbon[2]=string.format('+%d',s.gain)
            ribbon[3]=string.format('CHAIN x%d   %d PTS',s.chain,s.chainPoints)
            if not s.compact then
                for _,bonus in ipairs(BONUSES) do
                    if s.chain<bonus.count then
                        ribbon[3]..=string.format('   NEXT x%d +%d',bonus.count,bonus.points)
                        break
                    end
                end
            end
            if s.frenzy and s.chain>=3 then
                ribbon[3]..=string.format('   FRENZY x%.2f',streakBoost(s.chain))
            end
        end
        if s.bankUntil>now then ribbon[4]=string.format('%s   %d PTS    x%d',label(WORDS.bank),s.bankPoints,s.bankCount) end
        if s.resultsUntil>now then
            resultLines[1]=both('挑战结算','RESULTS')..'     '..(if s.record then label(WORDS.record) else '60s BOWLING')
            resultLines[2]=string.format('%s %d     %s %d',both('积分','SCORE'),s.score,both('最佳','BEST'),s.best)
            resultLines[3]=string.format('%s %d     %s x%d',both('车辆','CARS'),s.unique,both('最长连锁','CHAIN'),s.roundBest)
        end
    end
    local function draw(x,y,value,r,g,b,alpha)
        local ok,accepted=pcall(ui.draw_text,x,y,value,r,g,b,alpha or 1)
        if not ok or accepted==false then
            if not english then english=true; s.redraw=true; timingAt=0 end
            return false
        end
        return true
    end
    local rect=ui.draw_rect
    local function panel(x,y,w,h,a)
        rect(x,y,w,h,0.035,0.061,0.105,0.90*a,6)
        rect(x,y+4,3,h-8,0.27,0.94,0.79,a,1)
    end
    local function drawChallenge(x,y,now,status)
        local seconds=if status~='ON' then -2 elseif s.deadline then clamp(math.ceil(s.deadline-now-0.000001),1,60) else 0
        if seconds~=lastSecond then
            ribbon[5]=if seconds<0 then both('请先开启模组','ENABLE MOD TO START')
                elseif seconds==0 then both('首次抬升开始','60s BOWLING  READY')
                else string.format('%ds BOWLING    %s %d    %s %d',seconds,both('分数','SCORE'),s.score,both('车辆','CARS'),s.unique)
            lastSecond=seconds
        end
        if seconds>0 and seconds<=10 then return draw(x,y,ribbon[5],1,0.77,0.25) end
        return draw(x,y,ribbon[5],0.37,1,0.87)
    end
    local function paint(now,w,h,level,status,preset,feedback,hits,lifts,combo,best,avg,peak,notice,flash)
        local width=min(516,w-16)
        local x=if s.position=='left' then 8 elseif s.position=='right' then w-width-8 else (w-width)*0.5
        local y=max(6,h*0.085)
        if s.redraw then
            rebuild(now,level,status,preset,feedback,hits,lifts,combo,best)
            s.redraw=false
        end
        if s.menu>0 then
            local extra=if s.challenge or s.resultsUntil>now then 24 else 0
            local rows=pageRows(s)
            local pitch=clamp(math.floor((h-y-66-extra)/#rows),17,24)
            panel(x,y,width,58+#rows*pitch+extra,1)
            if not draw(x+14,y+5,menuLines[0],1,0.77,0.24) then return end
            for i,row in ipairs(rows) do
                local py=y+30+(i-1)*pitch
                if s.menu==i and s.page<4 then rect(x+8,py-1,width-16,pitch-1,0.58,0.12,0.36,0.94,3) end
                if not draw(x+15,py,menuLines[i],0.96,0.97,1) then return end
                local value=if s.page>=4 then menuLines[-i] else menuNames[s[row[1]]]
                if not draw(x+width*0.59,py,value,0.40,1,0.84) then return end
            end
            local footer=y+31+#rows*pitch
            if s.challenge then
                if not drawChallenge(x+14,footer,now,status) then return end
            elseif s.resultsUntil>now then
                if not draw(x+14,footer,menuLines.finished,0.37,1,0.87) then return end
            end
            draw(x+14,footer+extra,menuLines.footer,1,0.79,0.36)
            return
        end
        if s.resultsUntil>now then
            local alpha=min(1,(s.resultsUntil-now)*3)
            panel(x,y,width,82,alpha)
            for i=1,3 do
                if not draw(x+15,y+7+(i-1)*23,resultLines[i],1,if i==1 then 0.78 else 0.95,if i==1 then 0.21 else 0.9,alpha) then return end
            end
            -- Keep a new free-roam reward visible below the previous round.
            y+=87
        elseif notice>0 and (not s.compact or status=='OFF') then
            local report=status=='OFF' and s.total>0
            local height=if report then 151 else 112
            if now>=timingAt or not lines[5] then
                local timing=if english then 'AVG %.3f ms   PEAK %.3f ms' else '平均 / AVG %.3f ms   峰值 / PEAK %.3f ms'
                lines[5]=if avg then string.format(timing,avg,peak) else 'AVG --  PEAK --'
                timingAt=now+0.25
            end
            panel(x,y,width,height,1)
            for i=1,5 do
                if not draw(x+14,y+5+(i-1)*19,lines[i],1,0.94,0.86) then return end
            end
            if report then
                if not draw(x+14,y+101,lines[7],1,0.78,0.25) then return end
                if not draw(x+14,y+120,lines[8],0.38,1,0.85) then return end
            else
                local pitch=(width-20)/MAX_LEVEL
                for i=1,MAX_LEVEL do
                    local lit=status=='ON' and i<=level
                    rect(x+12+(i-1)*pitch,y+101,pitch-4,5,if lit then 1 else 0.24,if lit then 0.69 else 0.26,0.22,1,2)
                end
            end
            y+=height+5
        elseif notice>0 or flash>0 or combo>0 then
            panel(x,y,width,27,1)
            if not draw(x+14,y+4,lines[6],0.92,0.96,1) then return end
            y+=32
        end
        if s.challenge then
            panel(x,y,width,28,1)
            if not drawChallenge(x+14,y+4,now,status) then return end
            y+=33
        end
        if s.event then
            local seconds=math.ceil(s.eventUntil-now)
            if eventSecond~=seconds then
                ribbon[6]=label(EVENTS[s.event])..'     '..seconds..'s'
                eventSecond=seconds
            end
            panel(x,y,width,27,1)
            if not draw(x+14,y+4,ribbon[6],1,0.79,0.31) then return end
            y+=32
        end
        if s.drive=='pass' and status=='ON' then
            local active=now<s.passUntil
            panel(x,y,width,32,1)
            local line=string.format('PASS   %d PTS   x%d    BEST %d',if active then s.passScore else 0,
                if active then min(5,s.passChain) else 1,s.career.run)
            if not draw(x+15,y+4,line,0.4,1,0.84) then return end
            if active then rect(x+7,y+28,(width-14)*(s.passUntil-now)/4,2,1,0.36,0.66,1,1) end
            y+=37
        end
        if not s.rewards then return end
        if s.badgeUntil>now then
            panel(x,y,width,28,1)
            if not draw(x+15,y+4,'+ '..both(s.badge[2],s.badge[3]),1,0.52,0.78) then return end
            y+=33
        end
        if s.expires>now then
            local left=s.expires-now
            local progress=clamp(left*0.5,0,1)
            local enter=clamp((2-left)*7,0,1)
            local a=min(1,0.55+enter,left*5)
            local py=y-5*(1-enter)^2
            local height=if s.compact then 31 else 52
            panel(x,py,width,height,a)
            if not draw(x+15,py+5,ribbon[1],1,0.79,0.25,a) then return end
            if not draw(x+width-84,py+5,ribbon[2],0.38,1,0.82,a) then return end
            if not s.compact and not draw(x+15,py+25,ribbon[3],0.94,0.96,1,a) then return end
            rect(x+7,py+height-3,max(1,(width-14)*progress),2,1,0.73,0.22,a,1)
        elseif s.bankUntil>now then
            local a=min(1,(s.bankUntil-now)*4)
            panel(x,y,width,28,a)
            draw(x+15,y+4,ribbon[4],0.42,1,0.86,a)
        end
    end
    return function(now,level,status,preset,feedback,hits,lifts,combo,best,avg,peak,notice,flash)
        local w,h=ui.viewport_size()
        if not w or w<100 or not h or h<80 then return end
        local wasEnglish=english
        paint(now,w,h,level,status,preset,feedback,hits,lifts,combo,best,avg,peak,notice,flash)
        if english and not wasEnglish then
            paint(now,w,h,level,status,preset,feedback,hits,lifts,combo,best,avg,peak,notice,flash)
        end
    end
end

function Plow.start(api, options): {[string]: any}
    local s=settings(api.storage,options or {})
    s.customKeys=s.keys.preset~=KEYS.preset or s.keys.backslash~=KEYS.backslash
    local render=makeHud(api.ui,s)
    local level = math.floor(clamp(tonumber(api.storage.get('level')) or DEFAULT_LEVEL, 0, MAX_LEVEL))
    local presetIndex = initialPreset(level, tonumber(api.storage.get('presetIndex')))
    local enabled = level > 0 and api.storage.get('enabled') ~= false
    local now, playTime, notice, flash, feedback = 0, 0, 2.5, 0, ''
    local hits, lifts, combo, maxCombo, lastHitAt = 0, 0, 0, 0, 0
    local sessionTotal, sessionSamples, sessionPeak = 0, 0, 0
    local clock = api.time and api.time.clock
    local budgetTotal, budgetSamples, scanScale = 0, 0, 1
    local peak, total, samples, slow = 0, 0, 0, 0
    local summary, reportAt = {sent=0, verified=0}, 4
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
        notice, flash, s.redraw = 2.5, 0, true
        if enabled then
            if not physics then build() end
        else
            resetDrive()
            if s.total>0 then notice=4 end
        end
        api.log(string.format('[TrafficPlow] switch=%s level=%d preset=%s',tostring(enabled),level,preset().id))
        api.storage.set('level', level)
        api.storage.set('enabled', enabled)
        api.storage.set('presetIndex', presetIndex)
    end
    local function changeSetting()
        if s.page>=4 then return end
        local row=pageRows(s)[s.menu]
        local key,choices=row[1],row[4]
        if key=='challenge' then
            if s.drive~='arcade' then
                resetDrive()
                s.drive='arcade'
                api.storage.set('drive',s.drive)
            end
            setChallenge(s,not s.challenge)
        else
            if choices then s[key]=choices[table.find(choices,s[key])%#choices+1]
            else s[key]=not s[key] end
            if key=='events' then s.event,s.nextEvent=nil,playTime end
            if key=='drive' then resetDrive() end
            api.storage.set(key,s[key])
        end
        s.redraw=true
    end
    local keys=s.keys
    local function pressed(k)
        return k~=0 and api.input.just_pressed(k)
    end
    local function controls()
        local down=api.input.is_down
        if down('ALT') then return end
        if down('CTRL') then
            if not down('SHIFT') and pressed(keys.backslash) then
                s.menu=if s.menu==0 then 1 else 0
                s.page,s.hornLeft=1,0
                s.redraw,notice=true,2.5
            elseif s.menu>0 and pressed(keys.preset) then
                s.page,s.menu,s.redraw=s.page%#PAGES+1,1,true
            end
            return
        end
        if down('SHIFT') then
            if s.menu>0 and pressed(keys.preset) then changeSetting() end
            return
        end
        if pressed(keys.backslash) or pressed(keys.toggle) then
            s.menu=0
            if level==0 then level,presetIndex,enabled=DEFAULT_LEVEL,1,true
            else enabled=not enabled end
        elseif s.menu>0 then
            if pressed(keys.preset) then s.menu=s.menu%#pageRows(s)+1; s.redraw=true end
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
    local function report()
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
        api.log('[TrafficPlow] '..table.concat(parts,', '))
        table.clear(summary)
        summary.sent, summary.verified, reportAt = 0, 0, now+8
    end
    build()
    api.on_tick(function(dt)
        local step = max(0, tonumber(dt) or 0.016)
        now += step
        controls()
        if notice > 0 then notice -= step end
        if flash > 0 then
            flash -= step
            if flash <= 0 then s.redraw = true end
        end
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
            s.event,s.menu=nil,0
            return
        end
        if not reason then return end
        if startTime then recordTime((clock()-startTime)*1000) end
        summary[reason] = (summary[reason] or 0)+1
        if reason == 'sent' then
            hits += 1
            flash, feedback, s.redraw = 0.65, 'SENT', true
            if hits<=3 then api.log('[TrafficPlow] impulse requested, level='..level) end
        end
        if reason=='pass' then
            passScore(s,playTime)
        elseif reason=='nudge' then
            flash,feedback,s.redraw=0.65,'MOVE',true
        end
        if result then
            summary[result] = (summary[result] or 0)+1
            flash, feedback, s.redraw = 0.85, if result=='verified' then 'LIFT' elseif result=='clear' then 'CLEAR' else 'CHECK', true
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
            if hits<=3 then api.log('[TrafficPlow] readback='..result) end
        end
        if now >= reportAt then report() end
    end)

    api.ui.on_hud(function()
        if s.menu==0 and notice<=0 and flash<=0 and combo==0 and not s.challenge and not s.event
            and (not enabled or s.drive~='pass')
            and s.resultsUntil<=playTime and (not s.rewards or (s.badgeUntil<=playTime and s.expires<=playTime and s.bankUntil<=playTime)) then return end
        local status=if not physics then 'ERROR' elseif enabled then 'ON' else 'OFF'
        local hint=if flash>0 then feedback elseif s.customKeys then '' else 'CTRL+\\'
        render(playTime,level,status,preset(),hint,hits,lifts,combo,maxCombo,
            if sessionSamples>0 then sessionTotal/sessionSamples else nil,sessionPeak,notice,flash)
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
    local function roadCar(car)
        -- The 1.0.2.1 correction table and the name map disagree on CAR/BUS.
        -- Use wheel contact and exclude known non-road categories instead.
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
    local cooldown, roadCache, nextCleanup, side = {}, {}, 0, 1
    local slot=buffer.create(64)
    local previous, timer, sampleAt = nil,nil,0
    local sample = {}
    local scanAt, cursor, probes = 0,0,0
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
                if now >= cached.untilTime then roadCache[h] = nil end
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
                if probes<6 then api.log('[TrafficPlow] intercept skipped: '..skip);probes+=1 end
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
