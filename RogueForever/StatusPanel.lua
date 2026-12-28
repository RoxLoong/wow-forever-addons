-- Rogue Forever - 状态面板
-- /rogueforever 唤出：显示当前状态（目标框开关状态、能量、连击点、潜行等）。
-- 面板只做"看状态"，不做任何常驻显示。
local addonName, ns = ...

if RogueForever_Log then RogueForever_Log("info", "StatusPanel.lua executing") end

local PANEL_W, PANEL_H = 260, 190
local panel
local StartTicker, StopTicker   -- 前向声明（CreatePanel 里的 OnShow/OnHide 要用）

local function ClosePanel()
    if panel then panel:Hide() end
end

local function CreatePanel()
    if panel then return panel end

    panel = CreateFrame("Frame", "RogueForeverStatusPanel", UIParent, "BackdropTemplate")
    panel:SetSize(PANEL_W, PANEL_H)
    panel:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    panel:SetFrameStrata("MEDIUM")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    panel:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    panel:SetBackdropColor(0.05, 0.05, 0.08, 0.92)
    panel:SetBackdropBorderColor(0.35, 0.35, 0.45, 1)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("|cff33ff99Rogue Forever|r  —  状态")

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local lines = {}
    local function MakeLine(i)
        local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 12, -32 - (i - 1) * 20)
        fs:SetJustifyH("LEFT")
        lines[i] = fs
        return fs
    end
    for i = 1, 7 do MakeLine(i) end

    panel.lines = lines
    panel:SetScript("OnShow", function()
        RogueForever_RefreshPanel()
        StartTicker()
    end)
    panel:SetScript("OnHide", function()
        StopTicker()
    end)
    return panel
end

-- 读取状态并刷新面板；所有读 API 的操作都包 pcall，读不到就显示"未知"
function RogueForever_RefreshPanel()
    if not panel or not panel:IsShown() then return end
    local lines = panel.lines

    -- 1. 目标头像框状态
    local hiddenState = RogueForeverDB and RogueForeverDB.targetFrameHidden
    local playerHidden = RogueForeverDB and RogueForeverDB.playerFrameHidden
    lines[1]:SetText("目标框：" .. (hiddenState and "|cffff4040隐|r" or "|cff40ff40显|r")
        .. "  玩家框：" .. (playerHidden and "|cffff4040隐|r" or "|cff40ff40显|r"))

    -- 2. 框体实际是否还在显示
    local function ShownState(name)
        local fr = _G[name]
        if not fr or type(fr.IsShown) ~= "function" then return "|cff888888未找到|r" end
        return fr:IsShown() and "|cffffcc00仍显示|r" or "|cff40ff40已停靠|r"
    end
    lines[2]:SetText("实际：目标 " .. ShownState("TargetFrame") .. "  玩家 " .. ShownState("PlayerFrame"))

    -- 3. 能量
    local energy = "未知"
    local ok, power = pcall(UnitPower, "player", Enum.PowerType.Energy)
    if ok and power ~= nil and not (issecretvalue and issecretvalue(power)) then
        local okMax, maxPower = pcall(UnitPowerMax, "player", Enum.PowerType.Energy)
        if okMax and maxPower then
            energy = tostring(power) .. " / " .. tostring(maxPower)
        else
            energy = tostring(power)
        end
    elseif ok and issecretvalue and issecretvalue(power) then
        energy = "|cffffaa00secret（战斗中被隐藏）|r"
    end
    lines[3]:SetText("能量： " .. energy)

    -- 4. 连击点
    local cp = "未知"
    local okCP, cpValue = pcall(GetComboPoints, "player", "target")
    if okCP and cpValue ~= nil and not (issecretvalue and issecretvalue(cpValue)) then
        cp = tostring(cpValue)
    elseif okCP and issecretvalue and issecretvalue(cpValue) then
        cp = "|cffffaa00secret（战斗中被隐藏）|r"
    end
    local comboOn = RogueForeverDB and RogueForeverDB.showCombo
    lines[4]:SetText("连击点： " .. cp .. "  ｜ 姓名板显示：" .. (comboOn and "|cff40ff40开|r" or "|cffff4040关|r"))

    -- 5. 潜行
    local stealth = "未知"
    if type(IsStealthed) == "function" then
        local okSt, st = pcall(IsStealthed)
        if okSt then
            if issecretvalue and issecretvalue(st) then
                stealth = "|cffffaa00secret|r"
            else
                stealth = st and "|cff40ff40是|r" or "否"
            end
        end
    end
    lines[5]:SetText("潜行： " .. stealth)

    -- 6. 战斗状态
    local combat = "未知"
    local okCb, cb = pcall(UnitAffectingCombat, "player")
    if okCb and cb ~= nil and not (issecretvalue and issecretvalue(cb)) then
        combat = cb and "|cffff4040战斗中|r" or "|cff40ff40战斗外|r"
    end
    lines[6]:SetText("战斗： " .. combat)

    -- 7. 版本/提示
    lines[7]:SetText("|cff888888/rf hide|show 切框；/rf player hide|show|r")
