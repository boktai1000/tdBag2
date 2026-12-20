-- TaintCheck.lua
-- WoW Forever: when the game refuses an item click and blames tdBag2, print which value the click read was tainted, and by
-- whom. It does nothing until that error happens.
--
---@type ns
local ns = select(2, ...)
if not ns.BUILD_FOREVER then
    return
end

local _G = _G
local ipairs, pairs, type = ipairs, pairs, type
local tinsert, tconcat = table.insert, table.concat
local format = string.format
local issecurevariable = issecurevariable

-- what ContainerFrameItemButton_OnClick() reads on a right click, up to its call of UseContainerItem()
local GLOBALS = {
    'IsModifiedClick', 'ContainerFrameItemButton_OnClick', 'ContainerFrame_GetExtendedPriceString',
    'MerchantFrame_ResetRefundItem', 'BankUtil_IsAccountBankDepositRefundable', 'CreateFromMixins', 'Mixin', 'ItemLocation',
    'ItemLocationMixin', 'ItemButtonUtil', 'Enum', 'C_Container', 'C_Item', 'C_AuctionHouse', 'C_ItemSocketInfo',
    'C_ArtifactUI', 'C_MountJournal', 'C_Bank', 'MerchantFrame', 'BankFrame', 'MailFrame', 'TradeFrame', 'AuctionFrame',
    'AuctionHouseFrame', 'GuildBankFrame', 'AzeriteRespecFrame', 'RuneforgeFrame', 'ItemUpgradeFrame',
    'ObliterumForgeFrame', 'ChallengesKeystoneFrame',
}
local FIELDS = {
    BankFrame = {'BankPanel', 'GetActiveBankType', 'IsShown'},
    BankPanel = {'bankType', 'GetActiveBankType', 'IsShown'},
    MerchantFrame = {'IsShown', 'selectedTab'},
    Enum = {'BankType'},
    ItemButtonUtil = {'MarkItemSelectionFromBag'},
    C_Container = {'UseContainerItem', 'GetContainerItemInfo'},
    C_Item = {'DoesItemExist', 'CanBeRefunded'},
    C_AuctionHouse = {'IsSellItemValid'},
    C_ItemSocketInfo = {'IsArtifactRelicItem'},
    C_MountJournal = {'IsItemMountEquipment'},
    C_Bank = {'CanUseBank'},
}
local BUTTON_FIELDS = {'bagID', 'GetBagID', 'GetID', 'GetParent', 'OnClick'}

local TaintCheck = ns.Addon:NewModule('TaintCheck', 'AceEvent-3.0')

function TaintCheck:OnEnable()
    self:RegisterEvent('ADDON_ACTION_FORBIDDEN', 'OnRefused')
    self:RegisterEvent('ADDON_ACTION_BLOCKED', 'OnRefused')
end

function TaintCheck:Find()
    local found = {}
    local function check(label, tbl, key)
        local secure, addon = issecurevariable(tbl, key)
        if not secure then
            tinsert(found, format('%s (%s)', label, addon or '?'))
        end
    end

    for _, name in ipairs(GLOBALS) do
        check(name, _G, name)
    end
    for name, keys in pairs(FIELDS) do
        if type(_G[name]) == 'table' then
            for _, key in ipairs(keys) do
                check(name .. '.' .. key, _G[name], key)
            end
        end
    end
    -- CreateFromMixins() copies every key, so an extra one counts as well
    for _, name in ipairs {'ItemLocation', 'ItemLocationMixin'} do
        for key in pairs(_G[name] or {}) do
            check(name .. '.' .. key, _G[name], key)
        end
    end
    local button = GetMouseFoci and GetMouseFoci()[1]
    if button and not button:IsForbidden() and button.GetBagID then
        for _, key in ipairs(BUTTON_FIELDS) do
            check('button.' .. key, button, key)
        end
        -- no value is tainted then, the button itself is: see ItemReserve.lua
        if button.madeInCombat then
            tinsert(found, 'the button (created in combat)')
        end
        if button:GetParent().madeInCombat then
            tinsert(found, 'the bag frame (created in combat)')
        end
    end
    return found
end

function TaintCheck:OnRefused(_, addon, func)
    if addon ~= 'tdBag2' or type(func) ~= 'string' or not func:find('UseContainerItem', 1, true) then
        return
    end
    local found = self:Find()
    print('|cff00fffftdBag2|r: item click refused. Tainted: ' .. (#found > 0 and tconcat(found, ', ') or 'nothing on the list'))
end
