local addonName, ns = ...
local panel = CreateFrame("Frame", nil, UIParent)
panel:Hide()
local function Label(parent, size)
    local label = (parent or panel):CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    local font = label:GetFont()
    if font then label:SetFont(font, size or 13, "OUTLINE") end
    return label
end

local TEXT_Y = 1 -- 补偿数字字形偏低，图标保持在行中心。
local health, energy, victim = Label(), Label(), Label(panel, 14)
local victimBg = panel:CreateTexture(nil, "BACKGROUND")
victimBg:SetPoint("TOPLEFT", victim, "TOPLEFT", -3, 2)
victimBg:SetPoint("BOTTOMRIGHT", victim, "BOTTOMRIGHT", 3, -2)
health:SetTextColor(.45, 1, .35)
energy:SetTextColor(1, .84, .05)
energy:SetWidth(26)
energy:SetJustifyH("CENTER")

local function Relation()
    victim:Hide()
    victimBg:Hide()
    local same = UnitIsUnit("player", "targettarget")
    if issecretvalue and issecretvalue(same) then return end
    if same then
        victim:SetText("→ 你")
        victim:SetTextColor(1, .86, .55)
        victimBg:SetColorTexture(.5, .025, .02, .95)
    else
        local name = UnitName("targettarget")
        if (issecretvalue and issecretvalue(name)) or not name then return end
        victim:SetFormattedText("→ %s", name)
        victim:SetTextColor(.9, .92, 1)
        victimBg:SetColorTexture(.04, .04, .06, .9)
    end
    victim:Show()
    victimBg:Show()
end

local function Refresh(_, event)
    if not panel:IsVisible() then return end
    if event == "UNIT_TARGET" then Relation() return end
    energy:SetFormattedText("%d", UnitPower("player", Enum.PowerType.Energy))
    if event ~= "UNIT_POWER_FREQUENT" then
        health:SetFormattedText("%.0f%%", UnitHealthPercent("player", false, CurveConstants.ScaleTo100))
    end
end

panel:RegisterUnitEvent("UNIT_TARGET", "target")
for _, event in ipairs({"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT"}) do
    panel:RegisterUnitEvent(event, "player")
end
panel:SetScript("OnEvent", Refresh)
local icon = panel:CreateTexture(nil, "OVERLAY")
icon:SetSize(26, 26)
icon:SetTexCoord(.07, .93, .07, .93)
icon:Hide()
local ticker
local keyText = Label(panel, 15)
keyText:SetPoint("CENTER", icon, "CENTER")
keyText:SetShadowColor(0, 0, 0, 1)
keyText:SetShadowOffset(1, -1)
keyText:SetTextColor(1, .88, .42)
local bars = {
    {"ActionButton", "ACTIONBUTTON"},
    {"MultiBarBottomLeftButton", "MULTIACTIONBAR1BUTTON"},
    {"MultiBarBottomRightButton", "MULTIACTIONBAR2BUTTON"},
    {"MultiBarRightButton", "MULTIACTIONBAR3BUTTON"},
    {"MultiBarLeftButton", "MULTIACTIONBAR4BUTTON"},
    {"MultiBar5Button", "MULTIACTIONBAR5BUTTON"},
    {"MultiBar6Button", "MULTIACTIONBAR6BUTTON"},
    {"MultiBar7Button", "MULTIACTIONBAR7BUTTON"},
}

local function Binding(spell)
    local name = C_Spell.GetSpellName(spell)
    for _, bar in ipairs(bars) do
        for index = 1, 12 do
            local button = _G[bar[1] .. index]
            if button and button.action then
                local kind, id = GetActionInfo(button.action)
                if kind == "macro" and id then id = GetMacroSpell(id) end
                if (kind == "spell" or kind == "macro") and id
                    and (id == spell or (name and C_Spell.GetSpellName(id) == name)) then
                    local key = GetBindingKey(bar[2] .. index)
                    if key then return GetBindingText(key, "KEY_", 1) end
                end
            end
        end
    end
end

local displayedSpell
local function ShowKey(spell)
    if displayedSpell == spell then return end
    displayedSpell = spell
    keyText:Hide()
    if not spell then return end
    local ok, text = pcall(Binding, spell)
    if ok and text then
        keyText:SetText(text)
        keyText:Show()
    end
end

local function AlertLayer(parent)
    local layer = CreateFrame("Frame", nil, parent)
    layer:SetAllPoints(parent)
    return layer
