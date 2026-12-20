-- Events.lua
-- @Author : Dencer (tdaddon@163.com)
-- @Link   : https://dengsir.github.io
-- @Date   : 10/18/2019, 12:58:19 PM
--
---- LUA
local ipairs = ipairs
local unpack = unpack

local C = LibStub('C_Everywhere')

---- UI
local BankFrame = BankFrame
local C_Bank = C_Bank

---- G
local BANK_CONTAINER = BANK_CONTAINER
local NUM_BAG_SLOTS = NUM_TOTAL_EQUIPPED_BAG_SLOTS or Constants.InventoryConstants.NumBagSlots
local NUM_BANKGENERIC_SLOTS = NUM_BANKGENERIC_SLOTS

---@type ns
local ns = select(2, ...)

local L = ns.L
local Addon = ns.Addon
local BAG_ID = ns.BAG_ID

local METHODS = {'RegisterEvent', 'UnregisterEvent', 'UnregisterAllEvents', 'RegisterFrameEvent'}

---@class Events: AceModule, AceEvent-3.0, AceHook-3.0
local Events = ns.Addon:NewModule('Events', 'AceEvent-3.0', 'AceHook-3.0')
Events.handler = {}
Events.events = LibStub('CallbackHandler-1.0'):New(Events.handler, unpack(METHODS, 1, 3))

Events.handler.RegisterFrameEvent = function(self, event, callback)
    if callback == nil then
        callback = event
    end
    return self:RegisterEvent(event .. self.meta.bagId, callback)
end

function Events:OnInitialize()
    self.bagSizes = {}
end

function Events:OnEnable()
    self:RegisterEvent('BAG_UPDATE')
    self:RegisterEvent('BAG_CLOSED')
    self:RegisterEvent('PLAYERBANKSLOTS_CHANGED')
    self:RegisterEvent('ITEM_LOCK_CHANGED')

    if ns.BUILD_FOREVER then
        -- the tabbed bank reports purchases / bag swaps with these instead of PLAYERBANKBAGSLOTS_CHANGED
        self:RegisterEvent('BANK_TABS_CHANGED', 'UpdateBankBags')
        self:RegisterEvent('BAG_CONTAINER_UPDATE', 'UpdateBankBags')
    end

    self:RegisterMessage('BANK_OPENED')
    self:RegisterMessage('BANK_CLOSED')

    self:RegisterMessage('MAIL_OPENED', 'Fire')
    self:RegisterMessage('MAIL_CLOSED', 'Fire')

    self:RegisterEvent('BAG_NEW_ITEMS_UPDATED', 'Fire')
    self:RegisterEvent('BAG_UPDATE_COOLDOWN', 'Fire')
    self:RegisterEvent('BAG_UPDATE_DELAYED', 'Fire')
    self:RegisterEvent('CURSOR_CHANGED', 'Fire')
    self:RegisterEvent('QUEST_LOG_UPDATE', 'Fire')

    if ns.FEATURE_CURRENCY then
        if ns.BUILD_MAINLINE then
            EventRegistry:RegisterCallback('TokenFrame.OnTokenWatchChanged', self.BackpackTokenFrame_Update, self)
        else
            self:SecureHook('BackpackTokenFrame_Update')
        end
    end

    self:RegisterEvent('GET_ITEM_INFO_RECEIVED', 'Fire')
    self:RegisterEvent('PLAYER_MONEY', 'Fire')
    self:RegisterEvent('PLAYER_TRADE_MONEY', 'Fire')
    self:RegisterEvent('SEND_MAIL_COD_CHANGED', 'Fire')
    self:RegisterEvent('SEND_MAIL_MONEY_CHANGED', 'Fire')
    if not ns.BUILD_FOREVER then
        self:RegisterEvent('PLAYERBANKBAGSLOTS_CHANGED', 'Fire')
    end
    self:RegisterEvent('UNIT_PORTRAIT_UPDATE', 'Fire')
end

function Events:Embed(target)
    for _, v in ipairs(METHODS) do
        target[v] = self.handler[v]
    end
end

