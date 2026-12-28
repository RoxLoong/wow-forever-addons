local addonName, ns = ...
local colors = {
    {6947, "速效", "Instant Poison", .2, 1, .24},
    {2892, "致命", "Deadly Poison", .83, .32, 1},
    {3775, "致残", "Crippling Poison", 1, .54, .06},
    {5237, "麻痹", "Mind-numbing Poison", .15, .67, 1},
    {10918, "致伤", "Wound Poison", .95, .1, .16},
}
local unknown = {0, "", "", .85, .85, .85}
local function Secret(value)
    return issecretvalue and issecretvalue(value)
end

local function Identify(slot, icon)
    if not Secret(icon) and icon then
        for _, color in ipairs(colors) do
            local _, _, _, _, texture = C_Item.GetItemInfoInstant(color[1])
            if texture == icon then return color end
        end
    end
    local tooltip = C_TooltipInfo and C_TooltipInfo.GetInventoryItem("player", slot)
    for _, line in ipairs(tooltip and tooltip.lines or {}) do
        local text = line.leftText
        if not Secret(text) and text then
            for _, color in ipairs(colors) do
                if text:find(color[2] .. "毒药", 1, true) or text:find(color[3], 1, true) then
                    return color
                end
            end
        end
    end
    return unknown
end

local function Remaining(entry, seconds)
    local id, charges = entry.enchantID, entry.charges
    local timed = math.min(1, seconds / 1800)
    if Secret(id) or Secret(charges) or type(id) ~= "number" or id <= 0
        or type(charges) ~= "number" or charges < 0 then return timed end
    RogueForeverDB.poisonMax = RogueForeverDB.poisonMax or {}
    local maxima = RogueForeverDB.poisonMax
    if charges > (maxima[id] or 0) then maxima[id] = charges end
    if not maxima[id] then return timed end
    return math.min(timed, charges / maxima[id])
end

local function Inspect(hand)
    local item = GetInventoryItemID("player", hand.slot)
    if Secret(item) then return "unknown" end
    if not item then return "hidden" end
    local _, _, _, _, _, class = C_Item.GetItemInfoInstant(item)
    if class ~= Enum.ItemClass.Weapon then return "hidden" end
    local entries = C_Item.GetWeaponEnchantInfo(hand.weapon)
    if Secret(entries) or not entries then return "unknown" end
    local opaque = false
    for _, entry in pairs(entries) do
        local active, kind, ms = entry.hasEnchant, entry.enchantType, entry.timeLeft
        if Secret(active) or Secret(kind) or Secret(ms) then
            opaque = true
        elseif active and ms and ms > 0 and not (Enum.ItemEnchantType and kind == Enum.ItemEnchantType.Temporary) then
            local color = Identify(hand.slot, entry.enchantIconID)
            if color ~= unknown or (Enum.ItemEnchantType and kind ~= Enum.ItemEnchantType.Temporary) then
                local fraction = Remaining(entry, ms / 1000)
                if fraction == 0 then return "empty" end
                return "active", color, fraction
            end
        end
    end
    return opaque and "unknown" or "empty"
end

local function NewHand(slot, weapon, point, anchor, offset)
    local drop = CreateFrame("Frame", nil, ns.nameRoot)
    drop:SetSize(18, 18)
    drop:SetPoint(point, ns.nameRoot, anchor, offset, 0)
    local rim = drop:CreateTexture(nil, "BACKGROUND")
    rim:SetAllPoints()
    rim:SetTexture("Interface\\AddOns\\RogueForever\\Vial.tga")
    local liquid = drop:CreateTexture(nil, "ARTWORK")
    liquid:SetPoint("BOTTOM", drop)
    liquid:SetWidth(18)
    liquid:SetTexture("Interface\\AddOns\\RogueForever\\Liquid.tga")
    local pulse = drop:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(.42)
    fade:SetDuration(.65)
    fade:SetSmoothing("IN_OUT")
    local shine = drop:CreateTexture(nil, "OVERLAY")
    shine:SetColorTexture(1, 1, 1, .68)
    shine:SetPoint("TOP", liquid, "TOP")
    return {slot=slot, weapon=weapon, drop=drop, liquid=liquid, pulse=pulse, shine=shine}
end

local main = NewHand(16, Enum.WeaponSlot.MainHand, "RIGHT", "LEFT", -2)
local off = NewHand(17, Enum.WeaponSlot.OffHand, "LEFT", "RIGHT", 2)

local compact
local function Update(hand)
    local ok, state, color, fraction = pcall(Inspect, hand)
    if not ok then state = "unknown" end
    local drop, liquid, pulse = hand.drop, hand.liquid, hand.pulse
    drop:SetShown(state ~= "hidden" and (not compact or state == "empty" or (fraction and fraction < .15) or false))
    local urgent = fraction and fraction < .15
    if urgent then
        if not pulse:IsPlaying() then pulse:Play() end
    else
        pulse:Stop()
    end
    drop:SetAlpha(fraction and fraction > .3 and .72 or 1)
    hand.shine:Hide()
    liquid:SetShown(state ~= "empty")
    if state == "hidden" or state == "empty" then return end
    color = color or unknown
    local level = .11 + .68 * (fraction or .5)
    if fraction and fraction < .95 then
        local depth = (256 * (1 - level) - 8) / 238
        local radius = depth < .64 and (depth / .64)^1.25 or math.sqrt(1 - ((depth - .64) / .36)^2)
        hand.shine:SetSize(math.max(1, (86 * radius - 22) * 36 / 256), 1)
        hand.shine:Show()
    end
    liquid:SetVertexColor(color[4], color[5], color[6])
    liquid:SetHeight(18 * level)
    liquid:SetTexCoord(0, 1, 1 - level, 1)
end

local function Refresh()
    if not ns.nameRoot:IsVisible() then return end
    Update(main)
    Update(off)
end

local timer
function ns.CompactPoisons(panel)
    compact = panel
    for _, hand in ipairs({main, off}) do
        local left = hand == main
        local parent = panel or ns.nameRoot
        hand.drop:ClearAllPoints()
        hand.drop:SetParent(parent)
        hand.drop:SetPoint(left and "RIGHT" or "LEFT", parent, left and "LEFT" or "RIGHT",
            left and (panel and -60 or -2) or (panel and 36 or 2), 0)
    end
    Refresh()
end
ns.nameRoot:HookScript("OnShow", function()
    timer = C_Timer.NewTicker(1, Refresh)
    Refresh()
end)
ns.nameRoot:HookScript("OnHide", function()
    if timer then timer:Cancel() end
end)
main.drop:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
main.drop:SetScript("OnEvent", Refresh)
