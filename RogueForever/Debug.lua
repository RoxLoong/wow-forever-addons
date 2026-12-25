-- Rogue Forever - 调试日志
-- 目的：不用每次手动敲 /rf probe。/rf log on 后，关键事件会自动记录到
-- RogueForeverDB.log（SavedVariables，/reload 后写盘）；/rf log show 显示，/rf log clear 清空。
-- 日志只存最近 N 条，不会无限增长。
local addonName, ns = ...

local MAX = 300

RogueForeverDB.log = RogueForeverDB.log or {}
if RogueForeverDB.logEnabled == nil then RogueForeverDB.logEnabled = false end

local function Now()
    -- GetTime() 是游戏内秒数（/reload 会重置），用可读格式记录
    local t = GetTime and GetTime() or 0
    return string.format("%.1f", t)
end

local function Trim(s)
    s = tostring(s or "")
    if #s > 300 then s = s:sub(1, 300) .. "…" end
    return s
end

-- 记一条日志。tag 用来分类（如 "menudiag"、"probe"）。
function RogueForever_Log(tag, msg)
    local entry = {
        t = Now(),
        tag = tag or "info",
        msg = Trim(msg),
    }
    local log = RogueForeverDB.log
    log[#log + 1] = entry
    if #log > MAX then table.remove(log, 1) end
    -- 聊天框里只在开启时打印（带 tag）
    if RogueForeverDB.logEnabled then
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

function RogueForever_LogSet(on)
    RogueForeverDB.logEnabled = on and true or false
    print("|cff33ff99Rogue Forever|r 调试日志：" .. (on and "开" or "关") ..
        "（/rf log show 查看，/rf log clear 清空）")
end

-- 斜杠：/rf log on|off|show|clear
function RogueForever_LogCommand(arg)
    arg = (arg or ""):lower()
    if arg == "on" then RogueForever_LogSet(true)
    elseif arg == "off" then RogueForever_LogSet(false)
    elseif arg == "show" then RogueForever_LogDump()
    elseif arg == "clear" then RogueForever_LogClear()
    else
        print("|cff33ff99Rogue Forever|r 用法：/rf log on|off|show|clear（当前：" ..
            (RogueForeverDB.logEnabled and "开" or "关") .. "，共 " .. #(RogueForeverDB.log or {}) .. " 条）")
    end
end

-- 包装：把某函数包成“出错就记 error 日志”
function RogueForever_SafeCall(tag, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then RogueForever_Log("error", tag .. ": " .. tostring(err)) end
    return ok
end
