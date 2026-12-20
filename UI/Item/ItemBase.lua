-- ItemBase.lua
-- @Author : Dencer (tdaddon@163.com)
-- @Link   : https://dengsir.github.io
-- @Date   : 2/10/2020, 12:02:10 AM
--
---- LUA
local _G = _G
local select = select
local next = next
local pairs = pairs
local rawget = rawget
local time = time
local floor = math.floor
local tinsert = table.insert
local format = string.format
local securecall = securecall

local C = LibStub('C_Everywhere')

---- WOW
local BankButtonIDToInvSlotID = BankButtonIDToInvSlotID
local CreateFrame = CreateFrame
local CursorUpdate = CursorUpdate
local ResetCursor = ResetCursor

local ContainerFrameItemButton_OnEnter = ContainerFrameItemButton_OnEnter
local SetItemButtonCount = SetItemButtonCount
local SetItemButtonDesaturated = SetItemButtonDesaturated
local SetItemButtonTexture = SetItemButtonTexture

---- UI
local UIParent = UIParent

---- G
local LE_ITEM_CLASS_QUESTITEM = Enum.ItemClass.Questitem
local LE_ITEM_QUALITY_COMMON = LE_ITEM_QUALITY_COMMON or Enum.ItemQuality.Common
local TEXTURE_ITEM_QUEST_BANG = TEXTURE_ITEM_QUEST_BANG
local ITEM_QUALITY_COLORS = ITEM_QUALITY_COLORS
local GRAY_FONT_COLOR = GRAY_FONT_COLOR

---@type ns
local ns = select(2, ...)
local GameTooltip = ns.GameTooltip
local Addon = ns.Addon
local Cache = ns.Cache
local Search = ns.Search
local LibJunk = LibStub('LibJunk-1.0')

local EXPIRED = GRAY_FONT_COLOR:WrapTextInColorCode(ns.L['Expired'])
local MINUTE, HOUR, DAY = 60, 3600, ns.SECONDS_OF_DAY
local KEYRING_FAMILY = ns.KEYRING_FAMILY
local EMPTY_SLOT_TEXTURE = [[Interface\AddOns\tdBag2\Resource\UI-Backpack-EmptySlot]]

---@class UI.ItemBase: EventsMixin, Object, Button
---@field meta FrameMeta
---@field EMPTY_SLOT_TEXTURE string
local ItemBase = ns.Addon:NewClass('UI.ItemBase', ns.ITEM_BUTTON_CLASS)
ItemBase.pool = {}
ItemBase.pluginPendings = {}
ItemBase.GenerateName = ns.NameGenerator('tdBag2ItemBase')

-- methods that Blizzard's item button mixins (ContainerFrameItemButtonMixin & co) define as well
local SHADOWED_BY_MIXIN = {'OnEnter', 'OnLeave', 'OnShow', 'OnHide', 'UpdateCooldown'}
-- ... and the ones of those that stay ours on a button with NATIVE_HOVER: Blizzard's OnEnter/OnLeave/OnHide keep running
local OURS_ON_NATIVE = {OnShow = true, UpdateCooldown = true}
-- our event bus uses the names of real widget methods (see Events:Embed). Blizzard's OnHide calls UnregisterEvent() on the
-- button, so these must stay the game's own there. UI.Item doesn't use the event bus.
local NEVER_ON_NATIVE = {RegisterEvent = true, UnregisterEvent = true, UnregisterAllEvents = true}

-- WoW Forever: the tooltip, cursor and stack split of an item in the bags is drawn by Blizzard's own handlers, not by
-- ours. Calling ContainerFrameItemButtonMixin.OnEnter() from our script made all of it run under our taint; the game then
-- refused to use that item in combat (UseContainerItem() is protected). Classes that set this (UI.Item) only add to
-- Blizzard's handlers with HookScript, whose functions run after the original and cannot taint it.
ItemBase.NATIVE_HOVER = false

