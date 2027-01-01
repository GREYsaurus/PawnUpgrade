-- A small pop-up above your character when an upgrade is put on.
local _, PU = ...

local APPEAR, HOLD, FADE, MAX_WAITING = 0.15, 2.5, 0.5, 3
local HEIGHT, ICON, TEXT_X, MAX_NAME = 36, 28, 42, 190
local X, Y = 0, 190 -- from the middle of the screen, well above your character
local SLIDE = 8 -- how far it drops into place
local ARROW = "|TInterface\\AddOns\\PawnUpgrade\\Textures\\Up:14:14|t "

local frame
local waiting = {}

local function place(offset)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", X, Y + offset)
end

-- Only as wide as its text. Long item names are cut off.
local function fitWidth()
    frame.item:SetWidth(0) -- no limit, or it would measure the previous item's width
    local nameWidth = math.min(frame.item:GetStringWidth() + 1, MAX_NAME)
    frame.item:SetWidth(nameWidth)
    local gainWidth = frame.gain:GetStringWidth() + 6 + frame.note:GetStringWidth()
    frame:SetWidth(TEXT_X + math.max(nameWidth, gainWidth) + 40) -- the right end is see-through
end

local function showNext()
    local toast = table.remove(waiting, 1)
    if not toast then return frame:Hide() end
    frame.icon:SetTexture(select(5, C_Item.GetItemInfoInstant(toast.link)))
    local quality = select(3, C_Item.GetItemInfo(toast.link)) or 1
    local color = ITEM_QUALITY_COLORS[quality]
    frame.border:SetColorTexture(color.r, color.g, color.b, 1)
    frame.item:SetText((toast.link:gsub("|h%[(.-)%]|h", "|h%1|h"))) -- the name without its brackets
    frame.gain:SetText(ARROW .. toast.gain)
    frame.note:SetText(toast.note)
    fitWidth()
    frame.age, frame.settled = 0, false
    frame:SetAlpha(0)
    place(SLIDE)
    frame:Show()
end

local function onUpdate(self, elapsed)
    self.age = self.age + elapsed
    if self.age >= APPEAR + HOLD + FADE then return showNext() end
    if self.age < APPEAR then
        local part = self.age / APPEAR
        self:SetAlpha(part)
        place(SLIDE * (1 - part))
    elseif not self.settled then
        self:SetAlpha(1)
        place(0)
        self.settled = true
    end
    local fading = self.age - APPEAR - HOLD
    if fading > 0 then self:SetAlpha(1 - fading / FADE) end
end

local function line(font)
    local fs = frame:CreateFontString(nil, "OVERLAY", font)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- Has no mouse input, so clicks go through to the game.
local function create()
    frame = CreateFrame("Frame", "PawnUpgradeToast", UIParent)
    frame:Hide()
    frame:SetHeight(HEIGHT)
    frame:SetFrameStrata("HIGH")
    -- dark behind the icon and text, fading out to the right
    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(1, 1, 1, 1)
    back:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0.9), CreateColor(0, 0, 0, 0))
    local bar = frame:CreateTexture(nil, "BORDER")
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(2)
    bar:SetColorTexture(0.2, 0.9, 0.35, 1)

    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(ICON - 2, ICON - 2)
    frame.icon:SetPoint("LEFT", 8, 0)
    frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- cuts off the icon's own grey edge
    frame.border = frame:CreateTexture(nil, "BORDER")
    frame.border:SetSize(ICON, ICON)
    frame.border:SetPoint("CENTER", frame.icon)

    frame.item = line("GameFontHighlight")
    frame.item:SetPoint("TOPLEFT", TEXT_X, -5)
    frame.gain = line("GameFontNormalSmall")
    frame.gain:SetPoint("BOTTOMLEFT", TEXT_X, 5)
    frame.gain:SetTextColor(0.3, 1, 0.3)
    frame.note = line("GameFontDisableSmall")
    frame.note:SetTextColor(0.8, 0.8, 0.8) -- the font's own grey is hard to read where the background fades
    frame.note:SetPoint("LEFT", frame.gain, "RIGHT", 6, 0)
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
