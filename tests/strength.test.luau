-- Runs in vise-mod-test. Input and storage belong to the SDK's temporary game.
local T = require("vise_test")
local function tap(key)
    T.press(key)
    T.wait(50)
end

local function expectStrength(level, enabled, index)
    local saved, exists = T.storage_read("traffic_plow")
    T.equal(exists, true)
    T.equal(saved.level, level)
    T.equal(saved.enabled, enabled)
    T.equal(saved.presetIndex, index)
end

T.test("fresh install and preset cycle", function()
    T.logged("ready; enabled=true level=3 preset=paper mode=classic")
    tap("F3")
    expectStrength(6, true, 2)
    tap("F3")
    expectStrength(10, true, 3)
    tap("F3")
    expectStrength(3, true, 1)
end)

T.test("manual strength crosses five, caps at ten and disables at zero", function()
    for level = 4, 11 do
        tap("RBRACKET")
        expectStrength(math.min(level, 10), true, 0)
    end
    for level = 9, 0, -1 do
        tap("LBRACKET")
        expectStrength(level, level > 0, 0)
    end
    tap("F2")
    expectStrength(3, true, 1)
end)

T.test("menu keys edit the launch style without changing strength", function()
    T.hold("CTRL")
    tap("BACKSLASH")
    T.release("CTRL")
    tap("NUMPAD6")
    tap("RBRACKET")
    tap("NUMPAD0")
    local saved = T.storage_read("traffic_plow")
    T.equal(saved.mode, "rocket")
    -- A fresh install may have no stored level until the first manual change.
    T.equal(saved.level or 3, 3)
    tap("RBRACKET")
    expectStrength(4, true, 0)
end)
