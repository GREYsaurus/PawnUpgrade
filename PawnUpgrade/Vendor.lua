-- At a vendor: sell grey items and repair. Both are off until switched on.
local _, PU = ...

local POOR = 0

local function money(copper)
    return C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString and C_CurrencyInfo.GetCoinTextureString(copper)
        or GetCoinTextureString and GetCoinTextureString(copper) or (copper .. " copper")
end

local function repair()
    if not (CanMerchantRepair and CanMerchantRepair()) then return end
    local cost, needed = GetRepairAllCost()
    if not needed or (cost or 0) <= 0 then return end
    if cost > GetMoney() then return PU.Print("not enough gold to repair (" .. money(cost) .. ").") end
    RepairAllItems()
    PU.Print("repaired for " .. money(cost) .. ".")
end

local function sellJunk()
    local total = 0
    PU.EachBagItem(function(link, bag, slot, info)
        local price = select(11, C_Item.GetItemInfo(link)) or 0
        if info.quality == POOR and price > 0 and not info.hasNoValue and not info.isLocked then
            C_Container.UseContainerItem(bag, slot)
            total = total + price * (info.stackCount or 1)
        end
    end)
    if total > 0 then PU.Print("sold grey items for " .. money(total) .. ".") end
end

local f = CreateFrame("Frame")
f:RegisterEvent("MERCHANT_SHOW")
f:SetScript("OnEvent", function()
    if not PU.active then return end
    if PU.db.sellJunk then sellJunk() end
    if PU.db.repair then repair() end
end)
