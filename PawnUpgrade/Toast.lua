-- A short pop-up in the middle of the screen when an upgrade turns up or is put on.
local _, PU = ...

local HOLD, FADE, MAX_WAITING = 2.5, 0.6, 3
local ARROW = "|TInterface\\AddOns\\PawnUpgrade\\Textures\\Up:26:26|t "

local frame
local waiting = {}

local function showNext()
    local toast = table.remove(waiting, 1)
    if not toast then return frame:Hide() end
    frame.icon:SetTexture(select(5, C_Item.GetItemInfoInstant(toast.link)))
    frame.gain:SetText(ARROW .. toast.gain)
    frame.item:SetText(toast.link)
    frame.note:SetText(toast.note)
    frame.age = 0
    frame:SetAlpha(1)
    frame:Show()
end

local function onUpdate(self, elapsed)
    self.age = self.age + elapsed
    if self.age >= HOLD + FADE then return showNext() end
    if self.age > HOLD then self:SetAlpha(1 - (self.age - HOLD) / FADE) end
end

local function line(font, y)
    local fs = frame:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", 66, y)
    fs:SetPoint("RIGHT", -8, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- Has no mouse input, so clicks go through to the game.
local function create()
    frame = CreateFrame("Frame", "PawnUpgradeToast", UIParent)
    frame:Hide()
    frame:SetSize(330, 74)
    frame:SetPoint("CENTER", 0, 110) -- just above your character
    frame:SetFrameStrata("HIGH")
    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.75)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(48, 48)
    frame.icon:SetPoint("LEFT", 10, 0)
    frame.gain = line("GameFontNormalLarge", -8)
    frame.gain:SetTextColor(0.3, 1, 0.3)
    frame.item = line("GameFontHighlight", -35)
    frame.note = line("GameFontDisableSmall", -54)
    frame:SetScript("OnUpdate", onUpdate)
end

function PU.Toast(link, gain, note)
    if not frame then create() end
    if #waiting >= MAX_WAITING then return end
    waiting[#waiting + 1] = { link = link, gain = gain, note = note }
    if not frame:IsShown() then showNext() end
end

function PU.ToastExample()
    for slot = 1, 18 do
        local link = slot ~= 4 and GetInventoryItemLink("player", slot)
        if link then return PU.Toast(link, "+12.3% upgrade", "Example") end
    end
    PU.Print("wear something first, so there is an item to show.")
end

function PU.ClearToasts()
    wipe(waiting)
    if frame then frame:Hide() end
end
