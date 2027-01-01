local DIR = ...
local check, eq, near = T.check, T.eq, T.near
T.class, T.classID, T.level = "WARRIOR", 1, 30

-- Pawn stand-in
local BAN = -1000000
PawnIgnoreStatValue = BAN
local function starter(class, id, spec, label, values)
    return { Values = values, Provider = "Classic", ProviderActive = true, ClassID = id, SpecID = spec, LocalizedName = class .. ": " .. label, PerCharacterOptions = {} }
end
PawnCommon = { ShowBagUpgradeAdvisor = false, ShowLootUpgradeAdvisor = true, ShowQuestUpgradeAdvisor = true, Scales = {
    W1 = starter("Warrior", 1, 1, "Arms", { Str = 1, MeleeDps = 6 }),
    W2 = starter("Warrior", 1, 2, "Fury", { Str = 1, MeleeDps = 6 }),
    W3 = starter("Warrior", 1, 3, "Protection", { Sta = 1, MeleeDps = 2, IsOffHand = BAN }),
    M1 = starter("Mage", 8, 1, "Arcane", { Int = 1 }),
    R1 = starter("Rogue", 4, 1, "Combat", { Agi = 1, MeleeDps = 6, IsOffHand = BAN }),
    R0 = starter("Rogue", 4, nil, "Off Hand", { Agi = 1 }),
    Mine = { Values = { Spi = 1 }, PerCharacterOptions = {} },
    Hidden = { Values = { Spi = 1 }, PerCharacterOptions = {} },
} }
local pawnReady = false
function PawnIsReady() return pawnReady end
function PawnIsScaleVisible(n) return n == "Mine" end
local pawnTooltips, bagResets = 0, 0
function PawnUpdateTooltip() pawnTooltips = pawnTooltips + 1 end
function PawnShouldItemLinkHaveUpgradeArrow() return "pawn" end
PawnShouldItemLinkHaveUpgradeArrowUnbudgeted = PawnShouldItemLinkHaveUpgradeArrow
function PawnIsItemAnUpgrade() return "pawn" end
function PawnResetTooltips() end
function PawnResetBags() bagResets = bagResets + 1 end
function PawnGetItemLinkFromTooltip() return "hovered" end

-- Items: link = { id, loc, stats, level, options }
local I = {}
local function item(link, id, loc, stats, o)
    o = o or {}
    I[link] = { id = id, loc = "INVTYPE_" .. loc, stats = stats, level = o.level or 1, bind = o.bind or 1, spell = o.spell, red = o.red, quality = o.quality or 2, price = o.price or 5, sub = o.sub or 0 }
