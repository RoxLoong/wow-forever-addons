-- Rogue Forever - 玩家 3D 模型右键菜单 + 悬停光标
-- 背景：藏掉 TargetFrame 后，「对友好玩家右键 → 交易/组队/邀请/密语/决斗…」的入口没了。
-- 做法：监听 GLOBAL_MOUSE_DOWN / GLOBAL_MOUSE_UP，在「世界里的 3D 模型」上右键
--       一个友好真实玩家（且不是拖动转镜头），就调用暴雪的 UnitPopup_OpenMenu 弹出单位菜单。
--
-- 悬停光标（鼠标悬浮在友好玩家 3D 模型上 → 变成可交互的齿轮光标 INTERACT_CURSOR）：
--   引擎规定：鼠标悬停 WorldFrame 时光标被引擎锁定，SetCursor 不生效（wiki: SetCursor）。
--   所以这里叠一个「只收鼠标移动、不收点击」的全屏透明层：
--       frame:SetMouseClickEnabled(false)  → 不挡点击（右键菜单、点怪、转镜头都照旧）
--       frame:SetMouseMotionEnabled(true)  → 鼠标焦点会落到这个层上，世界不再锁光标
--   鼠标焦点一变（OnEnter/OnLeave），就按 mouseover 是不是友好玩家来 SetCursor / ResetCursor。
--   层平时隐藏（既不吃鼠标，也零开销）；进战斗时临时收起（战斗里光标/悬停没意义，
--   也避免遮挡操作），脱战恢复。
--
-- 注意：
--   * 只处理「友好真实玩家」：怪/敌对目标不碰（右键怪 = 攻击，是引擎自己的行为）。
--   * 只在鼠标焦点是「世界」时弹菜单（GetMouseFoci 为空或 WorldFrame）→ 点 UI 不会误触发。
--   * 用按下→抬起的光标位移判断「点击 vs 拖动转镜头」。
--   * 战斗中不弹菜单。
--   * 光标正拿着物品/法术/金币（拾取、施法选目标）时不覆盖游戏自己的光标。
local addonName, ns = ...

-- 注意：文件加载时 SavedVariables 还没读进来（要到 ADDON_LOADED 才有），
-- 所以这里写的值会被覆盖；默认值在 Debug.lua 的 ADDON_LOADED 里统一补。
-- 运行时一律按 “不是 false 就算开” 来判断，避免读到 nil 时误当关闭。
local function Enabled() return RogueForeverDB.worldMenu ~= false end

if RogueForever_Log then RogueForever_Log("info", "WorldMenu.lua executing") end

local f                           -- 事件帧，在下面创建（前向声明，供悬停回调提前引用）
local hoverLayer                  -- 全屏透明层（前向声明：OverWorld 要用，后面创建）
local pendingDown = nil   -- { x, y, unit } 记录右键按下的位置
local DRAG_DIST = 0.012   -- 光标归一化坐标位移超过它算“拖动”，不弹菜单

local function Log(tag, msg)
    if RogueForever_Log then RogueForever_Log(tag, msg) end
end

-- 鼠标焦点是否在「世界」上（不是任何 UI 控件）
-- 注意：我们的透明悬停层显示时，鼠标焦点会落在悬停层上（GetMouseFoci[1] == hoverLayer），
-- 它只收鼠标移动、不吃点击 —— 对它来说「点下去的是世界」。所以悬停层也算世界。
local function OverWorld()
    if type(GetMouseFoci) ~= "function" then return false end
    local ok, foci = pcall(GetMouseFoci)
    if not ok or type(foci) ~= "table" then return false end
    local first = foci[1]
    return first == nil or first == WorldFrame or (hoverLayer ~= nil and first == hoverLayer)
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
-- 悬停光标：透明层（只收鼠标移动、不收点击）→ 鼠标焦点不再落 WorldFrame →
-- 引擎不再锁光标 → 我们就能 SetCursor("INTERACT_CURSOR")。
-- ---------------------------------------------------------------------------
local hoverCursorActive   -- 是否已把光标设成齿轮

-- 光标正拿着东西/正在选目标：这时让游戏自己画光标，不覆盖
local function HasBusyCursor()
    local ok1, item = pcall(function() return CursorHasItem and CursorHasItem() end)
    if ok1 and item == true then return true end
    local ok2, spell = pcall(function() return CursorHasSpell and CursorHasSpell() end)
    if ok2 and spell == true then return true end
    local ok3, money = pcall(function() return CursorHasMoney and CursorHasMoney() end)
    if ok3 and money == true then return true end
    local ok4, targeting = pcall(function() return SpellIsTargeting and SpellIsTargeting() end)
    if ok4 and targeting == true then return true end
    return false
end

local function SetInteractCursor()
    if hoverCursorActive then return end
    if type(SetCursor) ~= "function" then return end
    local ok, result = pcall(SetCursor, "INTERACT_CURSOR")
    if ok and result ~= false then
        hoverCursorActive = true
    end
end

local function ClearInteractCursor()
    if not hoverCursorActive then return end
    hoverCursorActive = false
    if type(ResetCursor) == "function" then pcall(ResetCursor) end
end

-- 这个单位是不是「悬停时要给齿轮光标」的友好玩家
local function IsHoverTarget(unit)
    local okE, exists = pcall(UnitExists, unit)
    if not okE or exists ~= true then return false end
    return IsFriendlyPlayerUnit(unit)
end

-- OnEnter / OnLeave：鼠标进出透明层
local function OnHoverEnter()
    if HasBusyCursor() then return end
    -- 进层那一刻 mouseover 可能还没更新：先看 mouseover，再直接看鼠标下的单位
    if IsHoverTarget("mouseover") then
        SetInteractCursor()
    end
