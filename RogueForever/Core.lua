-- Rogue Forever
-- 默认关闭暴雪的 TargetFrame（目标头像框）和 PlayerFrame（玩家头像框），
-- 让目标信息只留姓名板、玩家自己的血量/能量等另找地方显示（"指示器不重复显示"）。
-- 思路参考 DaylightUI 的 Blizzard.Hide：不销毁、不 hook，只是把框体停到一个隐藏父框下。
local addonName, ns = ...

RogueForever_Debug_Boot = true
if RogueForever_Log then RogueForever_Log("info", "Core.lua executing") end

-- SavedVariables：RogueForeverDB.targetFrameHidden / playerFrameHidden（默认 true）
RogueForeverDB = RogueForeverDB or {}
if RogueForeverDB.targetFrameHidden == nil then
    RogueForeverDB.targetFrameHidden = true
end
if RogueForeverDB.playerFrameHidden == nil then
    RogueForeverDB.playerFrameHidden = true
end

-- 停靠用的隐藏父框：把 TargetFrame 挂到它下面，隐藏后不会被游戏重新显示
local hidden = CreateFrame("Frame")
hidden:Hide()

local parked = {}   -- 已经隐藏过的框体（用于反复 park）

-- 跟着主框体一起藏的子元素
local TARGET_CHILD_KEYS = { "totFrame", "spellbar", "healthBar", "manabar", "castBar", "CastingBarFrame" }
local PLAYER_CHILD_KEYS = { "healthBar", "manabar", "powerBar", "spellbar", "castBar", "CastingBarFrame" }

local function ResolveFrame(name)
    local frame = _G[name]
    if type(frame) == "table" then return frame end
    return nil
end

local function UnregisterChild(frame, key)
    local child = rawget(frame, key)
    if type(child) == "table" and type(child.UnregisterAllEvents) == "function" then
        pcall(child.UnregisterAllEvents)
    end
end

local function HideNow(frame, childKeys)
    if frame:GetParent() == hidden then return end
    pcall(function() frame:UnregisterAllEvents() end)
    for _, key in ipairs(childKeys or {}) do
        UnregisterChild(frame, key)
    end
    pcall(function() frame:Hide() end)
    pcall(function() frame:SetParent(hidden) end)
    parked[frame] = true
end

local function IsProtectedInCombat(frame)
    local ok, protected = pcall(function() return frame:IsProtected() end)
    return ok and protected and InCombatLockdown()
end

local function EditModeShown()
    local em = _G.EditModeManagerFrame
    if type(em) == "table" and type(em.IsShown) == "function" then
        return em:IsShown()
    end
    return false
end

-- 编辑模式下延迟重试只排一个计时器，防止事件连发时计时器叠加
local editRetryQueued = false

-- 停一个框体（受保护/编辑模式下会等）
local function ParkOne(name, childKeys)
    local frame = ResolveFrame(name)
    if not frame then return end
    if IsProtectedInCombat(frame) then
        return   -- 战斗中不能动受保护框体，等 PLAYER_REGEN_ENABLED 再试
    end
    if EditModeShown() then
        if not editRetryQueued then
            editRetryQueued = true
            C_Timer.After(0.25, function()
                editRetryQueued = false
                Apply()
            end)
        end
        return
    end
    HideNow(frame, childKeys)
end

-- 应用当前设置：默认把 TargetFrame（目标框）和 PlayerFrame（自己的头像框）都停掉
function Apply()
    if RogueForeverDB.targetFrameHidden then
        ParkOne("TargetFrame", TARGET_CHILD_KEYS)
    end
    if RogueForeverDB.playerFrameHidden then
        ParkOne("PlayerFrame", PLAYER_CHILD_KEYS)
    end
end

-- 事件：进入游戏 / 编辑模式布局变化 / 切换天赋 / 队伍变化 / 离开载具 / 脱战
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
eventFrame:RegisterEvent("UNIT_EXITED_VEHICLE")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
-- PLAYER_SPECIALIZATION_CHANGED 是单位事件，按玩家注册（老客户端可能没有，用 pcall 容错）
pcall(eventFrame.RegisterUnitEvent, eventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_TARGET_CHANGED" then
        -- 只在框体被重新挂回别处时才处理，平时零开销
        local tf = ResolveFrame("TargetFrame")
        local pf = ResolveFrame("PlayerFrame")
        if (tf and tf:GetParent() ~= hidden) or (pf and pf:GetParent() ~= hidden) then Apply() end
        return
    end
    Apply()
end)

-- 斜杠命令的 hide/show 分支（/rf 与 /rogueforever 共用，定义在 StatusPanel.lua）
function RogueForever_HandleHidden(msg)
    if msg == "hide" then
        RogueForeverDB.targetFrameHidden = true
        RogueForeverDB.playerFrameHidden = true
        Apply()
        print("|cff33ff99Rogue Forever|r: 已关闭目标头像框（TargetFrame）和玩家头像框（PlayerFrame）。")
    elseif msg == "show" then
        RogueForeverDB.targetFrameHidden = false
        RogueForeverDB.playerFrameHidden = false
        print("|cff33ff99Rogue Forever|r: 已打开目标/玩家头像框。输入 /reload 后完全恢复。")
    end
end

-- 单独控制玩家头像框：/rf player hide|show
function RogueForever_HandlePlayerHidden(msg)
    if msg == "hide" then
        RogueForeverDB.playerFrameHidden = true
        Apply()
        print("|cff33ff99Rogue Forever|r: 已关闭玩家头像框（PlayerFrame）。")
    elseif msg == "show" then
        RogueForeverDB.playerFrameHidden = false
        print("|cff33ff99Rogue Forever|r: 已打开玩家头像框。输入 /reload 后完全恢复。")
    end
end

-- 启动时写一条日志，方便确认插件确实加载了
if RogueForever_Log then
    RogueForever_Log("info", "Core ready; targetFrameHidden=" .. tostring(RogueForeverDB.targetFrameHidden) ..
        " playerFrameHidden=" .. tostring(RogueForeverDB.playerFrameHidden))
end

