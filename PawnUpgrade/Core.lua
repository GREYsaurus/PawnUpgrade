-- PawnUpgrade: one verdict on your gear, from your own spec's Pawn weights.
-- Pawn is used as installed while the game runs; none of its code or numbers are in here.
local ADDON, PU = ...
_G.PawnUpgrade = PU

local PREFIX = "|cff33c24dPawnUpgrade|r: "
local READY_TRIES, READY_WAIT, ASK_DELAY = 40, 0.5, 4

local DEFAULTS = {
    arrows = true,         -- bag arrows, loot roll pop-ups and quest reward icons
    tooltip = true,
    minPercent = 1,        -- smaller gains are not called upgrades (0.1, 1 or 3)
    autoEquip = true,
    autoTrinkets = false,  -- trinket effects can't be scored
    announce = true,
    toast = true,          -- small pop-up above your character
    sellJunk = false,
    repair = false,
    auctionTab = true,
    auctionMax = 10000,    -- copper; false for no limit
    auctionAhead = false,  -- also list gear for the next few levels
}
-- Whose own hints to hide. OneForAll's best in slot lists are information, not a verdict.
local HIDE = { pawn = true, rxp = true, ofa = true, ofabis = false }

function PU.Print(msg)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg) end
end

function PU.PawnReady()
    return type(PawnIsReady) == "function" and PawnIsReady() and type(PawnCommon) == "table"
        and type(PawnCommon.Scales) == "table"
end

-- Each dual spec talent set keeps its own answer.
function PU.SetKey()
    -- Forever gives the surname where other versions give the realm
    local name, surname = UnitName("player")
    if surname and surname ~= "" then name = name .. " " .. surname end
    local key = name .. "-" .. GetRealmName()
    local get = C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup
    local ok, group = pcall(get or function() return 1 end)
    group = ok and tonumber(group) or 1
    return group > 1 and (key .. "#" .. group) or key
end

-- Settings used to be saved without the surname. Moves them to this character, the first one with that name to log in.
local function moveOldKeys()
    local name, surname = UnitName("player")
    if not surname or surname == "" then return end
    local old = name .. "-" .. GetRealmName()
    local new = name .. " " .. surname .. "-" .. GetRealmName()
    for _, saved in ipairs({ PU.db.spec, PU.db.keep, PU.db.auction or {} }) do
        for _, set in ipairs({ "", "#2" }) do
            if saved[new .. set] == nil then saved[new .. set] = saved[old .. set] end
            saved[old .. set] = nil
        end
    end
end

