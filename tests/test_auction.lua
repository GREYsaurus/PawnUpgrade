-- The auction house scan, its list and buying, against a stand-in auction house.
local DIR = ...
local check, eq, near = T.check, T.eq, T.near
T.class, T.classID, T.level = "WARRIOR", 1, 24
local clock = 1000000
function time() return clock + math.floor(T.now) end

PawnIgnoreStatValue = -1000000
PawnCommon = { Scales = { W2 = { Values = { Str = 1 }, Provider = "Classic", ProviderActive = true, ClassID = 1, SpecID = 2, LocalizedName = "Warrior: Fury", PerCharacterOptions = {} } } }
function PawnIsReady() return true end
function PawnIsScaleVisible() return false end

-- Items: strength comes from the bonus, as with "of the Bandit"
local ITEMS = { [1] = { "Helm", "INVTYPE_HEAD", 20 }, [2] = { "Late Helm", "INVTYPE_HEAD", 27 }, [3] = { "Far Helm", "INVTYPE_HEAD", 50 },
    [4] = { "Ore", "" , 1 }, [5] = { "Slow Ring", "INVTYPE_FINGER", 10 }, [6] = { "Plate", "INVTYPE_HEAD", 10, red = true } }
local STR = { [101] = 6, [102] = 12, [103] = 1 }
local NAMES = { [101] = "of the Bear", [102] = "of the Tiger", [103] = "of the Owl" }
local function name(id, bonus) return ITEMS[id][1] .. " " .. NAMES[bonus] end
local function link(id, bonus, maker) return ("|cnIQ2:|Hitem:%d::::::::24:1488:::1:%d::::::%s|h[%s]|h|r"):format(id, bonus, maker or "", name(id, bonus)) end
local function parse(l)
    if type(l) == "number" then return l end
    local id, bonus = l:match("item:(%d+)::::::::24:1488:::1:(%d+)")
    if not id then id, bonus = l:match("item:(%d+)::::::::::::1:(%d+)") end -- built from Auctionator's key
    return tonumber(id or l:match("item:(%d+)")), tonumber(bonus)
end
local cached, asked = { [5] = false }, {}
C_Item = {
    GetItemInfo = function(l)
        local id, bonus = parse(l)
        if not id or cached[id] == false then return nil end
        local i = ITEMS[id]
        return bonus and name(id, bonus) or i[1], l, 2, 20, i[3], "", "", 1, i[2], 1, 5, 0, 0, 2
    end,
    GetItemInfoInstant = function(l)
        local id = parse(l)
        return id, "", "", ITEMS[id] and ITEMS[id][2], 1, 4, 0
    end,
    GetItemSpell = function() end, IsEquippableItem = function() return true end,
    IsItemDataCachedByID = function(id) return cached[id] ~= false end,
    RequestLoadItemDataByID = function(id) asked[id] = (asked[id] or 0) + 1 end,
}
C_TooltipInfo = { GetHyperlink = function(l)
    local i, w = ITEMS[(parse(l))], { r = 1, g = 1, b = 1 }
    return { lines = { { leftText = "x", leftColor = w }, { leftText = "Head", leftColor = w, rightText = "Plate", rightColor = i.red and { r = 1, g = 0.1, b = 0.1 } or w } } }
end }
function PawnGetItemData(l)
    local _, b = parse(l)
    return { Link = l, Level = 20, Stats = { Str = STR[b] } }
end
function PawnGetSingleValueFromItem(i)
    local v = i.Stats.Str * PawnCommon.Scales.W2.Values.Str
    return v, v
end
local gear = { [1] = link(1, 101), [11] = link(5, 102), [12] = link(5, 102) }
function GetInventoryItemLink(_, s) return gear[s] end
function UnitIsDeadOrGhost() return false end
function CursorHasItem() return false end
C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerNumFreeSlots = function() return 0 end, GetContainerItemInfo = function() end }
local gold = 50000
function GetMoney() return gold end
C_AddOns = { IsAddOnLoaded = function() return false end }

