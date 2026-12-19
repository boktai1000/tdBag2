-- SortButton.lua
-- Clean up button for clients that have a server side sorter (C_Container.SortBags), e.g. WoW Forever.
-- Addon.lua registers it as a plugin button when C_Container.SortBags exists.
--
---- LUA
local C = LibStub('C_Everywhere')

---- UI

---- G
local BAG_CLEANUP_BAGS = BAG_CLEANUP_BAGS
local BAG_CLEANUP_BANK = BAG_CLEANUP_BANK

---@type ns
local ns = select(2, ...)
local GameTooltip = ns.GameTooltip
---@class UI.SortButton: UI.MenuButton
local SortButton = ns.Addon:NewClass('UI.SortButton', ns.UI.MenuButton)

function SortButton:Constructor(_, meta)
    ---@type FrameMeta
    self.meta = meta
    self:RegisterForClicks('LeftButtonUp')
    self:SetScript('OnClick', self.OnClick)
    self:SetScript('OnEnter', self.OnEnter)
    self:SetScript('OnLeave', ns.HideTooltip)
end

function SortButton:CanSort()
    if self.meta:IsCached() then
        return false
    end
    if self.meta:IsBag() then
        return C.Container.SortBags ~= nil and C.Container.SortBags ~= false
    end
    if self.meta:IsBank() then
        return ns.BUILD_FOREVER and C.Container.SortBank and ns.BANK_TYPE ~= nil or false
    end
    return false
end

function SortButton:OnClick()
    if not self:CanSort() then
        return
    end
    ns.PlayToggleSound(1)
    if self.meta:IsBag() then
        C.Container.SortBags()
    else
        C.Container.SortBank(ns.BANK_TYPE)
    end
end

function SortButton:OnEnter()
    ns.AnchorTooltip(self)
    GameTooltip:SetText(self.meta:IsBank() and BAG_CLEANUP_BANK or BAG_CLEANUP_BAGS)
    GameTooltip:Show()
end
