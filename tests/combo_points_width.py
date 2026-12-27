"""Exercise the addon event path when nameplate geometry cannot be measured.

Run: uv run --with lupa==2.9 python tests/combo_points_width.py
The mock reproduces an API exception; it does not emulate WoW's secret-value VM
or rendering restrictions. Real-client validation is still required.
"""

from pathlib import Path
from lupa.lua51 import LuaRuntime

root = Path(__file__).resolve().parents[1]
source = (root / "RogueForever/ComboPoints.lua").read_text()
setup = r'''
local methods = {}
local function noop() end
for _, name in ipairs({"SetSize", "SetHeight", "ClearAllPoints", "SetPoint",
    "SetStatusBarTexture", "SetStatusBarColor", "SetMinMaxValues", "SetAllPoints",
    "SetTexture", "SetVertexColor", "SetFrameLevel"}) do
    methods[name] = noop
end
frames, messages = {}, {}
function methods:SetParent(parent) self.parent = parent end
function methods:GetFrameLevel() return 1 end
function methods:GetName() return self.name end
function methods:GetWidth() return 180 end
function methods:SetValue(value) self.value = value end
function methods:Hide() self.shown = false end
function methods:Show() self.shown = true end
function methods:IsShown() return self.shown end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:RegisterUnitEvent(event) self.events[event] = true end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:CreateTexture() return CreateFrame("Texture", nil, self) end
function CreateFrame(kind, name, parent)
    local frame = setmetatable({
        name = name, parent = parent, shown = true, events = {}, scripts = {},
    }, { __index = methods })
    table.insert(frames, frame)
    if name then _G[name] = frame end
    return frame
end
function Fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, "player", ...)
        end
    end
end
UIParent = CreateFrame("Frame", "UIParent")
RogueForeverDB = { showCombo = true }
plate = CreateFrame("Frame", "EnemyPlate", UIParent)
health = CreateFrame("StatusBar", nil, plate)
plate.UnitFrame = { healthBar = health }
function RogueForever_Log(tag, message) table.insert(messages, message) end
attackable = true
function UnitCanAttack() return attackable end
function UnitIsUnit(unit) return unit == "nameplate1" end
function GetComboPoints() return 3 end
function hooksecurefunc() end
function issecretvalue(value) return type(value) == "table" and value.secret == true end
C_NamePlate = { GetNamePlateForUnit = function() return plate end }
function CheckRow()
    local row = RogueForeverComboRow
    assert(row and row:IsShown(), "enemy combo row hidden: " .. table.concat(messages, " | "))
    for _, pip in ipairs(row.pips) do
        assert(pip.value == 3, "combo count did not reach native status bars")
    end
end
'''

scenarios = {
    "slice_warning": '''
        function UnitAffectingCombat() return true end
        function UnitIsDeadOrGhost() return false end
        function IsPlayerSpell() return true end
        function GetTime() return 100 end
        C_Spell = {GetSpellInfo = function() return {name="切割", iconID=1} end,
                   IsSpellUsable = function() return true end}
        C_UnitAuras = {GetAuraDataBySpellName = function() return aura end}
        Fire("PLAYER_TARGET_CHANGED")
        local row = RogueForeverComboRow
        local mock = getmetatable(row).__index
        mock.CreateFontString = mock.CreateTexture
        for _, key in ipairs({"SetColorTexture","SetDesaturated","SetAlpha"}) do
            mock[key] = function() end
        end
        function mock:SetText(value) self.text = value end
        function mock:SetDesaturated(value) self.gray = value end
        function mock:SetShown(value) self.shown = value end
        local function tick(seconds)
            aura = seconds and {expirationTime=100+seconds}
            row.scripts.OnUpdate(row, 0.2)
        end
        tick(5)
        assert(row.slice:IsShown() and row.slice.text.text == 5)
        tick(3)
        assert(row.slice.border:IsShown())
        tick(nil)
        assert(row.slice:IsShown() and row.slice.text.text == 3)
        local original = GetComboPoints
        GetComboPoints = function() return 0 end
        C_UnitAuras.GetAuraDataBySpellName = function() return nil end
        C_UnitAuras.GetPlayerAuraBySpellID = function(id) if id == 6774 then return aura end end
        tick(12)
        assert(row.slice:IsShown() and row.slice.text.text == 12 and not row.slice.icon.gray)
        tick(2)
        assert(row.slice.text.text == 2 and not row.slice.icon.gray)
        tick(nil)
        assert(row.slice.text.text == 2)
        Fire("PLAYER_DEAD")
        tick(nil)
        assert(row.slice.icon.gray and row.slice.text.text == "")
        local duration = {}
        function mock:SetHideCountdownNumbers() end
        function mock:SetDrawEdge() end
        function mock:SetReverse() end
        function mock:SetCooldownFromDurationObject(value) self.duration = value end
        C_UnitAuras.GetAuraDuration = function(unit, id)
            assert(unit == "player" and id == 17)
            return duration
        end
        C_UnitAuras.GetUnitAuraBySpellID = function()
            return {auraInstanceID=17, expirationTime={secret=true}}
        end
        tick(nil)
        assert(row.slice.timer:IsShown() and row.slice.timer.duration == duration)
        assert(row.slice.text.text == "" and not row.slice.icon.gray)
        C_UnitAuras.GetUnitAuraBySpellID = nil
        tick(nil)
        assert(not row.slice.timer:IsShown() and row.slice.icon.gray)
        C_UnitAuras.GetPlayerAuraBySpellID = function() error("restricted") end
        tick(nil)
        assert(row.slice:IsShown() and row.slice.text.text == "?")
        C_Spell.GetSpellDescription = function() return "3个连击点：15秒" end
        GetComboPoints = original
        Fire("UNIT_SPELLCAST_SENT", "", "cast", 5171)
        GetComboPoints = function() return 0 end
        Fire("UNIT_SPELLCAST_SUCCEEDED", "cast", 5171)
        tick(nil)
        assert(row.slice.text.text == 15 and not row.slice.icon.gray)
        GetTime = function() return 116 end
        C_UnitAuras.GetPlayerAuraBySpellID = nil
        tick(nil)
        assert(row.slice.text.text == "" and row.slice.icon.gray)
        GetComboPoints = original
    ''',
    "enemy_friendly_enemy": '''
        Fire("PLAYER_TARGET_CHANGED")
        CheckRow()
        attackable = false
        Fire("PLAYER_TARGET_CHANGED")
        assert(not RogueForeverComboRow:IsShown())
        attackable = true
        Fire("UNIT_FACTION")
        CheckRow()
    ''',
    "normal_width": "function health:GetWidth() return 180 end",
    "zero_width": "function health:GetWidth() return 0 end",
    "missing_width": "function health:GetWidth() return nil end",
    "secret_width": "function health:GetWidth() return {secret = true} end",
    "measurement_denied": '''function health:GetWidth()
        error("Can't measure restricted regions")
    end''',
}
failures = 0
for name, scenario in scenarios.items():
    runtime = LuaRuntime()
    runtime.execute(setup)
    runtime.execute(source)
    runtime.execute(scenario)
    try:
        runtime.execute('Fire("PLAYER_TARGET_CHANGED"); CheckRow()')
        print("PASS", name)
    except Exception as error:
        failures += 1
        print("FAIL", name, str(error).split("stack traceback:")[0].strip())
raise SystemExit(bool(failures))