local function initDB()
    if type(PawnUpgradeDB) ~= "table" then PawnUpgradeDB = {} end
    local db = PawnUpgradeDB
    db.spec = db.spec or {} -- [character or character#talent set] = Pawn scale name
    db.keep = db.keep or {} -- [same key] = { [item ID] = true }: taken off by hand, never put back on by us
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    if db.quiet == nil then db.quiet = true end
    db.hide = db.hide or {}
    for k, v in pairs(HIDE) do
        if db.hide[k] == nil then db.hide[k] = v end
    end
    db.minimap = db.minimap or { angle = 200, hide = false }
    -- Left over from version 1, which worked through another addon.
    db.asked, db.custom, db.used, db.oneSpecLine = nil, nil, nil, nil
    PU.db = db
end

local function missingParts()
    local missing = {}
    for _, name in ipairs({ "PawnIsReady", "PawnGetItemData", "PawnGetSingleValueFromItem", "PawnIsScaleVisible" }) do
        if type(_G[name]) ~= "function" then missing[#missing + 1] = name end
    end
    return missing
end

function PU.Hides(what) return PU.db.quiet and PU.db.hide[what] or false end

-- Forgets every verdict and redraws whatever shows one.
function PU.RefreshAll()
    PU.ClearVerdicts()
    if type(PawnResetBags) == "function" then pcall(PawnResetBags) end
    if Baganator and Baganator.API and Baganator.API.RequestItemButtonsRefresh then
        pcall(Baganator.API.RequestItemButtonsRefresh)
    end
    if PU.RefreshOptions then PU.RefreshOptions() end
end

local refreshPending = false
function PU.QueueRefresh()
    if refreshPending then return end
    refreshPending = true
    C_Timer.After(0.1, function()
        refreshPending = false
        PU.RefreshAll()
    end)
end

-- Call after changing a setting that affects what other addons show.
function PU.SettingsChanged()
    if not PU.active then return end
    PU.ApplyQuiet()
    PU.RefreshAll()
    PU.QueueSweep()
end

local function askIfNeeded()
    if not PU.ActiveScale() then PU.ShowPicker() end
end

local function start()
    moveOldKeys()
    PU.active = true
    PU.InstallDisplays()
    PU.ApplyQuiet()
    PU.RefreshAll()
    PU.StartAutoEquip()
    PU.StartAuction()
    if C_AddOns and C_AddOns.IsAddOnLoaded("GearMatic") then
        PU.Print("GearMatic is on too, so you will see two verdicts and both can swap your gear. Turn GearMatic off in the AddOns list.")
    end
    C_Timer.After(ASK_DELAY, askIfNeeded)
end

local function waitForPawn(tries)
    if PU.PawnReady() then return start() end
    if tries <= 0 then return PU.Print("Pawn never finished loading. Try /reload.") end
    C_Timer.After(READY_WAIT, function() waitForPawn(tries - 1) end)
end

local function status()
    local name = PU.active and PU.ActiveScale()
    if name then
        PU.Print(("judging your gear as |cffffffff%s|r, with the weights from Pawn."):format(PU.Label(name)))
    else
        PU.Print("no spec picked yet. Type |cffffffff/pu|r to choose one.")
    end
    PU.Print(("Auto-equip %s, other addons' hints %s."):format(PU.db.autoEquip and "on" or "off", PU.db.quiet and "hidden" or "shown"))
end

local commands = {
    status = status,
    options = function() PU.OpenOptions() end,
    quiet = function()
        PU.db.quiet = not PU.db.quiet
        PU.SettingsChanged()
        status()
    end,
    equip = function() PU.EquipNow() end,
    forget = function()
        PU.db.keep[PU.SetKey()] = nil
        PU.Print("auto-equip may use the items you took off again.")
        PU.QueueSweep()
    end,
    minimap = function()
        PU.SetMinimapButton(PU.db.minimap.hide)
        PU.Print("minimap button " .. (PU.db.minimap.hide and "hidden. /pu minimap brings it back." or "shown."))
    end,
}
commands.settings, commands.config = commands.options, commands.options

SLASH_PAWNUPGRADE1 = "/pu"
SLASH_PAWNUPGRADE2 = "/pawnupgrade"
SlashCmdList.PAWNUPGRADE = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if PU.broken then return PU.Print(PU.broken) end
    if msg == "" or msg == "spec" then return PU.ShowPicker() end
    if commands[msg] then return commands[msg]() end
    PU.Print("|cffffffff/pu|r pick your spec, |cffffffff/pu options|r settings, |cffffffff/pu status|r what is in use, "
        .. "|cffffffff/pu equip|r put on upgrades now, |cffffffff/pu forget|r allow items you took off, "
        .. "|cffffffff/pu quiet|r other addons' hints, |cffffffff/pu minimap|r the button.")
end

-- Weapon skill going up a point fires the same event as learning a new skill; only the second matters.
local skillLines
local function newSkill()
    if not GetNumSkillLines then return not InCombatLockdown() end
    local count = GetNumSkillLines()
    local changed = count ~= skillLines
    skillLines = count
    return changed
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_LOGOUT", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        initDB()
        local missing = missingParts()
        if #missing > 0 then
            PU.broken = "switched off, because a Pawn update changed something it needs (" .. table.concat(missing, ", ") .. ")."
        end
    elseif event == "PLAYER_LOGIN" then
        if PU.broken then return PU.Print(PU.broken) end
        PU.CreateOptions()
        PU.SetMinimapButton(not PU.db.minimap.hide)
        waitForPawn(READY_TRIES)
    elseif event == "PLAYER_LOGOUT" then
        if PU.active then PU.RestoreQuiet() end
    elseif PU.active then
        if event == "SKILL_LINES_CHANGED" and not newSkill() then return end
        PU.ForgetWearable()
        PU.QueueRefresh()
        PU.QueueSweep()
        if event == "ACTIVE_TALENT_GROUP_CHANGED" then C_Timer.After(1, askIfNeeded) end
    end
end)
