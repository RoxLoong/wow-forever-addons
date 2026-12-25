-- Rogue Forever - 连击点显示（目标姓名板）
-- 5 个 pip 始终占位（0 星为空，1~5 星点亮），跟着"当前目标"的姓名板走。
-- 位置：连击点放到血条「上方」（名字下面）——施法条在血条下方，互不干扰。
--       （定案见 rogue/README.md「六、连击点显示位置」）
-- 名字原来紧贴血条上方（名字底 = 血条顶 + 2），连击点行插在中间，所以把名字往上抬
-- 出连击点行的高度（ROWH + GAP）；不再需要下移施法条。
-- 连击点在 Forever 属于目标，所以连击点行是"目标的"：无目标/无姓名板时不显示。
local addonName, ns = ...

if RogueForeverDB.showCombo == nil then RogueForeverDB.showCombo = true end

local MAX = 5
local ROW_H = 6      -- 连击点行高度
local GAP = 2        -- 连击点行与血条之间的间距
local NAME_LIFT = ROW_H + GAP   -- 名字需要抬高多少

local row, currentPlate
-- 被我们抬过名字的姓名板：{ plate, name }（只抬当前目标那块；换目标恢复）
local liftedName, liftedPlate

-- 错误只打印一次（避免刷屏）；有错也不让游戏界面卡住；同时写入日志
local lastErr
local function LogErr(where, err)
    local msg = tostring(where) .. ": " .. tostring(err)
    if msg ~= lastErr then
        lastErr = msg
        if RogueForever_Log then
            RogueForever_Log("error", "ComboPoints " .. msg)
        else
            print("|cffff4040Rogue Forever 错误|r " .. msg)
        end
    end
end

local function FindHealthBar(uf)
    if type(uf) ~= "table" then return nil end
    local hp = rawget(uf, "healthBar") or rawget(uf, "healthbar")
    if type(hp) == "table" then return hp end
    local c = rawget(uf, "HealthBarsContainer")
    if type(c) == "table" then
        hp = rawget(c, "healthBar") or rawget(c, "healthbar")
        if type(hp) == "table" then return hp end
    end
    return nil
end

-- 姓名板上的名字 FontString（暴雪 NamePlateUnitFrameMixin 的 self.name）
local function FindName(uf)
    if type(uf) ~= "table" then return nil end
    local n = rawget(uf, "name")
    if type(n) == "table" then return n end
    return nil
end

local function BuildRow()
    if row then return row end
    -- 复用同名 frame（避免重复 CreateFrame 同名报错）
    local f = _G.RogueForeverComboRow or CreateFrame("Frame", "RogueForeverComboRow", UIParent)
    f:SetSize(120, ROW_H)
    f.pips = {}
    for i = 1, MAX do
        local pip = CreateFrame("StatusBar", nil, f)
        pip:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        pip:SetStatusBarColor(0.95, 0.78, 0.2, 1)
        pip:SetMinMaxValues(i - 1, i)   -- 第 i 个 pip 在连击点达到 i 时填满
        pip:SetValue(0)
        pip.bg = pip:CreateTexture(nil, "BACKGROUND")
        pip.bg:SetAllPoints()
        pip.bg:SetColorTexture(0.05, 0.05, 0.05, 0.85)
        f.pips[i] = pip
    end
    f:Hide()
    row = f
    return f
end

-- 名字是不是在血条上方（AboveHealthBar / CenteredAboveHealthBar）。
-- Modern / Block 这两种样式名字在血条里面（InsideHealthBar=1），不用抬（也不会和连击点重叠）。
local function NameAboveBar(uf)
    local opts = NamePlateSetupOptions
    if type(opts) ~= "table" then return true end
    local style = opts.unitNameAnchorStyle
    if style == nil then return true end
    return style ~= 1   -- NamePlateConstants.NAME_ANCHOR_STYLES.InsideHealthBar
end

local UnliftName   -- 前向声明（LiftName 里会用到）

