-- Rogue Forever - 玩家 3D 模型右键菜单
-- 背景：藏掉 TargetFrame 后，「对友好玩家右键 → 交易/组队/邀请/密语/决斗…」的入口没了。
-- 做法：监听 GLOBAL_MOUSE_DOWN / GLOBAL_MOUSE_UP，在「世界里的 3D 模型」上右键
--       一个友好真实玩家（且不是拖动转镜头），就调用暴雪的 UnitPopup_OpenMenu 弹出单位菜单。
--
-- 注意：
--   * 只处理「友好真实玩家」：怪/敌对目标不碰（右键怪 = 攻击，是引擎自己的行为）。
--   * 只在鼠标焦点是「世界」时弹菜单（GetMouseFoci 为空或 WorldFrame）→ 点 UI 不会误触发。
--   * 用按下→抬起的光标位移判断「点击 vs 拖动转镜头」。
--   * 战斗中不弹（在战斗中弹菜单没有意义，也避免干扰）。
--   * 悬停齿轮光标（见下）：用 OnUpdate **每帧**重申 SetCursor("INTERACT_CURSOR") ——
--     引擎每帧都会把世界上的光标写回它自己的（Point），所以每帧重设才会“粘住”。
--     （The game sets its own cursor back whenever it changes it, so this sets it again
--       each frame —— LairWatch Cursor.lua 在 Forever 同类客户端上验证过。）
--     **不要**叠全屏透明 mouse-motion 层：那会抢走鼠标移动焦点，导致视角不能拖、左右键失灵。
--
-- 另外：清理旧版（eba8884）Soft Target 方案残留的 CVar —— 见 RestoreLegacySoftTargetCVars。
local addonName, ns = ...

-- 注意：文件加载时 SavedVariables 还没读进来（要到 ADDON_LOADED 才有），
-- 所以这里写的值会被覆盖；默认值在 Debug.lua 的 ADDON_LOADED 里统一补。
-- 运行时一律按 “不是 false 就算开” 来判断，避免读到 nil 时误当关闭。
local function Enabled() return RogueForeverDB.worldMenu ~= false end

if RogueForever_Log then RogueForever_Log("info", "WorldMenu.lua executing") end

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
-- 悬停齿轮光标：鼠标指到「友好真实玩家」的 3D 模型上 → 光标变成可交互的齿轮
-- （INTERACT_CURSOR，跟指到可交互 NPC 一样的图标）；移开/进战斗/关开关时恢复。
--
-- 关键：引擎在鼠标悬停世界时，**每帧**都会把光标写回它自己的默认（普通指针），
-- 所以只在 UPDATE_MOUSEOVER_UNIT 里 SetCursor 一次会被立刻覆盖 —— 必须每帧重申
-- （LairWatch Cursor.lua 在 Forever 同类客户端上验证过；SurvivorUI 也每帧调）。
-- 注意：**不要**用全屏透明 mouse-motion 层去绕“锁光标”：那会抢走鼠标移动焦点，
-- 导致视角不能拖、左右键失灵（实测过，已回滚）。
-- ---------------------------------------------------------------------------
local hoverActive = false   -- 上一帧我们有没有把光标设成齿轮（离开时要复位）

local function HasBusyCursor()
    if type(CursorHasItem) == "function" then
        local ok, v = pcall(CursorHasItem)
        if ok and v == true then return true end
    end
    if type(CursorHasSpell) == "function" then
        local ok, v = pcall(CursorHasSpell)
        if ok and v == true then return true end
    end
    if type(CursorHasMoney) == "function" then
        local ok, v = pcall(CursorHasMoney)
        if ok and v == true then return true end
    end
    if type(SpellIsTargeting) == "function" then
        local ok, v = pcall(SpellIsTargeting)
        if ok and v == true then return true end
    end
    return false
end

-- 现在该不该把光标设成齿轮
local function WantsHoverCursor()
    if not Enabled() then return false end
    if InCombatLockdown() then return false end
    local okE, exists = pcall(UnitExists, "mouseover")
    if not okE or exists ~= true then return false end
    if not IsFriendlyPlayerUnit("mouseover") then return false end
    if not OverWorld() then return false end
    if type(IsMouselooking) == "function" then
        local okL, looking = pcall(IsMouselooking)
        if okL and looking == true then return false end   -- 转镜头时光标本来就隐藏
    end
    if HasBusyCursor() then return false end   -- 拿着物品/法术/金币、正在选目标：让游戏自己画
    return true
