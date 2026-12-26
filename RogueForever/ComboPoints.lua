-- Rogue Forever - 连击点显示（目标姓名板）
-- 5 个 pip 始终占位（0 星为空，1~5 星点亮），跟着"当前目标"的姓名板走。
-- 位置：血条正下方（紧贴血条，间距 GAP）。怪物施法条也在血条下方同一块区域，
--       所以把施法条整体向下挪 CAST_SHIFT 让位——两者不重叠、不会被遮挡。
-- 连击点在 Forever 属于目标，所以连击点行是"目标的"：无目标/无姓名板时不显示。
local addonName, ns = ...

if RogueForeverDB.showCombo == nil then RogueForeverDB.showCombo = true end

local MAX = 5
local ROW_H = 6                  -- 连击点行高度
local GAP = 2                    -- 连击点行与血条之间的间距
local CAST_SHIFT = ROW_H + GAP   -- 施法条下移让位的距离

local row, currentPlate
-- 当前被我们下移过的施法条（换目标/无目标时恢复）
local shiftedCb, shiftedUf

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

local function FindCastBar(uf)
    if type(uf) ~= "table" then return nil end
    local c = rawget(uf, "CastBarsContainer")
    if type(c) == "table" then
        local cb = rawget(c, "castBar")
        if type(cb) == "table" then return cb end
    end
    local cb = rawget(uf, "castBar")
    if type(cb) == "table" then return cb end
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

-- 把施法条整体上下挪 dy（负数 = 往下）。
-- 不能读锚点：姓名板子区域是 restricted region，GetPoint 会报
--   "Can't measure restricted regions"（旧版实测踩过），所以用 AdjustPointsOffset
--   直接给现有锚点加偏移（不测量）。
-- 各样式 castBar 的锚点关系（Blizzard NamePlateCastingBarMixin:ApplyStyleAndAnchoring）：
--   * 默认样式（图标在条下方）：Icon 锚 CastBarsContainer，条锚 Icon 顶 → 条 + Icon 都要挪；
--   * spellNameInsideCastBar（Block/CastFocus）：Icon 锚在条上、跟条走 → 只挪条；
--   * Classic：Border 锚 CastBarsContainer 居中，Icon 锚 Border → 条 + Border。
local function MoveCastBar(cb, dy)
    if type(cb) ~= "table" then return end
    local opts = NamePlateSetupOptions
    local classic = type(opts) == "table" and opts.useClassicCastBar == true
    local nameInside = type(opts) == "table" and opts.spellNameInsideCastBar == true
    local function bump(obj)
        if type(obj) == "table" and type(obj.AdjustPointsOffset) == "function" then
            local ok, err = pcall(function() obj:AdjustPointsOffset(0, dy) end)
            if not ok then LogErr("MoveCastBar", err) end
        end
    end
    bump(cb)
    if classic then
        bump(cb.Border)
    elseif not nameInside then
        bump(cb.Icon)
    end
end

local function RestoreShiftedCastBar()
    if shiftedCb == nil then return end
    MoveCastBar(shiftedCb, CAST_SHIFT)
    shiftedCb, shiftedUf = nil, nil
end

-- 暴雪 NamePlateUnitFrameMixin:UpdateAnchors() 会 ClearAllPoints 重设锚点
-- （换目标复用同一块姓名板、改样式/大小 CVar、debuff padding 变化等）——我们挪过的
-- 施法条会被复位。给 UnitFrame 的 UpdateAnchors 挂 hook：
--   * 若这是当前目标的 UnitFrame → 重设后再把施法条挪下去；
--   * 否则（对象池把这块 UnitFrame 借给了别的姓名板）→ 锚点已重置，下移记录作废。
-- 每块 UnitFrame 只 hook 一次。UnitFrame 来自对象池、会换给别的 plate，
-- 所以这里不捕获 plate，而是每次比对 currentPlate.UnitFrame == self。
local function HookUnitFrame(uf)
    if type(uf) ~= "table" or uf._rfAnchorsHooked then return end
    uf._rfAnchorsHooked = true
    pcall(hooksecurefunc, uf, "UpdateAnchors", function(self)
        if shiftedUf == self then shiftedCb, shiftedUf = nil, nil end
        if currentPlate ~= nil and currentPlate.UnitFrame == self then
            local cb = FindCastBar(self)
            if cb then
                MoveCastBar(cb, -CAST_SHIFT)
                shiftedCb, shiftedUf = cb, self
            end
        end
    end)
