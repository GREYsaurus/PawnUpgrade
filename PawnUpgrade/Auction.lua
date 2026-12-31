-- Finds upgrades in the auction house: reads the game's own full list (which it hands out once every
-- 15 minutes, to all addons together), keeps the lowest buyout of each piece of gear, and judges those.
-- With Auctionator installed it uses that addon's scan and prices instead, which have no 15 minute limit.
-- Also looks up one item live and buys it. AuctionTab.lua draws it.
local _, PU = ...

local WAIT_BETWEEN, SERVER_TIMEOUT = 15 * 60, 60
local READ_PER_FRAME, CHECK_MS = 1000, 6
local BUSY_LIMIT, MAX_RESENDS = 20, 5 -- seconds to wait for the game to accept a request; tries after a dropped one
local LOAD_LIMIT = 15        -- seconds to wait for items the game hasn't loaded yet
local KEEP_SAVED = 24 * 3600
local LEVELS_AHEAD = 5
local LOOKUP_TIMEOUT = 12

local A = { state = "idle", done = 0, total = 0, results = {}, LEVELS_AHEAD = LEVELS_AHEAD }
PU.Auction = A

local offers            -- [key] = { key, link, name, id, price }; nil before the first scan
local partial = false   -- the offers are only the saved upgrades of an earlier session
local judged = {}       -- [key] = verdict or false
local run = 0           -- goes up to stop whatever is still going on
local lastRead, lastTotal = nil, 0
local open = false

local function changed() if A.OnChange then A.OnChange() end end
-- A.scanning is true during a real scan, and not while the known offers are only checked again.
local function setState(state, done, total)
    A.state, A.done, A.total = state, done or 0, total or 0
    if state == "idle" then A.scanning = false end
    changed()
end

-- How much of the whole scan is done, 0 to 1: each step has its own stretch of the bar.
local STRETCH = { auctionator = { 0, 0.6 }, waiting = { 0, 0 }, reading = { 0, 0.4 }, loading = { 0.4, 0.6 }, checking = { 0.6, 1 } }
function A.Fraction()
    local stretch = STRETCH[A.state]
    if not stretch then return 1 end
    local part = A.total > 0 and math.min(1, A.done / A.total) or 0
    return stretch[1] + (stretch[2] - stretch[1]) * part
end

