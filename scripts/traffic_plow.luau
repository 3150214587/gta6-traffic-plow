-- 开路先锋 / Traffic Plow 0.1.1-alpha | VISE Luau | GTA VI 1.0.2.1, offline
-- [ / ] 调档，反斜杠开关。仅对前方 NPC 车辆施加一次速度变化。
local ok, plow = pcall(require, "traffic_plow_core")
if not ok then
    vise.log("[TrafficPlow] Cannot load scripts/lib/traffic_plow_core.luau: " .. tostring(plow))
    return
end
plow.start(vise)