end

-- 刷新节流：面板**显示时**才挂 OnUpdate，隐藏就摘掉（不跑无谓的每帧回调）。
-- 用 C_Timer.NewTicker 也类似；这里用 OnUpdate 挂/摘最直接。
local timer = 0
local ticker = CreateFrame("Frame")
local tickerOn = false

local function TickerOnUpdate(_, dt)
    timer = timer + dt
    if timer >= 1 then
        timer = 0
        RogueForever_RefreshPanel()
    end
end

StartTicker = function()
    if tickerOn then return end
    tickerOn = true
    timer = 0
    ticker:SetScript("OnUpdate", TickerOnUpdate)
end

StopTicker = function()
    if not tickerOn then return end
    tickerOn = false
    timer = 0
    ticker:SetScript("OnUpdate", nil)
end

-- 对外入口：/rogueforever 和 /rf panel 都调它
function RogueForever_TogglePanel()
    local p = CreatePanel()
    if p:IsShown() then
        p:Hide()
    else
        p:Show()
    end
end

-- 统一的斜杠处理：/rf 和 /rogueforever 都支持 hide | show | combo | probe | worldmenu | worlddiag | log；不带参数则开关面板
local function HandleCommand(msg)
    local m = (msg or ""):lower():match("^%s*(.-)%s*$")
    local horizontal, vertical = m:match("^health%s+(-?%d+)%s+(-?%d+)$")
    if horizontal or m == "health reset" then
        ns.PositionName(horizontal, vertical)
        return
    end
    if m == "alerts" then ns.TestAlerts() return end
    if m == "outline" then
        ns.ToggleOutline()
        return
    end
    if m == "health" or m == "health test" then
        ns.HealthCommand(m == "health test")
        return
    end
    if m == "hide" or m == "show" then
        if RogueForever_HandleHidden then RogueForever_HandleHidden(m) end
        return
    end
    if m == "player" or m:sub(1, 7) == "player " then
        local sub = m:sub(7):match("^%s*(.-)%s*$")
        if sub == "hide" or sub == "show" then
            if RogueForever_HandlePlayerHidden then RogueForever_HandlePlayerHidden(sub) end
        else
            print("|cff33ff99Rogue Forever|r 用法：/rf player hide | show")
        end
        return
    end
    if m == "combo" then
        if RogueForever_ToggleCombo then RogueForever_ToggleCombo() end
        return
    end
    if m == "probe" then
        if RogueForever_Probe then RogueForever_Probe() end
        return
    end
    if m == "worldmenu" then
        if RogueForever_ToggleWorldMenu then RogueForever_ToggleWorldMenu() end
        return
    end
    if m == "worlddiag" then
        if RogueForever_WorldDiag then RogueForever_WorldDiag() end
        return
    end
    if m:sub(1, 3) == "log" then
        if RogueForever_LogCommand then RogueForever_LogCommand(m:sub(5)) end
        return
    end
    RogueForever_TogglePanel()
end

SLASH_ROUGEFOREVER1 = "/rf"
SLASH_ROUGEFOREVER2 = "/rogueforever"
SlashCmdList["ROUGEFOREVER"] = HandleCommand
SlashCmdList["ROUGEFOREVER2"] = HandleCommand

