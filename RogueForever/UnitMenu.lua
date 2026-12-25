-- Rogue Forever - 友好玩家姓名板右键菜单
-- 背景：暴雪 TargetFrame 被藏了，挂它身上的「右键 → 交易/组队/邀请…」菜单也没了。
-- 结论：**只给友好可交互的真实玩家**挂右键菜单；战斗中禁止（防止右键打怪误点到玩家）。
--
-- 实现：在「当前目标的姓名板」上盖一个透明按钮（普通 Button，非 SecureUnitButtonTemplate）。
--   * 右键 → 打开暴雪单位菜单
--   * 左键 → 选中该单位
--   * 鼠标悬停 → 显示「可交互」光标（INTERACT_CURSOR）
--
-- 为什么不用 SecureUnitButtonTemplate + *type2="togglemenu"：
--   Forever(12.0 引擎) 的 SecureUnitButton_OnClick 会先查 C_ClickBindings.GetBindingType，
--   若该键没有 Click Binding 绑定，expectBinding 的 type 会被直接 return —— 右键毫无反应。
--   战斗外本来就不受保护代码限制，普通 Button 直接调 TargetFrame_OpenMenu 更可靠。
local addonName, ns = ...

if RogueForeverDB.showUnitMenu == nil then RogueForeverDB.showUnitMenu = true end
if RogueForever_Log then RogueForever_Log("info", "UnitMenu.lua executing") end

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

-- 打开暴雪的单位右键菜单，优先复用游戏自己的 TargetFrame_OpenMenu（它按单位类型选 which）。
local function OpenUnitMenu()
    RogueForever_Log("debug", "UnitMenu right-click: target=" .. tostring(UnitName("target")) ..
        " TargetFrame_OpenMenu=" .. type(TargetFrame_OpenMenu) ..
        " UnitPopup_OpenMenu=" .. type(UnitPopup_OpenMenu))
    if type(TargetFrame_OpenMenu) == "function" then
        local ok = pcall(TargetFrame_OpenMenu, btn)
        if ok then return end
    end
    if type(UnitPopup_OpenMenu) ~= "function" then return end
    local which = "PLAYER"
    if type(UnitInRaid) == "function" and UnitInRaid("target") then
        which = "RAID_PLAYER"
    elseif type(UnitInParty) == "function" and UnitInParty("target") then
        which = "PARTY"
    end
    pcall(UnitPopup_OpenMenu, which, { fromTargetFrame = true, ownerFrame = btn, unit = "target" })
end

-- 鼠标停在姓名板上时，把光标换成暴雪的「可交互」光标（跟移动到可交互 NPC 上时一样）。
local function OnEnter()
    if not currentPlate then return end
    RogueForever_Log("debug", "UnitMenu hover enter -> INTERACT_CURSOR")
    pcall(SetCursor, "INTERACT_CURSOR")
end

local function OnLeave()
    RogueForever_Log("debug", "UnitMenu hover leave -> reset cursor")
    if type(ResetCursor) == "function" then pcall(ResetCursor) end
end

local function GetBtn()
    if not btn then
        btn = CreateFrame("Button", "RogueForeverUnitMenuButton", UIParent)
        btn:RegisterForClicks("AnyUp")
        btn:EnableMouse(true)
        btn:SetScript("OnEnter", OnEnter)
        btn:SetScript("OnLeave", OnLeave)
        btn:SetScript("OnClick", function(_, button)
            if button == "RightButton" then
                OpenUnitMenu()
            elseif button == "LeftButton" then
                pcall(TargetUnit, "target")
            end
        end)
        btn:SetAlpha(0)
        btn:SetPoint("CENTER", UIParent, "CENTER", 0, -10000)   -- 先放到屏幕外
        btn:SetSize(10, 10)
    end
    return btn
end

GetBtn()

-- 没有要挂的目标时：按钮移到屏幕外
local function Park()
    if not btn then return end
    local ok, err = pcall(function()
        btn:ClearAllPoints()
        btn:SetParent(UIParent)
        btn:SetPoint("CENTER", UIParent, "CENTER", 0, -10000)
        btn:SetAlpha(0)
    end)
    if not ok then RogueForever_Log("error", "UnitMenu Park: " .. tostring(err)) end
    if currentPlate then RogueForever_Log("debug", "UnitMenu parked") end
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
        RogueForever_Log("debug", "UnitMenu attached to plate " .. tostring(plate:GetName()))
    else
        RogueForever_Log("error", "UnitMenu Attach: " .. tostring(err))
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
        RogueForever_Log("error", "UnitMenu event " .. tostring(event) .. ": " .. tostring(err))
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

-- 调试：/rf menudiag
function RogueForever_MenuDiag()
    print("|cff33ff99Rogue Forever menudiag|r")
    print("  TargetFrame_OpenMenu:", type(TargetFrame_OpenMenu), " UnitPopup_OpenMenu:", type(UnitPopup_OpenMenu))
    print("  friendlyPlayer:", tostring(IsFriendlyPlayer()), " inCombat:", tostring(InCombatLockdown()))
    print("  btn:", tostring(btn ~= nil), " shown:", tostring(btn and btn:IsShown()),
        " alpha:", tostring(btn and btn:GetAlpha()))
    if btn then
        print("  btn parent:", tostring(btn:GetParent() and btn:GetParent():GetName()),
            " mouse:", tostring(btn:IsMouseEnabled()), " visible:", tostring(btn:IsVisible()))
    end
    print("  currentPlate:", tostring(currentPlate ~= nil), " showUnitMenu:", tostring(RogueForeverDB.showUnitMenu))
    RogueForever_Log("info", "menudiag: TargetFrame_OpenMenu=" .. type(TargetFrame_OpenMenu) ..
        " friendlyPlayer=" .. tostring(IsFriendlyPlayer()) .. " inCombat=" .. tostring(InCombatLockdown()) ..
        " btn=" .. tostring(btn ~= nil) .. " plate=" .. tostring(currentPlate ~= nil))
end
