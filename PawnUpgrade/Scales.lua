-- Which Pawn scale is in use, and what an item is worth on it.
local _, PU = ...

local HUNTER, ROGUE = 3, 4 -- class IDs

local function usable(s)
    return type(s) == "table" and type(s.Values) == "table" and next(s.Values) ~= nil
        and (s.Provider == nil or s.ProviderActive)
end

-- "Warrior: Fury" reads as "Fury": the class is a given.
function PU.Label(name)
    local s = PawnCommon.Scales[name]
    local label = s and s.LocalizedName or name
    if s and s.Provider then label = label:match("^.-:%s*(.+)$") or label end
    return label
end

-- The Pawn scale picked for this character and talent set, or nil.
function PU.ActiveScale()
    local name = PU.db.spec[PU.SetKey()]
    return name and usable(PawnCommon.Scales[name]) and name or nil
end

-- What the picker offers: the class's spec scales in Pawn's order, then the player's own scales.
function PU.Choices()
    local _, _, classID = UnitClass("player")
    local specs, own = {}, {}
    for name, s in pairs(PawnCommon.Scales) do
        if usable(s) then
            if s.Provider then
                -- A scale without a spec is a helper list (Pawn's rogue off hand one), not a spec.
                if s.ClassID == classID and s.SpecID then specs[#specs + 1] = name end
            elseif s.PerCharacterOptions and PawnIsScaleVisible(name) then
                own[#own + 1] = name
            end
        end
    end
    table.sort(specs, function(a, b)
        local x, y = PawnCommon.Scales[a].SpecID, PawnCommon.Scales[b].SpecID
        if x ~= y then return x < y end
        return a < b
    end)
    table.sort(own)
    return specs, own
end

function PU.PickScale(name)
    local key = PU.SetKey()
    PU.db.spec[key] = name
    PU.db.keep[key] = nil
    PU.RefreshAll()
    PU.QueueSweep()
end

local function banned(name, stat)
    local v = PawnCommon.Scales[name].Values[stat]
    return type(v) == "number" and v <= (PawnIgnoreStatValue or -1000000)
end

function PU.OffHandWeaponsBanned(name)
    local s = PawnCommon.Scales[name]
    -- Pawn's rogue scales ban them only because Pawn keeps a separate rogue off hand list.
    if s.Provider and s.ClassID == ROGUE then return false end
    return banned(name, "IsOffHand")
end

-- Does weapon damage count? Then a two-hander and a pair can't be compared by adding points up.
function PU.IsMelee(name)
    local s = PawnCommon.Scales[name]
    local v = s.Values
    -- Hunters only carry melee weapons for the stats on them.
    if s.ClassID == HUNTER or (tonumber(v.RangedDps) or 0) > (tonumber(v.MeleeDps) or 0) then return false end
    for _, stat in ipairs({ "MeleeDps", "Dps", "MainHandDps", "TwoHandDps" }) do
        if (tonumber(v[stat]) or 0) > 0 then return true end
    end
    return false
end

-- Pawn's value for an item without its enchants, or nil while the item is loading.
function PU.Score(link, name)
    if not C_Item.GetItemInfo(link) then return nil end
    local ok, item = pcall(PawnGetItemData, link)
    if not ok or type(item) ~= "table" then return nil end
    local stats = item.UnenchantedStats
    if stats and stats.IsOffHand and banned(name, "IsOffHand") and not PU.OffHandWeaponsBanned(name)
        and type(PawnGetItemValue) == "function" then
        local plain = {}
        for k, v in pairs(stats) do
            if k ~= "IsOffHand" then plain[k] = v end
        end
        local fine, value = pcall(PawnGetItemValue, plain, item.Level, {}, name, false, false, true)
        return fine and tonumber(value) or nil
    end
    local fine, _, value = pcall(PawnGetSingleValueFromItem, item, name)
    return fine and tonumber(value) or nil
end