end

local hoverErrLogged = false

local function TickHoverCursor()
    -- 整个判断包一层 pcall：战斗中单位信息可能是 secret 值，比较时可能报错 → 当“不需要”处理
    local okW, want = pcall(WantsHoverCursor)
    if okW and want then
        if type(SetCursor) == "function" then
            local ok, err = pcall(SetCursor, "INTERACT_CURSOR")
            if not ok and not hoverErrLogged then
                hoverErrLogged = true
                Log("error", "WorldMenu SetCursor: " .. tostring(err))
            end
        end
        hoverActive = true
    elseif hoverActive then
        hoverActive = false
        if type(ResetCursor) == "function" then pcall(ResetCursor) end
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

-- 旧版（eba8884）遗留在角色级 config-cache.wtf 的 SoftTargetFriend=3：
-- 那个键会盖掉账号级的 0，所以光恢复账号级不够。这里在加载后无条件把
-- SoftTargetFriend 拉回 0（= 默认值 off）。只有两种情况下不做：
--   * 玩家自己把 SoftTargetFriend 设成了 1/2/3（原版功能，我们不动）；
--   * 我们已经写过一次（本次会话后来玩家又改，也不抢）。
local softTargetFriendFixed = false

local function FixResidualSoftTarget()
    if softTargetFriendFixed then return end
    softTargetFriendFixed = true
    if CvarGet("SoftTargetFriend") == "3" then
        CvarSet("SoftTargetFriend", "0")
        Log("info", "WorldMenu: reset residual SoftTargetFriend=3 -> 0 (legacy SoftTarget scheme leftover)")
    end
end

-- 事件帧
local f = CreateFrame("Frame")
f:RegisterEvent("GLOBAL_MOUSE_DOWN")
f:RegisterEvent("GLOBAL_MOUSE_UP")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, event, arg1)
    local ok, err
    if event == "GLOBAL_MOUSE_DOWN" then
        ok, err = pcall(OnMouseDown, _, arg1)
    elseif event == "GLOBAL_MOUSE_UP" then
        ok, err = pcall(OnMouseUp, _, arg1)
    elseif event == "ADDON_LOADED" then
        if arg1 == addonName then
            ok, err = pcall(function()
                RestoreLegacySoftTargetCVars()
                FixResidualSoftTarget()
            end)
        else
            return   -- 别的插件的 ADDON_LOADED：不处理，直接返回（避免误报 error）
        end
    end
    if not ok then Log("error", "WorldMenu event " .. tostring(event) .. ": " .. tostring(err)) end
end)

-- 每帧重申悬停齿轮光标（见上：引擎每帧都会把世界上的光标写回默认）
-- 注意：不用 EnableMouse / 透明层 —— 这里只 SetCursor，不碰鼠标焦点/点击/移动。
f:SetScript("OnUpdate", function()
    local ok, err = pcall(TickHoverCursor)
    if not ok then
        if not hoverErrLogged then
            hoverErrLogged = true
            Log("error", "WorldMenu OnUpdate: " .. tostring(err))
        end
    end
end)

-- 对外
function RogueForever_ToggleWorldMenu()
    RogueForeverDB.worldMenu = not Enabled()
    if not Enabled() and hoverActive then
        hoverActive = false
        if type(ResetCursor) == "function" then pcall(ResetCursor) end
    end
    print("|cff33ff99Rogue Forever|r 玩家 3D 模型悬停光标/右键菜单：" .. (Enabled() and "开" or "关"))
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
    print("  hoverActive:", tostring(hoverActive), " wantsHover:", tostring(WantsHoverCursor()),
        " busyCursor:", tostring(HasBusyCursor()))
    print("  UnitPopup_OpenMenu:", type(UnitPopup_OpenMenu), " InCombat:", tostring(InCombatLockdown()),
        " worldMenu:", tostring(RogueForeverDB.worldMenu), " enabled:", tostring(Enabled()))
end
