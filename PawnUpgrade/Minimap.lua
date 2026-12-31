-- Minimap button. Left click: settings; right click: pick a spec; drag: move it.
local _, PU = ...

local button

local function place()
    local radius = (Minimap:GetWidth() or 140) / 2 + 10
    local r = math.rad(PU.db.minimap.angle)
    local x, y = math.cos(r), math.sin(r)
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m, y / m
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x * radius, y * radius)
end

local function follow()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not (mx and cx and scale and scale > 0) then return end
    PU.db.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx)) % 360
    place()
end

local function showTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("PawnUpgrade")
    local scale = PU.active and PU.ActiveScale()
    GameTooltip:AddLine("Spec: " .. (scale and PU.Label(scale) or "not picked yet"), 0.2, 0.9, 0.4)
    GameTooltip:AddLine("Left-click: settings", 1, 1, 1)
    GameTooltip:AddLine("Right-click: pick your spec", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
    GameTooltip:Show()
end

local function create()
    local b = CreateFrame("Button", "PawnUpgradeMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    b:SetScript("OnClick", function(_, which)
        if which == "RightButton" then
            PU.ShowPicker()
        else
            PU.OpenOptions()
        end
    end)
    b:SetScript("OnEnter", showTip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", follow)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    return b
end

-- Shows or hides the button and remembers the choice.
function PU.SetMinimapButton(show)
    PU.db.minimap.hide = not show
    if show and not button and Minimap then
        button = create()
        place()
    end
    if button then
        if show then
            button:Show()
        else
            button:Hide()
        end
    end
end
