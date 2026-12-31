-- Loads the installed Pawn's Forever weight list (nothing is copied or changed) and checks that
-- every class gets its specs.
local DIR, ADDONS = ...
local check, eq = T.check, T.eq
PawnIgnoreStatValue, SECONDARYHANDSLOT = -1000000, "Off Hand"
PawnLocal = setmetatable({}, { __index = function() return {} end })
PawnClassicScaleProviderOptions = { LastAdded = 99 }
PawnGetClassInfo = function() return "Rogue" end
PawnCommon, PawnCore = { Scales = {} }, { IsForever = true }
local add
PawnAddPluginScaleProvider = function(_, _, fn) add = fn end
PawnAddPluginScaleFromTemplate = function(provider, classID, specID, values)
    local s = { Values = values, Provider = provider, ProviderActive = true, ClassID = classID, SpecID = specID, LocalizedName = "Class: " .. tostring(specID), PerCharacterOptions = {} }
    PawnCommon.Scales[classID .. "-" .. tostring(specID)] = s
    return s
end
T.load(ADDONS .. "/Pawn/ClassicHawsJon.lua", "Pawn", {})
add()
local PU = T.loadAddon(DIR)
local total = 0
for id, melee in pairs({ [1] = true, [2] = false, [3] = false, [4] = true, [5] = false, [7] = false, [8] = false, [9] = false, [11] = false }) do
    T.classID = id
    local specs = PU.Choices()
    total = total + #specs
    eq(#specs, id == 11 and 4 or 3, "specs for class " .. id)
    for i, name in ipairs(specs) do
        eq(PawnCommon.Scales[name].SpecID, i, "order")
        if melee then check(PU.IsMelee(name), "weapon damage counts for " .. name) end
        print(("  class %d spec %d  melee=%s  off hand weapons=%s"):format(id, i, tostring(PU.IsMelee(name)), tostring(not PU.OffHandWeaponsBanned(name))))
    end
end
eq(total, 28, "specs in all")
print(T.checks .. " checks, live")
return T.failures