end
item("helm5", 1, "HEAD", { Str = 5, Int = 5 })
item("helm6", 2, "HEAD", { Str = 6, Int = 6 })
item("helm9", 3, "HEAD", { Str = 9 }, { level = 60 })
item("helmBoE", 4, "HEAD", { Str = 20 }, { bind = 2 })
item("plate", 5, "HEAD", { Str = 50 }, { red = "right" })
item("helmTiny", 6, "HEAD", { Str = 5.02 })
item("cloth", 7, "HEAD", { Int = 9 })
item("ring3", 10, "FINGER", { Str = 3 })
item("ring8", 11, "FINGER", { Str = 8 })
item("ring5", 12, "FINGER", { Str = 5 })
item("ring8b", 11, "FINGER", { Str = 8 })
item("trinkProc", 20, "TRINKET", {}, { spell = true })
item("trink4", 21, "TRINKET", { Str = 4 })
item("sword", 30, "WEAPON", { Str = 1, MeleeDps = 10 })
item("sword2", 31, "WEAPON", { Str = 1, MeleeDps = 12 })
item("great", 32, "2HWEAPON", { Str = 10, MeleeDps = 15 })
item("shield", 33, "SHIELD", { Sta = 5, Int = 3 })
item("offdagger", 34, "WEAPONOFFHAND", { Agi = 3, MeleeDps = 9, IsOffHand = 1 })
item("staff", 35, "2HWEAPON", { Int = 10 })
item("wandmace", 36, "WEAPONMAINHAND", { Int = 6 })
item("orb", 37, "HOLDABLE", { Int = 7 })
item("pole", 38, "2HWEAPON", { Str = 0 }, { sub = 20 })
item("cheese", 40, "NON_EQUIP", {})
item("junk", 41, "NON_EQUIP", {}, { quality = 0, price = 7 })
C_Item = {
    GetItemInfo = function(l)
        local i = I[l]
        if not i then return nil end
        return l, l, i.quality, 10, i.level, "", "", 1, i.loc, 1, i.price, 0, 0, i.bind
    end,
    GetItemInfoInstant = function(l)
        local i = I[l]
        if not i then return 999 end
        return i.id, "", "", i.loc, 1, 2, i.sub
    end,
    GetItemSpell = function(l) return I[l] and I[l].spell and "Boom" or nil end,
    IsEquippableItem = function(l) return true end,
}
C_TooltipInfo = { GetHyperlink = function(l)
    local i = I[l]
    if not i then return nil end
    local red, white = { r = 1, g = 0.125, b = 0.125 }, { r = 1, g = 1, b = 1 }
    return { lines = { { leftText = l, leftColor = white }, { leftText = "Head", leftColor = white, rightText = "Plate", rightColor = i.red and red or white },
        { leftText = "Requires Level " .. i.level, leftColor = i.level > T.level and red or white } } }
end }
function PawnGetItemData(l)
    local i = I[l]
    return i and { Link = l, Level = 10, Stats = i.stats, UnenchantedStats = i.stats }
end
function PawnGetItemValue(stats, _, _, name)
    local t = 0
    for k, v in pairs(stats) do
        local w = PawnCommon.Scales[name].Values[k] or 0
        if w <= BAN then return 0 end
        t = t + v * w
    end
    return t
end
function PawnGetSingleValueFromItem(i, name)
    local v = PawnGetItemValue(i.Stats, 0, {}, name)
    return v + 100, v
end

-- The character's gear and bags, with the client's pick up and equip calls
local gear, bag, cursor, refuse = {}, {}, nil, false
function GetInventoryItemLink(_, s) return gear[s] end
function UnitIsDeadOrGhost() return false end
function CursorHasItem() return cursor ~= nil end
function GetCursorInfo()
    if cursor then return "item", I[bag[cursor]].id end
end
function ClearCursor() cursor = nil end
local dual = false
function IsPlayerSpell(id) return id == 674 and dual end
local unbound, sold = {}, {}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
    GetContainerNumFreeSlots = function(b) return b == 0 and 5 or 0 end,
    GetContainerItemInfo = function(b, s)
        if b == 0 and bag[s] then return { hyperlink = bag[s], quality = I[bag[s]] and I[bag[s]].quality or 1, stackCount = 2, isBound = not unbound[bag[s]] } end
    end,
    PickupContainerItem = function(_, s) cursor = s end,
    UseContainerItem = function(_, s)
        sold[#sold + 1] = bag[s]
        bag[s] = nil
    end,
}
local function wear(slot, link)
    gear[slot] = link
    T.fire("PLAYER_EQUIPMENT_CHANGED", slot)
end
function EquipCursorItem(slot)
    if refuse then return end
    local s, link = cursor, bag[cursor]
    cursor, bag[s] = nil, gear[slot]
    if I[link].loc == "INVTYPE_2HWEAPON" and gear[17] then
        bag[16] = gear[17]
        wear(17, nil)
    end
    wear(slot, link)
