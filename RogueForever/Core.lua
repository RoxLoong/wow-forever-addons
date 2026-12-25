-- Rogue Forever
-- Step 1: 默认关闭暴雪的目标头像框（TargetFrame），让"目标信息"只保留姓名板一处显示。
-- 思路参考 DaylightUI 的 Blizzard.Hide：不销毁、不 hook，只是把框体停到一个隐藏父框下。
local addonName, ns = ...

RogueForever_Debug_Boot = true
if RogueForever_Log then RogueForever_Log("info", "Core.lua executing") end

-- SavedVariables：RogueForeverDB.targetFrameHidden（默认 true）
RogueForeverDB = RogueForeverDB or {}
if RogueForeverDB.targetFrameHidden == nil then
    RogueForeverDB.targetFrameHidden = true
end

-- 停靠用的隐藏父框：把 TargetFrame 挂到它下面，隐藏后不会被游戏重新显示
local hidden = CreateFrame("Frame")
hidden:Hide()

local parked = {}   -- 已经隐藏过的框体（用于反复 park）

-- TargetFrame 上跟随它的子元素：目标的目标、施法条等
local CHILD_KEYS = { "totFrame", "spellbar", "healthBar", "manabar", "castBar", "CastingBarFrame" }

local function ResolveTargetFrame()
    local frame = _G.TargetFrame
    if type(frame) == "table" then return frame end
    return nil
end

local function UnregisterChild(frame, key)
    local child = rawget(frame, key)
    if type(child) == "table" and type(child.UnregisterAllEvents) == "function" then
        pcall(child.UnregisterAllEvents)
    end
end

local function HideNow(frame)
    if frame:GetParent() == hidden then return end
    pcall(function() frame:UnregisterAllEvents() end)
    for _, key in ipairs(CHILD_KEYS) do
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

-- 应用当前设置：默认把 TargetFrame 停掉
local function Apply()
    if not RogueForeverDB.targetFrameHidden then return end
    local frame = ResolveTargetFrame()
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
    HideNow(frame)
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
        local frame = ResolveTargetFrame()
        if frame and frame:GetParent() ~= hidden then Apply() end
        return
    end
    Apply()
end)

-- 斜杠命令的 hide/show 分支（/rf 与 /rogueforever 共用，定义在 StatusPanel.lua）
function RogueForever_HandleHidden(msg)
    if msg == "hide" then
        RogueForeverDB.targetFrameHidden = true
        Apply()
        print("|cff33ff99Rogue Forever|r: 已关闭目标头像框（TargetFrame）。")
    elseif msg == "show" then
        RogueForeverDB.targetFrameHidden = false
        print("|cff33ff99Rogue Forever|r: 已打开目标头像框。输入 /reload 后完全恢复。")
    end
end

-- 启动时写一条日志，方便确认插件确实加载了
if RogueForever_Log then
    RogueForever_Log("info", "Core ready; targetFrameHidden=" .. tostring(RogueForeverDB.targetFrameHidden))
end

