-- Shows the verdict: tooltip line, and Pawn's own arrows and pop-ups answered by PU.Judge.
local _, PU = ...

local UP = "Interface\\AddOns\\PawnUpgrade\\Textures\\Up"
local DOWN = "Interface\\AddOns\\PawnUpgrade\\Textures\\Down"
local ICON_SIZE, TOOLTIP_SIZE = 24, 20 -- a bag icon is 37 wide

local GREEN, RED, GREY = { 0.3, 1, 0.3 }, { 0.95, 0.4, 0.35 }, { 0.65, 0.65, 0.65 }

local HANDS = { [16] = "your main hand, ", [17] = "your off hand, " }

local function addLines(tooltip, link)
    if not PU.db.tooltip then return end
    local v = PU.Judge(link)
    if not v then return end
    local text, color
    if v.worn then
        text, color = "equipped", GREY
    elseif v.style then
        text, color = "different weapon style", GREY
    else
        text = PU.GainText(v)
        color = v.upgrade and GREEN or (v.gain < 0 and RED) or GREY
        if v.upgrade and v.percent then text = text .. " upgrade" end
        local arrow = v.upgrade and UP or (v.gain < 0 and DOWN)
        if arrow then text = ("|T%s:%d:%d|t %s"):format(arrow, TOOLTIP_SIZE, TOOLTIP_SIZE, text) end
    end
    tooltip:AddDoubleLine(PU.Label(v.scale), text, 0.2, 0.76, 0.3, color[1], color[2], color[3])
    if v.against and not v.worn then
        local name = C_Item.GetItemInfo(v.against)
        if name then tooltip:AddLine("  compared with " .. (GetInventoryItemLink("player", v.slot) == v.against and HANDS[v.slot] or "") .. name, 0.65, 0.65, 0.65) end
    end
    if not v.worn and (v.effect or v.againstEffect) then
        tooltip:AddLine("  stats only: special effects aren't scored", 0.65, 0.65, 0.65)
    end
end

local function onTooltip(tooltip, data)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    local link
    if TooltipUtil and TooltipUtil.GetDisplayedItem then
        link = select(2, TooltipUtil.GetDisplayedItem(tooltip))
    elseif tooltip.GetItem then
        link = select(2, tooltip:GetItem())
    end
    link = link or data and data.hyperlink
    -- The game can hand addons values they may not read.
    if issecretvalue and issecretvalue(link) then return end
    if type(link) == "string" then addLines(tooltip, link) end
end

-- Runs fn(original, ...) instead of a global function once a spec is picked.
local function wrap(name, fn)
    local original = _G[name]
    if type(original) ~= "function" then return end
    _G[name] = function(...)
        if not (PU.active and PU.ActiveScale()) then return original(...) end
        return fn(original, ...)
    end
end

local function hookPawn(postCall)
    for _, name in ipairs({ "PawnShouldItemLinkHaveUpgradeArrow", "PawnShouldItemLinkHaveUpgradeArrowUnbudgeted" }) do
        wrap(name, function(_, link, checkLevel) return PU.IsUpgrade(link, checkLevel) end)
    end
    -- Used by Pawn's loot roll pop-up, quest reward icons and compare window.
    wrap("PawnIsItemAnUpgrade", function(original, item, ...)
        if type(item) ~= "table" or not item.Link then return original(item, ...) end
        local v = PU.Judge(item.Link)
        if not (v and v.upgrade) then return nil end
        return { { ScaleName = v.scale, LocalizedScaleName = PU.Label(v.scale),
            PercentUpgrade = v.percent and v.percent / 100 or 100, ExistingItemLink = v.against } }
    end)
    wrap("PawnUpdateTooltip", function(original, name, method, ...)
        local tooltip = _G[name]
        if not PU.Hides("pawn") then
            original(name, method, ...)
        elseif name == "GameTooltip" then
            -- Pawn's compare key still needs to know the hovered item.
            local ok, link = pcall(PawnGetItemLinkFromTooltip, tooltip)
            if ok and link then PawnLastHoveredItem = link end
        end
        if not postCall and tooltip then
            onTooltip(tooltip)
            tooltip:Show()
        end
    end)
    -- Runs whenever weights are edited in Pawn.
    if type(PawnResetTooltips) == "function" then hooksecurefunc("PawnResetTooltips", PU.QueueRefresh) end
end

local function styleArrow(texture)
    texture:SetTexture(UP)
    texture:SetTexCoord(0, 1, 0, 1)
    texture:SetSize(ICON_SIZE, ICON_SIZE)
end

-- The default bags have a small arrow on every button, which Pawn shows and hides. Swap its picture.
local styled = {}
local function styleButton(button)
    local icon = button and button.UpgradeIcon
    if not icon or styled[icon] then return end
    styled[icon] = true
    styleArrow(icon)
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
end

local function hookDefaultBags()
    if ContainerFrameMixin then
        local function update(bag)
            for _, button in bag:EnumerateValidItems() do styleButton(button) end
        end
        if ContainerFrameCombinedBags then hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", update) end
        for i = 1, NUM_TOTAL_BAG_FRAMES or NUM_CONTAINER_FRAMES or 13 do
            local bag = _G["ContainerFrame" .. i]
            if bag and bag.UpdateItems then hooksecurefunc(bag, "UpdateItems", update) end
        end
    elseif ContainerFrame_Update then
        hooksecurefunc("ContainerFrame_Update", function(bag)
            for i = 1, bag.size or 0 do styleButton(_G[bag:GetName() .. "Item" .. i]) end
        end)
    end
