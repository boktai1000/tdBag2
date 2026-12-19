-- BagFrame.lua
-- @Author : Dencer (tdaddon@163.com)
-- @Link   : https://dengsir.github.io
-- @Date   : 10/20/2019, 3:32:48 AM
--
---- LUA
local ipairs = ipairs
local max = math.max

---- WOW
local CreateFrame = CreateFrame

---@type ns
local ns = select(2, ...)

---@class UI.BagFrame: EventsMixin, Object, Frame
local BagFrame = ns.Addon:NewClass('UI.BagFrame', 'Frame')
BagFrame.SPACING = 3
-- the smallest the bag buttons get when the row has to fit next to the plugin buttons (see FitWidth)
BagFrame.MIN_FIT_SCALE = 0.6
BagFrame.BAG_TEMPLATE = 'tdBag2BagTemplate'
BagFrame.KEYRING_TEMPLATE = 'tdBag2KeyringTemplate'

function BagFrame:Constructor(_, meta)
    ---@type FrameMeta
    self.meta = meta
    self:SetScript('OnShow', self.OnShow)
end

function BagFrame:OnShow()
    self:SetScript('OnShow', nil)
    self:Update()
end

function BagFrame:Update()
    local spacing = self.SPACING
    local button, prevButton
    local width = 0

    self.buttons = {}
    for i, bag in ipairs(self.meta.bags) do
        local template = ns.IsKeyring(bag) and self.KEYRING_TEMPLATE or self.BAG_TEMPLATE
        button = ns.UI.Bag:Bind(CreateFrame('Button', nil, self, template), self.meta, bag)
        if i == 1 then
            button:SetPoint('LEFT')
        else
            button:SetPoint('LEFT', prevButton, 'RIGHT', spacing, 0)
        end
        prevButton = button
        self.buttons[i] = button
        width = width + button:GetWidth() + spacing
    end
    if button then
        width = width - spacing
    end

    self.naturalWidth = width
    self.fitScale = 1
    self:SetSize(width, button:GetHeight())
end

-- Shrinks the bag buttons when the row is wider than maxWidth, and gives them their size back when it fits again.
-- WoW Forever has one bag button more (the reagent bag), and with the keyring the row ran under the plugin buttons
-- at the default 8 columns. The buttons are scaled, not this frame, so wherever a style anchors the row it stays put.
function BagFrame:FitWidth(maxWidth)
    local natural = self.naturalWidth
    if not natural or not self.buttons then
        return
    end

    local scale = 1
    if maxWidth and maxWidth < natural then
        scale = max(self.MIN_FIT_SCALE, maxWidth / natural)
    end
    if scale ~= self.fitScale then
        self.fitScale = scale
        for _, button in ipairs(self.buttons) do
            button:SetScale(scale)
        end
        self:SetWidth(natural * scale)
    end
end
