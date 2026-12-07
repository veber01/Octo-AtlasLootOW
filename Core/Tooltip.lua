-- extra info on GameTooltip and ItemRefTooltip
local GREY = "|cff999999"
local IterateSource = string.gmatch or string.gfind

local original_SetTooltipMoney = SetTooltipMoney
function SetTooltipMoney(frame, money)
    if frame.insideHook then
        frame.tooltipMoney = tonumber(money) or 0
    else
        original_SetTooltipMoney(frame, money)
    end
end

local function AddSourceLines(tooltip, source)
    local count = 0
    for entry in IterateSource(source, "[^;]+") do
        count = count + 1
        if count <= 3 then
            entry = string.gsub(entry, "^%s+", "")
            tooltip:AddLine(GREY..entry.."|r", 1, 1, 1, 1)
        end
    end
    if count > 3 then
        tooltip:AddLine(GREY.."+"..(count - 3).." more sources|r")
    end
    return count > 0
end

local function GetItemSource(itemID)
    local sources = AtlasLoot_Data["AtlasLootSources"]
    return sources and sources[tonumber(itemID)]
end

local upgradeQuests = {
    [18] = "Saving the Best for Last",
    [19] = "Anthion's Parting Words",
    [20] = "Saving the Best for Last",
    [21] = "An Earnest Proposition",
    [22] = "Just Compensation",
    [23] = "Just Compensation",
    [24] = "Anthion's Parting Words",
    [25] = "Anthion's Parting Words",
}

local setDropSources
local setItemRows
local function GetSetDropSources()
    if setDropSources then return setDropSources end

    setItemRows = {}
    for key, rows in pairs(AtlasLoot_Data["AtlasLootSetItems"]) do
        for _, row in ipairs(rows) do
            if type(row[2]) == "number" and type(row[4]) == "string" then
                local quest = string.find(key, "^T0%a+$") and upgradeQuests[row[1]]
                local _, _, encoded = string.find(row[5] or "", "=q7=(.+)$")
                if quest or not setItemRows[row[2]] then
                    setItemRows[row[2]] = {quest = quest, source = encoded}
                elseif encoded and not setItemRows[row[2]].source then
                    setItemRows[row[2]].source = encoded
                end
            end
        end
    end

    local found = {}
    for _, category in ipairs({"AtlasLootItems", "AtlasLootWBItems"}) do
        for key, rows in pairs(AtlasLoot_Data[category] or {}) do
            local base = string.gsub(key, "OctoLootPage%d+$", "")
            local page = AtlasLoot_TableNames[base]
            if page and page[2] == category then
                local zone = page[3] and string.gsub(page[3], "^|c%x+%[[^%]]+%]|r%s*", "") or ""
                local source = page[1]
                if zone ~= "" and zone ~= source then source = zone.." - "..source end
                for _, row in ipairs(rows) do
                    local itemID = row[2]
                    if setItemRows[itemID] and type(row[4]) == "string" then
                        found[itemID] = found[itemID] or {}
                        found[itemID][source] = true
                    end
                end
            end
        end
    end

    setDropSources = {}
    for itemID, sources in pairs(found) do
        local ordered = {}
        for source in pairs(sources) do table.insert(ordered, source) end
        table.sort(ordered)
        setDropSources[itemID] = table.concat(ordered, "; ")
    end
    return setDropSources
end

function AtlasLoot.AddSetItemSources(tooltip, itemID, fromContainer)
    local context = AtlasLootItemsFrame.refresh
    if not AtlasLootCharDB.ShowSource or not context then return end
    if context[2] ~= "AtlasLootSetItems" and not fromContainer then return end

    itemID = tonumber(itemID)
    if not itemID or itemID <= 0 then return end
    local drops = GetSetDropSources()
    local setItem = setItemRows[itemID]
    if not setItem then return end

    if setItem.quest then
        local faction = UnitFactionGroup("player")
        local turnIn = faction == "Horde" and "Mokvar (Orgrimmar)"
            or faction == "Alliance" and "Deliana (Ironforge)"
        AddSourceLines(tooltip, "Quest: "..setItem.quest..(turnIn and " - "..turnIn or ""))
        return
    end

    local source = drops[itemID] or AtlasLoot.DecompressText(setItem.source) or GetItemSource(itemID)
    if source then AddSourceLines(tooltip, source) end