-- 把名字往上抬 NAME_LIFT。
-- 注意：不能用 GetPoint/GetNumPoints 去读名字原来的锚点——姓名板的子区域在战斗中
--   属于「restricted region」，读锚点/测量会报 "Can't measure restricted regions"，
--   所以我们改用 AdjustPointsOffset(0, +NAME_LIFT) 直接给所有锚点加偏移（不测量）。
local function LiftName(plate, uf)
    local name = FindName(uf)
    if not name then return end
    if liftedName == name then return end   -- 已经抬过（同一个名字）
    if not NameAboveBar(uf) then
        -- 名字在血条里面（Modern/Block 样式）：不用抬，也不用让位
        if liftedName then UnliftName() end
        return
    end
    if liftedName then UnliftName() end     -- 换 plate 时先恢复上一块
    local ok = pcall(function() name:AdjustPointsOffset(0, NAME_LIFT) end)
    if not ok then
        -- 没有 AdjustPointsOffset 才退回读锚点改偏移（仅非战斗时可用）
        pcall(function()
            local n = name:GetNumPoints()
            local pts = {}
            for i = 1, n do
                local point, rel, relPoint, x, y = name:GetPoint(i)
                pts[i] = { point, rel, relPoint, x, y }
            end
            name:ClearAllPoints()
            for _, p in ipairs(pts) do
                name:SetPoint(p[1], p[2], p[3], p[4], (p[5] or 0) + NAME_LIFT)
            end
        end)
    end
    liftedName, liftedPlate = name, plate
end

UnliftName = function()
    local name = liftedName
    if not name then return end
    pcall(function() name:AdjustPointsOffset(0, -NAME_LIFT) end)
    liftedName, liftedPlate = nil, nil
end

-- 暴雪 NamePlateUnitFrameMixin:UpdateAnchors() 会 ClearAllPoints 重设名字锚点
-- （换目标复用同一块姓名板、改样式 CVar、仅名字模式切换时）——抬起会被重置掉。
-- 所以给 UnitFrame 的 UpdateAnchors 挂一个 hook：
--   * 若这是当前目标的 UnitFrame → UpdateAnchors 跑完后再把名字抬起来；
--   * 否则（对象池把这块 UnitFrame 借给了别的姓名板）→ 锚点已被重置，
--     旧的"已抬起"记录作废，不需要再做任何事。
-- 每块 UnitFrame 只 hook 一次。UnitFrame 来自对象池、会换给别的 plate，
-- 所以这里不捕获 plate，而是每次比对 currentPlate.UnitFrame == self。
local function HookUnitFrame(uf)
    if type(uf) ~= "table" or uf._rfAnchorsHooked then return end
    uf._rfAnchorsHooked = true
    pcall(hooksecurefunc, uf, "UpdateAnchors", function(self)
        local name = FindName(self)
        if liftedName == nil or name ~= liftedName then return end
        if currentPlate ~= nil and currentPlate.UnitFrame == self then
            pcall(function() name:AdjustPointsOffset(0, NAME_LIFT) end)
        else
            liftedName, liftedPlate = nil, nil
        end
    end)
end

