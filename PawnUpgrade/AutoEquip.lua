-- Puts on upgrades from the bags, one at a time, out of combat. Leaves alone anything that would bind,
-- and anything you took off yourself.
local _, PU = ...

local BIND_ON_EQUIP = 2
local FISHING_POLE = 20 -- weapon subclass
local WAIT, MAX_TRIES = 1, 2

local expected = {} -- [slot] = item ID we are putting there
local lastWorn = {} -- [slot] = link
local tries, told = {}, {}
local queued, firstLook = false, true

local function keepOff()
    local key = PU.SetKey()
    PU.db.keep[key] = PU.db.keep[key] or {}
    return PU.db.keep[key]
end

local function busy()
    if InCombatLockdown() or UnitIsDeadOrGhost("player") then return true end
    -- These end without an event we listen to, so look again shortly.
    if CursorHasItem() or UnitCastingInfo and UnitCastingInfo("player") or UnitChannelInfo and UnitChannelInfo("player") then
        PU.QueueSweep(3)
        return true
    end
    for _, name in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame", "BankFrame", "AuctionHouseFrame", "AuctionFrame" }) do
        local f = _G[name]
        if f and f:IsShown() then return true end
    end
    return false
end

local function fishing()
    local link = GetInventoryItemLink("player", 16)
    if not link then return false end
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(link)
    return classID == 2 and subclassID == FISHING_POLE
end

local function freeSlots()
    local free = 0
    for bag = 0, NUM_BAG_SLOTS or 4 do free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0) end
    return free
end

-- Why an upgrade in the bags is not put on, or nil when it can be.
local function whyNot(link, info, v, manual)
    if select(14, C_Item.GetItemInfo(link)) == BIND_ON_EQUIP and not info.isBound then return "it would bind to you" end
    if v.trinket and not PU.db.autoTrinkets then return "trinkets are yours to choose" end
    if v.againstEffect and not v.trinket then return "what you wear has a special effect" end
    if keepOff()[PU.ItemID(link)] and not manual then return "you took it off" end
    if v.needsMainHand then return "it needs a one-hand weapon first" end
    if (v.slot == 16 or v.slot == 17) and fishing() then return "you are fishing" end
    if (tries[link] or 0) >= MAX_TRIES then return "the game refused it" end
    return nil
end

local function announce(text)
    if PU.db.announce then PU.Print(text) end
end

local function equippedToast(link, v)
    if PU.db.toast then PU.Toast(link, PU.GainText(v) .. (v.percent and " upgrade" or ""), "Equipped") end
end

local function putOn(best)
    local id = PU.ItemID(best.link)
    tries[best.link] = (tries[best.link] or 0) + 1
    expected[best.v.slot] = id
    -- A two-hander also empties the off hand.
    local loc = select(4, C_Item.GetItemInfoInstant(best.link))
    if loc == "INVTYPE_2HWEAPON" then expected[17] = 0 end
    C_Container.PickupContainerItem(best.bag, best.slot)
    if not CursorHasItem() then
        wipe(expected)
        return PU.QueueSweep()
    end
    EquipCursorItem(best.v.slot)
    C_Timer.After(WAIT, function()
        local now = GetInventoryItemLink("player", best.v.slot)
        if now and PU.ItemID(now) == id then
            tries[best.link] = nil
            told[id] = true
            announce("equipped " .. best.link .. " (" .. PU.GainText(best.v) .. ")")
            equippedToast(best.link, best.v)
        else
            local kind, cursorID = GetCursorInfo()
            if kind == "item" and cursorID == id then ClearCursor() end
        end
        wipe(expected)
        PU.QueueSweep()
    end)
end

