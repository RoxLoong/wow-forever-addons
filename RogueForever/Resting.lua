local indicator = CreateFrame("Frame", nil, UIParent)
indicator:SetSize(54, 60)
indicator:Hide()

local letters = {}
for index = 1, 3 do
    local letter = indicator:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    letter:SetText("Z")
    letter:SetTextColor(0.78, 0.9, 1)
    letter:SetShadowColor(0.02, 0.05, 0.13, 1)
    letter:SetShadowOffset(1, -2)
    letters[index] = letter
end

local function Position()
    indicator:ClearAllPoints()
    indicator:SetPoint("BOTTOM", UIParent, "CENTER",
        RogueForeverDB.sleepX or 18, RogueForeverDB.sleepY or 64)
end

local function Animate()
    local cycle = GetTime() / 2.7
    for index, letter in ipairs(letters) do
        local phase = (cycle + index / 3) % 1
        letter:SetAlpha(math.min(1, phase * 6, (1 - phase) * 4))
        letter:SetTextHeight(12 + phase * 10)
        letter:ClearAllPoints()
        letter:SetPoint("CENTER", indicator, "BOTTOM", -9 + 24 * phase + 3 * math.sin(phase * 6.28), 8 + phase * 45)
    end
end

indicator:SetScript("OnUpdate", Animate)
indicator:RegisterEvent("PLAYER_ENTERING_WORLD")
indicator:RegisterEvent("PLAYER_UPDATE_RESTING")
indicator:SetScript("OnEvent", function()
    if IsResting() then
        Position()
        Animate()
        indicator:Show()
    else
        indicator:Hide()
    end
end)

SLASH_ROGUEFOREVERSLEEP1 = "/rfzzz"
SlashCmdList.ROGUEFOREVERSLEEP = function(message)
    local horizontal, vertical = message:match("^%s*(-?%d+)%s+(-?%d+)%s*$")
    if message == "reset" then
        RogueForeverDB.sleepX, RogueForeverDB.sleepY = nil, nil
    elseif horizontal then
        RogueForeverDB.sleepX, RogueForeverDB.sleepY = tonumber(horizontal), tonumber(vertical)
    else
        print("休息动画位置 /rfzzz 18 64（右、上）或 /rfzzz reset")
        return
    end
    Position()
end