local function LayoutRow(plate)
    local ok, res = pcall(function()
        local r = BuildRow()
        local uf = plate.UnitFrame
        local hp = FindHealthBar(uf)
        if not hp then return false end

        -- 换 plate 时，把上一块 plate 的名字先恢复
        if liftedPlate ~= nil and liftedPlate ~= plate then UnliftName() end
        HookUnitFrame(uf)
        -- 若名字已被暴雪重设过（锚点变了/又回到原位），作废"已抬起"记录，下面重新抬
        if liftedName ~= nil and liftedName ~= FindName(uf) then
            liftedName, liftedPlate = nil, nil
        end

        r:ClearAllPoints()
        pcall(function() r:SetParent(plate) end)
        pcall(function() r:SetFrameLevel(hp:GetFrameLevel() + 2) end)
        -- 放到血条上方：行底 = 血条顶 + GAP
        r:SetPoint("BOTTOMLEFT", hp, "TOPLEFT", 0, GAP)
        r:SetPoint("BOTTOMRIGHT", hp, "TOPRIGHT", 0, GAP)
        r:SetHeight(ROW_H)

        -- 横向均分 5 个 pip
        local width = hp:GetWidth()
        if type(width) ~= "number" or width <= 0 then width = 120 end
        local pw = (width - (MAX - 1) * 2) / MAX
        for i, pip in ipairs(r.pips) do
            pip:ClearAllPoints()
            pip:SetPoint("TOPLEFT", r, "TOPLEFT", (i - 1) * (pw + 2), 0)
            pip:SetSize(math.max(2, pw), ROW_H)
        end

        -- 名字上抬，给连击点行让位
        LiftName(plate, uf)
        return true
    end)
    if not ok then
        LogErr("LayoutRow", res)
        return false
    end
    return res
end

local lastCount   -- 上次写入的连击点值；相同就不重复 SetValue

local function ApplyCount(n)
    local pips = row.pips
    pips[1]:SetValue(n)
    pips[2]:SetValue(n)
    pips[3]:SetValue(n)
    pips[4]:SetValue(n)
    pips[5]:SetValue(n)
end

local function UpdateCount()
    if not row then return end
    local okG, v = pcall(GetComboPoints, "player", "target")
    local n = 0
    if okG and v ~= nil then n = v end
    if n == lastCount then return end   -- 值没变就不动 widget
    lastCount = n
    local ok, err = pcall(ApplyCount, n)
    if not ok then LogErr("UpdateCount", err) end
end

local function Detach()
    local ok, err = pcall(function()
        UnliftName()
        if row then
            row:Hide()
            row:ClearAllPoints()
            row:SetParent(UIParent)
        end
        currentPlate = nil
        lastCount = nil
    end)
    if not ok then LogErr("Detach", err) end
end

-- 判断某个姓名板单位是不是当前目标。UnitIsUnit 的结果可能是 secret，先判再比。
local function IsTargetUnit(unit)
    local ok, same = pcall(UnitIsUnit, unit, "target")
    if not ok or same == nil then return false end
    if issecretvalue and issecretvalue(same) then return false end
    return same == true
end

-- 当前已知的姓名板单位 token（来自 NAME_PLATE_UNIT_ADDED/REMOVED 事件）。
-- 这个客户端上 GetNamePlateForUnit("target") 时好时坏，所以优先用事件拿到的 token。
local knownUnits = {}

local function FindTargetPlate()
    local get = C_NamePlate and C_NamePlate.GetNamePlateForUnit
    if not get then return nil end

    for unit in pairs(knownUnits) do
        if IsTargetUnit(unit) then
            local ok, plate = pcall(get, unit)
            if ok and type(plate) == "table" then return plate, unit end
        end
    end

    for i = 1, 150 do
        local token = "nameplate" .. i
        if IsTargetUnit(token) then
            local ok, plate = pcall(get, token)
            if ok and type(plate) == "table" then
                knownUnits[token] = true
                return plate, token
            end
        end
    end

    local okT, direct = pcall(get, "target")
    if okT and type(direct) == "table" then return direct, "target" end
    return nil
end

local lastPlaceWhy
local function Place(force)
    if not RogueForeverDB.showCombo then
        if lastPlaceWhy ~= "combo-off" then lastPlaceWhy = "combo-off"; RogueForever_Log("debug", "CP place: combo off") end
        Detach()
        return
    end
    local plate = FindTargetPlate()
    if type(plate) ~= "table" then
        if lastPlaceWhy ~= "no-plate" then lastPlaceWhy = "no-plate"; RogueForever_Log("debug", "CP place: no target plate") end
        Detach()
        return
    end
    local r = BuildRow()
    if plate ~= currentPlate or force then
        currentPlate = plate
        if not LayoutRow(plate) then
            Detach()
            return
        end
        if lastPlaceWhy ~= "attached" then lastPlaceWhy = "attached"; RogueForever_Log("debug", "CP place: attached to " .. tostring(plate:GetName())) end
    end
    UpdateCount()
    if not r:IsShown() then pcall(r.Show, r) end