end
RXP = { settings = { profile = { disableUpgradeTooltip = false, enableQuestChoiceRecommendation = true } } }
local ofa = { gearValue = true, bisTip = true }
OneForAll = { QoL = { Get = function(k) return ofa[k] end, Set = function(k, v) ofa[k] = v end } }
C_AddOns = { IsAddOnLoaded = function() return false end }
local widgets = {}
Baganator = { API = { RegisterCornerWidget = function(_, id, fn) widgets[id] = fn end, RegisterUpgradePlugin = function() end, RequestItemButtonsRefresh = function() end } }
Enum, TooltipUtil = { TooltipDataType = { Item = 0 } }, { GetDisplayedItem = function() return nil, T.hover end }
local tip, onTip = {}, nil
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) onTip = fn end }
GameTooltip.AddDoubleLine = function(_, a, b) tip[#tip + 1] = a .. "|" .. b end
GameTooltip.AddLine = function(_, a) tip[#tip + 1] = a end
local function tooltip(link)
    tip = {}
    T.hover = link
    onTip(GameTooltip, {})
    return table.concat(tip, "\n")
end

bagIcon = { SetTexture = function(s, f) s.file = f end, SetSize = function(s, n) s.size = n end, SetTexCoord = function() end, ClearAllPoints = function() end, SetPoint = function() end }
ContainerFrameMixin = {}
ContainerFrame1 = { UpdateItems = function() end, EnumerateValidItems = function() return ipairs({ { UpgradeIcon = bagIcon } }) end }
-- Quest reward, loot roll and loot won frames, drawn on the way Pawn does.
local function texture(l, r, t, b, size)
    local x = { shown = true, coords = { l, t, l, b, r, t, r, b }, size = size }
    function x:IsObjectType(k) return k == "Texture" end
    function x:IsShown() return self.shown end
    function x:Show() self.shown = true end
    function x:Hide() self.shown = false end
    function x:GetDrawLayer() return "OVERLAY", 7 end
    function x:GetTexCoord() return unpack(self.coords) end
    function x:SetTexCoord(...) self.coords = { ... } end
    function x:GetWidth() return self.size end
    function x:SetSize(n) self.size = n end
    function x:SetTexture(f) self.file = f end
    function x:SetPoint() end
    return x
end
questUp, questVendor, questMap = texture(0, .5, 0, .5, 30), texture(0, .5, .5, 1, 30), texture(0, .5, 0, .5, 18)
local function rewardButton(x) return { GetRegions = function() return x end } end
QuestInfoFrame = { rewardsFrame = { RewardButtons = { rewardButton(questUp), rewardButton(questVendor), rewardButton(questMap) } } }
function PawnUI_OnQuestInfo_ShowRewards() end
rollFrame = { rollID = 1, IconFrame = { CreateTexture = function() return texture(0, 1, 0, 1, 0) end } }
function rollFrame:GetID() return 1 end
function rollFrame:IsShown() return true end
function rollFrame:HookScript(_, fn) self.onShow = fn end
GroupLootFrame1 = rollFrame
popupText = "Upgrade:|TInterface\\AddOns\\Pawn\\Textures\\UpgradeArrow:0|t +20%"
PawnUI_LootUpgradeAdvisor1 = { IsShown = function() return true end, SetHeight = function() end,
    text = { GetText = function() return popupText end, SetText = function(_, t) popupText = t end, GetHeight = function() return 20 end } }
function GetLootRollItemLink() return rollItem end
wonFrame = { PawnLootAdvisorArrow = texture(0, .5, 0, .5, 40) }
function LootWonAlertFrame_SetUp() end
PawnUpgradeDB = { asked = {}, custom = {}, minimap = { angle = 10, hide = false } } -- as version 1 left it
gear[1] = "helm5"
local PU = T.loadAddon(DIR)
T.fire("ADDON_LOADED", "PawnUpgrade")
check(PU.db.asked == nil and PU.db.autoEquip, "old settings cleaned up")
T.fire("PLAYER_LOGIN")
T.wait(2)
check(not PU.active, "waits for Pawn")
pawnReady = true
T.wait(1)

-- The question
eq(PU.IsUpgrade("helm6"), nil, "no verdict before a spec is picked")
eq(PawnShouldItemLinkHaveUpgradeArrow("helm6"), "pawn", "Pawn answers itself until then")
T.wait(5)
check(PawnUpgradePicker.shown, "asks after login")
check(T.button("Arms") and T.button("My Pawn scale: Mine"), "specs and own scales offered")
check(not T.button("Arcane") and not T.button("Hidden"), "nothing from other classes")
T.button("Arms").scripts.OnClick()
eq(PU.ActiveScale(), "W1", "spec saved")
check(not PawnUpgradePicker.shown, "closes")

-- Judging
local J = function(l)
    PU.ClearVerdicts()
    return PU.Judge(l)
end
near(J("helm6").percent, 20, "percent over the worn item")
eq(J("helm6").upgrade, true, "upgrade")
eq(J("helm5").worn, true, "worn item")
eq(J("cheese"), false, "not gear")
eq(J("plate"), false, "red text: can't wear")
eq(J("notloaded"), nil, "loading")
eq(J("helmTiny").upgrade, false, "gain under 1%")
eq(J("cloth").upgrade, nil, "worthless")
eq(PU.IsUpgrade("helm9"), true, "future level is an upgrade")
eq(PU.IsUpgrade("helm9", true), false, "but no arrow yet")
gear[11], gear[12] = "ring8", "ring3"
eq(J("ring5").slot, 12, "replaces the weaker ring")
near(J("ring8b").percent, 0, "copy of a worn ring stands against that one")
gear[12] = nil
eq(J("ring5").empty, true, "empty ring slot")
gear[13], gear[14] = "trinkProc", "trink4"
eq(J("trink4").worn, true, "trinket worn")
gear[14] = "trinkProc"
eq(J("trink4").upgrade, false, "never beats an effect on points")
gear[14] = nil
eq(J("trink4").upgrade, true, "empty trinket slot")

gear[16] = "great"
eq(J("sword").upgrade, nil, "worse one-hander")
eq(J("shield").style, true, "melee: shield against a two-hander isn't compared")
gear[16], gear[17] = "sword", nil
near(J("great").percent, (100 - 61) / 61 * 100, "two-hander against a lone one-hander")
gear[17] = "shield"
eq(J("great").style, true, "melee: two-hander against a pair isn't compared")
eq(J("sword2").slot, 16, "weapon goes to the main hand")
dual = true
eq(J("sword2").slot, 16, "never replaces a shield")
gear[17] = nil
eq(J("sword2").slot, 17, "dual wield fills the off hand")
PU.PickScale("W3")
eq(J("sword2").slot, 16, "tank keeps the off hand for a shield")
eq(J("offdagger").upgrade, nil, "tank: no off hand weapon")
PU.PickScale("R1")
gear[17] = "sword"
eq(J("offdagger").score, 57, "rogue off hand weapon has its value")

-- Casters: staff against main hand plus off hand, in both directions, without flip-flopping.
PU.PickScale("M1")
gear[16], gear[17] = "staff", nil
eq(J("wandmace").upgrade, nil, "main hand alone loses")
bag[1] = "orb"
near(J("wandmace").percent, 30, "with the off hand from the bags it wins")
bag[3] = "wandmace"
eq(J("orb").needsMainHand, true, "off hand waits for it")
bag[3] = nil
gear[16], bag[2] = "wandmace", "staff"
eq(J("staff").upgrade, nil, "the staff doesn't come back")
gear[17], bag[1] = "orb", nil
near(J("staff").percent, (10 - 13) / 13 * 100, "staff against both")

-- Displays
bag, gear = {}, { "helm5" }
PU.PickScale("W2")
T.wait(10)
eq(PawnShouldItemLinkHaveUpgradeArrow("helm6", true), true, "bag arrow")
eq(PawnShouldItemLinkHaveUpgradeArrowUnbudgeted("cloth"), false, "no arrow")
local info = PawnIsItemAnUpgrade({ Link = "helm6" })
near(info[1].PercentUpgrade, 0.2, "loot roll pop-up")
eq(info[1].ExistingItemLink, "helm5", "names the old item")
eq(PawnIsItemAnUpgrade({ Link = "cloth" }), nil, "no pop-up")
eq(widgets.pawnupgrade(nil, { itemLink = "helm6" }), true, "Baganator arrow")
PU.db.arrows = false
eq(widgets.pawnupgrade(nil, { itemLink = "helm6" }), false, "no Baganator arrow with arrows off")
PU.db.arrows = true
local text = tooltip("helm6")
check(text:find("Textures\\Up:20:20|t +20.0% upgrade", 1, true) and text:find("compared with helm5", 1, true), "tooltip: " .. text)
check(tooltip("cloth"):find("Textures\\Down:20:20|t", 1, true), "red arrow on a downgrade")
eq(tooltip("helm5"), "Fury|equipped", "worn tooltip")
item("mainsword", 39, "WEAPONMAINHAND", { Str = 1, MeleeDps = 11 })
dual, gear[16], gear[17] = true, "sword2", "sword"
PU.ClearVerdicts()
check(tooltip("mainsword"):find("compared with your main hand, sword2", 1, true), "a main hand weapon only stands against the main hand")
eq(J("mainsword").upgrade, nil, "even when it beats the off hand")
I.sword3 = { id = 95, loc = "INVTYPE_WEAPON", stats = { Str = 1, MeleeDps = 11 }, level = 1, bind = 1, quality = 2 }
check(tooltip("sword3"):find("compared with your off hand, sword", 1, true), "a one-hander against the weaker hand")
dual, gear[16], gear[17] = false, nil, nil
PU.ClearVerdicts()
ContainerFrame1:UpdateItems()
eq(bagIcon.size, 24, "bigger arrow in the default bags")
check(bagIcon.file:find("PawnUpgrade", 1, true), "own arrow picture")
eq(tooltip("cheese"), "", "nothing on other items")
PawnUI_OnQuestInfo_ShowRewards()
check(questUp.file and questUp.file:find("PawnUpgrade", 1, true) and questUp.size == 30, "quest reward arrow")
eq(questMap.size, 24, "map one enlarged")
eq(questVendor.file, nil, "vendor mark untouched")
rollItem = "helm6"
rollFrame:onShow()
check(rollFrame.PawnUpgradeArrow.shown, "arrow on the rolled item")
check(popupText:find("PawnUpgrade\\Textures\\Up:20:20|t +20%", 1, true), "arrow in the pop-up")
rollItem = "cloth"
rollFrame:onShow()
check(not rollFrame.PawnUpgradeArrow.shown, "gone for the next item")
rollItem = "late"
rollFrame:onShow()
I.late = I.helm6
T.wait(1)
check(rollFrame.PawnUpgradeArrow.shown, "shown once the item loads")
LootWonAlertFrame_SetUp(wonFrame)
check(wonFrame.PawnLootAdvisorArrow.file:find("PawnUpgrade", 1, true), "loot won arrow")
issecretvalue = function(v) return v == "helm6" end
eq(tooltip("helm6"), "", "protected values left alone")
issecretvalue = nil
PawnUpdateTooltip("GameTooltip")
eq(pawnTooltips, 0, "Pawn's lines hidden")
eq(PawnLastHoveredItem, "hovered", "compare key works")
eq(PawnCommon.ShowBagUpgradeAdvisor, true, "arrows on")
eq(ofa.gearValue, false, "OneForAll quiet")
eq(RXP.settings.profile.disableUpgradeTooltip, true, "RestedXP quiet")
PawnCommon.Scales.W2.Values.Str = 0
PawnCommon.Scales.W2.Values.Int = 1
PawnResetTooltips()
T.wait(1)
eq(PU.IsUpgrade("cloth"), true, "edited Pawn weights count at once")
PawnCommon.Scales.W2.Values = { Str = 1, MeleeDps = 6 }
PawnResetTooltips()
T.wait(1)

-- Auto-equip
local function loot(slot, link)
    bag[slot] = link
    T.fire("BAG_UPDATE_DELAYED")
    T.wait(8)
end
T.combat = true
loot(1, "helm6")
eq(gear[1], "helm5", "not in combat")
T.combat = false
T.fire("PLAYER_REGEN_ENABLED")
T.wait(8)
eq(gear[1], "helm6", "after combat")
eq(bag[1], "helm5", "old item in the bags")
check(T.said("equipped helm6 (+20.0%)"), "says so")
check(next(PU.db.keep[PU.SetKey()] or {}) == nil, "own swaps aren't mistaken for the player's")
unbound.helmBoE = true
loot(2, "helmBoE")
eq(gear[1], "helm6", "never binds an item")
check(T.said("it would bind to you"), "says why")
bag[2] = nil
loot(3, "helm9")
eq(gear[1], "helm6", "level too high")
bag[3] = nil
-- enchanting what I wear isn't taking something off
item("helm5Enchanted", 1, "HEAD", { Str = 5, Int = 5 })
bag, gear = { "helm6" }, { "helm5" }
T.fire("PLAYER_EQUIPMENT_CHANGED", 1)
PU.db.keep[PU.SetKey()] = nil
wear(1, "helm5Enchanted")
check(next(PU.db.keep[PU.SetKey()] or {}) == nil, "enchanting a worn item doesn't block the upgrade in the bags")
T.wait(8)
bag, gear = {}, { "helm6" }
T.fire("PLAYER_EQUIPMENT_CHANGED", 1)
PU.db.keep[PU.SetKey()] = nil
bag[1] = "helm6"
wear(1, "helm5")
T.wait(8)
eq(gear[1], "helm5", "a swap by hand is respected")
SlashCmdList.PAWNUPGRADE("equip")
T.wait(8)
eq(gear[1], "helm6", "/pu equip overrides that")
bag[1] = nil
loot(4, "trink4")
eq(gear[13], nil, "trinkets off")
PU.db.autoTrinkets = true
loot(4, "trink4")
eq(gear[13], "trink4", "trinkets on")
gear[16] = "pole"
loot(5, "great")
eq(gear[16], "pole", "not while fishing")
gear[16] = "sword"
refuse = true
bag[5] = nil
loot(5, "sword2")
T.wait(20)
eq(cursor, nil, "refused item put back")
check(T.said("game refused it"), "gives up")
refuse = false
PU.db.autoEquip = false
loot(6, "ring8")
eq(gear[11], nil, "switched off")
check(T.said("upgrade in your bags: ring8"), "still tells")
MerchantFrame = CreateFrame("Frame")
PU.db.autoEquip = true
loot(6, "ring8")
eq(gear[11], nil, "not at a vendor")

-- Speed: nothing is worked out again unless something changed
MerchantFrame:Hide()
PU.db.autoEquip = false
local scored, realData = 0, PawnGetItemData
function PawnGetItemData(l)
    scored = scored + 1
    return realData(l)
end
bag[8] = "helm9"
T.fire("BAG_UPDATE_DELAYED")
T.wait(12)
scored = 0
T.fire("BAG_UPDATE_DELAYED")
T.wait(8)
eq(scored, 0, "bag change doesn't score known items again")
local lines = 5
function GetNumSkillLines() return lines end
T.fire("SKILL_LINES_CHANGED")
T.wait(8)
scored = 0
T.fire("SKILL_LINES_CHANGED")
T.wait(8)
eq(scored, 0, "a skill point changes nothing")
lines = 6
T.fire("SKILL_LINES_CHANGED")
T.wait(8)
check(scored > 0, "a new skill does")
local asked, realInfo = 0, C_Item.GetItemInfo
C_Item.GetItemInfo = function(l)
    if l == "stuck" then
        asked = asked + 1
        return nil
    end
    return realInfo(l)
end
for _ = 1, 60 do PU.Judge("stuck") end
eq(asked, 1, "an item still loading isn't tried every frame")
T.wait(11)
eq(PU.Judge("stuck"), false, "and is given up on in the end")
C_Item.GetItemInfo, PawnGetItemData = realInfo, realData
bag[8] = nil
PU.db.autoEquip = true
MerchantFrame:Show()

-- Vendor
local repaired = 0
function CanMerchantRepair() return true end
function GetRepairAllCost() return 50, true end
function GetMoney() return 100 end
function RepairAllItems() repaired = repaired + 1 end
bag[7] = "junk"
T.fire("MERCHANT_SHOW")
check(#sold == 0 and repaired == 0, "vendor features start off")
PU.db.sellJunk, PU.db.repair = true, true
T.fire("MERCHANT_SHOW")
check(#sold == 1 and sold[1] == "junk", "sells only grey items")
eq(repaired, 1, "repairs")
check(T.said("sold grey items for 14"), "whole stack counted")
MerchantFrame:Hide()
T.fire("MERCHANT_CLOSED")
T.wait(8)
eq(gear[11], "ring8", "equips once the window closes")

-- Settings, minimap, talent sets, logout
local mini = PawnUpgradeMinimapButton
mini.scripts.OnEnter(mini)
mini.scripts.OnClick(mini, "RightButton")
check(PawnUpgradePicker.shown, "right click: spec")
mini.scripts.OnClick(mini, "LeftButton")
check(PawnUpgradeOptions.shown, "left click: settings")
check(T.tick("Pawn: its own").checked, "boxes show settings")
T.tick("Arrows on bags", false)
eq(PawnCommon.ShowBagUpgradeAdvisor, false, "arrows off")
T.tick("Put on upgrades", false)
check(T.tick("Including trinkets").off, "sub option greys out")
T.tick("3%", true)
eq(PU.db.minPercent, 3, "minimum gain")
gear[1] = "helm5"
eq(J("helmTiny").upgrade, false, "0.4% is nothing at 3%")
T.tick("0.1%", true)
eq(PU.db.minPercent, 0.1, "0.1% setting")
eq(J("helmTiny").upgrade, true, "0.4% counts at 0.1%")
check(T.tick("0.1%").checked and not T.tick("3%").checked, "one choice ticked")
I.helmEdge = { id = 90, loc = "INVTYPE_HEAD", stats = { Str = 5.005 }, level = 1, bind = 1, quality = 2 }
eq(J("helmEdge").upgrade, true, "exactly 0.1% counts")
I.helmEdge.stats.Str = 5.004
eq(J("helmEdge").upgrade, false, "0.08% doesn't")
-- The pop-up
PU.ClearToasts()
PU.db.autoEquip, PU.db.announce = false, false
I.toastA = { id = 91, loc = "INVTYPE_HEAD", stats = { Str = 10 }, level = 1, bind = 1, quality = 2 }
I.toastB = { id = 92, loc = "INVTYPE_HEAD", stats = { Str = 15 }, level = 1, bind = 1, quality = 2 }
local toast = PawnUpgradeToast
bag = { "toastA", "toastB" }
T.fire("BAG_UPDATE_DELAYED")
T.wait(8)
check(not toast.shown, "no pop-up for an upgrade that only lands in the bags")
local function byHand(slot, link)
    wear(slot, link)
    T.wait(3)
end
local wornBefore, ringsBefore = gear[1], { gear[11], gear[12] }
bag = {}
byHand(1, "toastA")
check(toast.shown and toast.gain.text:find("+100.0% upgrade", 1, true), "pop-up when I put it on, even with chat off: " .. toast.gain.text)
eq(toast.item.text .. "/" .. toast.note.text, "toastA/Equipped", "and the item")
bag = { "toastB" }
byHand(1, "toastB")
eq(toast.item.text, "toastA", "the next one waits")
local alpha
toast.SetAlpha = function(_, value) alpha = value end
toast.scripts.OnUpdate(toast, 0.5)
eq(alpha, 1, "fully visible even when a slow frame skips the fade in")
toast.scripts.OnUpdate(toast, 4)
eq(toast.item.text, "toastB", "then the next one")
check(toast.gain.text:find("+50.0% upgrade", 1, true), "against what I wore just before: " .. toast.gain.text)
toast.scripts.OnUpdate(toast, 4)
check(not toast.shown, "then goes away")
byHand(1, "toastA")
check(not toast.shown, "no pop-up for putting on something worse")
byHand(1, nil)
check(not toast.shown, "or for taking it off")
I.ringLow = { id = 96, loc = "INVTYPE_FINGER", stats = { Str = 4 }, level = 1, bind = 1, quality = 2 }
I.ringMid = { id = 97, loc = "INVTYPE_FINGER", stats = { Str = 8 }, level = 1, bind = 1, quality = 2 }
I.ringNew = { id = 98, loc = "INVTYPE_FINGER", stats = { Str = 10 }, level = 1, bind = 1, quality = 2 }
byHand(11, "ringLow")
byHand(12, "ringMid")
PU.ClearToasts()
bag = { "ringNew" }
T.fire("BAG_UPDATE_DELAYED")
T.wait(3)
bag = {}
byHand(12, "ringNew")
check(toast.gain.text:find("+25.0% upgrade", 1, true), "a ring is compared with the finger it went on: " .. toast.gain.text)
PU.ClearToasts()
byHand(11, ringsBefore[1])
byHand(12, ringsBefore[2])
byHand(1, wornBefore)
PU.ClearToasts()
PU.db.keep[PU.SetKey()] = nil
I.toastC = { id = 93, loc = "INVTYPE_HEAD", stats = { Str = 20 }, level = 1, bind = 1, quality = 2 }
bag = { "toastC" }
PU.db.autoEquip = true
T.fire("BAG_UPDATE_DELAYED")
T.wait(8)
eq(gear[1], "toastC", "equipped")
check(toast.shown and toast.note.text == "Equipped", "pop-up after auto-equip")
T.tick("Pop-up when an upgrade", false)
check(not PU.db.toast and not toast.shown, "switched off")
I.toastD = { id = 94, loc = "INVTYPE_HEAD", stats = { Str = 30 }, level = 1, bind = 1, quality = 2 }
bag = { "toastD" }
T.fire("BAG_UPDATE_DELAYED")
T.wait(8)
eq(gear[1], "toastD", "still equips")
check(not toast.shown, "without a pop-up")
PU.ToastExample()
check(toast.shown, "example works anyway")
PU.ClearToasts()
bag = {}
T.tick("Hide the ones", false)
eq(ofa.gearValue, true, "hints back")
PawnUpdateTooltip("GameTooltip")
eq(pawnTooltips, 1, "Pawn's lines back")
T.tick("Hide the ones", true)
T.group = 2
T.fire("ACTIVE_TALENT_GROUP_CHANGED")
T.wait(2)
check(PawnUpgradePicker.shown, "second talent set is asked")
T.button("Protection").scripts.OnClick()
T.group = 1
eq(PU.ActiveScale(), "W2", "each set keeps its spec")
for _, c in ipairs({ "status", "help", "options", "quiet", "quiet", "forget", "minimap", "minimap", "" }) do SlashCmdList.PAWNUPGRADE(c) end
-- two characters with the same first name
local plainName, oldKey = UnitName, PU.SetKey()
function UnitName() return "Tester", "Grove" end
check(PU.SetKey() ~= oldKey and PU.SetKey():find("Tester Grove", 1, true), "the surname counts")
UnitName = plainName
T.fire("PLAYER_LOGOUT")
eq(ofa.gearValue, true, "logout restores OneForAll")
eq(RXP.settings.profile.enableQuestChoiceRecommendation, true, "and RestedXP")
eq(PawnCommon.ShowLootUpgradeAdvisor, true, "and Pawn")

print(T.checks .. " checks")
return T.failures
