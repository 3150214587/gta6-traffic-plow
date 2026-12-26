-- 开路先锋 / Traffic Plow 0.3.1-alpha | VISE Luau | GTA VI 1.0.2.1, offline
-- [ / ] 调档，反斜杠或 F2 开关。3 档纸片，5 档狂暴。
local ok, plow = pcall(require, "traffic_plow_core")
if not ok then
    vise.log("[TrafficPlow] Cannot load scripts/lib/traffic_plow_core.luau: " .. tostring(plow))
    return
end
plow.start(vise)