end

local function HandleEvent(event, arg1)
    if event == "NAME_PLATE_UNIT_ADDED" then
        if type(arg1) == "string" then knownUnits[arg1] = true end
        if IsTargetUnit(arg1) then Place(true) end
        return
    end
    if event == "NAME_PLATE_UNIT_REMOVED" then
        if type(arg1) == "string" then knownUnits[arg1] = nil end
        Place(true)
        return
    end
    if event == "UNIT_POWER_FREQUENT" then
        -- 能量/连击点变化很频繁：只更新数值，不重新布局
        if currentPlate then UpdateCount() end
        return
    end
    Place(true)
end

-- 事件
local f = CreateFrame("Frame")
f:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
f:RegisterEvent("COMBO_TARGET_CHANGED")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
f:SetScript("OnEvent", function(_, event, arg1)
    local ok, err = pcall(HandleEvent, event, arg1)
    if not ok then LogErr("event " .. tostring(event), err) end
end)

-- 对外：/rf combo 开关；供 StatusPanel 读取状态
function RogueForever_ToggleCombo()
    RogueForeverDB.showCombo = not RogueForeverDB.showCombo
    Place(true)
    print("|cff33ff99Rogue Forever|r 姓名板连击点：" .. (RogueForeverDB.showCombo and "开" or "关"))
end

function RogueForever_ComboState()
    return RogueForeverDB.showCombo, currentPlate ~= nil
end

-- 调试：/rf probe —— 逐段 pcall，任何一步出错都会把错误打出来
function RogueForever_Probe()
    local function Say(...) print(...) end
    Say("|cff33ff99Rogue Forever probe|r")
    Say("loaded:", tostring(RogueForever_Loaded == true), " showCombo:", tostring(RogueForeverDB.showCombo))
    local ok, err = pcall(function()
        Say("target:", tostring(UnitName("target")), "exists:", tostring(UnitExists("target")))
        local okP, pErr = pcall(Place, true)
        Say("Place(true) ok:", tostring(okP), " err:", tostring(pErr))
        local plate, token = FindTargetPlate()
        Say("FindTargetPlate -> plate:", type(plate), "token:", tostring(token))
        if type(plate) == "table" then
            local uf = plate.UnitFrame
            Say("plate.UnitFrame:", type(uf))
            if type(uf) == "table" then
                local hp = FindHealthBar(uf)
                local name = FindName(uf)
                Say("  FindHealthBar:", type(hp), " FindName:", type(name))
                if hp then
                    local okW, w = pcall(function() return hp:GetWidth() end)
                    Say("  hp:GetWidth():", tostring(okW and w))
                end
            end
        end
        Say("row:", tostring(row ~= nil), " row shown:", tostring(row and row:IsShown()),
            " currentPlate:", tostring(currentPlate ~= nil),
            " liftedName:", tostring(liftedName ~= nil),
            " inCombat:", tostring(InCombatLockdown()))
        if row then
            local okG, g = pcall(GetComboPoints, "player", "target")
            Say("  GetComboPoints:", tostring(okG), tostring(g),
                " isSecret:", tostring(issecretvalue and issecretvalue(g)))
            local p1 = row.pips and row.pips[1]
            if p1 then
                Say("  pip1 value:", tostring(p1:GetValue()), " width:", tostring(p1:GetWidth()))
            end
        end
    end)
    if not ok then Say("|cffff4040probe err:|r", tostring(err)) end
end

RogueForever_Loaded = true
if RogueForever_Log then RogueForever_Log("info", "ComboPoints loaded") end

-- 供调试/复用：当前目标姓名板 + 它的血条
RogueForever_FindTargetPlate = FindTargetPlate
RogueForever_FindHealthBar = FindHealthBar
