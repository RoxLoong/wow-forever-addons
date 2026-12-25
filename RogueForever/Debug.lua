-- Rogue Forever - 调试日志
-- 目的：不用每次手动敲 probe / log on —— 关键事件**始终**自动记录到
-- RogueForeverDB.log（SavedVariables，/reload 后写盘）。
-- 默认**不向聊天框打印**（避免刷屏）；想看时 /rf log show，清空 /rf log clear。
-- 日志只存最近 MAX 条，不会无限增长。
local addonName, ns = ...

local MAX = 300

-- 关键：WoW 在「文件加载时」还不会把 SavedVariables 读进来（要到 ADDON_LOADED 才有）。
-- 所以这里不能在顶层直接访问 RogueForeverDB，必须先建一个空表占位，等 ADDON_LOADED 再补默认值。
RogueForeverDB = RogueForeverDB or {}
local bootFrame = CreateFrame("Frame")
bootFrame:RegisterEvent("ADDON_LOADED")
bootFrame:SetScript("OnEvent", function(_, _, name)
    if name ~= addonName then return end
    bootFrame:UnregisterEvent("ADDON_LOADED")
    RogueForeverDB = RogueForeverDB or {}
    RogueForeverDB.log = RogueForeverDB.log or {}
    RogueForeverDB.logEcho = RogueForeverDB.logEcho
    if RogueForeverDB.showCombo == nil then RogueForeverDB.showCombo = true end
    if RogueForeverDB.targetFrameHidden == nil then RogueForeverDB.targetFrameHidden = true end
    if RogueForeverDB.playerFrameHidden == nil then RogueForeverDB.playerFrameHidden = true end
    if RogueForeverDB.worldMenu == nil then RogueForeverDB.worldMenu = true end
    RogueForever_DBReady = true
    if RogueForever_Log then
        RogueForever_Log("info", "ADDON_LOADED: db ready; modules loaded:"
            .. " core=" .. tostring(RogueForever_Log ~= nil)
            .. " status=" .. tostring(RogueForever_TogglePanel ~= nil)
            .. " combo=" .. tostring(RogueForever_ToggleCombo ~= nil)
            .. " worldmenu=" .. tostring(RogueForever_ToggleWorldMenu ~= nil))
    end
end)

local function Now()
    -- GetTime() 是游戏内秒数（/reload 会重置），只用来标顺序
    local t = GetTime and GetTime() or 0
    return string.format("%.1f", t)
end

local function Trim(s)
    s = tostring(s or "")
    if #s > 300 then s = s:sub(1, 300) .. "…" end
    return s
end

-- 记一条日志（始终写本地；只有 logEcho 开着才打印到聊天框）。
-- 注意：文件加载阶段（ADDON_LOADED 之前）SavedVariables 还没读进来，RogueForeverDB.log 可能是 nil，要防一下。
function RogueForever_Log(tag, msg)
    local entry = {
        t = Now(),
        tag = tag or "info",
        msg = Trim(msg),
    }
    RogueForeverDB = RogueForeverDB or {}
    RogueForeverDB.log = RogueForeverDB.log or {}
    local log = RogueForeverDB.log
    log[#log + 1] = entry
    if #log > MAX then table.remove(log, 1) end
    if RogueForeverDB.logEcho then
        if tag == "error" then
            print("|cffff4040Rogue Forever [错误]|r " .. entry.msg)
        elseif tag == "warn" then
            print("|cffffcc00Rogue Forever [警告]|r " .. entry.msg)
        else
            print("|cff33ff99Rogue Forever [日志]|r " .. entry.msg)
        end
    end
    return entry
end

function RogueForever_LogFormat(entry)
    return ("[%s][%s] %s"):format(entry.t or "?", entry.tag or "?", entry.msg or "")
end

function RogueForever_LogDump()
    local log = RogueForeverDB.log or {}
    if #log == 0 then
        print("|cff33ff99Rogue Forever|r 日志为空。")
        return
    end
    print("|cff33ff99Rogue Forever|r 日志（共 " .. #log .. " 条）：")
    for i = math.max(1, #log - 49), #log do
        print("  " .. RogueForever_LogFormat(log[i]))
    end
end

function RogueForever_LogClear()
    RogueForeverDB.log = {}
    print("|cff33ff99Rogue Forever|r 日志已清空。")
end

-- /rf log echo on|off —— 是否同时在聊天框打印（默认关）
function RogueForever_LogEcho(on)
    RogueForeverDB.logEcho = on and true or false
    print("|cff33ff99Rogue Forever|r 日志聊天框输出：" .. (on and "开" or "关") ..
        "（记录本身始终开着，可用 /rf log show 查看）")
end

-- 斜杠：/rf log [show|clear|echo on|echo off]
function RogueForever_LogCommand(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    if arg == "show" then RogueForever_LogDump()
    elseif arg == "clear" then RogueForever_LogClear()
    elseif arg == "echo on" then RogueForever_LogEcho(true)
    elseif arg == "echo off" then RogueForever_LogEcho(false)
    elseif arg == "on" then RogueForever_LogEcho(true)   -- 兼容旧写法
    elseif arg == "off" then RogueForever_LogEcho(false)
    else
        print("|cff33ff99Rogue Forever|r 日志（始终自动记录，共 " .. #(RogueForeverDB.log or {}) ..
            " 条）；聊天框输出：" .. (RogueForeverDB.logEcho and "开" or "关") ..
            "。用法：/rf log show | /rf log clear | /rf log echo on|off")
    end
end

-- 包装：把某函数包成“出错就记 error 日志”
function RogueForever_SafeCall(tag, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then RogueForever_Log("error", tag .. ": " .. tostring(err)) end
    return ok
end