end

local function LayoutRow(plate)
    local ok, res = pcall(function()
        local r = BuildRow()
        local uf = plate.UnitFrame
        local hp = FindHealthBar(uf)
        if not hp then
            LogErr("LayoutRow", "target plate health bar not found")
            return false
        end

        HookUnitFrame(uf)

        r:ClearAllPoints()
        pcall(function() r:SetParent(plate) end)
        pcall(function() r:SetFrameLevel(hp:GetFrameLevel() + 2) end)
        -- 放到血条正下方：行顶 = 血条底 - GAP
        r:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 0, -GAP)
        r:SetPoint("TOPRIGHT", hp, "BOTTOMRIGHT", 0, -GAP)
        r:SetHeight(ROW_H)

        -- 横向均分 5 个 pip
        local width = hp:GetWidth()
        if (issecretvalue and issecretvalue(width)) or type(width) ~= "number" or width <= 0 then
            width = 120
        end
        local pw = (width - (MAX - 1) * 2) / MAX
        for i, pip in ipairs(r.pips) do
            pip:ClearAllPoints()
            pip:SetPoint("TOPLEFT", r, "TOPLEFT", (i - 1) * (pw + 2), 0)
            pip:SetSize(math.max(2, pw), ROW_H)
        end

        -- 施法条整体下移，给连击点行让位（换 plate 时先恢复上一块的施法条）
        local cb = FindCastBar(uf)
        if cb then
            if shiftedCb ~= cb then
                RestoreShiftedCastBar()
                MoveCastBar(cb, -CAST_SHIFT)
                shiftedCb, shiftedUf = cb, uf
            end
        elseif shiftedCb ~= nil then
            RestoreShiftedCastBar()
        end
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
    local okCount, count = pcall(GetComboPoints, "player", "target")
    local countIsSecret = okCount and issecretvalue and issecretvalue(count)
    if not okCount or (not countIsSecret and type(count) ~= "number") then count = 0 end
    if not countIsSecret and count == lastCount then return end
    lastCount = nil
    local ok, err = pcall(ApplyCount, count)
    if not ok then
        LogErr("UpdateCount", err)
    elseif not countIsSecret then
        lastCount = count
    end
end

local function Detach()
    local ok, err = pcall(function()
        RestoreShiftedCastBar()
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
    if not ok or (issecretvalue and issecretvalue(same)) then return false end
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
    local function Describe(value)
        if issecretvalue and issecretvalue(value) then return "<secret>" end
        return tostring(value)
    end
    Say("|cff33ff99Rogue Forever probe|r")
    Say("loaded:", tostring(RogueForever_Loaded == true), " showCombo:", tostring(RogueForeverDB.showCombo))
    local ok, err = pcall(function()
        Say("target:", Describe(UnitName("target")), "exists:", Describe(UnitExists("target")))
        local okP, pErr = pcall(Place, true)
        Say("Place(true) ok:", tostring(okP), " err:", tostring(pErr))
        local plate, token = FindTargetPlate()
        Say("FindTargetPlate -> plate:", type(plate), "token:", tostring(token))
        if type(plate) == "table" then
            local uf = plate.UnitFrame
            Say("plate.UnitFrame:", type(uf))
            if type(uf) == "table" then
                local hp = FindHealthBar(uf)
                local cb = FindCastBar(uf)
                Say("  FindHealthBar:", type(hp), " FindCastBar:", type(cb))
                if hp then
                    local okW, w = pcall(function() return hp:GetWidth() end)
                    Say("  hp:GetWidth():", Describe(okW and w))
                end
            end
        end
        Say("row:", tostring(row ~= nil), " row shown:", Describe(row and row:IsShown()),
            " row visible:", Describe(row and row:IsVisible()),
            " currentPlate:", tostring(currentPlate ~= nil),
            " shiftedCastBar:", tostring(shiftedCb ~= nil),
            " inCombat:", tostring(InCombatLockdown()))
        if row then
            local okG, g = pcall(GetComboPoints, "player", "target")
            Say("  GetComboPoints:", tostring(okG), Describe(g),
                " isSecret:", tostring(issecretvalue and issecretvalue(g)))
            local p1 = row.pips and row.pips[1]
            if p1 then
                Say("  pip1 value:", Describe(p1:GetValue()), " width:", Describe(p1:GetWidth()))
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
