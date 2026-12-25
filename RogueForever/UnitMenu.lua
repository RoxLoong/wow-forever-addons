-- Rogue Forever - 目标姓名板右键菜单
-- 背景：我们把暴雪的 TargetFrame 藏了，挂在它身上的「右键目标 → 交易/组队/邀请…」菜单也没了。
-- 这里在「当前目标的姓名板」上盖一个透明安全按钮：
--   右键 = 暴雪的单位菜单（*type2 = "togglemenu"）
--   左键 = 选中该单位（*type1 = "target"）
--
-- 安全按钮的注意事项（WoW 的“保护代码”限制）：
--   * SetAttribute / RegisterForClicks 只能在脱战时做 → 登录时一次设好，永不改。
--   * Show/Hide 在战斗中对保护框体是受限的 → 我们**不 Hide/Show**，改为
--     “有目标：贴到目标姓名板 + alpha 1；无目标：移到屏幕外 + alpha 0”。
--     SetParent / SetPoint / SetAlpha / SetFrameLevel 在战斗中都是允许的。
local addonName, ns = ...

if RogueForeverDB.showUnitMenu == nil then RogueForeverDB.showUnitMenu = true end

local btn
local currentPlate

local function GetBtn()
    if not btn then
        btn = CreateFrame("Button", "RogueForeverUnitMenuButton", UIParent, "SecureUnitButtonTemplate")
        btn:SetAttribute("unit", "target")
        btn:SetAttribute("*type1", "target")       -- 左键：选中该单位
        btn:SetAttribute("*type2", "togglemenu")   -- 右键：暴雪单位菜单
        btn:RegisterForClicks("AnyUp")
        btn:EnableMouse(true)
        btn:SetAlpha(0)
        btn:SetPoint("CENTER", UIParent, "CENTER", 0, -10000)   -- 先放到屏幕外
        btn:SetSize(10, 10)
    end
    return btn
end

-- 没有目标时：按钮移到屏幕外（不 Hide——Hide 在战斗中受限）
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
f:SetScript("OnEvent", function(_, event)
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
    print("|cff33ff99Rogue Forever|r 姓名板右键菜单：" .. (RogueForeverDB.showUnitMenu and "开" or "关"))
end

function RogueForever_UnitMenuState()
    return RogueForeverDB.showUnitMenu, currentPlate ~= nil
end