-- WoW Forever: LibClass's Bind() gives the button our metatable, so every widget method that Blizzard's own handlers
-- call on it (self:GetID(), self:GetParent(), self:GetRight(), ...) is looked up through tables we wrote. That alone
-- taints Blizzard's click handler, and the game then refuses C_Container.UseContainerItem(): "tdBag2 blocked from using
-- UseContainerItem()" in combat, "forbidden" for an item that is equipped. Classes with NATIVE_HOVER are bound by this
-- instead: our methods are copied onto the button, which keeps Blizzard's metatable, and the fields that Blizzard's
-- mixins put on the button stay Blizzard's (but OURS_ON_NATIVE). Use it on the class: Item:BindNative(button).
function ItemBase:BindNative(object)
    local chain = {}
    local class = self
    while class do
        tinsert(chain, 1, class)
        class = class:GetSuper()
    end

    -- chain[1] is LibClass's base widget class, a frame of Blizzard's: its fields are widget and mixin ones, not ours
    local methods = {}
    for i = 2, #chain do
        for k, v in pairs(chain[i]) do
            if k ~= 'Constructor' and k ~= 'Inherit' then
                methods[k] = v
            end
        end
    end
    for k, v in pairs(methods) do
        if not NEVER_ON_NATIVE[k] and (rawget(object, k) == nil or OURS_ON_NATIVE[k]) then
            object[k] = v
        end
    end

    local parent = object:GetParent()
    for i = 1, #chain do
        local ctor = rawget(chain[i], 'Constructor')
        if type(ctor) == 'function' then
            ctor(object, parent)
        end
    end
    return object
end

function ItemBase:Constructor()
    self:Hide()

    if ns.BUILD_FOREVER and not self.NATIVE_HOVER then
        for _, key in ipairs(SHADOWED_BY_MIXIN) do
            if rawget(self, key) ~= nil then
                self[key] = nil
            end
        end
    end

    local name = self:GetName()
    self.QuestBorder = _G[name .. 'IconQuestTexture'] or self.IconOverlay
    ---@type FontString
    self.Timeout = _G[name .. 'Stock']

    self.QuestBorder:SetTexture(TEXTURE_ITEM_QUEST_BANG)
    self.QuestBorder:ClearAllPoints()
    self.QuestBorder:SetPoint('BOTTOMLEFT', 5, 4)
    self.QuestBorder:SetSize(8.88, 25.46)
    self.QuestBorder:SetTexCoord(0.14, 0.38, 0.23, 0.9)
    self.QuestBorder:SetAlpha(0.9)
    self.QuestBorder:SetDrawLayer('ARTWORK', 2)

    if ns.Addon.borderStyle == 'Default' then
        self.IconBorder:SetTexture([[Interface\Buttons\UI-ActionButton-Border]])
        self.IconBorder:SetBlendMode('ADD')
        self.IconBorder:ClearAllPoints()
        self.IconBorder:SetPoint('CENTER')
        self.IconBorder:SetSize(67, 67)
    else
        self.ignoreBorderGlow = true
    end

    self.nt = self:GetNormalTexture()

    if not self.JunkIcon then
        self.JunkIcon = self.searchOverlay
        self.JunkIcon:ClearAllPoints()
        self.JunkIcon:SetAtlas('bags-junkcoin', true)
        self.JunkIcon:SetPoint('TOPLEFT', 1, 0)
        self.JunkIcon:SetDrawLayer('ARTWORK', 1)
    end

    self:SetScript('OnShow', self.OnShow)
    if self.NATIVE_HOVER then
        self:HookScript('OnEnter', self.OnNativeEnter)
        self:HookScript('OnHide', self.OnNativeHide)
    else
        self.UpdateTooltip = self.OnEnter
        self:SetScript('OnHide', self.OnHide)
        self:SetScript('OnEnter', self.OnEnter)
        self:SetScript('OnLeave', self.OnLeave)
    end
    self:SetScript('OnEvent', nil)

    for _, opts in Addon:IterateItemPlugins() do
        if opts.init then
            securecall(opts.init, self)
        end
    end
end

---@generic T
---@param self T
---@return T
function ItemBase:Alloc()
    local obj = next(self.pool)
    if not obj then
        obj = self:Create()
    else
        self.pool[obj] = nil
    end
    return obj
end

