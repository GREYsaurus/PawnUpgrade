-- The PawnUpgrade tab in the auction house window.
local _, PU = ...
local A = PU.Auction

local TAB_ID = "PawnUpgrade"
local ROW, MAX_ROWS = 24, 200
local DRAWN = 25 -- about 16 rows fit in the window, drawing all 200 froze the game for a moment
local SLOT_NAMES = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [15] = "Back", [5] = "Chest", [9] = "Wrist", [10] = "Hands",
    [6] = "Waist", [7] = "Legs", [8] = "Feet", [11] = "Finger", [13] = "Trinket", [16] = "Main hand", [17] = "Off hand", [18] = "Ranged" }
local SLOT_ORDER = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 13, 16, 17, 18 }
local PAIR = { [12] = 11, [14] = 13 } -- second ring and trinket slot
local COLUMNS = {
    { key = "name", label = "Item", x = 34, width = 330 },
    { key = "slot", label = "Slot", x = 370, width = 90 },
    { key = "level", label = "Level", x = 465, width = 50 },
    { key = "gain", label = "Upgrade", x = 520, width = 105 },
    { key = "price", label = "Price", x = 630, width = 110 },
}

local frame, tab
local rows, shown = {}, {}
local slotFilter, selected
local sortBy, descending = "gain", true

function PU.Money(copper)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "|cffffd700g|r" end
    if silver > 0 then parts[#parts + 1] = silver .. "|cffc7c7cfs|r" end
    if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. "|cffeda55fc|r" end
    return table.concat(parts, " ")
end

local function slotOf(v) return PAIR[v.slot] or v.slot end

local function sortValue(result)
    if sortBy == "name" then return result.offer.name end
    if sortBy == "slot" then return SLOT_NAMES[slotOf(result.v)] or "" end
    if sortBy == "level" then return result.level end
    if sortBy == "price" then return result.offer.price end
    return result.v.percent or math.huge -- an empty slot is the biggest gain
end

-- Fills `shown`; returns how many upgrades only the price limit hides.
local function filter()
    wipe(shown)
    local tooDear, limit = 0, PU.db.auctionMax
    for _, result in ipairs(A.results) do
        -- kept on the offer, asking the game for thousands of items on every redraw is slow
        local offer = result.offer
        if not offer.level then offer.level = select(5, C_Item.GetItemInfo(offer.link)) end
        result.level = offer.level or 0
        if (not slotFilter or slotOf(result.v) == slotFilter)
            and (PU.db.auctionAhead or result.level <= UnitLevel("player")) then
            if limit and result.offer.price > limit then
                tooDear = tooDear + 1
            else
                shown[#shown + 1] = result
            end
        end
    end
    table.sort(shown, function(a, b)
        local x, y = sortValue(a), sortValue(b)
        if x == y then
            if a.offer.price ~= b.offer.price then return a.offer.price < b.offer.price end
            return a.offer.key < b.offer.key
        end
        if descending then return x > y end
        return x < y
    end)
    return tooDear
end

local function minutesAgo(seconds)
    if seconds < 90 then return "just now" end
    if seconds < 5400 then return math.floor(seconds / 60 + 0.5) .. " min ago" end
    return math.floor(seconds / 3600 + 0.5) .. " h ago"
end

local function statusText(tooDear)
    if not PU.ActiveScale() then return "Pick your spec first: click Scan." end
    if A.scanning then return "Scanning..." end
    if A.state == "checking" then return "Checking gear for you..." end
    if A.problem then return "|cffff6050" .. A.problem .. "|r" end
    local age = A.Age()
    if not age then return "No scan yet. Click Scan to look for upgrades." end
    local text = ("%d upgrades, %s %s"):format(#shown, A.viaAuctionator and "from Auctionator's scan" or "scanned", minutesAgo(age))
    if tooDear > 0 then text = text .. (", %d more over your max price"):format(tooDear) end
    return text
end

local STEPS = {
    waiting = "Step 1 of 4: waiting for the auction house",
    reading = "Step 2 of 4: reading auctions",
    loading = "Step 3 of 4: loading items",
    checking = "Step 4 of 4: checking gear for you",
}

local function thousands(n)
    local text = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (text:gsub("^,", ""))
end

local function drawProgress()
    local bar = frame.progress
    bar:SetShown(A.scanning and true or false)
    if not A.scanning then return end
    local fraction = A.Fraction()
    bar:SetValue(fraction)
    bar.percent:SetText(math.floor(fraction * 100) .. "%")
    bar.step:SetText(A.state == "auctionator" and "Step 1 of 2: Auctionator is scanning"
        or A.viaAuctionator and "Step 2 of 2: checking gear for you" or STEPS[A.state] or "")
    if A.state == "auctionator" then
        bar.count:SetText("Keep the auction house open and don't search meanwhile.")
    elseif A.state == "waiting" then
        bar.count:SetText(("%d seconds so far. This can take a minute."):format(A.done))
    else
        bar.count:SetText(thousands(A.done) .. " of " .. thousands(A.total))
    end
end

local refresh, drawLookup

local function makeRow(i)
    local row = CreateFrame("Button", nil, frame.list)
    row:SetSize(745, ROW)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints()
    row.stripe:SetColorTexture(1, 1, 1, 0.04)
    row.mark = row:CreateTexture(nil, "BORDER")
    row.mark:SetAllPoints()
    row.mark:SetColorTexture(0.2, 0.76, 0.3, 0.25)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.08)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 6, 0)
    row.cells = {}
    for _, column in ipairs(COLUMNS) do
        local cell = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cell:SetPoint("LEFT", column.x, 0)
        cell:SetWidth(column.width)
        cell:SetJustifyH("LEFT")
        cell:SetWordWrap(false)
        row.cells[column.key] = cell
    end
    row:SetScript("OnClick", function(self)
        local offer = self.result.offer
        if IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then return HandleModifiedItemClick(offer.link) end
        if A.lookup and A.lookup.step == "buying" then return end
        selected = offer
        A.LookUp(offer)
        drawLookup()
    end)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.result.offer.link)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = row
    return row
