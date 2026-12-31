-- 开路先锋 / Traffic Plow | VISE Luau | GTA VI 1.0.2.1, offline
-- [ / ] 调整 0–10 档，反斜杠或 F2 开关。F3 循环切换纸片 3、推土机 6、狂暴 10。
-- 小键盘 0 或 Ctrl + 反斜杠打开/收起设置。切换总开关时保留设置面板。
-- Windows virtual keys. Set lower and raise to 0 if the launcher uses [ ] for aiming.
-- Ctrl+F3 翻页。鸣笛键跟随本地键盘映射 N，可改成自己的喇叭键或 0 禁用。
-- 菜单内小键盘 8/2 选行，4/6 更改，7/9 翻页，5 确认，0 收起。默认跟随游戏语言。
-- Keep both lib modules and hud.png. Numpad 0 or Ctrl+\ toggles settings.
local version = '0.6.4-alpha'
local options = {
    keys = {toggle=0x71, backslash=0xDC, menu=0x60, preset=0x72, lower=0xDB, raise=0xDD, horn=0x4E},
}
local ok, plow = pcall(require, "traffic_plow_core")
if not ok then
    vise.log("[TrafficPlow] Cannot load scripts/lib/traffic_plow_core.luau: " .. tostring(plow))
    return
end
-- An older core can have different controls or write to the player's car.
if type(plow)~='table' or plow.VERSION~=version or type(plow.start)~='function' then
    vise.log('[TrafficPlow] Core version mismatch. Install the complete scripts folder from '..version)
    return
end
if vise.ui.canvas_create then
    local loaded, font = pcall(require, "traffic_plow_font")
    if loaded and type(font)=='table' and font.version==version then
        options.font=font
    else
        vise.log('[TrafficPlow] Font module missing or outdated. Using hud.png.')
    end
end
plow.start(vise, options)
