-- Settings: Options > AddOns > PawnUpgrade, /pu options, or left-click the minimap button.
local _, PU = ...

local panel, category
local boxes = {}
local specText

local function text(font, value, x, y, width)
    local fs = panel:CreateFontString(nil, "ARTWORK", font)
    fs:SetPoint("TOPLEFT", x, y)
    if width then
        fs:SetWidth(width)
        fs:SetJustifyH("LEFT")
    end
    fs:SetText(value)
    return fs
end

local function refresh()
    local scale = PU.active and PU.ActiveScale()
    specText:SetText(scale and ("|cff33c24d" .. PU.Label(scale) .. "|r, with the weights from Pawn") or "Not picked yet")
    for _, box in ipairs(boxes) do
        box:SetChecked(box.get() and true or false)
        local usable = not box.usable or box.usable()
        if usable then
            box:Enable()
        else
            box:Disable()
        end
        box:SetAlpha(usable and 1 or 0.45)
    end
end
PU.RefreshOptions = function()
    if panel and panel.built and panel:IsShown() then refresh() end
end

local function checkbox(label, x, y, get, set, usable)
    local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    box:SetPoint("TOPLEFT", x, y)
    local fs = box:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", box, "RIGHT", 2, 0)
    fs:SetText(label)
    box.label, box.get, box.usable = label, get, usable
    box:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        refresh()
    end)
    boxes[#boxes + 1] = box
end

local function pushButton(label, x, y, width, onClick)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
end

-- A checkbox for a plain on/off setting.
local function setting(label, x, y, key, usable)
    checkbox(label, x, y, function() return PU.db[key] end, function(on)
        PU.db[key] = on
        PU.SettingsChanged()
    end, usable)
end

local function hideBox(label, y, what, loaded)
    checkbox(label .. (loaded and "" or "  |cff888888(not loaded)|r"), 44, y,
        function() return PU.db.hide[what] end,
        function(on)
            PU.db.hide[what] = on
            PU.SettingsChanged()
        end,
        function() return PU.db.quiet and loaded end)
end

local function build()
    text("GameFontNormalLarge", "PawnUpgrade", 16, -16)
    text("GameFontNormal", "Your spec", 16, -44)
    specText = text("GameFontHighlight", "", 20, -64)
    pushButton("Change spec", 20, -82, 130, function() PU.ShowPicker() end)
    pushButton("Edit weights in Pawn", 158, -82, 170, function()
        if SlashCmdList.PAWN then SlashCmdList.PAWN("") end
    end)

    text("GameFontNormal", "Show upgrades", 16, -118)
    setting("On item tooltips", 20, -134, "tooltip")
    setting("Arrows on bags, loot rolls and quest rewards", 20, -158, "arrows")
    setting("Tell me in chat about upgrades", 20, -182, "announce")
    checkbox("Pop-up in the middle of the screen", 20, -206,
        function() return PU.db.toast end,
        function(on)
            PU.db.toast = on
            if not on then PU.ClearToasts() end
        end)
    pushButton("Show an example", 310, -208, 130, function() PU.ToastExample() end)
    text("GameFontHighlight", "Smallest gain that counts:", 24, -238)
    for i, percent in ipairs({ 0.1, 1, 3 }) do
        checkbox(percent .. "%", 130 + i * 70, -230,
            function() return PU.db.minPercent == percent end,
            function()
                PU.db.minPercent = percent
                PU.SettingsChanged()
            end)
    end

    text("GameFontNormal", "Auto-equip and vendors", 16, -264)
    setting("Put on upgrades from my bags (out of combat, never something that would bind)", 20, -280, "autoEquip")
    setting("Including trinkets", 44, -304, "autoTrinkets", function() return PU.db.autoEquip end)
    setting("Sell grey items at vendors", 20, -328, "sellJunk")
    setting("Repair at vendors", 20, -352, "repair")

    text("GameFontNormal", "Hide other addons' gear hints", 16, -386)
    checkbox("Hide the ones ticked below while I play", 20, -402,
        function() return PU.db.quiet end,
        function(on)
            PU.db.quiet = on
            PU.SettingsChanged()
        end)
    local ofa = type(OneForAll) == "table"
    hideBox("Pawn: its own tooltip lines", -426, "pawn", true)
    hideBox("RestedXP: upgrade tooltip and quest reward picks", -450, "rxp", type(RXP) == "table")
    hideBox("OneForAll: gear value and upgrade arrows", -474, "ofa", ofa)
    hideBox("OneForAll: best in slot lists on tooltips", -498, "ofabis", ofa)

    checkbox("Show the minimap button", 20, -532,
        function() return not PU.db.minimap.hide end,
        function(on) PU.SetMinimapButton(on) end)
    checkbox("Upgrade tab in the auction house", 310, -532,
        function() return PU.db.auctionTab end,
        function(on) PU.db.auctionTab = on end)
end

function PU.CreateOptions()
    if panel or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    panel = CreateFrame("Frame", "PawnUpgradeOptions", UIParent)
    panel:Hide()
    panel:SetScript("OnShow", function(self)
        if not self.built then
            self.built = true
            build()
        end
        refresh()
    end)
    category = Settings.RegisterCanvasLayoutCategory(panel, "PawnUpgrade")
    Settings.RegisterAddOnCategory(category)
end

function PU.OpenOptions()
    if not category then return PU.Print("settings aren't available in this version of the game. Type /pu help for the commands.") end
    if InCombatLockdown() then return PU.Print("settings open after combat.") end
    Settings.OpenToCategory(category:GetID())
end