end

local function drawBuy()
    frame.gold:SetText("Your gold: " .. PU.Money(GetMoney()))
    local job = A.lookup
    local text, usable = "", false
    if job and job.offer == selected then
        if job.step == "search" then
            text = "Looking up " .. selected.link .. "..."
        elseif job.step == "buying" then
            text = "Buying " .. selected.link .. "..."
        else
            usable = GetMoney() >= job.price
            text = selected.link .. "  " .. PU.Money(job.price) .. (usable and "" or "  |cffff6050not enough gold|r")
        end
    elseif #shown > 0 then
        text = "|cff999999Click an item to look up its current price.|r"
    end
    frame.buyText:SetText(text)
    frame.buy:SetEnabled(usable)
end

-- the marked row and the line with the Buy button, without touching the rest of the list
drawLookup = function()
    if not (frame and frame:IsShown()) then return end
    for _, row in ipairs(rows) do
        row.mark:SetShown(row.result ~= nil and row.result.offer == selected)
    end
    drawBuy()
end

local function drawRow(row, place)
    local result = shown[place]
    row.place, row.result = place, result
    local v, offer = result.v, result.offer
    row:SetPoint("TOPLEFT", 0, -(place - 1) * ROW)
    row.stripe:SetShown(place % 2 == 0)
    row.icon:SetTexture(select(5, C_Item.GetItemInfoInstant(offer.link)))
    row.cells.name:SetText((offer.link:gsub("[%[%]]", "")))
    row.cells.slot:SetText(SLOT_NAMES[slotOf(v)] or "")
    row.cells.level:SetText((result.level > UnitLevel("player") and "|cffff6050" or "|cffffffff") .. result.level .. "|r")
    local gain = PU.GainText(v)
    if v.empty and not v.percent then gain = "empty slot" end
    row.cells.gain:SetText("|cff4dff4d" .. gain .. "|r")
    row.cells.price:SetText(PU.Money(offer.price))
    row.mark:SetShown(offer == selected)
    row:Show()
end

