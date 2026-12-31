-- Sets the other upgrade advisers while playing. Each setting is put back at logout, so
-- removing PawnUpgrade leaves the other addons the way they were.
local _, PU = ...

local restore = {}

local function override(id, get, set, value)
    if restore[id] then return end
    local ok, before = pcall(get)
    if not ok or before == value then return end
    if not pcall(set, value) then return end
    restore[id] = function()
        local fine, now = pcall(get)
        -- Changed by the player since: theirs stays.
        if fine and now == value then pcall(set, before) end
    end
end

local function overrideField(id, tbl, key, value)
    if type(tbl) ~= "table" then return end
    override(id, function() return tbl[key] end, function(v) tbl[key] = v end, value)
end

local function refreshPawnBags()
    if PawnBags and PawnBags.RefreshAll then pcall(PawnBags.RefreshAll, PawnBags) end
end

function PU.RestoreQuiet()
    for id, undo in pairs(restore) do
        undo()
        restore[id] = nil
    end
end

function PU.ApplyQuiet()
    PU.RestoreQuiet()
    -- Pawn draws these; PawnUpgrade decides what they say (Show.lua).
    for _, key in ipairs({ "ShowBagUpgradeAdvisor", "ShowLootUpgradeAdvisor", "ShowQuestUpgradeAdvisor" }) do
        overrideField("pawn." .. key, PawnCommon, key, PU.db.arrows)
    end
    if PU.Hides("rxp") then
        local rxp = type(RXP) == "table" and type(RXP.settings) == "table" and RXP.settings.profile
        overrideField("rxp.tooltip", rxp, "disableUpgradeTooltip", true)
        overrideField("rxp.quest", rxp, "enableQuestChoiceRecommendation", false)
    end
    local qol = type(OneForAll) == "table" and OneForAll.QoL
    if type(qol) == "table" and qol.Get and qol.Set then
        for what, key in pairs({ ofa = "gearValue", ofabis = "bisTip" }) do
            if PU.Hides(what) then
                override("ofa." .. key, function() return qol.Get(key) end, function(v) qol.Set(key, v) end, false)
            end
        end
    end
    refreshPawnBags()
end