function Events:Fire(event, ...)
    return self.events:Fire(event, ...)
end

function Events:FireFrame(event, bagId, ...)
    return self.events:Fire(event .. bagId, ...)
end

function Events:UpdateBagSize(bag)
    local old = self.bagSizes[bag]
    local new = C.Container.GetContainerNumSlots(bag) or 0

    if old ~= new then
        self.bagSizes[bag] = new
        self:Fire('BAG_SIZE_CHANGED', bag)
    end
end

function Events:UpdateBag(bag)
    self:Fire('BAG_UPDATE', bag)
end

function Events:BAG_UPDATE(_, bag)
    self:UpdateBagSize(bag)
    self:UpdateBag(bag)
end

function Events:BAG_CLOSED(_, bag)
    self:Fire('BAG_CLOSED', bag)
    self:BAG_UPDATE(nil, bag)
end
Events.BAG_CLOSED = ns.Spawned(Events.BAG_CLOSED)

-- Forever: re-read every bank bag (size, bag item, purchased state)
function Events:UpdateBankBags()
    for _, bag in ipairs(ns.GetBags(BAG_ID.BANK)) do
        self:UpdateBagSize(bag)
        self:UpdateBag(bag)
    end
    self:Fire('PLAYERBANKBAGSLOTS_CHANGED')
end

function Events:PLAYERBANKSLOTS_CHANGED(_, slot)
    if ns.BUILD_FOREVER then
        return self:UpdateBankBags()
    end
    if slot <= NUM_BANKGENERIC_SLOTS then
        self:BAG_UPDATE(nil, BANK_CONTAINER)

        C_Timer.After(1, function()
            self:BAG_UPDATE(nil, BANK_CONTAINER)
        end)
    end
end

-- Forever: the first bank tab is free, Blizzard's bank frame buys it when it opens. That frame is hidden by us, and addons
-- aren't allowed to buy it, so a new character's bank is empty until the player buys the tab with a click on a bag slot.
function Events:CheckFreeBankTab()
    if not ns.BUILD_FOREVER or not ns.BANK_TYPE then
        return
    end
    if C_Bank.FetchNumPurchasedBankTabs(ns.BANK_TYPE) > 0 then
        return
    end
    local tabData = C_Bank.FetchNextPurchasableBankTabData(ns.BANK_TYPE)
    if tabData and tabData.tabCost == 0 and C_Bank.CanPurchaseBankTab(ns.BANK_TYPE) then
        print('|cff00fffftdBag2|r: ' .. L.TIP_FREE_BANK_SLOT)
    end
end

function Events:BANK_OPENED()
    BankFrame:Show()
    Addon:SetBankPanelShown(true)
    self:Fire('BANK_OPENED')
    Addon:ShowFrame(BAG_ID.BANK)
    Addon:SetFrameOwner(BAG_ID.BANK)
    self:CheckFreeBankTab()
end

function Events:BANK_CLOSED()
    BankFrame:Hide()
    Addon:SetBankPanelShown(false)
    self:Fire('BANK_CLOSED')
    Addon:HideFrame(BAG_ID.BANK)
end

function Events:ITEM_LOCK_CHANGED(_, bag, slot)
    if slot then
        if ns.BUILD_FOREVER and bag == ns.BANK_BAG_LOCATION then
            -- a bank bag (the item in the bank bag slot) was picked up / dropped
            self:Fire('BAG_LOCK_CHANGED', ns.BANK_CONTAINER + slot - 1)
        elseif not ns.BUILD_FOREVER and ns.IsBank(bag) and slot > NUM_BANKGENERIC_SLOTS then
            self:Fire('BAG_LOCK_CHANGED', slot - NUM_BANKGENERIC_SLOTS + NUM_BAG_SLOTS)
        else
            self:Fire('ITEM_LOCK_CHANGED', bag, slot)
        end
    else
        bag = ns.SlotToBag(bag)
        if bag then
            self:Fire('BAG_LOCK_CHANGED', bag)
        end
    end
end

function Events:BackpackTokenFrame_Update()
    self.events:Fire('WATCHED_CURRENCY_CHANGED')
end
