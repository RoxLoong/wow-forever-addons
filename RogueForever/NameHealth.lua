local _, ns = ...
local root = CreateFrame("StatusBar", nil, UIParent)
root:SetMinMaxValues(0, 1)
root:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
root:GetStatusBarTexture():SetAlpha(0)
root:Hide()


local function Label(parent, red, green, blue)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    local font, size = text:GetFont()
    if font and size then text:SetFont(font, size + 2, "OUTLINE") end
    text:SetPoint("CENTER", root, "CENTER")
    text:SetTextColor(red, green, blue)
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -2)
    return text
end

local dim = Label(root, .52, .52, .52)
ns.nameRoot = root
local nameLabels = { dim }
local clip = CreateFrame("Frame", nil, root)
clip:SetAllPoints(root:GetStatusBarTexture())
clip:SetClipsChildren(true)
local green = Label(clip, .36, 1, .18)
local yellow = Label(clip, 1, .82, .06)
local red = Label(clip, 1, .22, .16)
local flash = CreateFrame("Frame", nil, clip)
flash:SetAllPoints(clip)
local pulse = Label(flash, 1, .48, .29)
nameLabels[#nameLabels + 1] = green
nameLabels[#nameLabels + 1] = yellow
nameLabels[#nameLabels + 1] = red
nameLabels[#nameLabels + 1] = pulse
local animation = pulse:CreateAnimationGroup()
animation:SetLooping("BOUNCE")
local fade = animation:CreateAnimation("Alpha")
fade:SetFromAlpha(0)
fade:SetToAlpha(.8)
fade:SetDuration(.55)
fade:SetSmoothing("IN_OUT")

function ns.SetNameVisible(visible)
    for _, label in ipairs(nameLabels) do
        label:SetShown(visible)
    end
end

local function Curve(...)
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Linear)
    for index = 1, select("#", ...), 2 do
        local position, value = select(index, ...)
        curve:AddPoint(position, value)
    end
    return curve
end


local healthy = Curve(0, 0, .6, 0, .65, 1, 1, 1)
local medium = Curve(0, 0, .3, 0, .35, 1, .6, 1, .65, 0, 1, 0)
local low = Curve(0, 1, .3, 1, .35, 0, 1, 0)
local critical = Curve(0, 1, .1, 1, .11, 0, 1, 0)

local function Position()
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", RogueForeverDB.nameX or 0, RogueForeverDB.nameY or 32)
end

local function Restore()
    root:Hide()
    animation:Stop()
    local original = RogueForeverDB.originalOwnName
    if original and not InCombatLockdown() then
        C_CVar.SetCVar("UnitNameOwn", original)
        if C_CVar.GetCVar("UnitNameOwn") == original then RogueForeverDB.originalOwnName = nil end
    end
end

local function Bind()
    local name, surname = UnitFullName("player")
    if (issecretvalue and issecretvalue(name)) or not name or name == "" then return end
    if not (issecretvalue and issecretvalue(surname)) and surname and surname ~= "" then
        name = name .. " " .. surname
    end
    for _, label in ipairs({dim, green, yellow, red, pulse}) do label:SetText(name) end
    root:SetSize(math.ceil(dim:GetStringWidth()), math.ceil(dim:GetStringHeight()) + 6)
    Position()
    local original = C_CVar.GetCVar("UnitNameOwn")
    if not original then return end
    if original ~= "0" then
        -- 自定义姓名不应依赖 CVar 是否能在战斗中修改；战斗内只延后隐藏系统姓名。
        if not InCombatLockdown() then
            RogueForeverDB.originalOwnName = original
            C_CVar.SetCVar("UnitNameOwn", "0")
        end
    end
    root:Show()
    animation:Play()
end

local preview, timer
local function StopTest()
    if timer then timer:Cancel() end
    preview, timer = nil, nil
end

local function Read(curve)
    if preview then
        if curve then return curve:Evaluate(preview) end
        return preview
    end
    return UnitHealthPercent("player", false, curve)
end


local function Refresh()
    if UnitIsDeadOrGhost("player") then StopTest() end
    if not preview and (RogueForeverDB.nameHealth == false or UnitIsDeadOrGhost("player")) then
        Restore()
        return
    end
    if not root:IsShown() then Bind() end
    if not root:IsShown() then return end
    root:SetValue(Read())
    green:SetAlpha(Read(healthy))
    yellow:SetAlpha(Read(medium))
    red:SetAlpha(Read(low))
    flash:SetAlpha(Read(critical))
end

local samples = {.75, .5, .25, .1, .5, 1}
function ns.HealthCommand(test)
    StopTest()
    if test then
        if InCombatLockdown() or UnitIsDeadOrGhost("player") then
            print("请在存活且脱战时演示名字血量。")
        else
            local index = 1
            preview = samples[index]
            timer = C_Timer.NewTicker(2, function()
                index = index + 1
                preview = samples[index]
                if not preview then StopTest() end
                Refresh()
            end)
        end
    else
        RogueForeverDB.nameHealth = RogueForeverDB.nameHealth == false
        print("Rogue Forever 名字血量 " .. (RogueForeverDB.nameHealth and "开" or "关"))
    end
    Refresh()
end


function ns.PositionName(horizontal, vertical)
    RogueForeverDB.nameX, RogueForeverDB.nameY = tonumber(horizontal), tonumber(vertical)
    Position()
end

root:RegisterEvent("PLAYER_LOGOUT")
root:RegisterEvent("PLAYER_LOGIN")
root:RegisterEvent("PLAYER_REGEN_ENABLED")
root:RegisterUnitEvent("UNIT_HEALTH", "player")
root:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "PLAYER_ALIVE",
    "PLAYER_UNGHOST", "PLAYER_REGEN_DISABLED"}) do
    root:RegisterEvent(event)
end
root:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then Restore(); return end
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD" then
        StopTest()
    end
    Refresh()
end)

-- 某些客户端在 PLAYER_LOGIN 时还未准备好玩家姓名；用低频重试补上初始化窗口，
-- 仅在姓名尚未显示时执行，不影响战斗中的血量刷新。
local retry = 0
root:SetScript("OnUpdate", function(_, elapsed)
    if root:IsShown() then return end
    retry = retry + elapsed
    if retry < 0.5 then return end
    retry = 0
    if not UnitIsDeadOrGhost("player") and RogueForeverDB.nameHealth ~= false then
        Refresh()
    end
end)