local function sweep(manual)
    if not (PU.active and PU.ActiveScale()) then return end
    if not (PU.db.autoEquip or PU.db.announce or PU.db.toast or manual) then return end
    if next(expected) then return end
    if busy() then return end -- the matching "finished" event asks again
    PU.BagsChanged()
    local best, loading
    PU.EachBagItem(function(link, bag, slot, info)
        local v = PU.Judge(link)
        if v == nil and (C_Item.IsEquippableItem or function() end)(link) then loading = true end
        if not (v and v.upgrade and v.levelOK) or info.isLocked then return end
        local reason = whyNot(link, info, v, manual)
        if not reason and (PU.db.autoEquip or manual) then
            if not best or v.gain > best.v.gain then best = { link = link, bag = bag, slot = slot, v = v } end
        elseif not told[PU.ItemID(link)] then
            told[PU.ItemID(link)] = true
            if not firstLook and reason ~= "you took it off" then
                announce("upgrade in your bags: " .. link .. " (" .. PU.GainText(v) .. ")" .. (reason and ", not equipped: " .. reason or ""))
            end
        end
    end)
    firstLook = false
    if best then
        local twoHand = select(4, C_Item.GetItemInfoInstant(best.link)) == "INVTYPE_2HWEAPON"
        if twoHand and GetInventoryItemLink("player", 17) and freeSlots() < 1 then return end
        putOn(best)
    elseif manual and not loading then
        PU.Print("nothing better to put on.")
    end
    if loading and not best then PU.QueueSweep(3) end
end

function PU.QueueSweep(delay)
    if queued then return end
    queued = true
    C_Timer.After(delay or WAIT, function()
        queued = false
        sweep(false)
    end)
end

function PU.EquipNow()
    if not PU.ActiveScale() then return PU.ShowPicker() end
    if busy() then return PU.Print("can't change gear right now (combat, casting, or a vendor, mail, bank or trade window).") end
    wipe(tries)
    sweep(true)
end

-- Gear changed by hand: whatever in the bags would undo that choice is left alone from now on.
local function changedByHand(slot)
    local keep = keepOff()
    PU.ClearVerdicts()
    PU.EachBagItem(function(link)
        local v = PU.Judge(link)
        if v and v.upgrade and v.levelOK and (v.slot == slot or (slot == 17 and v.slot == 16)) then keep[PU.ItemID(link)] = true end
    end)
    local now = GetInventoryItemLink("player", slot)
    if now then keep[PU.ItemID(now)] = nil end
end

-- I put something on myself. careful, has to run before the verdicts are cleared
local function toastByHand(slot, link, before)
    local v = PU.Judge(link) -- the verdict from when it was still in the bags, if it was looked at there
    if not v then return end
    if not v.worn and v.slot == slot then
        if v.upgrade then equippedToast(link, v) end
        return
    end
    -- not looked at before, or it went on the other finger: compare with what was in this slot
    local isTwoHand = select(4, C_Item.GetItemInfoInstant(link)) == "INVTYPE_2HWEAPON"
    local wasTwoHand = before and select(4, C_Item.GetItemInfoInstant(before)) == "INVTYPE_2HWEAPON" or false
    if before and isTwoHand ~= wasTwoHand then return end -- a two-hander against one half of a pair says nothing
    local theirs = 0
    if before then theirs = PU.Score(before, v.scale) end
    if not theirs then return end -- still loading
    local gain = v.score - theirs
    local percent = theirs > 0 and gain / theirs * 100 or nil
    if gain <= 0 or (percent and percent < PU.db.minPercent - 1e-6) then return end
    equippedToast(link, { score = v.score, gain = gain, percent = percent, empty = not before })
end

local function onGearChanged(slot)
    local link = GetInventoryItemLink("player", slot)
    if link == lastWorn[slot] then return end
    local before = lastWorn[slot]
    lastWorn[slot] = link
    -- the link also changes when I enchant the item, that's not taking it off
    local sameItem = before and link and PU.ItemID(before) == PU.ItemID(link)
    if expected[slot] == nil and link and not sameItem and PU.db.toast then toastByHand(slot, link, before) end
    if expected[slot] == nil and before and not sameItem and PU.ActiveScale() then changedByHand(slot) end
    PU.QueueRefresh()
    PU.QueueSweep()
end

function PU.StartAutoEquip()
    for slot = 1, 18 do lastWorn[slot] = GetInventoryItemLink("player", slot) end
    local f = CreateFrame("Frame")
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "PLAYER_EQUIPMENT_CHANGED", "MERCHANT_CLOSED",
        "MAIL_CLOSED", "BANKFRAME_CLOSED", "TRADE_CLOSED", "PLAYER_UNGHOST", "PLAYER_ALIVE" }) do
        pcall(f.RegisterEvent, f, event)
    end
    f:SetScript("OnEvent", function(_, event, slot)
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            onGearChanged(slot)
        else
            PU.QueueSweep()
        end
    end)
    PU.QueueSweep(5)
end
