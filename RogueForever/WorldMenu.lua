-- Rogue Forever - 玩家 3D 模型右键菜单
-- 背景：藏掉 TargetFrame 后，「对友好玩家右键 → 交易/组队/邀请/密语/决斗…」的入口没了。
-- 做法：监听 GLOBAL_MOUSE_DOWN / GLOBAL_MOUSE_UP，在「世界里的 3D 模型」上右键
--       一个友好真实玩家（且不是拖动转镜头），就调用暴雪的 UnitPopup_OpenMenu 弹出单位菜单。
--
-- 注意：
--   * 只处理「友好真实玩家」：怪/敌对目标不碰（右键怪 = 攻击，是引擎自己的行为）。
--   * 只在鼠标焦点是「世界」时生效（GetMouseFoci 为空或 WorldFrame）→ 点 UI 不会误触发。
--   * 用按下→抬起的光标位移判断「点击 vs 拖动转镜头」。
--   * 战斗中不弹（在战斗中弹菜单没有意义，也避免干扰）。
--
-- 悬停提示走**官方 Soft Target（软目标）系统**（引擎自带，零 Lua 轮询）：
--   SoftTargetFriend = 3       任何输入方式都启用 soft friend 选择
--   SoftTargetIconFriend = 1   在 soft friend 头顶显示图标（图标即该单位的鼠标光标图像）
--   SoftTargetLowPriorityIcons = 1  普通指针这类低优先级图标也显示
-- 引擎 10 次/秒自己挑选“鼠标指着的友好单位”（softfriend）并画图标；不像 SetCursor 那样会被覆盖。
-- 开关时保存/恢复玩家原来的 CVar 值。
local addonName, ns = ...

-- 注意：文件加载时 SavedVariables 还没读进来（要到 ADDON_LOADED 才有），
-- 所以这里写的值会被覆盖；默认值在 Debug.lua 的 ADDON_LOADED 里统一补。
-- 运行时一律按 “不是 false 就算开” 来判断，避免读到 nil 时误当关闭。
local function Enabled() return RogueForeverDB.worldMenu ~= false end

if RogueForever_Log then RogueForever_Log("info", "WorldMenu.lua executing") end

local f                           -- 事件帧，在下面创建（前向声明，供悬停回调提前引用）
local pendingDown = nil   -- { x, y, unit } 记录右键按下的位置
local DRAG_DIST = 0.012   -- 光标归一化坐标位移超过它算“拖动”，不弹菜单

local function Log(tag, msg)
    if RogueForever_Log then RogueForever_Log(tag, msg) end
end

-- 鼠标焦点是否在「世界」上（不是任何 UI 控件）
local function OverWorld()
    if type(GetMouseFoci) ~= "function" then return false end
    local ok, foci = pcall(GetMouseFoci)
    if not ok or type(foci) ~= "table" then return false end
    local first = foci[1]
    return first == nil or first == WorldFrame
end

-- 判断鼠标指向的单位是不是「友好、真实玩家」
local function IsFriendlyPlayerUnit(unit)
    local ok1, isPlayer = pcall(UnitIsPlayer, unit)
    if not ok1 or isPlayer ~= true then return false end
    local ok2, isFriend = pcall(UnitIsFriend, "player", unit)
    if not ok2 or isFriend ~= true then return false end
    local ok3, canAttack = pcall(UnitCanAttack, "player", unit)
    if ok3 and canAttack == true then return false end
    local ok4, same = pcall(UnitIsUnit, unit, "player")
    if ok4 and same == true then return false end   -- 自己不算
    return true
end

-- 选 which：跟暴雪 TargetFrame_OpenMenu 同样的判断顺序
local function WhichFor(unit)
    local okR, inRaid = pcall(UnitInRaid, unit)
    if okR and inRaid then return "RAID_PLAYER" end
    local okP, inParty = pcall(UnitInParty, unit)
    if okP and inParty then return "PARTY" end
    local okC, coop = pcall(UnitCanCooperate, "player", unit)
    if okC and coop then return "PLAYER" end
    return nil   -- 敌对等 → 不处理
end

-- 打开某单位的暴雪单位菜单
local function OpenUnitMenu(unit)
    if type(UnitPopup_OpenMenu) ~= "function" then
        Log("error", "WorldMenu: UnitPopup_OpenMenu 不存在")
        return
    end
    local which = WhichFor(unit)
    if not which then return end
    local contextData = {
        unit = unit,
        name = UnitName(unit),
        ownerFrame = UIParent,
    }
    local ok, err = pcall(UnitPopup_OpenMenu, which, contextData)
    Log("info", "WorldMenu open: unit=" .. tostring(unit) .. " which=" .. tostring(which) ..
        " ok=" .. tostring(ok) .. (ok and "" or (" err=" .. tostring(err))))
end

local function CursorPos()
    local ok, x, y = pcall(GetCursorPosition)
    if ok and type(x) == "number" and type(y) == "number" then return x, y end
    return nil, nil
end

local function OnMouseDown(_, button)
    if button ~= "RightButton" then return end
    pendingDown = nil
    if not Enabled() then return end
    if InCombatLockdown() then return end
    -- 必须指向世界（不是 UI）
    if not OverWorld() then return end
    local unit = "mouseover"
    local okE, exists = pcall(UnitExists, unit)
    if not okE or exists ~= true then return end
    if not IsFriendlyPlayerUnit(unit) then return end
    local x, y = CursorPos()
    pendingDown = { x = x, y = y, unit = unit }
