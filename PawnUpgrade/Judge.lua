-- The verdict: is this item better than what you wear? Everything else in the addon asks here.
local _, PU = ...

local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
local MAIN, OFF = 16, 17
local MAIN_HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }
local OFF_HAND = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local HELD = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local TWO_HAND = "INVTYPE_2HWEAPON"
local DUAL_WIELD_SPELL = 674

-- Bag addons ask again every frame while the answer is nil, so an unfinished item is only looked at
-- twice a second, and given up on when it stays unfinished.
local RETRY, GIVE_UP = 0.5, 10

local verdicts, wearable = {}, {}
local firstTry, lastTry = {}, {}

function PU.ClearVerdicts()
    wipe(verdicts)
    wipe(lastTry)
    if PU.OnVerdictsCleared then PU.OnVerdictsCleared() end
end

-- After a new level or skill, which can change what the character may wear.
function PU.ForgetWearable() wipe(wearable) end

-- Bags changed: only verdicts that counted on another bag item can be different now.
function PU.BagsChanged()
    for link, v in pairs(verdicts) do
        if v and v.usesBags then verdicts[link] = nil end
    end
end

local function equipLocOf(link) return (select(4, C_Item.GetItemInfoInstant(link))) end
local function idOf(link) return (C_Item.GetItemInfoInstant(link)) end
PU.ItemID = idOf

local function isRed(color)
    return color and color.r and color.r > 0.9 and color.g < 0.25 and color.b < 0.25
end

