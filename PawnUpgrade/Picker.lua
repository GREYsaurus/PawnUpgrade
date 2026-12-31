-- "What spec are you?"
local _, PU = ...

local WIDTH, BUTTON_H, GAP, PAD = 300, 26, 6, 18
local frame, waiting

local function pick(name)
    PU.PickScale(name)
    PU.Print(("judging your gear as |cffffffff%s|r. Change it with /pu."):format(PU.Label(name)))
end

local function create()
    local f = CreateFrame("Frame", "PawnUpgradePicker", UIParent, "BackdropTemplate")
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 80)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOP", 0, -PAD)
    f.title:SetText("What spec are you?")
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetPoint("TOP", f.title, "BOTTOM", 0, -8)
    f.text:SetWidth(WIDTH - PAD * 2)
    f.text:SetText("Your gear is scored for this spec, with its weights from Pawn.")
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", -4, -4)
    f.close:SetScript("OnClick", function() f:Hide() end)
    f.buttons = {}
    f:Hide()
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "PawnUpgradePicker") end
    return f
end

local function entries()
    local specs, own = PU.Choices()
    local active, out = PU.ActiveScale(), {}
    for _, name in ipairs(specs) do
        out[#out + 1] = { label = PU.Label(name), name = name, current = name == active }
    end
    for _, name in ipairs(own) do
        out[#out + 1] = { label = "My Pawn scale: " .. name, name = name, current = name == active }
    end
    return out
end

function PU.ShowPicker()
    if not PU.active then return PU.Print("still loading, try again in a moment.") end
    if InCombatLockdown() then
        if not waiting then
            waiting = CreateFrame("Frame")
            waiting:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                PU.ShowPicker()
            end)
        end
        waiting:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    frame = frame or create()
    local list, previous = entries(), frame.text
    for i, entry in ipairs(list) do
        local b = frame.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
            b:SetSize(WIDTH - PAD * 2, BUTTON_H)
            frame.buttons[i] = b
        end
        b:SetText(entry.current and ("|cff33ff66" .. entry.label .. "|r") or entry.label)
        b:ClearAllPoints()
        b:SetPoint("TOP", previous, "BOTTOM", 0, i == 1 and -12 or -GAP)
        b:SetScript("OnClick", function()
            pick(entry.name)
            frame:Hide()
        end)
        b:Show()
        previous = b
    end
    for i = #list + 1, #frame.buttons do frame.buttons[i]:Hide() end
    frame:SetSize(WIDTH, PAD + frame.title:GetStringHeight() + 8 + frame.text:GetStringHeight() + 12
        + #list * (BUTTON_H + GAP) - GAP + PAD)
    frame:Show()
end