-- The auction house
local auctions, listed, requests = {}, {}, 0
local function auction(id, bonus, price, o)
    o = o or {}
    auctions[#auctions + 1] = { id = id, link = link(id, bonus, #auctions), price = price, count = o.count or 1, owner = o.owner or "Someone" }
end
auction(1, 102, 9000)
auction(1, 102, 7000)
auction(1, 101, 100)
auction(1, 103, 50)
auction(2, 102, 500)
auction(3, 102, 500)
auction(4, 101, 10, { count = 20 })
auction(6, 102, 10)
auction(1, 102, 1, { owner = "Tester" })
auction(1, 102, 0)
for _ = 1, 2500 do auction(4, 101, 10) end
auction(5, 102, 10)
ITEMS[7] = { "Good Ring", "INVTYPE_FINGER", 10 }
STR[104], NAMES[104] = 24, "of Kings"
cached[7] = false
auction(7, 104, 20000)
local queries, bids, results, ready = {}, {}, {}, true
C_AuctionHouse = {
    ReplicateItems = function()
        requests = requests + 1
        listed = auctions
    end,
    GetNumReplicateItems = function() return #listed end,
    GetReplicateItemInfo = function(i)
        local a = listed[i + 1]
        return a.id, 1, a.count, 2, true, 1, "", 0, 0, a.price, 0, nil, nil, a.owner, a.owner, 0, a.id, cached[a.id] ~= false
    end,
    GetReplicateItemLink = function(i) return listed[i + 1].link end,
    IsThrottledMessageSystemReady = function() return ready end,
    SendBrowseQuery = function(q) queries[#queries + 1] = q.searchString end,
    GetBrowseResults = function() return { { itemKey = { itemID = 1, itemSuffix = 1 } }, { itemKey = { itemID = 1, itemSuffix = 2 } }, { itemKey = { itemID = 9 } } } end,
    GetItemKeyInfo = function(k) return { itemName = name(1, k.itemSuffix == 2 and 102 or 101) } end,
    SendSearchQuery = function(k) queries[#queries + 1] = k end,
    GetNumItemSearchResults = function() return #results end,
    GetItemSearchResultInfo = function(_, i) return results[i] end,
    PlaceBid = function(id, price) bids[#bids + 1] = id .. ":" .. price end,
}
AuctionHouseFrame = CreateFrame("Frame")
AuctionHouseFrame.Tabs = { CreateFrame("Frame") }
AuctionHouseFrame.SetDisplayMode = function() end
function PanelTemplates_TabResize() end
function PanelTemplates_DeselectTab() end
function PanelTemplates_SelectTab() end

PawnUpgradeDB = { spec = { ["Tester-Realm"] = "W2" }, autoEquip = false, announce = false, toast = false }
local PU = T.loadAddon(DIR)
local A = PU.Auction
T.fire("ADDON_LOADED", "PawnUpgrade")
T.fire("PLAYER_LOGIN")
T.wait(10)

local f
local function set(widget, key, fn) rawset(widget, key, fn) end
local function openTab()
    T.fire("AUCTION_HOUSE_SHOW")
    T.wait(0.1)
    f = PawnUpgradeAuctionFrame
    set(f.buy, "SetEnabled", function(self, on) self.on = on end)
    set(f.scan, "SetEnabled", function(self, on) self.on = on end)
    PawnUpgradeAuctionTab.scripts.OnClick()
    f.scripts.OnShow(f)
    T.wait(1)
end
local function names()
    local out = {}
    for _, r in ipairs(A.results) do out[#out + 1] = r.offer.name .. "=" .. r.offer.price end
    table.sort(out)
    return table.concat(out, ", ")
end
local function rowsShown()
    local out = {}
    for _, w in ipairs(T.frames) do
        if w.cells and w.shown and w.result then out[#out + 1] = w.result.offer.name end
    end
    return table.concat(out, ", "), #out
end
local function clickRow(n)
    for _, w in ipairs(T.frames) do
        if w.cells and w.shown and w.result and w.result.offer.name == n then
            w.scripts.OnClick(w)
            return true
        end
    end
end

-- Scanning
openTab()
check(f.status.text:find("No scan yet", 1, true), "asks for a scan: " .. f.status.text)
check(not f.progress.shown, "no bar before a scan")
local seen, last, backwards = {}, 0, false
set(f.progress, "SetValue", function(_, v)
    if v < last then backwards = true end
    last, seen[A.state] = v, f.progress.count.text
end)
f.scan.scripts.OnClick()
eq(A.state, "waiting", "waits for the server")
check(f.progress.shown, "bar during a scan")
eq(f.progress.percent.text, "0%", "starts at 0")
T.wait(3.5)
check(f.progress.count.text:find("3 seconds", 1, true), "counts the wait: " .. f.progress.count.text)
eq(requests, 1, "asks once")
f.scan.scripts.OnClick()
eq(requests, 1, "a second click does nothing")
T.fire("REPLICATE_ITEM_LIST_UPDATE")
T.wait(1)
eq(A.state, "loading", "waits for unknown items")
eq(f.progress.step.text, "Step 3 of 4: loading items", "names the step")
eq(f.progress.count.text, "0 of 2", "items loaded")
eq(asked[7], 1, "asks the game for each once")
cached[7], cached[5] = nil, nil
T.wait(3)
eq(A.state, "idle", "done")
check(not f.progress.shown, "bar gone afterwards")
check(not backwards, "never goes backwards")
check(last > 0.6 and last <= 1, "bar reached the last step: " .. last)
check(seen.reading and seen.checking, "drew every step")
eq(names(), "Good Ring of Kings=20000, Helm of the Tiger=7000, Late Helm of the Tiger=500", "lowest price per bonus; no downgrades, plate, own auctions or bids")
near(A.results[1].v.percent, 100, "percent")
eq(rowsShown(), "Helm of the Tiger", "1 gold limit and own level by default")
check(f.status.text:find("1 more over your max price", 1, true), "says what the limit hides: " .. f.status.text)
check(not f.scan.on and f.scan.text:find("Scan in 15 min", 1, true), "shows the wait: " .. f.scan.text)
local function setMax(gold, silver)
    f.maxGold.text, f.maxSilver.text = gold, silver
    f.maxSilver.scripts.OnEditFocusLost(f.maxSilver)
    return PU.db.auctionMax
end
eq(f.maxGold.text, "1", "default shown in gold")
eq(f.maxSilver.text, "", "no silver by default")
eq(setMax("", "50"), 5000, "silver only")
eq(f.maxGold.text, "", "gold stays empty")
eq(f.maxSilver.text, "50", "silver kept")
eq(setMax("", "150"), 15000, "silver over 99")
eq(f.maxGold.text .. "/" .. f.maxSilver.text, "1/50", "carried into gold")
eq(setMax("abc", "-5"), false, "nonsense is no limit")
eq(setMax("2,5", ""), 25000, "max price")
eq(f.maxSilver.text, "50", "half a gold shown as silver")
eq(select(2, rowsShown()), 2, "ring now in reach")
eq(setMax("", ""), false, "no limit")
f.ahead.checked = true
f.ahead.scripts.OnClick(f.ahead)
eq(select(2, rowsShown()), 3, "next levels too")
T.fire("REPLICATE_ITEM_LIST_UPDATE")
eq(A.state, "idle", "the same list isn't read again")
MenuUtil = { CreateContextMenu = function(_, fn) fn(nil, { CreateRadio = function(_, label, _, pick)
    if label == "Finger" then pick() end
end }) end }
f.slot.scripts.OnClick(f.slot)
eq(rowsShown(), "Good Ring of Kings", "slot filter")
MenuUtil.CreateContextMenu = function(_, fn) fn(nil, { CreateRadio = function(_, label, _, pick)
    if label == "All slots" then pick() end
end }) end
f.slot.scripts.OnClick(f.slot)

-- Buying
ready = false
check(clickRow("Helm of the Tiger"), "row clicked")
eq(#queries, 0, "waits until the game takes a question")
ready = true
T.wait(1)
eq(queries[1], "Helm of the Tiger", "looks the item up")
check(not f.buy.on, "can't buy yet")
f.buy.scripts.OnClick()
eq(#bids, 0, "nor by clicking")
T.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
eq(queries[2].itemSuffix, 2, "the right bonus")
results = { { auctionID = 5, buyoutAmount = 60, itemLink = link(1, 101) }, { auctionID = 6, buyoutAmount = 70, itemLink = link(1, 102), containsOwnerItem = true },
    { auctionID = 7, buyoutAmount = 60000, itemLink = link(1, 102) }, { auctionID = 8, buyoutAmount = nil, itemLink = link(1, 102) } }
T.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1 })
check(not f.buy.on and f.buyText.text:find("not enough gold", 1, true), "too expensive now")
f.buy.scripts.OnClick()
eq(#bids, 0, "doesn't try")
results[3].buyoutAmount = 8000
T.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1 })
check(f.buy.on and f.buyText.text:find("80|cffc7c7cfs", 1, true), "live price: " .. f.buyText.text)
f.buy.scripts.OnClick()
eq(bids[1], "7:8000", "buys that auction at that price")
f.buy.scripts.OnClick()
eq(#bids, 1, "only once")
T.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 7)
check(T.said("bought ") and not names():find("Helm of the Tiger=8000", 1, true), "bought and off the list")
clickRow("Late Helm of the Tiger")
C_AuctionHouse.GetBrowseResults = function() return {} end
T.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(T.said("is not for sale any more"), "sold to someone else")
eq(names(), "Good Ring of Kings=20000", "gone from the list")

-- Gear changes, closing, a /reload
gear[1] = link(1, 103)
PU.RefreshAll()
T.wait(2)
check(names():find("Helm of the Bear=100", 1, true), "worse gear: more upgrades: " .. names())
T.fire("AUCTION_HOUSE_CLOSED")
eq(A.state, "idle", "closed")
check(A.lookup == nil, "lookup dropped")
eq(#PU.db.auction["Tester-Realm"].offers, 2, "upgrades saved")
local before = PawnUpgradeDB
T.frames, T.timers, listed = {}, {}, {}
PawnUpgradeDB = before
PU = T.loadAddon(DIR)
A = PU.Auction
T.fire("ADDON_LOADED", "PawnUpgrade")
T.fire("PLAYER_LOGIN")
T.wait(10)
openTab()
eq(names(), "Good Ring of Kings=20000, Helm of the Bear=100", "last scan is back after a /reload")
f.scan.scripts.OnClick()
eq(requests, 1, "no request inside the 15 minutes")
check(T.said("every 15 minutes"), "says why")
clock = clock + 1000
f.scan.scripts.OnClick()
eq(requests, 2, "allowed again")
T.fire("AUCTION_HOUSE_CLOSED")
T.wait(70)
eq(A.state, "idle", "closing stops a scan")

-- Requests the game drops or doesn't answer
function date(_, t) return "at" .. t end
local DROPPED = "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"
clock = clock + 2000
C_AuctionHouse.ReplicateItems = (function(old) return function()
    old()
    listed = {}
end end)(C_AuctionHouse.ReplicateItems)
openTab()
requests, ready = 0, false
f.scan.scripts.OnClick()
T.wait(2)
eq(requests, 0, "holds the request while the game is busy")
check(f.progress.shown, "bar meanwhile")
ready = true
T.wait(1)
eq(requests, 1, "sends once the game is ready")
ready = false
T.fire(DROPPED)
T.fire(DROPPED)
T.wait(1)
eq(requests, 1, "dropped: waits for its turn")
ready = true
T.wait(1)
eq(requests, 2, "then sends again, once")
for _ = 1, 10 do
    T.fire(DROPPED)
    T.wait(0.5)
end
eq(requests, 6, "but not for ever")
T.wait(70)
eq(A.state, "idle", "gives up")
check(f.status.text:find("didn't answer", 1, true), "says so on the tab: " .. f.status.text)
clock = clock + 60
f.scan.scripts.OnClick()
check(not f.status.text:find("answer", 1, true), "a new try clears it")
T.wait(70)
check(f.status.text:find("already asked for", 1, true), "explains the 15 minutes: " .. f.status.text)
T.fire(DROPPED)
T.wait(1)
eq(requests, 7, "nothing is sent after giving up")
clock = clock + 1000
f.scan.scripts.OnClick()
T.wait(1)
listed = auctions
T.fire("REPLICATE_ITEM_LIST_UPDATE")
T.wait(20)
eq(A.state, "idle", "works afterwards")
check(f.status.text:find("upgrades, scanned", 1, true), "list again: " .. f.status.text)
T.fire("AUCTION_HOUSE_CLOSED")
PU.db.auctionTab = false
T.fire("AUCTION_HOUSE_SHOW")
T.wait(1)
check(not PawnUpgradeAuctionTab.shown, "tab switched off")


-- With Auctionator
local E = { ScanProgress = "p", ScanComplete = "c", ScanFailed = "f" }
local listener, started = nil, 0
local day = tostring(math.floor(time() / 86400))
local scan = { doingFullScan = false }
function scan:InitiateScan()
    started = started + 1
    self.doingFullScan = true
end
Auctionator = {
    Constants = { IsForever = true, SCAN_DAY_0 = 0 }, Utilities = { SuffixBonusIDs = { [101] = 7, [102] = 12, [103] = 4, [104] = 1 } },
    State = { CurrentRealm = "R", IncrementalScanFrameRef = scan }, SavedState = { TimeOfLastBrowseScan = time() + 1 },
    IncrementalScan = { Events = E }, EventBus = { Register = function(_, l) listener = l end },
    Database = { ProcessScan = function() end, db = { suffixes = true, version = 2,
        ["gr:1:12"] = { m = 900, h = { [day] = 900 } }, ["1"] = { m = 100, h = { [day] = 100 } }, ["gr:1:4"] = { m = 5, h = { [day] = 5 } },
        ["gr:2:12"] = { m = 300, h = { ["1"] = 300 } }, ["gr:3:12"] = { m = 1, h = { [day] = 1 } }, ["4"] = { m = 1, h = { [day] = 1 } } } },
}
local function finish(info)
    scan.doingFullScan = false
    Auctionator.Database:ProcessScan(info)
    listener:ReceiveEvent(E.ScanComplete, {})
end
gear[1] = link(1, 101)
PawnUpgradeDB.auctionTab = true
PawnUpgradeDB.auctionMax = false
PawnUpgradeDB.auction = {}
T.frames, T.timers, listed, requests = {}, {}, {}, 0
PU = T.loadAddon(DIR)
A = PU.Auction
T.fire("ADDON_LOADED", "PawnUpgrade")
T.fire("PLAYER_LOGIN")
T.wait(10)
openTab()
T.wait(3)
eq(names(), "Helm of the Tiger=900", "today's saved prices: right bonus, not the plain key, not an old day")
check(A.results[1].offer.link:find("|h[Helm of the Tiger]|h", 1, true), "full link: " .. A.results[1].offer.link)
check(f.status.text:find("from Auctionator's scan", 1, true) and f.scan.on, "says where from, and can scan: " .. f.status.text)
f.scan.scripts.OnClick()
eq(started, 1, "starts Auctionator's scan")
eq(requests, 0, "not the game's full list")
check(f.progress.shown, "bar")
f.scan.scripts.OnClick()
eq(started, 1, "once")
listener:ReceiveEvent(E.ScanProgress, 0.5)
eq(f.progress.percent.text, "30%", "Auctionator's progress")
finish({ ["gr:1:12"] = { { price = 700 }, { price = 600 } }, ["1"] = { { price = 600 } }, ["gr:2:12"] = { { price = 400 } }, ["7"] = { { price = 0 } } })
T.wait(3)
eq(names(), "Helm of the Tiger=600, Late Helm of the Tiger=400", "result of the scan")
eq(A.state, "idle", "finished")
check(not f.progress.shown, "no bar")
f.scan.scripts.OnClick()
eq(started, 2, "again at once, no 15 minutes")
listener:ReceiveEvent(E.ScanFailed)
check(f.status.text:find("didn't finish", 1, true), "failed: " .. f.status.text)
local asks = #queries
clickRow("Helm of the Tiger")
eq(#queries, asks, "no lookup in the middle of a scan")
scan.doingFullScan = false
f.scan.scripts.OnClick()
T.wait(70)
check(f.status.text:find("scan stopped", 1, true), "silent: " .. f.status.text)
scan.doingFullScan = false
C_AuctionHouse.GetBrowseResults = function() return { { itemKey = { itemID = 1, itemSuffix = 2 } } } end
clickRow("Helm of the Tiger")
T.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
STR[105], STR[106], NAMES[105], NAMES[106] = 1, 12, "of the Tiger", "of the Tiger"
results = { { auctionID = 20, buyoutAmount = 10, itemLink = link(1, 105) }, { auctionID = 21, buyoutAmount = 20, itemLink = link(1, 106) } }
T.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1 })
f.buy.scripts.OnClick()
eq(bids[#bids], "21:20", "a twin bonus only when it is an upgrade itself")
T.fire("AUCTION_HOUSE_CLOSED")
check(A.problem == nil, "closed clean")

-- A big list: clicking and buying must not go through all of it again
local big = {}
for i = 1001, 3250 do
    ITEMS[i] = { "Big" .. i, i % 2 == 0 and "INVTYPE_HEAD" or "INVTYPE_FINGER", 1 + i % 20 }
    big["gr:" .. i .. ":1"] = { { price = i } }
end
openTab()
f.scan.scripts.OnClick()
finish(big)
T.wait(30)
eq(#A.results, 2250, "all of them are upgrades")
local lookups, realInfo = 0, C_Item.GetItemInfo
C_Item.GetItemInfo = function(l)
    lookups = lookups + 1
    return realInfo(l)
end
local sorts, realSort = 0, table.sort
table.sort = function(...)
    sorts = sorts + 1
    return realSort(...)
end
local function marked()
    local out = {}
    for _, w in ipairs(T.frames) do
        if w.cells and w.shown and w.mark.shown then out[#out + 1] = w.result.offer.name end
    end
    return table.concat(out, ", ")
end
local first
for _, w in ipairs(T.frames) do
    if w.cells and w.shown and w.result then
        first = w.result.offer
        break
    end
end
C_AuctionHouse.GetBrowseResults = function() return { { itemKey = { itemID = first.id, itemSuffix = 1 } } } end
C_AuctionHouse.GetItemKeyInfo = function() return { itemName = first.name } end
eq(f.gold.text, "Your gold: " .. PU.Money(gold), "shows my gold")
gold = gold - 12345
T.fire("PLAYER_MONEY")
eq(f.gold.text, "Your gold: " .. PU.Money(gold), "and keeps up with it")
gold = gold + 12345
clickRow(first.name)
eq(marked(), first.name, "the clicked row is marked")
check(f.buyText.text:find("Looking up", 1, true), "looks it up: " .. f.buyText.text)
T.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
results = { { auctionID = 30, buyoutAmount = first.price, itemLink = first.link } }
T.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = first.id })
check(f.buy.on, "can buy it")
f.buy.scripts.OnClick()
check(f.buyText.text:find("Buying", 1, true), "says it's buying: " .. f.buyText.text)
eq(sorts, 0, "the list isn't sorted again for any of that")
T.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 30)
eq(#A.results, 2249, "bought and off the big list")
eq(marked(), "", "nothing marked any more")
eq(sorts, 1, "sorted once without it")
check(lookups < 10, "levels aren't asked for again: " .. lookups)
-- only what fits on screen is drawn, and scrolling brings up the rest
local function places()
    local low, high, count = nil, nil, 0
    for _, w in ipairs(T.frames) do
        if w.cells and w.shown then
            count = count + 1
            if not low or w.place < low then low = w.place end
            if not high or w.place > high then high = w.place end
        end
    end
    return low .. "-" .. high .. " in " .. count
end
eq(places(), "1-25 in 25", "draws the top of the list")
local atPlace = {}
for _, w in ipairs(T.frames) do
    if w.cells and w.shown then atPlace[w.place] = w end
end
local offset = 24 * 10
set(f.scroll, "GetVerticalScroll", function() return offset end)
f.scroll.scripts.OnVerticalScroll(f.scroll, offset)
eq(places(), "11-35 in 25", "scrolled down 10 rows")
check(atPlace[15].place == 15, "a row still on screen stays the same one")
local unique = {}
for _, w in ipairs(T.frames) do
    if w.cells and w.shown then
        check(not unique[w.result], "no item twice")
        unique[w.result] = true
        check(w.cells.name.text:find(w.result.offer.name, 1, true), "text matches its item")
    end
end
offset = 24 * 5000
f.scroll.scripts.OnVerticalScroll(f.scroll, offset)
eq(places(), "176-200 in 25", "never past the end")
offset = 0
f.scroll.scripts.OnVerticalScroll(f.scroll, offset)
eq(places(), "1-25 in 25", "back at the top")
eq(sorts, 1, "scrolling doesn't sort")
-- another price than in the scan
local second
for _, w in ipairs(T.frames) do
    if w.cells and w.shown and w.result then
        second = w.result.offer
        break
    end
end
first = second
clickRow(second.name)
T.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
results = { { auctionID = 31, buyoutAmount = 49999, itemLink = second.link } }
T.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = second.id })
eq(sorts, 2, "a new price sorts the list again")
local priceShown
for _, w in ipairs(T.frames) do
    if w.cells and w.shown and w.result and w.result.offer == second then priceShown = w.cells.price.text end
end
eq(priceShown or PU.Money(49999), PU.Money(49999), "and shows in its row")
check(f.buyText.text:find(PU.Money(49999), 1, true), "and next to Buy: " .. f.buyText.text)
table.sort, C_Item.GetItemInfo = realSort, realInfo
T.fire("AUCTION_HOUSE_CLOSED")

print(T.checks .. " checks, auction house")
return T.failures