-- Can this character ever wear it? The game paints what it can't in red (armor type, weapon skill,
-- class, profession). A level that is still to come doesn't count. nil while loading.
function PU.CanWear(link)
    local id = idOf(link)
    if wearable[id] ~= nil then return wearable[id] end
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return true end
    local data = C_TooltipInfo.GetHyperlink(link)
    if not (data and data.lines and #data.lines > 1) then return nil end
    local levelText = (ITEM_MIN_LEVEL or "Requires Level %d"):gsub("%%d", "%%d+")
    local can = true
    for i = 2, #data.lines do
        local line = data.lines[i]
        if isRed(line.rightColor) and (line.rightText or "") ~= "" then can = false end
        if isRed(line.leftColor) and (line.leftText or "") ~= "" and not line.leftText:find(levelText) then can = false end
    end
    wearable[id] = can
    return can
end

function PU.LevelOK(link)
    local level = select(5, C_Item.GetItemInfo(link))
    return (level or 0) <= UnitLevel("player")
end

-- "Use:" and most "Equip:" effects, which have no Pawn value.
function PU.HasEffect(link)
    return (C_Item.GetItemSpell and C_Item.GetItemSpell(link)) and true or false
end

local function canDualWield()
    if IsPlayerSpell and IsPlayerSpell(DUAL_WIELD_SPELL) then return true end
    if IsSpellKnown and IsSpellKnown(DUAL_WIELD_SPELL) then return true end
    local off = GetInventoryItemLink("player", OFF)
    return off and not HELD[equipLocOf(off) or ""] or false
end

-- Worn item in a slot: { link, loc, score }, false when empty, nil while loading.
local function worn(slot, name)
    local link = GetInventoryItemLink("player", slot)
    if not link then
        if GetInventoryItemID and GetInventoryItemID("player", slot) then return nil end
        return false
    end
    local score = PU.Score(link, name)
    if not score then return nil end
    return { link = link, loc = equipLocOf(link), score = score }
end

-- Calls fn(link, bag, slot, info) for everything in the bags.
function PU.EachBagItem(fn)
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink then fn(info.hyperlink, bag, slot, info) end
        end
    end
end

-- The best score in the bags for the other hand, for casters who could switch between staff and pair.
local function bestPartner(kinds, name)
    local best = 0
    PU.EachBagItem(function(link)
        if kinds[equipLocOf(link) or ""] and PU.LevelOK(link) and PU.CanWear(link) then
            best = math.max(best, PU.Score(link, name) or 0)
        end
    end)
    return best
end

-- mine / theirs are the scores to compare; `against` is the worn item it would replace.
local function verdict(v, slot, mine, theirs, against)
    v.slot, v.gain = slot, mine - theirs
    v.against = against and against.link or nil
    v.empty = not against
    if theirs > 0 then v.percent = (mine - theirs) / theirs * 100 end
    return v
end

-- One item into one of these slots: the emptiest or weakest one.
local function intoSlots(v, slots, mine, name)
    local pick, pickSlot
    for _, slot in ipairs(slots) do
        local w = worn(slot, name)
        if w == nil then return nil end
        -- A second copy of a worn item can only stand against that one (rings are often unique).
        if w and idOf(w.link) == idOf(v.link) then return verdict(v, slot, mine, w.score, w) end
        if pick == nil or (pick and (not w or w.score < pick.score)) then pick, pickSlot = w, slot end
    end
    return verdict(v, pickSlot, mine, pick and pick.score or 0, pick or nil)
end

local function weapon(v, loc, mine, name)
    v.usesBags = not PU.IsMelee(name)
    local main, off = worn(MAIN, name), worn(OFF, name)
    if main == nil or off == nil then return nil end
    local melee = PU.IsMelee(name)
    local wearsTwoHand = main and main.loc == TWO_HAND

    if loc == TWO_HAND then
        if wearsTwoHand or not (main or off) then return verdict(v, MAIN, mine, main and main.score or 0, main or nil) end
        if melee then
            if off then
                v.style = true
                return v
            end
            return verdict(v, MAIN, mine, main.score, main)
        end
        local pair = (main and main.score or 0) + (off and off.score or bestPartner(HELD, name))
        return verdict(v, MAIN, mine, pair, main or off)
    end

    if wearsTwoHand then
        if MAIN_HAND[loc] then
            return verdict(v, MAIN, mine + (melee and 0 or bestPartner(HELD, name)), main.score, main)
        end
        local partner = not melee and HELD[loc] and bestPartner(MAIN_HAND, name) or 0
        if partner == 0 then
            v.style = true
            return v
        end
        verdict(v, OFF, mine + partner, main.score, main)
        v.needsMainHand = true
        return v
    end

    if loc == "INVTYPE_WEAPON" then
        local slots = { MAIN }
        if canDualWield() and not PU.OffHandWeaponsBanned(name) and not (off and HELD[off.loc]) then slots[2] = OFF end
        return intoSlots(v, slots, mine, name)
    end
    return intoSlots(v, { OFF_HAND[loc] and OFF or MAIN }, mine, name)
end

local function judge(link, name)
    local _, _, _, _, _, _, _, _, loc = C_Item.GetItemInfo(link)
    if loc == nil then return nil end
    local isWeapon = MAIN_HAND[loc] or OFF_HAND[loc] or loc == TWO_HAND
    if not (SLOTS[loc] or isWeapon) then return false end
    local can = PU.CanWear(link)
    if can == nil then return nil end
    if not can then return false end
    local mine = PU.Score(link, name)
    if not mine then return nil end

    local v = { link = link, scale = name, score = mine, trinket = loc == "INVTYPE_TRINKET", levelOK = PU.LevelOK(link) }
    for _, slot in ipairs(isWeapon and { MAIN, OFF } or SLOTS[loc]) do
        if GetInventoryItemLink("player", slot) == link then
            v.worn = true
            return v
        end
    end
    if isWeapon then
        v = weapon(v, loc, mine, name)
    else
        v = intoSlots(v, SLOTS[loc], mine, name)
    end
    if not v or v.style then return v end

    v.effect = PU.HasEffect(link)
    v.againstEffect = v.against and PU.HasEffect(v.against) or false
    if mine > 0 and v.gain > 0 then
        v.upgrade = v.percent == nil or v.percent >= PU.db.minPercent - 1e-6
        -- An effect may be all a trinket is for, so points alone can't call a winner.
        if v.trinket and not v.empty and (v.effect or v.againstEffect or not v.percent) then v.upgrade = false end
    end
    return v
end

-- Anything that goes in a gear slot, known without loading the item.
function PU.IsGear(id)
    local loc = select(4, C_Item.GetItemInfoInstant(id)) or ""
    return (SLOTS[loc] or MAIN_HAND[loc] or OFF_HAND[loc] or loc == TWO_HAND) and true or false
end

-- For going through thousands of items once: the verdict isn't kept.
function PU.JudgeOnce(link)
    if verdicts[link] ~= nil then return verdicts[link] end
    local ok, v = pcall(judge, link, PU.ActiveScale())
    if ok then return v end
    if geterrorhandler then geterrorhandler()(v) end
    return false
end

-- A verdict table, false for things you can't wear, nil while loading or before a spec is picked.
function PU.Judge(link)
    local name = PU.active and PU.ActiveScale()
    if not (name and link) then return nil end
    local known = verdicts[link]
    if known ~= nil then return known end
    local now = GetTime()
    if lastTry[link] and now - lastTry[link] < RETRY then return nil end
    local ok, v = pcall(judge, link, name)
    if not ok then
        if geterrorhandler then geterrorhandler()(v) end
        v = false
    end
    if v == nil then
        firstTry[link] = firstTry[link] or now
        lastTry[link] = now
        if now - firstTry[link] < GIVE_UP then return nil end
        v = false
    else
        firstTry[link] = nil
    end
    verdicts[link] = v
    return v
end

-- true / false / nil (ask again), the way bag addons want it.
function PU.IsUpgrade(link, checkLevel)
    local v = PU.Judge(link)
    if not v then return v end
    if checkLevel and not v.levelOK then return false end
    return v.upgrade == true
end

-- "+12.3%", "empty slot", ...
function PU.GainText(v)
    if v.percent then return ("%+.1f%%"):format(v.percent) end
    if v.empty and v.score > 0 then return "fills an empty slot" end
    if v.gain and v.gain > 0 then return "better" end
    return "no value for you"
end