end

local function OnMouseUp(_, button)
    if button ~= "RightButton" then return end
    local down = pendingDown
    pendingDown = nil
    if not down then return end
    if InCombatLockdown() then return end
    if not Enabled() then return end
    -- 拖动转镜头：位移超过阈值就不算点击
    local x, y = CursorPos()
    if down.x and x and (math.abs(x - down.x) > DRAG_DIST or math.abs(y - down.y) > DRAG_DIST) then
        return
    end
    -- 抬起时仍指向同一个友好玩家（避免中途划走）
    local okE, exists = pcall(UnitExists, "mouseover")
    if not okE or exists ~= true then return end
    if not IsFriendlyPlayerUnit("mouseover") then return end
    if not OverWorld() then return end
    Log("debug", "WorldMenu up: triggering menu")
    OpenUnitMenu("mouseover")
end

-- ---------------------------------------------------------------------------
-- 官方 Soft Target 悬停提示：用 CVar 打开引擎自带的 soft friend 图标。
-- ---------------------------------------------------------------------------
local SOFT_CVARS = {
    { name = "SoftTargetFriend", value = "3" },
    { name = "SoftTargetIconFriend", value = "1" },
    { name = "SoftTargetLowPriorityIcons", value = "1" },
}

local function CvarGet(name)
    if C_CVar and C_CVar.GetCVar then
        local ok, v = pcall(C_CVar.GetCVar, name)
        if ok then return v end
    end
    local ok2, v2 = pcall(GetCVar, name)
    if ok2 then return v2 end
    return nil
end

local function CvarSet(name, value)
    if C_CVar and C_CVar.SetCVar then
        return pcall(C_CVar.SetCVar, name, value)
    end
    return pcall(SetCVar, name, value)
end

-- 开：记下玩家原值（只记一次）→ 设成官方推荐值
local function ApplyOfficialHover()
    if not Enabled() then return end
    RogueForeverDB.softTargetBackup = RogueForeverDB.softTargetBackup or {}
    for _, c in ipairs(SOFT_CVARS) do
        if RogueForeverDB.softTargetBackup[c.name] == nil then
            RogueForeverDB.softTargetBackup[c.name] = CvarGet(c.name) or ""
        end
        CvarSet(c.name, c.value)
    end
    Log("info", "official soft-target hover enabled: SoftTargetFriend=3 SoftTargetIconFriend=1 SoftTargetLowPriorityIcons=1")
end

-- 关：恢复玩家原值
local function RestoreOfficialHover()
    local b = RogueForeverDB.softTargetBackup
    if not b then return end
    for _, c in ipairs(SOFT_CVARS) do
        if b[c.name] ~= nil then CvarSet(c.name, b[c.name]) end
    end
    RogueForeverDB.softTargetBackup = nil
    Log("info", "official soft-target hover restored")
end

f = CreateFrame("Frame")
f:RegisterEvent("GLOBAL_MOUSE_DOWN")
f:RegisterEvent("GLOBAL_MOUSE_UP")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, event, arg1, arg2)
    local ok, err
    if event == "GLOBAL_MOUSE_DOWN" then
        ok, err = pcall(OnMouseDown, _, arg1)
    elseif event == "GLOBAL_MOUSE_UP" then
        ok, err = pcall(OnMouseUp, _, arg1)
    elseif event == "ADDON_LOADED" then
        if arg1 == addonName then
            ok, err = pcall(ApplyOfficialHover)
        end
    end
    if not ok then Log("error", "WorldMenu event " .. tostring(event) .. ": " .. tostring(err)) end
end)

-- 对外
function RogueForever_ToggleWorldMenu()
    RogueForeverDB.worldMenu = not Enabled()
    if Enabled() then ApplyOfficialHover() else RestoreOfficialHover() end
    print("|cff33ff99Rogue Forever|r 玩家 3D 模型右键菜单：" .. (Enabled() and "开" or "关"))
end

function RogueForever_WorldMenuState()
    return Enabled()
end

-- 调试：/rf worlddiag
function RogueForever_WorldDiag()
    local okE, exists = pcall(UnitExists, "mouseover")
    local okF, foci = pcall(function() return GetMouseFoci and GetMouseFoci() end)
    local first = okF and type(foci) == "table" and foci[1] or nil
    print("|cff33ff99Rogue Forever worlddiag|r")
    print("  UnitExists(mouseover):", tostring(exists), " name:", tostring(UnitName("mouseover")),
        " isPlayer:", tostring(UnitIsPlayer("mouseover")),
        " isFriend:", tostring(UnitIsFriend("player", "mouseover")),
        " canAttack:", tostring(UnitCanAttack("player", "mouseover")))
    print("  GetMouseFoci[1]:", tostring(first), " isWorld:", tostring(first == nil or first == WorldFrame))
    print("  UnitPopup_OpenMenu:", type(UnitPopup_OpenMenu), " InCombat:", tostring(InCombatLockdown()),
        " worldMenu:", tostring(RogueForeverDB.worldMenu), " enabled:", tostring(Enabled()))
    print("  soft CVars: SoftTargetFriend=" .. tostring(CvarGet("SoftTargetFriend")) ..
        " SoftTargetIconFriend=" .. tostring(CvarGet("SoftTargetIconFriend")) ..
        " SoftTargetLowPriorityIcons=" .. tostring(CvarGet("SoftTargetLowPriorityIcons")) ..
        " softfriend=" .. tostring(UnitName("softfriend")))
end
