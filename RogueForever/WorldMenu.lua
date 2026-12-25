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
-- 悬停光标：鼠标指到「友好真实玩家」的 3D 模型上时，把光标换成暴雪的「可交互」光标
-- （跟指到可交互 NPC 上时一样，INTERACT_CURSOR）；移开/进战斗/关掉开关时恢复。
--
-- 游戏引擎会在鼠标移动时把光标重置回默认的「手」，所以只在 UPDATE_MOUSEOVER_UNIT 里
-- SetCursor 一次会被立刻覆盖（表现是“闪一下又变回去”）。
-- 这里改为：悬停期间用 OnUpdate 每 0.05s 重新 SetCursor；**不悬停时不挂 OnUpdate**
-- （没有悬停就没有每帧回调，零开销）。
-- 若光标正拿着物品/法术/金币（拾取、拖拽、目标选择中），不覆盖游戏自己的光标。
-- ---------------------------------------------------------------------------
local hoverCursorSet = false
local hoverOnUpdate = false
local hoverTick = 0

local function HasBusyCursor()
    local ok, v = pcall(CursorHasItem)
    if ok and v == true then return true end
    ok, v = pcall(CursorHasSpell)
    if ok and v == true then return true end
    ok, v = pcall(CursorHasMoney)
    if ok and v == true then return true end
    ok, v = pcall(SpellIsTargeting)
    if ok and v == true then return true end
    return false
end

local function SetInteractCursor()
    if type(SetCursor) ~= "function" then return end
    local ok = pcall(SetCursor, "INTERACT_CURSOR")
    if ok then hoverCursorSet = true end
end

local function ClearInteractCursor()
    if not hoverCursorSet then return end
    hoverCursorSet = false
    if type(ResetCursor) == "function" then pcall(ResetCursor) end
end

local function WantsHoverCursor()
    if not Enabled() then return false end
    if InCombatLockdown() then return false end
    if not OverWorld() then return false end
    local okE, exists = pcall(UnitExists, "mouseover")
    if not okE or exists ~= true then return false end
    return IsFriendlyPlayerUnit("mouseover")
end

-- 每帧回调（只在悬停期间挂）
local function TickHoverCursor(_, dt)
    hoverTick = hoverTick + dt
    if hoverTick < 0.05 then return end
    hoverTick = 0
    local want = WantsHoverCursor()
    if want then
        if not HasBusyCursor() then SetInteractCursor() else hoverCursorSet = false end
    else
        -- 不再悬停：清光标 + 摘掉 OnUpdate
        if hoverCursorSet then ClearInteractCursor() end
        if hoverOnUpdate then
            hoverOnUpdate = false
            f:SetScript("OnUpdate", nil)
        end
    end
end

local function StartHoverOnUpdate()
    if hoverOnUpdate then return end
    hoverOnUpdate = true
    hoverTick = 0
    f:SetScript("OnUpdate", TickHoverCursor)
end

local function StopHoverOnUpdate()
    if not hoverOnUpdate then return end
    hoverOnUpdate = false
    hoverTick = 0
    f:SetScript("OnUpdate", nil)
end

-- 事件来时立即尝试一次（不用等下一帧）
local function ApplyHoverCursor()
    hoverTick = 0
    local want = WantsHoverCursor()
    if want then
        if not HasBusyCursor() then SetInteractCursor() else hoverCursorSet = false end
        StartHoverOnUpdate()
    else
        if hoverCursorSet then ClearInteractCursor() end
        StopHoverOnUpdate()
    end
end

f = CreateFrame("Frame")
f:RegisterEvent("GLOBAL_MOUSE_DOWN")
f:RegisterEvent("GLOBAL_MOUSE_UP")
f:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event, button)
    local ok, err
    if event == "GLOBAL_MOUSE_DOWN" then
        ok, err = pcall(OnMouseDown, _, button)
    elseif event == "GLOBAL_MOUSE_UP" then
        ok, err = pcall(OnMouseUp, _, button)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        ok, err = pcall(ApplyHoverCursor)
    elseif event == "PLAYER_REGEN_DISABLED" then
        ok, err = pcall(ClearInteractCursor); if ok then ok, err = pcall(StopHoverOnUpdate) end
    else -- PLAYER_REGEN_ENABLED
        ok, err = pcall(ApplyHoverCursor)
    end
    if not ok then Log("error", "WorldMenu event " .. tostring(event) .. ": " .. tostring(err)) end
end)

-- 对外
function RogueForever_ToggleWorldMenu()
    RogueForeverDB.worldMenu = not Enabled()
    if not Enabled() then ClearInteractCursor() else ApplyHoverCursor() end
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
end