end
local riposteLayer = AlertLayer(panel)
local castLayer = AlertLayer(panel)
local kickLayer = AlertLayer(castLayer)
local riposteIcon = riposteLayer:CreateTexture(nil, "OVERLAY")
riposteIcon:SetSize(24, 24)
riposteIcon:SetTexCoord(.07, .93, .07, .93)
local gold = riposteLayer:CreateTexture(nil, "ARTWORK")
gold:SetPoint("TOPLEFT", riposteIcon, "TOPLEFT", -2, 2)
gold:SetPoint("BOTTOMRIGHT", riposteIcon, "BOTTOMRIGHT", 2, -2)
gold:SetColorTexture(1, .72, .05, 1)
local riposteCooldown = CreateFrame("Cooldown", nil, riposteLayer, "CooldownFrameTemplate")
riposteCooldown:SetAllPoints(riposteIcon)
riposteCooldown:SetHideCountdownNumbers(true)
riposteCooldown:SetDrawEdge(true)
riposteCooldown:SetSwipeColor(0, 0, 0, .75)
local riposteKeyLayer = AlertLayer(riposteLayer)
riposteKeyLayer:SetFrameLevel(riposteCooldown:GetFrameLevel() + 1)
local riposteKey = Label(riposteKeyLayer, 15)
riposteKey:SetPoint("CENTER", riposteIcon, "CENTER")
riposteKey:SetTextColor(1, .88, .42)
local function HideRiposte()
    riposteCooldown:Clear()
    riposteIcon:Hide()
    gold:Hide()
    riposteKey:Hide()
end
HideRiposte()
local kickIcon = kickLayer:CreateTexture(nil, "OVERLAY")
kickIcon:SetSize(24, 24)
local firstAlert
local function LayoutAlerts()
    local first
    if kickIcon:IsShown() and riposteIcon:IsShown() then
        first = firstAlert or kickIcon
    elseif kickIcon:IsShown() then
        first = kickIcon
    elseif riposteIcon:IsShown() then
        first = riposteIcon
    end
    if first == firstAlert then return end
    firstAlert = first
    if not first then return end
    local second = first == kickIcon and riposteIcon or kickIcon
    first:ClearAllPoints()
    second:ClearAllPoints()
    first:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    second:SetPoint("LEFT", first, "RIGHT", 7, 0)
end
kickIcon:SetTexCoord(.07, .93, .07, .93)
local kickKey = Label(kickLayer, 15)
kickKey:SetPoint("CENTER", kickIcon, "CENTER")
kickKey:SetTextColor(1, .88, .42)
local bindings = CreateFrame("Frame")
for _, event in ipairs({"UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED",
    "UPDATE_BONUS_ACTIONBAR", "UPDATE_MACROS", "UPDATE_STEALTH"}) do
    bindings:RegisterEvent(event)
end
bindings:SetScript("OnEvent", function()
    kickIcon:Hide()
    kickKey:Hide()
    HideRiposte()
    displayedSpell = nil
    keyText:Hide()
end)
local glow = kickLayer:CreateTexture(nil, "ARTWORK")
local heart = panel:CreateTexture(nil, "ARTWORK")
heart:SetTexture("Interface\\AddOns\\RogueForever\\RubyHeart.tga")
heart:SetSize(18, 18)
heart:SetPoint("LEFT", panel, "LEFT", -3, 0)
health:SetPoint("LEFT", heart, "RIGHT", 2, TEXT_Y)
glow:SetPoint("TOPLEFT", kickIcon, "TOPLEFT", -3, 3)
glow:SetPoint("BOTTOMRIGHT", kickIcon, "BOTTOMRIGHT", 3, -3)
kickIcon:Hide()
kickKey:Hide()
glow:SetColorTexture(1, .05, .02, 1)
glow:Hide()
local pulse = glow:CreateAnimationGroup()
pulse:SetLooping("BOUNCE")
local fade = pulse:CreateAnimation("Alpha")
fade:SetFromAlpha(1)
fade:SetToAlpha(.32)
fade:SetDuration(.24)

local function Secret(value)
    return issecretvalue and issecretvalue(value)
end

local previewUntil
local lastDecision = {}
local function CheckAlert(label, check)
    local ok, texture, detail, native = pcall(check)
    if not previewUntil and RogueForever_Log then
        local reason
        if not ok then
            reason = Secret(texture) and "接口异常" or tostring(texture)
        elseif texture then
            reason = native or "触发"
        else
            reason = detail or "无图标"
        end
        if lastDecision[label] ~= reason then
            lastDecision[label] = reason
            RogueForever_Log(ok and "debug" or "error", "Alerts " .. label .. " " .. reason)
        end
    end
    return ok, texture, detail
end

