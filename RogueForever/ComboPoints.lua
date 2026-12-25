-- Rogue Forever - 连击点显示（目标姓名板）
-- 5 个 pip 始终占位（0 星为空，1~5 星点亮），跟着"当前目标"的姓名板走。
-- 位置：连击点占「施法条原来的位置」（血条正下方），施法条整体下移让位。
-- 连击点在 Forever 属于目标，所以连击点行是"目标的"：无目标/无姓名板时不显示。
local addonName, ns = ...

if RogueForeverDB.showCombo == nil then RogueForeverDB.showCombo = true end

local MAX = 5
local ROW_H = 6      -- 连击点行高度
local GAP = 3        -- 与血条之间的间距

local row, currentPlate
local attachedCastBar, savedCast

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
    local cb = rawget(uf, "castBar")
    if type(cb) == "table" then return cb end
    local c = rawget(uf, "CastBarsContainer")
    if type(c) == "table" then
        cb = rawget(c, "castBar")
        if type(cb) == "table" then return cb end
    end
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

local function SaveCastBar(cb)
    if type(cb) ~= "table" or type(cb.GetNumPoints) ~= "function" then return nil end
    local n = cb:GetNumPoints()
    local pts = {}
    for i = 1, n do
        local point, rel, relPoint, x, y = cb:GetPoint(i)
        pts[i] = { point, rel, relPoint, x, y }
    end
    return { cb = cb, pts = pts }
end

local function RestoreCastBar()
    if not savedCast then return end
    local cb = savedCast.cb
    pcall(function()
        cb:ClearAllPoints()
        for _, p in ipairs(savedCast.pts) do
            cb:SetPoint(p[1], p[2], p[3], p[4], p[5])
        end
    end)
    savedCast = nil
    attachedCastBar = nil
end

-- 把施法条往下让出连击点行的位置（把它的 y 偏移减去 shift）
local function ShiftCastBar(cb, shift)
    if type(cb) ~= "table" or type(cb.GetNumPoints) ~= "function" then return end
    savedCast = SaveCastBar(cb)
    if not savedCast then return end
    attachedCastBar = cb
    pcall(function()
        cb:ClearAllPoints()
        for _, p in ipairs(savedCast.pts) do
            local point, rel, relPoint, x, y = p[1], p[2], p[3], p[4], (p[5] or 0) - shift
            cb:SetPoint(point, rel, relPoint, x, y)
        end
    end)
end

local function LayoutRow(plate)
    local ok, res = pcall(function()
        local r = BuildRow()
        local uf = plate.UnitFrame
        local hp = FindHealthBar(uf)
        if not hp then return false end

        -- 先恢复上一块 plate 上被下移过的施法条
        if attachedCastBar ~= nil then RestoreCastBar() end
        local cb = FindCastBar(uf)

        -- 连击点放在"施法条原来的位置"：量一下血条底到施法条顶的原始间距
        -- （战斗中坐标可能是 secret 值，不能比较/算术；那就退回默认间距）
        local offset = GAP
        if cb then
            local okGeo, hpBottom, cbTop = pcall(function() return hp:GetBottom(), cb:GetTop() end)
            if okGeo and type(hpBottom) == "number" and type(cbTop) == "number"
                and not (issecretvalue and (issecretvalue(hpBottom) or issecretvalue(cbTop))) then
                local d = hpBottom - cbTop
                if d >= 0 and d < 40 then offset = d end
            end
        end

        r:ClearAllPoints()
        pcall(function() r:SetParent(plate) end)
        pcall(function() r:SetFrameLevel(hp:GetFrameLevel() + 2) end)
        r:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 0, -offset)
        r:SetPoint("TOPRIGHT", hp, "BOTTOMRIGHT", 0, -offset)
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

        -- 施法条下移：正好让出连击点行 + 行间距（战斗中不能动受保护框体，跳过）
        if cb and not InCombatLockdown() then
            ShiftCastBar(cb, ROW_H + GAP)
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
        if attachedCastBar ~= nil then RestoreCastBar() end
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
                local cb = FindCastBar(uf)
                Say("  FindHealthBar:", type(hp), " FindCastBar:", type(cb))
                if hp then
                    local okW, w = pcall(function() return hp:GetWidth() end)
                    Say("  hp:GetWidth():", tostring(okW and w))
                end
            end
        end
        Say("row:", tostring(row ~= nil), " row shown:", tostring(row and row:IsShown()),
            " currentPlate:", tostring(currentPlate ~= nil),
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