end

-- quest rewards: Pawn has one picture sheet for upgrade, vendor and trinket marks and shows a quarter of it. the top left
-- quarter is the upgrade arrow, the other two stay as they are
local function restyleQuestRewards()
    local rewards = QuestInfoFrame and QuestInfoFrame.rewardsFrame
    for _, button in ipairs(rewards and rewards.RewardButtons or {}) do
        for _, region in ipairs({ button:GetRegions() }) do
            if region:IsObjectType("Texture") and region:IsShown() then
                local layer, level = region:GetDrawLayer()
                if layer == "OVERLAY" and level == 7 then
                    local left, top, _, _, right, _, _, bottom = region:GetTexCoord()
                    if left == 0 and top == 0 and right == 0.5 and bottom == 0.5 then
                        local size = math.max(region:GetWidth(), ICON_SIZE)
                        styleArrow(region)
                        region:SetSize(size, size)
                    end
                end
            end
        end
    end
end

-- Loot rolls: an arrow on the item's icon, and the same picture in Pawn's pop-up text.
local function markRoll(frame, tries)
    local arrow = frame.PawnUpgradeArrow
    if arrow then arrow:Hide() end
    if not (PU.db.arrows and PU.ActiveScale() and frame.rollID) then return end
    local link = GetLootRollItemLink(frame.rollID)
    local up = link and PU.IsUpgrade(link)
    if up == nil or not link then
        local roll = frame.rollID
        if tries > 0 then
            C_Timer.After(0.5, function()
                if frame:IsShown() and frame.rollID == roll then markRoll(frame, tries - 1) end
            end)
        end
        return
    end
    if not up then return end
    if not arrow then
        arrow = frame.IconFrame:CreateTexture(nil, "OVERLAY", nil, 7)
        styleArrow(arrow)
        arrow:SetPoint("TOPLEFT", frame.IconFrame, "TOPLEFT", 0, 0)
        frame.PawnUpgradeArrow = arrow
    end
    arrow:Show()
end

local PAWN_INLINE = "|TInterface\\AddOns\\Pawn\\Textures\\UpgradeArrow:0|t"
local function restylePopup(frame)
    local popup = _G["PawnUI_LootUpgradeAdvisor" .. frame:GetID()]
    local text = popup and popup:IsShown() and popup.text and popup.text:GetText()
    if not text then return end
    local from, to = text:find(PAWN_INLINE, 1, true)
    if not from then return end
    popup.text:SetText(text:sub(1, from - 1) .. ("|T%s:%d:%d|t"):format(UP, TOOLTIP_SIZE, TOOLTIP_SIZE) .. text:sub(to + 1))
    popup:SetHeight(popup.text:GetHeight() + 32)
end

local function hookLootRolls()
    for i = 1, 4 do
        local frame = _G["GroupLootFrame" .. i]
        if frame then
            frame:HookScript("OnShow", function(self)
                restylePopup(self)
                markRoll(self, 6)
            end)
        end
    end
end

-- The loot won window and loot history: Pawn makes the arrow once and keeps it on the frame.
local function hookLootWindows()
    local function restyle(frame, size)
        local arrow = frame and frame.PawnLootAdvisorArrow
        if not arrow or styled[arrow] then return end
        styled[arrow] = true
        styleArrow(arrow)
        arrow:SetSize(size, size)
    end
    if LootWonAlertFrame_SetUp then
        hooksecurefunc("LootWonAlertFrame_SetUp", function(frame) restyle(frame, 40) end)
    end
    if LootHistoryFrame_UpdateItemFrame then
        hooksecurefunc("LootHistoryFrame_UpdateItemFrame", function(_, frame) restyle(frame, 20) end)
    end
end

local function hookBaganator()
    local api = Baganator and Baganator.API
    if not (api and api.RegisterCornerWidget) then return end
    api.RegisterCornerWidget("PawnUpgrade", "pawnupgrade", function(_, details)
        if not details.itemLink or not PU.db.arrows then return false end
        return PU.IsUpgrade(details.itemLink, true)
    end, function(button)
        local arrow = button:CreateTexture(nil, "OVERLAY")
        styleArrow(arrow)
        return arrow
    end, { corner = "top_left", priority = 1 })
    if api.RegisterUpgradePlugin then
        api.RegisterUpgradePlugin("PawnUpgrade", "pawnupgrade", function(link)
            return PU.db.arrows and PU.IsUpgrade(link, true) or false
        end)
    end
end

function PU.InstallDisplays()
    local postCall = TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    if postCall then TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onTooltip) end
    hookPawn(postCall)
    pcall(hookDefaultBags)
    pcall(hookLootRolls)
    pcall(hookLootWindows)
    if PawnUI_OnQuestInfo_ShowRewards then
        hooksecurefunc("PawnUI_OnQuestInfo_ShowRewards", function() pcall(restyleQuestRewards) end)
    end
    pcall(hookBaganator)
end
