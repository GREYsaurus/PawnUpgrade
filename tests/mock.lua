-- A small stand-in for the game API, shared by both test files.
T = { failures = 0, checks = 0, printed = {}, frames = {}, timers = {}, now = 100, combat = false, group = 1 }

function T.check(cond, what)
    T.checks = T.checks + 1
    if not cond then
        T.failures = T.failures + 1
        print("FAIL: " .. tostring(what))
    end
end
function T.eq(a, b, what) T.check(a == b, what .. " (got " .. tostring(a) .. ", expected " .. tostring(b) .. ")") end
function T.near(a, b, what) T.check(type(a) == "number" and math.abs(a - b) < 1e-6, what .. " (got " .. tostring(a) .. ", expected " .. tostring(b) .. ")") end

local function widget()
    local w = { shown = true, scripts = {}, events = {}, text = "" }
    return setmetatable(w, { __index = function(_, key)
        if key == "SetText" then return function(self, t) self.text = t end end
        if key == "GetText" then return function(self) return self.text end end
        if key == "Show" then return function(self) self.shown = true end end
        if key == "Hide" then return function(self) self.shown = false end end
        if key == "IsShown" then return function(self) return self.shown end end
        if key == "SetShown" then return function(self, v) self.shown = v and true or false end end
        if key == "GetFrameLevel" then return function() return 1 end end
        if key == "SetChecked" then return function(self, v) self.checked = v end end
        if key == "GetChecked" then return function(self) return self.checked end end
        if key == "Enable" then return function(self) self.off = false end end
        if key == "Disable" then return function(self) self.off = true end end
        if key == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
        if key == "HookScript" then return function(self, n, fn)
            local old = self.scripts[n]
            self.scripts[n] = function(...)
                if old then old(...) end
                fn(...)
            end
        end end
        if key == "RegisterEvent" then return function(self, e) self.events[e] = true end end
        if key == "UnregisterEvent" then return function(self, e) self.events[e] = nil end end
        if key == "UnregisterAllEvents" then return function(self) self.events = {} end end
        if key == "CreateFontString" or key == "CreateTexture" then return function() return widget() end end
        if key == "GetStringHeight" or key == "GetStringWidth" or key == "GetWidth" or key == "GetHeight" or key == "NumLines" then return function() return 12 end end
        if type(key) == "string" and key:match("^%u") then return function() end end
    end })
end
function CreateFrame(_, name)
    local f = widget()
    T.frames[#T.frames + 1] = f
    if name then _G[name] = f end
    return f
end
CreateColor = function() return {} end
ITEM_QUALITY_COLORS = {}
for quality = 0, 7 do ITEM_QUALITY_COLORS[quality] = { r = 1, g = 1, b = 1, hex = "|cffffffff" } end
UIParent, GameTooltip, ItemRefTooltip, Minimap = widget(), widget(), widget(), widget()
Minimap.GetCenter = function() return 0, 0 end
Minimap.GetEffectiveScale = function() return 1 end
function GetCursorPosition() return 0, 50 end
Settings = {
    RegisterCanvasLayoutCategory = function(p) return { panel = p, GetID = function() return p end } end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function(p)
        p:Show()
        p.scripts.OnShow(p)
    end,
}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) T.printed[#T.printed + 1] = m end }
SlashCmdList, UISpecialFrames = {}, {}
C_Timer = { After = function(d, fn) T.timers[#T.timers + 1] = { at = T.now + d, fn = fn } end }
function GetTime() return T.now end
function InCombatLockdown() return T.combat end
function UnitLevel() return T.level or 60 end
function UnitName() return "Tester" end
function UnitClass() return T.class, T.class, T.classID end
function hooksecurefunc(tbl, name, fn)
    if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
    local old = tbl[name]
    tbl[name] = function(...)
        local r = { old(...) }
        fn(...)
        return unpack(r)
    end
end

-- Runs timers due within `seconds`, in order.
function T.wait(seconds)
    local stop = T.now + seconds
    while true do
        local pick
        for i, t in ipairs(T.timers) do
            if t.at <= stop and (not pick or t.at < T.timers[pick].at) then pick = i end
        end
        if not pick then break end
        local t = table.remove(T.timers, pick)
        T.now = math.max(T.now, t.at)
        t.fn()
    end
    T.now = stop
end
function T.fire(event, ...)
    for _, f in ipairs({ unpack(T.frames) }) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end
function T.load(path, name, ns) assert(loadstring(slurp(path), "@" .. path))(name, ns) end
function T.loadAddon(dir)
    local ns = {}
    for line in slurp(dir .. "/PawnUpgrade.toc"):gmatch("[^\r\n]+") do
        if line:match("%.lua$") then T.load(dir .. "/" .. line, "PawnUpgrade", ns) end
    end
    return ns
end
function T.tick(label, on)
    for _, f in ipairs(T.frames) do
        if f.label and f.label:find(label, 1, true) then
            if on ~= nil then
                f.checked = on
                f.scripts.OnClick(f)
            end
            return f
        end
    end
end
function T.said(text)
    for i = #T.printed, 1, -1 do
        if T.printed[i]:find(text, 1, true) then return true end
    end
    return false
end
wipe = function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end
GetRealmName = function() return "Realm" end
C_SpecializationInfo = { GetActiveSpecGroup = function() return T.group end }
function T.button(label)
    for _, b in ipairs(PawnUpgradePicker.buttons) do
        if b.shown and b.text:find(label, 1, true) then return b end
    end
end
