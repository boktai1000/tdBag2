-- ItemReserve.lua
-- WoW Forever: an item button that is created in combat is tainted for good. Its items can't be used with a right click
-- until the next /reload ("tdBag2 forbidden from using UseContainerItem()"), also after combat. The bag's buttons used to
-- be created when the bag was opened for the first time, so doing that in combat broke the whole bag. This module keeps
-- enough of them ready that the bag window never has to create one in combat.
--
---@type ns
local ns = select(2, ...)
if not ns.BUILD_FOREVER then
    return
end

local ipairs, pairs = ipairs, pairs
local InCombatLockdown = InCombatLockdown

local C = LibStub('C_Everywhere')

local Addon = ns.Addon
local BAG_ID = ns.BAG_ID

---@class ItemReserve: AceModule, AceEvent-3.0
local ItemReserve = Addon:NewModule('ItemReserve', 'AceEvent-3.0')

function ItemReserve:OnEnable()
    self:RegisterEvent('BAG_UPDATE_DELAYED', 'Update')
    -- comes right before the game locks down for combat, so this is the last chance
    self:RegisterEvent('PLAYER_REGEN_DISABLED', 'Update')
    self:RegisterEvent('PLAYER_REGEN_ENABLED')
    self:Update()
end

function ItemReserve:Update()
    -- A button takes over the settings of the style (empty slot texture, border style) when it is created. This module can be
    -- enabled before they are there: Addon:OnEnable() loads the style's addon, and that makes AceAddon enable our modules right
    -- away. Addon:OnEnable() calls this again when it is done.
    if not Addon.borderStyle or InCombatLockdown() then
        return
    end

    local buttons, bagFrames = 0, 0
    for _, bag in ipairs(ns.GetBags(BAG_ID.BAG)) do
        buttons = buttons + (C.Container.GetContainerNumSlots(bag) or 0)
        bagFrames = bagFrames + 1
    end

    -- what the bag window already has doesn't need a spare
    local frame = Addon:GetFrame(BAG_ID.BAG)
    if frame then
        for _, itemButtons in pairs(frame.Container.itemButtons) do
            for _, button in pairs(itemButtons) do
                if not button.madeInCombat then
                    buttons = buttons - 1
                end
            end
        end
        for _, bagFrame in pairs(frame.Container.bagFrames) do
            if not bagFrame.madeInCombat then
                bagFrames = bagFrames - 1
            end
        end
    end

    ns.UI.Item:Reserve(buttons)
    ns.UI.Container:ReserveBagFrames(bagFrames)
end

function ItemReserve:PLAYER_REGEN_ENABLED()
    self:Update()

    -- an open window gets rid of its buttons from combat now, a closed one when it is opened again
    for _, bagId in ipairs {BAG_ID.BAG, BAG_ID.BANK} do
        local frame = Addon:GetFrame(bagId)
        if frame and frame:IsShown() and frame.Container:HasCombatButtons() then
            frame.Container:RequestLayout()
        end
    end
end