local function Ready(spell, layer)
    layer:SetAlpha(1)
    if C_Spell.GetSpellCooldownDuration then
        local duration = C_Spell.GetSpellCooldownDuration(spell, true)
        if duration then
            local zero = duration:IsZero()
            if not Secret(zero) then return zero end
            layer:SetAlphaFromBoolean(zero, 1, 0)
            return true, "原生冷却判定"
        end
    end
    local cooldown = C_Spell.GetSpellCooldown(spell)
    return cooldown and not Secret(cooldown.duration) and cooldown.duration == 0
end

local function Kick()
    if previewUntil then return C_Spell.GetSpellTexture(1766), true end
    local name, _, _, _, _, _, _, blocked = UnitCastingInfo("target")
    if not Secret(name) and not name then
        name, _, _, _, _, _, blocked = UnitChannelInfo("target")
    end
    if not Secret(name) and not name then return nil, "未读条" end
    if Secret(blocked) then
        castLayer:SetAlphaFromBoolean(blocked, 0, 1)
    elseif blocked ~= false then
        return nil, blocked and "不可打断" or "无打断标记"
    else
        castLayer:SetAlpha(1)
    end
    local kick = 1766
    local usable, lacking = C_Spell.IsSpellUsable(kick)
    if Secret(usable) or Secret(lacking) then return nil, "可用性受限" end
    if not usable or lacking then return nil, lacking and "能量不足" or "不可用" end
    local nearby = C_Spell.IsSpellInRange(kick, "target")
    if not Secret(nearby) and nearby == false then return nil, "距离过远" end
    local ready, native = Ready(kick, kickLayer)
    if not ready then return nil, "冷却中或冷却受限" end
    local urgent = not Secret(name) and (name:find("治疗", 1, true) or name:find("恐惧", 1, true)
        or name:find("Heal", 1, true) or name:find("Fear", 1, true))
    return C_Spell.GetSpellTexture(1766), urgent, native or (Secret(blocked) and "原生打断判定")
end

local RIPOSTE = 14251
local function Riposte()
    if previewUntil then
        riposteCooldown:Clear()
        return C_Spell.GetSpellTexture(RIPOSTE)
    end
    if not IsSpellKnown(RIPOSTE) then return nil, "未识别已学技能 14251" end
    local usable, lacking = C_Spell.IsSpellUsable(RIPOSTE)
    if Secret(usable) or Secret(lacking) then return nil, "可用性受限" end
    if not usable or lacking then return nil, lacking and "能量不足" or "不可用" end
    local nearby = C_Spell.IsSpellInRange(RIPOSTE, "target")
    if not Secret(nearby) and nearby == false then return nil, "距离过远" end
    if C_Spell.GetSpellCooldownDuration and riposteCooldown.SetCooldownFromDurationObject then
        local duration = C_Spell.GetSpellCooldownDuration(RIPOSTE, true)
        if duration then
            riposteCooldown:SetCooldownFromDurationObject(duration)
            return C_Spell.GetSpellTexture(RIPOSTE)
        end
    end
    local cooldown = C_Spell.GetSpellCooldown(RIPOSTE)
    if cooldown then
        riposteCooldown:SetCooldown(cooldown.startTime, cooldown.duration, cooldown.modRate or 1)
    else
        riposteCooldown:Clear()
    end
    return C_Spell.GetSpellTexture(RIPOSTE)
end

local function UpdateRiposte()
    local ok, texture = CheckAlert("还击", Riposte)
    if not ok or not texture then HideRiposte() return false end
    if not riposteIcon:IsShown() then
        riposteIcon:SetTexture(texture)
        riposteIcon:Show()
        gold:Show()
        local bound, key = pcall(Binding, RIPOSTE)
        if bound and key then
            riposteKey:SetText(key)
            riposteKey:Show()
        end
    end
    return true
end

-- 只有满能量的刺击需要替换，读取受限时保留原始推荐。
local function AvoidOverflow(spell)
    if Secret(spell) or type(spell) ~= "number" or spell <= 0 then return spell end
    local name = C_Spell.GetSpellName(spell)
    if spell ~= 1329549 and (Secret(name) or name ~= "刺击") then return spell end
    local current = UnitPower("player", Enum.PowerType.Energy)
    local maximum = UnitPowerMax("player", Enum.PowerType.Energy)
    if Secret(current) or Secret(maximum) or not current or not maximum or maximum <= 0 then return spell end
    if current >= maximum and IsSpellKnown(1752) then return 1752 end
    return spell
end

local lastEngineState
local function EngineState(engine)
    if not engine then return "未加载" end
    if not engine.NextSpell then return "未绑定职业循环" end
    if not engine.rotationEnabled then return "循环未启动" end
    if Secret(engine.Spell) then return "推荐受限" end
    if type(engine.Spell) ~= "number" or engine.Spell <= 0 then return "暂无推荐" end
    return "已输出推荐"