-- only the part of the list on screen. scrolling reuses the rows that went out of view
local function drawRows(all)
    local count = math.min(#shown, MAX_ROWS)
    local first = math.floor((frame.scroll:GetVerticalScroll() or 0) / ROW) + 1
    first = math.max(1, math.min(first, count - DRAWN + 1)) -- still scrolled down when the list just got shorter
    for place = first, first + DRAWN - 1 do
        -- a place in the list always gets the same row, so the tooltip under the mouse keeps working
        local i = (place - 1) % DRAWN + 1
        local row = rows[i] or makeRow(i)
        if place > count then
            row.place, row.result = nil, nil
            row:Hide()
        elseif all or row.place ~= place then
            drawRow(row, place)
        end
    end
end

refresh = function()
    if not (frame and frame:IsShown()) then return end
    local tooDear = 0
    if A.state == "idle" then
        tooDear = filter()
    else
        wipe(shown)
    end
    drawRows(true)
    frame.list:SetHeight(math.max(1, math.min(#shown, MAX_ROWS) * ROW))
    frame.status:SetText(statusText(tooDear))
    drawProgress()
    local wait = A.WaitLeft()
    local ready = A.state == "idle" and (wait == 0 or not A.HasOffers())
    frame.scan:SetText(A.state == "idle" and not ready and ("Scan in %d min"):format(math.ceil(wait / 60)) or "Scan")
    frame.scan:SetEnabled(ready)
    frame.slot:SetText(slotFilter and SLOT_NAMES[slotFilter] or "All slots")
    drawBuy()
end

local function button(label, width)
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(label)
    return b
end

local function pickSlot(self)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(self, function(_, root)
        local function add(label, slot)
            root:CreateRadio(label, function() return slotFilter == slot end, function()
                slotFilter = slot
                refresh()
            end)
        end
        add("All slots", nil)
        for _, slot in ipairs(SLOT_ORDER) do add(SLOT_NAMES[slot], slot) end
    end)
end

local function showMax()
    local silver = math.floor((PU.db.auctionMax or 0) / 100)
    local gold = math.floor(silver / 100)
    silver = silver % 100
    frame.maxGold:SetText(gold > 0 and tostring(gold) or "")
    frame.maxSilver:SetText(silver > 0 and tostring(silver) or "")
end

-- Both boxes together are the limit, so 150 silver becomes 1 gold 50. Both empty means no limit.
local function readMax()
    local function amount(box) return math.max(0, tonumber((box:GetText():gsub(",", "."))) or 0) end
    local silver = math.floor(amount(frame.maxGold) * 100 + amount(frame.maxSilver) + 0.5)
    PU.db.auctionMax = silver > 0 and silver * 100 or false
    showMax()
    refresh()
end

local function maxBox(anchor, gap, width, unit)
    local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    box:SetSize(width, 20)
    box:SetPoint("LEFT", anchor, "RIGHT", gap, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", readMax)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", box, "RIGHT", 4, 0)
    label:SetText(unit)
    return box, label
end

local function build()
    frame = CreateFrame("Frame", "PawnUpgradeAuctionFrame", AuctionHouseFrame)
    frame:Hide()
    frame:SetPoint("TOPLEFT", 4, -24)
    frame:SetPoint("BOTTOMRIGHT", -4, 4)
    frame:SetFrameLevel((AuctionHouseFrame:GetFrameLevel() or 1) + 20)
    frame:EnableMouse(true)
    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.07, 0.065, 0.06, 1)

    frame.scan = button("Scan", 110)
    frame.scan:SetPoint("TOPLEFT", 62, -8) -- right of the window's round picture
    frame.scan:SetScript("OnClick", function() A.Scan() end)
    frame.scan:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText("Scan for upgrades")
        GameTooltip:AddLine("Reads every auction and lists the gear that is better than yours, at its lowest buyout. "
            .. (A.UsesAuctionator() and "Uses Auctionator's scan, so you can do this as often as you like."
            or "The game allows this once every 15 minutes, for all your addons together."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.scan:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.status:SetPoint("LEFT", frame.scan, "RIGHT", 12, 0)
    frame.status:SetWidth(590)
    frame.status:SetJustifyH("LEFT")

    frame.slot = button("All slots", 110)
    frame.slot:SetPoint("TOPLEFT", 62, -36)
    frame.slot:SetScript("OnClick", pickSlot)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", frame.slot, "RIGHT", 14, 0)
    label:SetText("Max price")
    local goldLabel, silverLabel
    frame.maxGold, goldLabel = maxBox(label, 10, 45, "gold")
    frame.maxSilver, silverLabel = maxBox(goldLabel, 12, 30, "silver")
    frame.maxGold:SetScript("OnTabPressed", function() frame.maxSilver:SetFocus() end)
    frame.maxSilver:SetScript("OnTabPressed", function() frame.maxGold:SetFocus() end)
    showMax()
    frame.ahead = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    frame.ahead:SetSize(24, 24)
    frame.ahead:SetPoint("LEFT", silverLabel, "RIGHT", 14, 0)
    frame.ahead:SetChecked(PU.db.auctionAhead)
    frame.ahead:SetScript("OnClick", function(self)
        PU.db.auctionAhead = self:GetChecked() and true or false
        refresh()
    end)
    local ahead = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ahead:SetPoint("LEFT", frame.ahead, "RIGHT", 2, 0)
    ahead:SetText(("Also gear for my next %d levels"):format(A.LEVELS_AHEAD))

    for _, column in ipairs(COLUMNS) do
        local head = CreateFrame("Button", nil, frame)
        head:SetSize(column.width, 20)
        head:SetPoint("TOPLEFT", 10 + column.x, -66)
        local text = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        text:SetPoint("LEFT")
        text:SetText(column.label)
        head:SetScript("OnClick", function()
            if sortBy == column.key then
                descending = not descending
            else
                sortBy, descending = column.key, column.key == "gain"
            end
            refresh()
        end)
    end

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -88)
    scroll:SetPoint("BOTTOMRIGHT", -30, 40)
    scroll:HookScript("OnVerticalScroll", function() drawRows(false) end)
    frame.scroll = scroll
    frame.list = CreateFrame("Frame", nil, scroll)
    frame.list:SetSize(745, 1)
    scroll:SetScrollChild(frame.list)

    -- In the middle of the list, which is empty during a scan.
    local bar = CreateFrame("StatusBar", nil, frame)
    frame.progress = bar
    bar:Hide()
    bar:SetSize(420, 22)
    bar:SetPoint("CENTER", 0, 10)
    bar:SetFrameLevel(scroll:GetFrameLevel() + 10)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.2, 0.76, 0.3)
    bar:SetMinMaxValues(0, 1)
    local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
    edge:SetPoint("TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0.45, 0.42, 0.35, 1)
    local trough = bar:CreateTexture(nil, "BACKGROUND")
    trough:SetAllPoints()
    trough:SetColorTexture(0.03, 0.03, 0.03, 1)
    bar.percent = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bar.percent:SetPoint("CENTER")
    bar.step = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bar.step:SetPoint("BOTTOM", bar, "TOP", 0, 8)
    bar.count = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.count:SetPoint("TOP", bar, "BOTTOM", 0, -8)

    frame.buy = button("Buy", 110)
    frame.buy:SetPoint("BOTTOMRIGHT", -8, 8)
    frame.buy:SetScript("OnClick", function() A.Buy() end)
    frame.buyText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.buyText:SetPoint("RIGHT", frame.buy, "LEFT", -12, 0)

    frame.gold = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.gold:SetPoint("BOTTOMLEFT", 14, 13)
    frame:RegisterEvent("PLAYER_MONEY")
    frame:SetScript("OnEvent", function() drawLookup() end)

    frame:SetScript("OnShow", function() A.Show() end)
    frame:SetScript("OnHide", function()
        selected = nil
        A.Hide()
    end)
    A.OnChange = refresh
    A.OnLookup = drawLookup
end

-- Without LibAHTab (which Auctionator brings along) the tab goes behind the game's own.
local function ownTab()
    local tabs = AuctionHouseFrame.Tabs
    local holder = CreateFrame("Frame", nil, AuctionHouseFrame)
    holder:SetSize(10, 10)
    holder:SetPoint("TOPLEFT", tabs[#tabs], "TOPRIGHT")
    tab = CreateFrame("Button", "PawnUpgradeAuctionTab", holder, "AuctionHouseFrameDisplayModeTabTemplate")
    tab:SetText("PawnUpgrade")
    tab:SetPoint("TOPLEFT", 3, 0)
    PanelTemplates_TabResize(tab, 20, nil, 70)
    PanelTemplates_DeselectTab(tab)
    tab:SetScript("OnClick", function()
        AuctionHouseFrame:SetDisplayMode({})
        for _, other in ipairs(tabs) do PanelTemplates_DeselectTab(other) end
        PanelTemplates_SelectTab(tab)
        AuctionHouseFrame:SetTitle("PawnUpgrade")
        frame:Show()
    end)
    hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", function(_, mode)
        if mode and #mode > 0 then
            frame:Hide()
            PanelTemplates_DeselectTab(tab)
        end
    end)
end

function PU.ShowAuctionTab()
    if not AuctionHouseFrame then return end
    if not frame then
        build()
        local lib = LibStub and LibStub("LibAHTab-1-0", true)
        if lib then
            lib:CreateTab(TAB_ID, frame, "PawnUpgrade", "PawnUpgrade")
            tab = lib:GetButton(TAB_ID)
        else
            ownTab()
        end
    end
    tab:Show()
end

function PU.HideAuctionTab()
    if tab then tab:Hide() end
end