-- "Fighter Broadsword of the Bandit" and "... of the Bear" share an item ID but not their bonus. What
-- else is in a link (who made it, your level) doesn't matter here.
local function describe(link)
    local fields = {}
    for field in ((link:match("item:([%-%d:]*)") or "") .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = field end
    local name = link:match("%[(.-)%]")
    if not fields[1] or fields[1] == "" or not name or name == "" then return nil end
    local bonuses = tonumber(fields[13]) or 0
    local key = { fields[1], fields[7] or "" }
    for i = 14, 13 + bonuses do key[#key + 1] = fields[i] or "" end
    return table.concat(key, ":"), name
end
A.Describe = describe

local function saved()
    PU.db.auction = PU.db.auction or {}
    return PU.db.auction
end

function A.Age()
    return A.time and time() - A.time or nil
end

-- Auctionator's page by page scanner, if that addon is there and still looks the way this file expects.
local function scanner()
    local other = Auctionator
    local frame = other and other.State and other.State.IncrementalScanFrameRef
    return frame and frame.InitiateScan and A.listening and frame or nil
end
function A.UsesAuctionator() return scanner() ~= nil end

function A.WaitLeft()
    if scanner() then return 0 end
    return math.max(0, WAIT_BETWEEN - (time() - (PU.db.auctionLast or 0)))
end

function A.HasOffers() return offers ~= nil and not partial end

-- Judging -------------------------------------------------------------------------------
local function finishCheck()
    local best = {}
    for key, offer in pairs(offers) do
        local v = judged[key]
        if v then
            -- The same bonus can exist in two versions with the same name and stats: show the cheaper.
            local same = offer.name .. "|" .. tostring(v.score)
            if not best[same] or offer.price < best[same].offer.price then best[same] = { offer = offer, v = v } end
        end
    end
    wipe(A.results)
    for _, result in pairs(best) do A.results[#A.results + 1] = result end
    if not partial then
        local list = {}
        for _, result in ipairs(A.results) do list[#list + 1] = { result.offer.link, result.offer.price } end
        saved()[PU.SetKey()] = { time = A.time, offers = list }
    end
    setState("idle")
end

local function judgeOffer(offer)
    -- The plain item first: it needs the same level, and the game loads it once for all its bonuses.
    local _, _, _, _, level = C_Item.GetItemInfo(offer.id)
    if not level then return nil end
    if level > UnitLevel("player") + LEVELS_AHEAD then return false end
    local name, link, quality = C_Item.GetItemInfo(offer.link)
    if not name then return nil end
    if not offer.name then -- from Auctionator, so not a full link yet
        if not link or describe(link) ~= offer.key then
            local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            link = (color and color.hex or "|cffffffff") .. "|H" .. offer.link .. "|h[" .. name .. "]|h|r"
        end
        offer.name, offer.link = name, link
    end
    local v = PU.JudgeOnce(offer.link)
    if v == nil then return nil end
    return v and v.upgrade and v or false
end

local function check()
    run = run + 1
    local mine = run
    if not offers then return setState("idle") end
    if not PU.ActiveScale() then
        wipe(A.results)
        return setState("idle")
    end
    local todo = {}
    for key, offer in pairs(offers) do
        if judged[key] == nil then todo[#todo + 1] = offer end
    end
    local total, done, later, giveUp = #todo, 0, {}, nil
    local at = 1
    setState("checking", 0, total)
    local function step()
        if mine ~= run then return end
        local started = debugprofilestop and debugprofilestop()
        local n = 0
        while at <= #todo do
            local offer = todo[at]
            at, n = at + 1, n + 1
            local v = judgeOffer(offer)
            if v == nil then later[#later + 1] = offer else judged[offer.key], done = v, done + 1 end
            if started and debugprofilestop() - started > CHECK_MS or n >= 500 then break end
        end
        A.done = done
        changed()
        if at <= #todo then return C_Timer.After(0, step) end
        giveUp = giveUp or GetTime() + LOAD_LIMIT -- everything was asked for once
        if #later == 0 or GetTime() > giveUp then return finishCheck() end
        todo, later, at = later, {}, 1
        C_Timer.After(0.5, step)
    end
    step()
end

-- Gear, spec, weights or settings changed.
local recheckPending = false
function PU.OnVerdictsCleared()
    wipe(judged)
    if not open or recheckPending then return end
    recheckPending = true
    C_Timer.After(0.5, function()
        recheckPending = false
        if open and A.shown and (A.state == "idle" or A.state == "checking") then
            if A.HasOffers() then check() else A.Show() end
        end
    end)
end

-- Auctionator ---------------------------------------------------------------------------
-- Its prices are kept per item and bonus: "gr:15231:15" is item 15231 with its bonus number 15, and
-- "15231" is the lowest price of any bonus, or of an item that has none.
local AUCTIONATOR_SILENT = 60
local heard = 0          -- when Auctionator last reported progress
local processed          -- what it is saving now: [key] = { { price }, ... }
local latest             -- { time, offers } of its last scan while this addon was listening
local emptyTime

local function collect(prices)
    local bonusOf, found, plain, hasBonus, isGear = {}, {}, {}, {}, {}
    for bonus, number in pairs(Auctionator.Utilities.SuffixBonusIDs) do bonusOf[number] = bonus end
    local function add(id, link, price)
        if isGear[id] == nil then isGear[id] = PU.IsGear(id) end
        if not isGear[id] then return end
        local key = id .. ":" .. (link:match(":1:(%d+)$") and ":" .. link:match(":1:(%d+)$") or "")
        found[key] = { key = key, link = link, id = id, price = price }
    end
    for key, price in pairs(prices) do
        local id, number = key:match("^gr:(%d+):(%d+)$")
        if id then
            hasBonus[id] = true
            local bonus = bonusOf[tonumber(number)]
            if bonus then add(tonumber(id), "item:" .. id .. (":"):rep(12) .. "1:" .. bonus, price) end
        elseif key:match("^%d+$") then
            plain[key] = price
        end
    end
    for id, price in pairs(plain) do
        if not hasBonus[id] then add(tonumber(id), "item:" .. id, price) end
    end
    return next(found) and found or nil
end

local function auctionatorTime()
    if not A.listening then return nil end
    if latest then return latest.time end
    local realm = Auctionator.State.CurrentRealm
    local t = PU.db.auctionatorTime and realm and PU.db.auctionatorTime[realm]
        or Auctionator.SavedState and Auctionator.SavedState.TimeOfLastBrowseScan
    return t and time() - t < KEEP_SAVED and t or nil
end

-- From its saved prices: only what it saw on the day of its last scan.
local function savedPrices(t)
    local day = tostring(math.floor((t - Auctionator.Constants.SCAN_DAY_0) / 86400))
    local prices = {}
    for key, entry in pairs(Auctionator.Database.db) do
        if type(entry) == "table" and type(entry.h) == "table" and entry.h[day] and (entry.m or 0) > 0 then prices[key] = entry.m end
    end
    return collect(prices)
end

local function useAuctionator(t)
    local found = latest and latest.offers or savedPrices(t)
    if not found then
        emptyTime = t
        return false
    end
    offers, partial, A.time = found, false, t
    wipe(judged)
    A.scanning, A.problem, A.viaAuctionator = true, nil, true
    check()
    return true
end

local function failed(text)
    A.problem = text
    setState("idle")
end

local function askAuctionator(frame)
    A.StopLookup()
    run = run + 1
    local mine = run
    A.scanning, A.problem, A.viaAuctionator = true, nil, true
    heard = GetTime()
    setState("auctionator", 0, 100)
    if not frame.doingFullScan then frame:InitiateScan() end
    local function watch()
        if mine ~= run or A.state ~= "auctionator" then return end
        if GetTime() - heard > AUCTIONATOR_SILENT then
            return failed("Auctionator's scan stopped. Close and reopen the auction house, then try again.")
        end
        C_Timer.After(5, watch)
    end
    C_Timer.After(5, watch)
end

local function listen()
    local other = Auctionator
    if A.listening or not (other and other.EventBus and other.Database and other.Database.db and other.State
        and other.Constants and other.Constants.IsForever and other.Constants.SCAN_DAY_0
        and other.Utilities and other.Utilities.SuffixBonusIDs
        and other.IncrementalScan and other.IncrementalScan.Events) then return end
    local events = other.IncrementalScan.Events
    hooksecurefunc(other.Database, "ProcessScan", function(_, info) processed = info end)
    local listener = {}
    function listener:ReceiveEvent(event, value)
        if event == events.ScanProgress then
            heard = GetTime()
            if A.state ~= "auctionator" then return end
            A.done = math.max(A.done, math.floor((tonumber(value) or 0) * 100))
            changed()
        elseif event == events.ScanFailed then
            if A.state == "auctionator" then failed("Auctionator's scan didn't finish. Try again.") end
        elseif event == events.ScanComplete then
            local prices = {}
            for key, list in pairs(processed or {}) do
                for _, one in ipairs(list) do
                    if one.price and one.price > 0 and (not prices[key] or one.price < prices[key]) then prices[key] = one.price end
                end
            end
            processed = nil
            latest = { time = time(), offers = collect(prices) }
            if other.State.CurrentRealm then
                PU.db.auctionatorTime = PU.db.auctionatorTime or {}
                PU.db.auctionatorTime[other.State.CurrentRealm] = latest.time
            end
            local asked = A.state == "auctionator"
            if not latest.offers then
                latest = nil
                if asked then failed("Auctionator's scan found no gear. Try again.") end
            elseif A.shown and (asked or A.state == "idle" or A.state == "checking") then
                useAuctionator(latest.time)
            elseif asked then
                setState("idle")
            end
        end
    end
    other.EventBus:Register(listener, { events.ScanProgress, events.ScanFailed, events.ScanComplete })
    A.listening = true
end

-- The tab was opened: use what is known, or this character's last scan.
function A.Show()
    A.shown = true
    if A.state ~= "idle" and A.state ~= "checking" then return changed() end
    local old = saved()[PU.SetKey()]
    local newer = PU.ActiveScale() and auctionatorTime()
    if newer and newer ~= emptyTime and newer > (offers and not partial and A.time or old and old.time or 0)
        and useAuctionator(newer) then return end
    if not offers or partial then
        offers, partial, A.time = nil, false, nil
        wipe(judged)
        wipe(A.results)
        if old and old.time and time() - old.time < KEEP_SAVED then
            offers, partial, A.time = {}, true, old.time
            for _, entry in ipairs(old.offers) do
                local key, name = describe(entry[1])
                if key then offers[key] = { key = key, link = entry[1], name = name, id = PU.ItemID(entry[1]), price = entry[2] } end
            end
        end
    end
    check()
end

function A.Hide()
    A.shown = false
    A.StopLookup()
end

-- Reading the list ----------------------------------------------------------------------
local readList
readList = function()
    local api = C_AuctionHouse
    run = run + 1
    local mine = run
    local total = api.GetNumReplicateItems() or 0
    local me = UnitName("player")
    local found, isGear, waiting, giveUp = {}, {}, {}, nil
    local toLoad -- how many items had to be loaded at first

    -- false when the game doesn't know the item's full name yet
    local function take(index, id, price)
        local link = api.GetReplicateItemLink(index)
        local key, name
        if link then key, name = describe(link) end
        if not key then return false end
        local offer = found[key]
        if not offer then
            found[key] = { key = key, link = link, name = name, id = id, price = price }
        elseif price < offer.price then
            offer.link, offer.price = link, price
        end
        return true
    end

    local function done()
        -- The list can arrive in parts: read again if it grew meanwhile.
        if (api.GetNumReplicateItems() or 0) > total then return readList() end
        lastRead, lastTotal = GetTime(), total
        offers, partial, A.time = found, false, time()
        wipe(judged)
        if A.shown then check() else setState("idle") end
    end

    local function load()
        if mine ~= run then return end
        local left = 0
        for id, list in pairs(waiting) do
            local still = {}
            if not C_Item.IsItemDataCachedByID or C_Item.IsItemDataCachedByID(id) then
                for _, entry in ipairs(list) do
                    if not take(entry[1], id, entry[2]) then still[#still + 1] = entry end
                end
            else
                still = list
            end
            waiting[id] = #still > 0 and still or nil
            left = left + (#still > 0 and 1 or 0)
        end
        if left == 0 or GetTime() > giveUp then return done() end
        toLoad = toLoad or left
        setState("loading", toLoad - left, toLoad)
        C_Timer.After(0.4, load)
    end

    local function read(first)
        if mine ~= run then return end
        local last = math.min(first + READ_PER_FRAME, total) - 1
        for i = first, last do
            local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, id, complete = api.GetReplicateItemInfo(i)
            if id and buyout and buyout > 0 and (count or 1) <= 1 and owner ~= me then
                if isGear[id] == nil then isGear[id] = PU.IsGear(id) end
                if isGear[id] and not (complete and take(i, id, buyout)) then
                    if not waiting[id] then
                        waiting[id] = {}
                        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
                    end
                    table.insert(waiting[id], { i, buyout })
                end
            end
        end
        if last + 1 < total then
            setState("reading", last + 1, total)
            return C_Timer.After(0, function() read(last + 1) end)
        end
        giveUp = GetTime() + LOAD_LIMIT
        load()
    end
    A.scanning, A.problem, A.viaAuctionator = true, nil, false
    setState("reading", 0, total)
    read(0)
end

-- The game silently drops a request made while it is busy with another one, as it is right after the
-- auction house opens. So wait until it is ready, and send again when it says something was dropped.
local request -- { run, resends, sent, before }
local function ask()
    local mine, giveUp = request, GetTime() + BUSY_LIMIT
    mine.sent = false
    local function try()
        if request ~= mine or mine.run ~= run or A.state ~= "waiting" then return end
        local ready = C_AuctionHouse.IsThrottledMessageSystemReady
        if ready and not ready() and GetTime() < giveUp then return C_Timer.After(0.3, try) end
        mine.sent = true
        C_AuctionHouse.ReplicateItems()
    end
    try()
end

local function onDropped()
    if not request or request.run ~= run or A.state ~= "waiting" or not request.sent or request.resends >= MAX_RESENDS then return end
    request.resends = request.resends + 1
    ask()
end

local function noAnswer(before)
    local left = before and WAIT_BETWEEN - (request.started - before) or 0
    if left > 0 then
        return ("No answer: a scan was already asked for at %s, and the game allows one every 15 minutes. Try again at %s.")
            :format(date("%H:%M", before), date("%H:%M", before + WAIT_BETWEEN + 60))
    end
    return "The auction house didn't answer. Try again in a few minutes."
end

function A.Scan()
    if not PU.ActiveScale() then return PU.ShowPicker() end
    if A.state ~= "idle" then return end
    local frame = scanner()
    if frame then return askAuctionator(frame) end
    local api = C_AuctionHouse
    if A.WaitLeft() > 0 then
        -- The game still holds the last list, for example after a /reload.
        if (api.GetNumReplicateItems() or 0) > 0 then return readList() end
        return PU.Print(("the game allows one full scan every 15 minutes. Next one in %d min."):format(math.ceil(A.WaitLeft() / 60)))
    end
    A.StopLookup()
    run = run + 1
    local mine = run
    A.scanning, A.problem, A.viaAuctionator = true, nil, false
    setState("waiting")
    local function tick() -- counts the seconds
        if mine ~= run or A.state ~= "waiting" then return end
        A.done = A.done + 1
        changed()
        C_Timer.After(1, tick)
    end
    C_Timer.After(1, tick)
    request = { run = mine, resends = 0, started = time(), before = PU.db.auctionAsked }
    ask()
    C_Timer.After(SERVER_TIMEOUT, function()
        if mine ~= run or A.state ~= "waiting" then return end
        if (api.GetNumReplicateItems() or 0) > 0 then return readList() end
        A.problem = noAnswer(request.before)
        setState("idle")
        PU.Print(A.problem)
    end)
end

local function onList()
    if A.state == "reading" or A.state == "loading" then return end
    local total = C_AuctionHouse.GetNumReplicateItems() or 0
    if total == 0 then return end
    -- The event comes again later for a list that was already read.
    if A.state ~= "waiting" and lastRead and GetTime() - lastRead < WAIT_BETWEEN - 60 and total <= lastTotal then return end
    PU.db.auctionLast = time()
    readList()
end

-- One item live, then buying it ---------------------------------------------------------
-- A.lookup = { offer, step = "search" | "ready" | "buying", auctionID, price }
local lookupEvents = CreateFrame("Frame")
local LOOKUP_EVENTS = { "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "ITEM_KEY_ITEM_INFO_RECEIVED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "ADDON_ACTION_BLOCKED" }

function A.StopLookup()
    A.lookup = nil
    lookupEvents:UnregisterAllEvents()
end

local function remove(offer)
    if offers then offers[offer.key] = nil end
    for i = #A.results, 1, -1 do
        if A.results[i].offer == offer then table.remove(A.results, i) end
    end
    local list = saved()[PU.SetKey()]
    for i = list and #list.offers or 0, 1, -1 do
        if list.offers[i][1] == offer.link then table.remove(list.offers, i) end
    end
end

local function sorting(name, fallback)
    local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder[name] or fallback
    return { { sortOrder = order, reverseSort = false } }
end

-- Sends once the game accepts another question.
local function send(job, fn)
    if A.lookup ~= job then return end
    if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
        return C_Timer.After(0.3, function() send(job, fn) end)
    end
    fn()
end

local function findKey(job)
    if job.itemKey then return end
    local matches, exact = {}, nil
    for _, result in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
        local key = result.itemKey
        if key and key.itemID == job.offer.id then
            matches[#matches + 1] = key
            local info = C_AuctionHouse.GetItemKeyInfo(key)
            if info and info.itemName == job.offer.name then exact = exact or key end
        end
    end
    job.itemKey = exact or (#matches == 1 and matches[1]) or nil
    if job.itemKey then
        send(job, function() C_AuctionHouse.SendSearchQuery(job.itemKey, sorting("Buyout", 4), false) end)
    end
    return #matches
end

local function readListings(job)
    local best
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(job.itemKey) or 0 do
        local r = C_AuctionHouse.GetItemSearchResultInfo(job.itemKey, i)
        local price = r and r.buyoutAmount
        if price and price > 0 and r.itemLink and not r.containsOwnerItem and (not best or price < best.buyoutAmount) then
            -- A few bonuses exist twice under one name, and Auctionator can't tell which one it saw. Then the
            -- listing itself has to be an upgrade.
            local key, name = describe(r.itemLink)
            local same = key == job.offer.key
            if not same and name == job.offer.name then
                local v = PU.JudgeOnce(r.itemLink)
                same = v and v.upgrade
            end
            if same then best = r end
        end
    end
    if best then
        job.step, job.auctionID, job.price = "ready", best.auctionID, best.buyoutAmount
        job.offer.price = best.buyoutAmount
    else
        remove(job.offer)
        A.StopLookup()
        PU.Print(job.offer.link .. " is not for sale any more.")
    end
    changed()
end

lookupEvents:SetScript("OnEvent", function(_, event, arg1)
    local job = A.lookup
    if not job then return end
    if event == "ADDON_ACTION_BLOCKED" then
        if arg1 ~= "PawnUpgrade" or job.step ~= "buying" then return end
        A.StopLookup()
        PU.Print("the game didn't let the addon buy this. Search for " .. job.offer.link .. " on the auction house's Buy tab.")
        changed()
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if job.step ~= "buying" or arg1 ~= job.auctionID then return end
        remove(job.offer)
        A.StopLookup()
        PU.Print("bought " .. job.offer.link .. " for " .. PU.Money(job.price) .. ". It is in your mail.")
        changed()
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if not job.itemKey or job.step == "buying" or type(arg1) ~= "table" or arg1.itemID ~= job.offer.id then return end
        readListings(job)
    elseif job.step == "search" then
        local matches = findKey(job)
        if matches == 0 and event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            remove(job.offer)
            A.StopLookup()
            PU.Print(job.offer.link .. " is not for sale any more.")
            changed()
        end
    end
end)

function A.LookUp(offer)
    A.StopLookup()
    if A.state == "waiting" or A.state == "reading" or A.state == "loading" or A.state == "auctionator" then return end
    local frame = scanner()
    if frame and frame.doingFullScan then -- a search now would break it off
        return PU.Print("Auctionator is still scanning. Try again when it's done.")
    end
    local job = { offer = offer, step = "search" }
    A.lookup = job
    for _, event in ipairs(LOOKUP_EVENTS) do pcall(lookupEvents.RegisterEvent, lookupEvents, event) end
    send(job, function()
        C_AuctionHouse.SendBrowseQuery({ searchString = offer.name, sorts = sorting("Price", 0), filters = {}, itemClassFilters = {} })
    end)
    C_Timer.After(LOOKUP_TIMEOUT, function()
        if A.lookup ~= job or job.step ~= "search" then return end
        A.StopLookup()
        PU.Print("the auction house didn't answer. Try again in a moment.")
        changed()
    end)
    changed()
end

-- Must run straight from the player's click, or the game refuses it.
function A.Buy()
    local job = A.lookup
    if not (job and job.step == "ready") or GetMoney() < job.price then return end
    job.step = "buying"
    C_AuctionHouse.PlaceBid(job.auctionID, job.price)
    C_Timer.After(LOOKUP_TIMEOUT, function()
        if A.lookup ~= job then return end
        A.StopLookup() -- the game shows its own message when a purchase fails
        changed()
    end)
    changed()
end

-- Start ---------------------------------------------------------------------------------
function PU.StartAuction()
    if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then return end
    -- Also when another addon asks: the 15 minutes count for all of them.
    hooksecurefunc(C_AuctionHouse, "ReplicateItems", function() PU.db.auctionAsked = time() end)
    local events = CreateFrame("Frame")
    events:RegisterEvent("AUCTION_HOUSE_SHOW")
    events:RegisterEvent("AUCTION_HOUSE_CLOSED")
    events:SetScript("OnEvent", function(_, event)
        if event == "REPLICATE_ITEM_LIST_UPDATE" then
            onList()
        elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
            onDropped()
        elseif event == "AUCTION_HOUSE_SHOW" then
            if not PU.db.auctionTab then return PU.HideAuctionTab() end
            open = true
            events:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
            pcall(events.RegisterEvent, events, "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
            -- A moment later, so the game's own window and other addons' tabs are there first.
            C_Timer.After(0, function()
                if not open then return end
                listen()
                PU.ShowAuctionTab()
            end)
        else
            open = false
            events:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
            pcall(events.UnregisterEvent, events, "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
            run = run + 1
            A.Hide()
            setState("idle")
            A.problem = nil
        end
    end)
end