end

function ns.ProbeEngine()
    print("MaxDps：" .. EngineState(_G.MaxDps), "推荐图标可见：", tostring(icon:IsVisible()))
end

local function Recommendation()
    local engine = _G.MaxDps
    local state = EngineState(engine)
    if state ~= lastEngineState and RogueForever_Log then
        RogueForever_Log("debug", "MaxDps：" .. state)
        lastEngineState = state
    end
    if previewUntil and (InCombatLockdown() or GetTime() >= previewUntil) then previewUntil = nil end
    local ready = UpdateRiposte()
    local ok, kickTexture, urgent = CheckAlert("脚踢", Kick)
    if ok and kickTexture then
        if not kickIcon:IsShown() then
            kickIcon:SetTexture(kickTexture)
            kickIcon:Show()
            local bound, key = pcall(Binding, 1766)
            if bound and key then
                kickKey:SetText(key)
                kickKey:Show()
            end
        end
        glow:Show()
        if urgent then
            if not pulse:IsPlaying() then pulse:Play() end
        elseif pulse:IsPlaying() then
            pulse:Stop()
        end
    else
        if pulse:IsPlaying() then pulse:Stop() end
        glow:Hide()
        kickIcon:Hide()
        kickKey:Hide()
    end
    LayoutAlerts()
    local spell = engine and engine.rotationEnabled and engine.Spell
    local adjusted, replacement = pcall(AvoidOverflow, spell)
    if adjusted then spell = replacement end
    if not Secret(spell) and type(spell) == "number" and spell > 0
        and not (ready and spell == RIPOSTE) and not (ok and kickTexture and spell == 1766) then
        local texture = C_Spell.GetSpellTexture(spell)
        if texture then
            icon:SetTexture(texture)
            ShowKey(spell)
            icon:Show()
            return
        end
    end
    ShowKey(nil)
    icon:Hide()
end

function ns.TestAlerts()
    if not panel:IsVisible() or InCombatLockdown() then
        print("请脱战并选中有姓名板的敌人。")
        return
    end
    castLayer:SetAlpha(1)
    kickLayer:SetAlpha(1)
    riposteLayer:SetAlpha(1)
    previewUntil = GetTime() + 5
    Recommendation()
    print("还击、脚踢图标预览 5 秒")
end

local castEvents = CreateFrame("Frame")
castEvents:RegisterEvent("SPELL_UPDATE_USABLE")
castEvents:RegisterEvent("SPELL_UPDATE_COOLDOWN")
for _, event in ipairs({"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_INTERRUPTED"}) do
    castEvents:RegisterUnitEvent(event, "target")
end
castEvents:SetScript("OnEvent", function()
    if panel:IsVisible() then Recommendation() end
end)

panel:SetScript("OnHide", function()
    firstAlert = nil
    previewUntil = nil
    kickIcon:Hide()
    kickKey:Hide()
    HideRiposte()
    ShowKey(nil)
    pulse:Stop()
    glow:Hide()
    if ticker then ticker:Cancel() end
    icon:Hide()
end)
panel:SetScript("OnShow", function()
    Refresh()
    Relation()
    ticker = C_Timer.NewTicker(.1, Recommendation)
    Recommendation()
end)

function ns.AttachDashboard(row, unitFrame, bar, gap, rowHeight)
    panel:Hide()
    local dead = UnitIsDeadOrGhost("target")
    if UnitIsDeadOrGhost("player") or (not (issecretvalue and issecretvalue(dead)) and dead) then return end
    panel:SetParent(row)
    -- 从血条左端依次排布，百分比变宽时后续元素自动右移。
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT",bar,"BOTTOMLEFT",0,-gap)
    panel:SetPoint("TOPRIGHT",bar,"BOTTOMRIGHT",0,-gap)
    panel:SetHeight(rowHeight)
    local previous = health
    for index, pip in ipairs(row.pips) do
        pip:ClearAllPoints()
        pip:SetPoint("LEFT", previous, "RIGHT", index == 1 and 4 or 1, index == 1 and -TEXT_Y or 0)
        previous = pip
    end
    energy:ClearAllPoints()
    energy:SetPoint("LEFT", previous, "RIGHT", 4, TEXT_Y)
    icon:ClearAllPoints()
    icon:SetPoint("LEFT", energy, "RIGHT", 8, -TEXT_Y)
    victim:ClearAllPoints()
    victim:SetPoint("LEFT", bar, "RIGHT", 32, 0)
    panel:Show()
end
