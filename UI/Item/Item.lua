-- Item.lua
-- @Author : Dencer (tdaddon@163.com)
-- @Link   : https://dengsir.github.io
-- @Date   : 9/17/2019, 12:05:58 AM
--
---- LUA
local _G = _G
local next, pairs = next, pairs
local floor = math.floor
local format = string.format

local C = LibStub('C_Everywhere')

---- WOW
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local C_Engraving = C_Engraving

---- UI
local StackSplitFrame = StackSplitFrame
local UIParent = UIParent

---- G
local MAX_CONTAINER_ITEMS = MAX_CONTAINER_ITEMS or 36
-- Classic reuses the pre-made ContainerFrame%dItem%d buttons; the Mainline code family (incl. Forever) has none
local MAX_BLIZZARD_ITEMS = (NUM_CONTAINER_FRAMES or 0) * MAX_CONTAINER_ITEMS

local DEFAULT_SLOT_COLOR = {r = 1, g = 1, b = 1}

---@type ns
local ns = select(2, ...)
local ItemBase = ns.UI.ItemBase

---@class UI.Item: UI.ItemBase, ContainerFrameItemButtonTemplate
---@field hasStackSplit boolean
local Item = ns.Addon:NewClass('UI.Item', ItemBase)
Item.NATIVE_HOVER = ns.BUILD_FOREVER
Item.pool = {}
-- WoW Forever: free buttons that were created in combat, see Core/ItemReserve.lua. They can show and move items, but not use
-- them, so they are only handed out in combat, and only when there is no other button left.
Item.combatPool = {}
Item.GenerateName = ns.NameGenerator('tdBag2Item')

function Item:Constructor()
    local name = self:GetName()
    if not self.Cooldown then
        self.Cooldown = _G[name .. 'Cooldown']
    end
    self.Timeout = _G[name .. 'Stock']

    self.NewItemTexture:SetTexture([[Interface\Buttons\UI-ActionButton-Border]])
    self.NewItemTexture:SetBlendMode('ADD')
    self.NewItemTexture:ClearAllPoints()
    self.NewItemTexture:SetPoint('CENTER')
    self.NewItemTexture:SetSize(67, 67)

    self.BattlepayItemTexture:Hide()

    self:SetScript('OnShow', self.OnShow)
    if self.NATIVE_HOVER then
        -- hooks are set in ItemBase:Constructor
    else
        self.UpdateTooltip = self.OnEnter
        self:SetScript('OnHide', self.OnHide)
        self:SetScript('OnEnter', self.OnEnter)
        self:SetScript('OnLeave', self.OnLeave)
    end
    self:SetScript('OnEvent', nil)
end

local index = 0
function Item:Create()
    if self.NATIVE_HOVER then
        -- never one of Blizzard's own bag buttons here: those are Blizzard's to update and must not get our fields
        local button = Item:BindNative(CreateFrame(ns.ITEM_BUTTON_CLASS, Item:GenerateName(), UIParent,
                                                   'ContainerFrameItemButtonTemplate'))
        if InCombatLockdown() then
            button.madeInCombat = true
            button.pool = Item.combatPool -- where ItemBase:Free puts it
        end
        return button
    end
    if index < MAX_BLIZZARD_ITEMS then
        index = index + 1

        local i = floor(index / MAX_CONTAINER_ITEMS) + 1
        local j = (index - 1) % MAX_CONTAINER_ITEMS + 1
        local item = _G[format('ContainerFrame%dItem%d', i, j)]
        if item then
            return Item:Bind(item)
        end
    end
    return Item:Bind(
               CreateFrame(ns.ITEM_BUTTON_CLASS, Item:GenerateName(), UIParent, 'ContainerFrameItemButtonTemplate'))
end

function Item:Alloc()
    if self.NATIVE_HOVER and InCombatLockdown() and not next(self.pool) then
        local button = next(self.combatPool)
        if button then
            self.combatPool[button] = nil
            return button
        end
    end
    return ItemBase.Alloc(self)
end

-- makes sure that at least this many buttons are free. Not in combat.
function Item:Reserve(count)
    for _ in pairs(self.pool) do
        count = count - 1
    end
    for _ = 1, count do
        self.pool[self:Create()] = true
    end
end

function Item:OnHide()
    if self.hasStackSplit == 1 then
        StackSplitFrame:Hide()
    end

    if self:IsNew() then
        C.NewItems.RemoveNewItem(self.bag, self.slot)
    end
end

