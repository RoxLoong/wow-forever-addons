-- Rogue Forever - 友好玩家姓名板右键菜单
-- 背景：暴雪 TargetFrame 被藏了，挂它身上的「右键 → 交易/组队/邀请…」菜单也没了。
-- 结论：**只给友好可交互的真实玩家**挂右键菜单（怪不需要；敌对右键在模型上本来就是攻击）。
-- 做法：在「当前目标的姓名板」上盖一个透明安全按钮：
--   右键 = 暴雪单位菜单（*type2 = "togglemenu"）
--   左键 = 选中该单位（*type1 = "target"）
--
-- 安全按钮的注意事项（WoW 的“保护代码”限制）：
--   * SetAttribute / RegisterForClicks 只能在脱战时做 → 登录时一次设好，永不改。
--   * Show/Hide 在战斗中对保护框体受限 → 我们**不 Hide/Show**，改为
--     “挂上：贴到姓名板 + alpha 1；卸下：移到屏幕外 + alpha 0”。
--     SetParent / SetPoint / SetAlpha / SetFrameLevel 在战斗中都是允许的。
local addonName, ns = ...

if RogueForeverDB.showUnitMenu == nil then RogueForeverDB.showUnitMenu = true end

local btn
local currentPlate

-- 判断目标是不是「友好、真实玩家、可交互」：
--   UnitIsPlayer  真实玩家（非 NPC）
--   UnitIsFriend  友好
--   not UnitCanAttack  打不到（不是 PvP 敌对）
local function IsFriendlyPlayer()
    local ok1, isPlayer = pcall(UnitIsPlayer, "target")
    if not ok1 or isPlayer ~= true then return false end
    local ok2, isFriend = pcall(UnitIsFriend, "player", "target")
    if not ok2 or isFriend ~= true then return false end
    local ok3, canAttack = pcall(UnitCanAttack, "player", "target")
    if ok3 and canAttack == true then return false end   -- 敌对（PvP 可攻击）→ 不要菜单
    return true
end

-- 鼠标停在姓名板上时，把光标换成暴雪的「可交互」光标（跟移动到可交互 NPC 上时一样）。
-- 永服（Forever）里 SetCursor 认的是 token 形式（INTERACT_CURSOR 等）；战斗里不改光标。
local function OnEnter()
    if not currentPlate then return end
    if InCombatLockdown() then return end
    pcall(SetCursor, "INTERACT_CURSOR")
end

local function OnLeave()
    if InCombatLockdown() then return end
    if type(ResetCursor) == "function" then pcall(ResetCursor) end
end

local function GetBtn()
    if not btn then
        btn = CreateFrame("Button", "RogueForeverUnitMenuButton", UIParent, "SecureUnitButtonTemplate")
        btn:SetAttribute("unit", "target")
        btn:SetAttribute("*type1", "target")       -- 左键：选中该单位
        btn:SetAttribute("*type2", "togglemenu")   -- 右键：暴雪单位菜单
        btn:RegisterForClicks("AnyUp")
        btn:EnableMouse(true)
        btn:SetScript("OnEnter", OnEnter)
        btn:SetScript("OnLeave", OnLeave)
        btn:SetAlpha(0)
        btn:SetPoint("CENTER", UIParent, "CENTER", 0, -10000)   -- 先放到屏幕外
        btn:SetSize(10, 10)
    end
    return btn
end

-- 登录时（脱战）就把按钮和安全属性建好；战斗里才首次 Attach 也不会去动安全属性
GetBtn()

-- 没有要挂的目标时：按钮移到屏幕外（不 Hide——Hide 在战斗中受限）
local function Park()
    if not btn then return end
    local ok, err = pcall(function()
        btn:ClearAllPoints()
        btn:SetParent(UIParent)
        btn:SetPoint("CENTER", UIParent, "CENTER", 0, -10000)
        btn:SetAlpha(0)
    end)
    if not ok then print("|cffff4040Rogue Forever (UnitMenu) Park|r " .. tostring(err)) end
    currentPlate = nil
end

-- 把按钮盖到目标姓名板的血条 + 名字区域
local function Attach(plate)
    local b = GetBtn()
    local hp = RogueForever_FindHealthBar and RogueForever_FindHealthBar(plate.UnitFrame)
    if not hp then Park() return end
    local ok, err = pcall(function()
        b:ClearAllPoints()
        b:SetParent(plate)
        b:SetFrameLevel(hp:GetFrameLevel() + 10)
        -- 覆盖血条（往上带一点，把名字也包住：名字在血条上方）
        b:SetPoint("TOPLEFT", hp, "TOPLEFT", -6, 18)
        b:SetPoint("BOTTOMRIGHT", hp, "BOTTOMRIGHT", 6, -6)
        b:SetAlpha(1)
    end)
    if ok then
        currentPlate = plate
    else
        print("|cffff4040Rogue Forever (UnitMenu) Attach|r " .. tostring(err))
        Park()
    end
end

local function Place()
    if not RogueForeverDB.showUnitMenu then Park() return end
    -- 战斗中禁止：右键本来就是打怪，别因为鼠标划到玩家姓名板误弹菜单
    if InCombatLockdown() then Park() return end
    -- 只给「友好、真实玩家」挂右键菜单
    if not IsFriendlyPlayer() then Park() return end
    local finder = RogueForever_FindTargetPlate
    if not finder then return end
    local plate = finder()
    if type(plate) ~= "table" then Park() return end
    if plate ~= currentPlate then
        Attach(plate)
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
f:RegisterEvent("UNIT_FACTION")          -- 目标变友好/敌对时重算（如脱战/PvP 标志变化）
f:RegisterEvent("PLAYER_REGEN_DISABLED") -- 进战斗：立刻卸下（战斗中禁止）
f:RegisterEvent("PLAYER_REGEN_ENABLED")  -- 脱战：重新判定/挂上
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        Park()
        return
    end
    local ok, err = pcall(Place)
    if not ok then
        print("|cffff4040Rogue Forever (UnitMenu) 错误|r " .. tostring(err))
    end
    -- 游戏在它自己的 NAME_PLATE_UNIT_ADDED 处理里才把 frame 交给 plate（可能排在我们之后），
    -- 所以补一次下一帧的重算。
    if event == "NAME_PLATE_UNIT_ADDED" then
        C_Timer.After(0, function() pcall(Place) end)
    end
end)

-- 对外
function RogueForever_ToggleUnitMenu()
    RogueForeverDB.showUnitMenu = not RogueForeverDB.showUnitMenu
    Place()
    print("|cff33ff99Rogue Forever|r 友好玩家姓名板右键菜单：" .. (RogueForeverDB.showUnitMenu and "开" or "关"))
end

function RogueForever_UnitMenuState()
    return RogueForeverDB.showUnitMenu, currentPlate ~= nil
end