function ItemBase:Create()
    return self:Bind(CreateFrame(ns.ITEM_BUTTON_CLASS, self:GenerateName(), UIParent,
                                 ns.ITEM_BUTTON_CLASS ~= 'ItemButton' and 'ItemButtonTemplate' or nil))
end

function ItemBase:Free()
    if self.CachedOverlay then
        self.CachedOverlay:Hide()
    end
    self.bag = nil
    self.slot = nil
    self:SetID(0)
    self:Hide()
    self.pool[self] = true
    self.pluginPendings[self] = nil
end

function ItemBase:SetBagSlot(parent, meta, bag, slot)
    self:SetParent(parent)
    self.meta = meta
    self.bag = bag
    self.slot = slot
    self:SetID(slot)
end

function ItemBase:OnShow()
    self:Update()
end

--[=[@debug@
function ItemBase:OnHide()
end

--@end-debug@]=]

function ItemBase:OnEnter()
    if self:IsCached() then
        local Overlay = self.Overlay or self:CreateOverlay()
        Overlay:Hide()
        Overlay:SetParent(self)
        Overlay:SetAllPoints(true)
        Overlay:Show()
    elseif self.info.id then
        if ns.IsBank(self.bag) and not ns.BUILD_FOREVER then
            ns.AnchorTooltip(self)
            GameTooltip:SetInventoryItem('player', BankButtonIDToInvSlotID(self.slot))
            GameTooltip:Show()
            CursorUpdate(self)
        elseif ns.IsEquip(self.bag) then
            ns.AnchorTooltip(self)
            GameTooltip:SetInventoryItem('player', self.slot)
            GameTooltip:Show()
            CursorUpdate(self)
        elseif ns.BUILD_FOREVER then
            ns.AnchorTooltip(self)
            GameTooltip:SetBagItem(self.bag, self.slot)
            GameTooltip:Show()
        else
            ContainerFrameItemButton_OnEnter(self)
        end
        self:UpdateBorder()
    else
        self:OnLeave()
    end
end

function ItemBase:OnLeave()
    GameTooltip:Hide()
    ResetCursor()

    if ns.BUILD_FOREVER and ClearCursorHoveredItem then
        ClearCursorHoveredItem()
    end
end

-- persistent: one overlay for each button that stays over it while the item is cached, so the mouse never reaches the
-- button's own Blizzard handlers (they would draw the tooltip of the same slot of the *current* character). Otherwise a
-- single overlay is moved onto the item under the mouse.
function ItemBase:CreateOverlay(persistent)
    local Overlay = CreateFrame('Button')
    Overlay:RegisterForClicks('anyUp')
    Overlay:Hide()

    local function OverlayOnEnter(self)
        ---@type UI.ItemBase
        local parent = self:GetParent()
        local item = parent:IsCached() and parent.info.link
        if item then
            ns.AnchorTooltip(self)
            GameTooltip:SetHyperlink(item, parent.info.count)
            GameTooltip:Show()
        elseif parent.meta:IsEquip() then
            ns.AnchorTooltip(self)
            GameTooltip:SetText(ns.INV_TOOLTIPS[parent.slot])
            GameTooltip:Show()
        end
        parent:LockHighlight()
        CursorUpdate(parent)
    end

    local function OverlayOnLeave(self)
        -- not parent:OnLeave(): on a NATIVE_HOVER button that is Blizzard's, and must not run from our script
        ItemBase.OnLeave(self:GetParent())
        if not persistent then
            self:Hide()
        end
    end

    local function OverlayOnHide(self)
        local parent = self:GetParent()
        if parent then
            parent:UnlockHighlight()
        end
    end

    local function OverlayOnClick(self)
        local parent = self:GetParent()
        local link = parent:IsCached() and parent.info.link
        HandleModifiedItemClick(link)
    end

    Overlay.UpdateTooltip = OverlayOnEnter
    if not persistent then
        Overlay:SetScript('OnShow', OverlayOnEnter)
    end
    Overlay:SetScript('OnHide', OverlayOnHide)
    Overlay:SetScript('OnEnter', OverlayOnEnter)
    Overlay:SetScript('OnLeave', OverlayOnLeave)
    Overlay:SetScript('OnClick', OverlayOnClick)

    if persistent then
        self.CachedOverlay = Overlay
    else
        ItemBase.Overlay = Overlay
    end
    return Overlay