function Item:Update()
    self:UpdateInfo()
    self:UpdateCachedOverlay()
    self:UpdateItem()
    self:UpdateSearch()
    self:UpdateLocked()
    self:UpdateFocus()
    self:UpdateBorder()
    self:UpdateSlotColor()
    self:UpdateRune()
    self:UpdateCooldown()
    self:UpdatePlugin()
end

function Item:UpdateRune()
    if not ns.FEATURE_RUNE then
        return
    end
    local texture = self:GetRuneTexture()
    if texture then
        self.subicon:SetTexture(texture)
        self.subicon:Show()
    else
        self.subicon:Hide()
    end
end

function Item:UpdateBorder()
    local sets = self.meta.sets
    local new = sets.glowNew and self:IsNew()
    local r, g, b = self:GetBorderColor()

    if new then
        if not self.newitemglowAnim:IsPlaying() then
            self.newitemglowAnim:Play()
            self.flashAnim:Play()
        end

        local paid = self:IsPaid()

        self.BattlepayItemTexture:SetShown(paid)
        self.NewItemTexture:SetShown(not paid)
        self.NewItemTexture:SetVertexColor(r or 1, g or 1, b or 1)
    else
        if self.newitemglowAnim:IsPlaying() or self.flashAnim:IsPlaying() then
            self.flashAnim:Stop()
            self.newitemglowAnim:Stop()
        end

        self.BattlepayItemTexture:Hide()
        self.NewItemTexture:Hide()
    end

    self:ApplyBorderColor(r and not new, r, g, b, sets.glowAlpha)
    self.QuestBorder:SetShown(sets.iconQuestStarter and self:IsQuestStarter())
    self.JunkIcon:SetShown(sets.iconJunk and self:IsJunk())
end

function Item:UpdateSlotColor()
    local color = DEFAULT_SLOT_COLOR
    local alpha = self.info.id and 1 or self.meta.sets.emptyAlpha

    if self.meta.sets.colorSlots and not self.info.id then
        local family = self:GetBagFamily()
        local key = ns.BAG_FAMILY_KEYS[family]
        if key then
            color = self.meta.sets[key]
        else
            color = self.meta.sets.colorNormal
        end
    end

    self.nt:SetVertexColor(color.r, color.g, color.b, alpha)
    self.icon:SetVertexColor(color.r, color.g, color.b, alpha)
end

function Item:UpdateCooldown()
    if self.info.id and not self:IsCached() then
        if ContainerFrame_UpdateCooldown then
            ContainerFrame_UpdateCooldown(self.bag, self)
        else
            -- Mainline code family: same thing ContainerFrameItemButtonMixin:UpdateCooldown does, without it
            -- overwriting self.hasItem (Blizzard reads that field in its hover code)
            local start, duration, enable = C.Container.GetContainerItemCooldown(self.bag, self.slot)
            CooldownFrame_Set(self.Cooldown, start, duration, enable)
            if duration and duration > 0 and enable == 0 then
                SetItemButtonTextureVertexColor(self, 0.4, 0.4, 0.4)
            else
                SetItemButtonTextureVertexColor(self, 1, 1, 1)
            end
        end
    else
        self.Cooldown:Hide()
        CooldownFrame_Set(self.Cooldown, 0, 0, 0)
    end
end

function Item:UpdateSearch()
    local isNew = self.newitemglowAnim:IsPlaying()
    if isNew then
        self.newitemglowAnim:Stop()
        self.flashAnim:Stop()
    end

    ItemBase.UpdateSearch(self)

    if isNew then
        self.newitemglowAnim:Play()
    end
end

function Item:IsNew()
    return self.bag and ns.IsContainerBag(self.bag) and not self:IsCached() and
               C.NewItems.IsNewItem(self.bag, self.slot)
end

if C.Container.IsBattlePayItem then
    function Item:IsPaid()
        return C.Container.IsBattlePayItem(self.bag, self.slot)
    end
else
    Item.IsPaid = nop
end

function Item:GetRuneTexture()
    if not C_Engraving then
        return
    end
    if self:IsCached() then
        return
    end

    -- blizzard bug
    if not self.meta:IsContainer() or self.bag < 0 then
        return
    end

    if C_Engraving.IsEngravingEnabled() and C_Engraving.IsInventorySlotEngravable(self.bag, self.slot) then
        local info = C_Engraving.GetRuneForInventorySlot(self.bag, self.slot)
        return info and info.iconTexture
    end
end