end

local function ExtendTooltip(tooltip)
    if AtlasLootCharDB.ShowSource then
        local source = GetItemSource(tooltip.itemID)
        if source and AddSourceLines(tooltip, source) then tooltip:Show() end
    end
    local money = tonumber(tooltip.tooltipMoney) or 0
    if money > 0 then
        original_SetTooltipMoney(tooltip, money)
    end
end

local function HookTooltip(tooltip)
    if not (tooltip and type(tooltip.GetFrameType) == "function" and tooltip:GetFrameType() == "GameTooltip") then
        return
    end

    if type(tooltip.HookScript) == "function" then
        tooltip:HookScript("OnTooltipSetItem", function(self)
            local itemName, itemLink, itemID = self:GetItem()
            self.itemID = itemID or AtlasLoot.GetIDFromItemLink(itemLink)
        end)
        tooltip:HookScript("OnTooltipCleared", function(self)
            self.itemID = nil
            self.tooltipMoney = 0
        end)
        for _, method in pairs({
            "SetBagItem","SetInventoryItem","SetLootRollItem","SetLootItem","SetMerchantItem","SetQuestLogItem",
            "SetQuestItem","SetHyperlink","SetInboxItem","SetCraftItem","SetCraftSpell","SetTradeSkillItem",
            "SetAuctionItem","SetAuctionSellItem","SetTradePlayerItem","SetTradeTargetItem","SetAction","SetBuybackItem"
        }) do
            hooksecurefunc(tooltip, method, ExtendTooltip)
        end
        return
    end

    local original_SetBagItem = tooltip.SetBagItem
    function tooltip.SetBagItem(self, container, slot)
        self.insideHook = true
        local hasCooldown, repairCost = original_SetBagItem(self, container, slot)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetContainerItemLink(container, slot))
        ExtendTooltip(self)
        return hasCooldown, repairCost
    end

    local original_SetInventoryItem = tooltip.SetInventoryItem
    function tooltip.SetInventoryItem(self, unit, slot, nameOnly)
        self.insideHook = true
        local hasItem, hasCooldown, repairCost = original_SetInventoryItem(self, unit, slot, nameOnly)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetInventoryItemLink(unit, slot))
        ExtendTooltip(self)
        return hasItem, hasCooldown, repairCost
    end

    local original_SetLootRollItem = tooltip.SetLootRollItem
    function tooltip.SetLootRollItem(self, rollID)
        self.insideHook = true
        original_SetLootRollItem(self, rollID)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetLootRollItemLink(rollID))
        ExtendTooltip(self)
    end

    local original_SetLootItem = tooltip.SetLootItem
    function tooltip.SetLootItem(self, slot)
        self.insideHook = true
        original_SetLootItem(self, slot)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetLootSlotLink(slot))
        ExtendTooltip(self)
    end

    local original_SetMerchantItem = tooltip.SetMerchantItem
    function tooltip.SetMerchantItem(self, merchantIndex)
        self.insideHook = true
        original_SetMerchantItem(self, merchantIndex)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetMerchantItemLink(merchantIndex))
        ExtendTooltip(self)
    end

    local original_SetQuestLogItem = tooltip.SetQuestLogItem
    function tooltip.SetQuestLogItem(self, itemType, index)
        self.insideHook = true
        original_SetQuestLogItem(self, itemType, index)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetQuestLogItemLink(itemType, index))
        ExtendTooltip(self)
    end

    local original_SetQuestItem = tooltip.SetQuestItem
    function tooltip.SetQuestItem(self, itemType, index)
        self.insideHook = true
        original_SetQuestItem(self, itemType, index)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetQuestItemLink(itemType, index))
        ExtendTooltip(self)
    end

    local original_SetHyperlink = tooltip.SetHyperlink
    function tooltip.SetHyperlink(self, arg1)
        self.insideHook = true
        original_SetHyperlink(self, arg1)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(arg1)
        ExtendTooltip(self)
    end

    local original_SetInboxItem = tooltip.SetInboxItem
    function tooltip.SetInboxItem(self, mailID, attachmentIndex)
        self.insideHook = true
        original_SetInboxItem(self, mailID, attachmentIndex)
        self.insideHook = nil
        if GetInboxItemLink then
            self.itemID = AtlasLoot.GetIDFromItemLink(GetInboxItemLink(mailID, attachmentIndex))
        else
            self.itemID = AtlasLoot.GetItemIDByName(GetInboxItem(mailID, attachmentIndex))
        end
        ExtendTooltip(self)
    end

    local original_SetCraftItem = tooltip.SetCraftItem
    function tooltip.SetCraftItem(self, skill, slot)
        self.insideHook = true
        original_SetCraftItem(self, skill, slot)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetCraftReagentItemLink(skill, slot))
        ExtendTooltip(self)
    end

    local original_SetCraftSpell = tooltip.SetCraftSpell
    function tooltip.SetCraftSpell(self, slot)
        self.insideHook = true
        original_SetCraftSpell(self, slot)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetCraftItemLink(slot))
        ExtendTooltip(self)
    end

    local original_SetTradeSkillItem = tooltip.SetTradeSkillItem
    function tooltip.SetTradeSkillItem(self, skillIndex, reagentIndex)
        self.insideHook = true
        original_SetTradeSkillItem(self, skillIndex, reagentIndex)
        self.insideHook = nil
        if reagentIndex then
            self.itemID = AtlasLoot.GetIDFromItemLink(GetTradeSkillReagentItemLink(skillIndex, reagentIndex))
        else
            self.itemID = AtlasLoot.GetIDFromItemLink(GetTradeSkillItemLink(skillIndex))
        end
        ExtendTooltip(self)
    end

    local original_SetAuctionItem = tooltip.SetAuctionItem
    function tooltip.SetAuctionItem(self, atype, index)
        self.insideHook = true
        original_SetAuctionItem(self, atype, index)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetAuctionItemLink(atype, index))
        ExtendTooltip(self)
    end

    local original_SetAuctionSellItem = tooltip.SetAuctionSellItem
    function tooltip.SetAuctionSellItem(self)
        self.insideHook = true
        original_SetAuctionSellItem(self)
        self.insideHook = nil
        local name, texture, count, quality, canUse, price, maxStack, itemLink = GetAuctionSellItemInfo()
        if itemLink then
            self.itemID = AtlasLoot.GetIDFromItemLink(itemLink)
        else
            self.itemID = AtlasLoot.GetItemIDByName(name)
        end
        ExtendTooltip(self)
    end

    local original_SetTradePlayerItem = tooltip.SetTradePlayerItem
    function tooltip.SetTradePlayerItem(self, index)
        self.insideHook = true
        original_SetTradePlayerItem(self, index)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetTradePlayerItemLink(index))
        ExtendTooltip(self)
    end

    local original_SetTradeTargetItem = tooltip.SetTradeTargetItem
    function tooltip.SetTradeTargetItem(self, index)
        self.insideHook = true
        original_SetTradeTargetItem(self, index)
        self.insideHook = nil
        self.itemID = AtlasLoot.GetIDFromItemLink(GetTradeTargetItemLink(index))
        ExtendTooltip(self)
    end

    local original_OnHide = tooltip:GetScript("OnHide")
    tooltip:SetScript("OnHide", function()
        if original_OnHide then original_OnHide(tooltip) end
        tooltip.itemID = nil
        tooltip.tooltipMoney = 0
    end)
end

local AtlasLootTip = CreateFrame("Frame", "AtlasLootTip", GameTooltip)
AtlasLootTip:SetScript("OnShow", function()
    if not (aux_frame and aux_frame:IsShown()) then return end
    local focus = GetMouseFocus()
    if not focus then return end
    local parent = focus:GetParent()
    if not (parent and parent.row and parent.row.record) then return end
    GameTooltip.itemID = tonumber(parent.row.record.item_id)
    ExtendTooltip(GameTooltip)
end)

AtlasLoot.HookAddonOrVariable("Tmog", function()
    HookTooltip(TmogTooltip)
end)

HookTooltip(GameTooltip)
HookTooltip(ItemRefTooltip)
