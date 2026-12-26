local addonName, ns = ...
local settings = {
    findYourselfAnywhere = "1",
    findYourselfAnywhereOnlyInCombat = "0",
    findYourselfMode = "1",
    findYourselfModeCircle = "1",
    findYourselfModeOutline = "1",
    occludedSilhouettePlayer = "1",
}

local function ApplyOutline()
    local database = RogueForeverDB
    local enabled = database.playerOutline ~= false
    local saved = database.outlineOriginal or {}
    database.outlineOriginal = saved
    for key in pairs(settings) do
        if enabled and saved[key] == nil then
            saved[key] = C_CVar.GetCVar(key)
        end
    end
    for key, value in pairs(settings) do
        if saved[key] then
            local desired = enabled and value or saved[key]
            if C_CVar.GetCVar(key) ~= desired then
                pcall(C_CVar.SetCVar, key, desired)
            end
            if C_CVar.GetCVar(key) ~= desired then
                RogueForever_Log("warn", "无法设置 " .. key)
            elseif not enabled then
                saved[key] = nil
            end
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", ApplyOutline)

function ns.ToggleOutline()
    RogueForeverDB.playerOutline = RogueForeverDB.playerOutline == false
    ApplyOutline()
    print("Rogue Forever 角色描边 " .. (RogueForeverDB.playerOutline and "开" or "关"))
end