end

-- NATIVE_HOVER buttons: cover a cached item (another character's, or the bank away from the bank) with its own overlay
function ItemBase:UpdateCachedOverlay()
    if not self.NATIVE_HOVER then
        return
    end
    if self:IsCached() then
        local Overlay = self.CachedOverlay or self:CreateOverlay(true)
        Overlay:SetParent(self)
        Overlay:SetAllPoints(self)
        Overlay:SetFrameLevel(self:GetFrameLevel() + 5)
        Overlay:Show()
    elseif self.CachedOverlay then
        self.CachedOverlay:Hide()
    end
end

-- NATIVE_HOVER: runs after Blizzard's own OnEnter / OnHide for the item
function ItemBase:OnNativeEnter()
    self:UpdateBorder()
end

function ItemBase:OnNativeHide()
    if self:IsNew() then
        C.NewItems.RemoveNewItem(self.bag, self.slot)
    end
end

function ItemBase:Update()
    self:UpdateInfo()
    self:UpdateCachedOverlay()
    self:UpdateItem()
    self:UpdateSearch()
    self:UpdateLocked()
    self:UpdateBorder()
    self:UpdateFocus()
    self:UpdateRemain()
    self:UpdatePlugin()
end

function ItemBase:GetItem()
    return self.info.hasItem
end

function ItemBase:UpdateInfo()
    self.info = Cache:GetItemInfo(self.meta.owner, self.bag, self.slot)
    -- Blizzard's own hover code reads these two fields of the button (HasItem / IsReadable), so a button whose hover is
    -- native (UI.Item on Forever) must not have them written by us: a field we write is tainted, and whoever reads it
    -- afterwards runs tainted too. Our own code reads self.info.id instead.
    if not self.NATIVE_HOVER then
        self.hasItem = self.info.id
        self.readable = self.info.readable
    end
end

function ItemBase:GetEmptyIcon()
    if self.meta:IsEquip() then
        return ns.INV_ICONS[self.slot]
    else
        local mode = self.meta.sets.emptyTexture
        if mode == ns.EMPTY_TEXTURE.HIDE then
            return [[]]
        elseif mode == ns.EMPTY_TEXTURE.SHOW then
            return EMPTY_SLOT_TEXTURE
        end
        return self.EMPTY_SLOT_TEXTURE or EMPTY_SLOT_TEXTURE
    end
end

function ItemBase:UpdateItem()
    SetItemButtonTexture(self, self.info.icon or self:GetEmptyIcon())
    SetItemButtonCount(self, self.info.count)
end

function ItemBase:UpdateLocked()
    SetItemButtonDesaturated(self, self.info.id and (self.info.locked or self.notMatched))
end

function ItemBase:UpdateBorder()
    local sets = self.meta.sets
    local r, g, b = self:GetBorderColor()

    self:ApplyBorderColor(r, r, g, b, sets.glowAlpha)
    self.QuestBorder:SetShown(sets.iconQuestStarter and self:IsQuestStarter())
    self.JunkIcon:SetShown(sets.iconJunk and self:IsJunk())
end

function ItemBase:ApplyBorderColor(shown, r, g, b, a)
    if shown then
        self.IconBorder:SetVertexColor(r, g, b, self.ignoreBorderGlow and 1 or a)
        self.IconBorder:Show()
    else
        self.IconBorder:Hide()
    end
end

function ItemBase:UpdateFocus()
    if Addon:IsBagFocused(self.bag) then
        self:LockHighlight()
    else
        self:UnlockHighlight()
    end
end

function ItemBase:UpdateSearch()
    self.notMatched = not self:IsMatched() or nil
    self:SetAlpha(self.notMatched and 0.3 or 1)
end

function ItemBase:UpdateRemain()
    if not self.info.timeout then
        self.Timeout:Hide()
        return
    end
    local remainLimit = self.meta.sets.remainLimit
    if not remainLimit or remainLimit < 0 then
        self.Timeout:Hide()
        return
    end

    local remain = self.info.timeout - time()
    local days = floor(remain / DAY)

    if remainLimit > 0 and days > remainLimit then
        self.Timeout:Hide()
        return
    end

    local text
    if remain < 0 then
        text = EXPIRED
    elseif remain < MINUTE then
        text = format('|cffff2020%ds|r', remain)
    elseif remain < HOUR then
        text = format('|cffff2020%dm|r', remain / MINUTE)
    elseif remain < DAY then
        text = format('|cffff2020%dh|r', remain / HOUR)
    elseif days <= 5 then
        text = format('|cffff2020%dd|r', days)
    else
        text = format('|cff20ff20%dd|r', days)
    end

    self.Timeout:SetText(text)
    self.Timeout:Show()
end

local PendingUpdatePlugin
do
    local timer
    local pendings = ItemBase.pluginPendings

    local function OnTimer()
        timer = nil

        for obj in pairs(pendings) do
            obj:OnUpdatePlugin()
        end
        wipe(pendings)
    end

    function PendingUpdatePlugin(obj)
        if not timer then
            timer = true
            C.Timer.After(0.01, OnTimer)
        end
        pendings[obj] = true
    end
end

function ItemBase:UpdatePlugin()
    if not Addon:HasAnyItemPlugin() then
        return
    end
    return PendingUpdatePlugin(self)
end

function ItemBase:OnUpdatePlugin()
    if not self:IsVisible() then
        return
    end
    for _, opts in Addon:IterateItemPlugins() do
        securecall(opts.update, self)
    end
end

function ItemBase:GetBagFamily()
    return self.meta:GetBagFamily(self.bag)
end

function ItemBase:GetBorderColor()
    local sets = self.meta.sets
    local quality = self.info.quality
    if self.info.id then
        if sets.glowEquipSet and self:IsInEquipSet() then
            return 0.1, 1, 1
        elseif sets.glowQuest and self:IsQuestItem() then
            return 1, 0.82, 0.2
        elseif sets.glowUnusable and self:IsUnusable() then
            return 1, 0.1, 0.1
        elseif sets.glowQuality and quality and quality > LE_ITEM_QUALITY_COMMON then
            local color = ITEM_QUALITY_COLORS[quality]
            return color.r, color.g, color.b
        end
    end
end

function ItemBase:IsCached()
    return self.info and self.info.cached
end

local IsQuestItem = ns.memorize(function(link)
    return select(12, C.Item.GetItemInfo(link)) == LE_ITEM_CLASS_QUESTITEM or Search:IsQuestItem(link) or false
end)

function ItemBase:IsQuestItem()
    if not self.info.id then
        return
    end

    if not self:IsCached() and self.meta:IsContainer() then
        local info = C.Container.GetContainerItemQuestInfo(self.bag, self.slot)
        if info and info.questID then
            return true
        end
    end
    return IsQuestItem(self.info.id)
end

function ItemBase:IsQuestStarter()
    if not self.info.id then
        return
    end
    if self:IsCached() or not self.meta:IsContainer() then
        return
    end
    local info = C.Container.GetContainerItemQuestInfo(self.bag, self.slot)
    if not info then
        return
    end
    return info.questID and not info.isActive
end

function ItemBase:IsMatched()
    if self.meta:IsGlobalSearch() then
        return true
    end
    if not self.info.id then
        return true
    end
    local search = Addon:GetSearch()
    if not search then
        return true
    end
    return Search:Matches(self.info.link, search)
end

function ItemBase:IsJunk()
    if not self.info.id then
        return
    end
    return LibJunk:IsJunk(self.info.id)
end

function ItemBase:IsInEquipSet()
    if Search.BelongsToSet == nop then
        local id = self.info.id
        if C.Item.IsEquippableItem(id) then
            for _, setID in pairs(C.EquipmentSet.GetEquipmentSetIDs()) do
                local items = C.EquipmentSet.GetItemIDs(setID)
                for _, v in pairs(items) do
                    if v == id then
                        return true
                    end
                end
            end
        end
    end
    return Search:BelongsToSet(self.info.id)
end

function ItemBase:IsUnusable()
    return Search:IsUnusable(self.info.id)
end