end

local function OnHoverLeave()
    ClearInteractCursor()
end

-- 刷一下悬停状态（事件驱动：UPDATE_MOUSEOVER_UNIT 等）
local function RefreshHoverCursor()
    if not hoverLayer or not hoverLayer:IsShown() then
        ClearInteractCursor()
        return
    end
    if HasBusyCursor() then
        ClearInteractCursor()
        return
    end
    if IsHoverTarget("mouseover") then
        SetInteractCursor()
    else
        ClearInteractCursor()
    end
end

local function CreateHoverLayer()
    if hoverLayer then return hoverLayer end
    local layer = CreateFrame("Frame", nil, UIParent)
    layer:SetAllPoints(UIParent)
    layer:SetFrameStrata("BACKGROUND")
    layer:SetFrameLevel(0)
    -- 只收鼠标移动：不吃点击 → 右键菜单/点怪/转镜头全都不受影响
    if type(layer.SetMouseClickEnabled) == "function" then
        layer:SetMouseClickEnabled(false)
    else
        layer:EnableMouse(false)
    end
    if type(layer.SetMouseMotionEnabled) == "function" then
        layer:SetMouseMotionEnabled(true)
    else
        layer:EnableMouseMotion(true)
    end
    layer:SetScript("OnEnter", OnHoverEnter)
    layer:SetScript("OnLeave", OnHoverLeave)
    layer:Hide()
    hoverLayer = layer
    return layer
end

-- 悬停层该不该启用：开关开、不在战斗、在世界里（不在载入/过场）
local function ShouldHoverLayerShow()
    if not Enabled() then return false end
    if InCombatLockdown() then return false end
    return true
end

local function UpdateHoverLayer()
    local layer = CreateHoverLayer()
    local want = ShouldHoverLayerShow()
    if want and not layer:IsShown() then
        layer:Show()
        -- 鼠标可能已经停在玩家模型上：显示后补刷一次
        RefreshHoverCursor()
    elseif not want and layer:IsShown() then
        layer:Hide()
        ClearInteractCursor()
    end
end

-- ---------------------------------------------------------------------------
-- 清理旧版（eba8884）Soft Target 方案残留的 CVar。
-- 旧版把 SoftTargetFriend=3 / SoftTargetIconFriend=1 / SoftTargetLowPriorityIcons=1
-- 写进 config-cache.wtf（已落盘），并把这些键的原值存在 RogueForeverDB.softTargetBackup。
-- 旧代码删了这些 CVar 也不会自己回去 → 表现为"走路自动锁定玩家目标 + 头顶手指图标"。
-- 所以插件加载后（ADDON_LOADED，此时 SavedVariables 已读入）按备份把它们恢复掉。
-- ---------------------------------------------------------------------------
local LEGACY_SOFT_CVARS = { "SoftTargetFriend", "SoftTargetIconFriend", "SoftTargetLowPriorityIcons" }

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
        local ok, r = pcall(C_CVar.SetCVar, name, value)
        if ok then return r end
    end
    local ok2, r2 = pcall(SetCVar, name, value)
    return ok2 and r2
end

local function RestoreLegacySoftTargetCVars()
    local b = RogueForeverDB and RogueForeverDB.softTargetBackup
    if type(b) ~= "table" then return end
    local parts = {}
    for _, name in ipairs(LEGACY_SOFT_CVARS) do
        local want = b[name]
        if want ~= nil and want ~= "" then
            CvarSet(name, want)
            parts[#parts + 1] = name .. "=" .. tostring(want)
        end
    end
    RogueForeverDB.softTargetBackup = nil
    Log("info", "WorldMenu: restored legacy SoftTarget CVars: " .. table.concat(parts, " "))
end

-- 事件帧 = f（下面创建）
f = CreateFrame("Frame")
f:RegisterEvent("GLOBAL_MOUSE_DOWN")
f:RegisterEvent("GLOBAL_MOUSE_UP")
f:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, event, arg1)
    local ok, err
    if event == "GLOBAL_MOUSE_DOWN" then
        ok, err = pcall(OnMouseDown, _, arg1)
    elseif event == "GLOBAL_MOUSE_UP" then
        ok, err = pcall(OnMouseUp, _, arg1)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        ok, err = pcall(RefreshHoverCursor)
    elseif event == "ADDON_LOADED" then
        if arg1 == addonName then
            ok, err = pcall(RestoreLegacySoftTargetCVars)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        ok, err = pcall(function()
            ClearInteractCursor()
            UpdateHoverLayer()
        end)
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LOGIN" then
        ok, err = pcall(UpdateHoverLayer)
    end
    if not ok then Log("error", "WorldMenu event " .. tostring(event) .. ": " .. tostring(err)) end
end)

-- 对外
function RogueForever_ToggleWorldMenu()
    RogueForeverDB.worldMenu = not Enabled()
    if Enabled() then
        UpdateHoverLayer()
    else
        ClearInteractCursor()
        UpdateHoverLayer()
    end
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
    print("  hoverLayer:", tostring(hoverLayer ~= nil), " shown:", tostring(hoverLayer and hoverLayer:IsShown()),
        " cursorActive:", tostring(hoverCursorActive),
        " hasBusyCursor:", tostring(HasBusyCursor()))
    print("  UnitPopup_OpenMenu:", type(UnitPopup_OpenMenu), " InCombat:", tostring(InCombatLockdown()),
        " worldMenu:", tostring(RogueForeverDB.worldMenu), " enabled:", tostring(Enabled()))
end
