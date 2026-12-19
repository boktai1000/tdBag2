-- Style.lua
-- @Author : Dencer (tdaddon@163.com)
-- @Link   : https://dengsir.github.io
-- @Date   : 4/24/2020, 4:21:46 PM
--
local DressUpTexturePath = DressUpTexturePath

---@type ns
local ns = select(2, ...)

---@class Addon
local Addon = ns.Addon

-- WoW Forever: the frame's tiled rock and InsetFrameTemplate's tiled marble are a lot taller than one tile inside a full
-- bag, and show up as bright bands with hard steps, with a differently drawn header, bevel and bottom bar around them.
-- Forever's own bags are one flat dark panel, so draw the same flat colour over the whole inside of the frame.
-- Only this default style does that: a style that replaces it (td_Glass etc.) keeps painting its own background.
local function ApplyFlatPanel(self)
    local r, g, b = 0.05, 0.05, 0.05
    local color = _G.PANEL_BACKGROUND_COLOR
    if type(color) == 'table' and color.GetRGB then
        r, g, b = color:GetRGB()
    end

    -- BACKGROUND sublevel 7 is above the frame's rock (sublevel -6) and below every border piece and child frame
    local panel = self:CreateTexture(nil, 'BACKGROUND', nil, 7)
    if self.TopTileStreaks then
        panel:SetPoint('TOPLEFT', self.TopTileStreaks, 'BOTTOMLEFT', -4, 0)
    else
        panel:SetPoint('TOPLEFT', 2, -60)
    end
    panel:SetPoint('BOTTOMRIGHT', -2, 2)
    panel:SetColorTexture(r, g, b, 1)
    self.FlatBackground = panel

    -- the inset (marble + bevel) and the button-frame bottom bar would leave a differently drawn ring inside the panel;
    -- hidden rather than removed, so frame.Inset stays valid as an anchor
    if self.Inset then
        self.Inset:Hide()
    end
    for _, key in ipairs {'BtnCornerLeft', 'BtnCornerRight', 'ButtonBottomBorder'} do
        if self[key] then
            self[key]:Hide()
        end
    end
end

function Addon:SetupDefaultStyles()
    self:RegisterStyle(ns.DEFAULT_STYLE, {
        overrides = {
            OwnerSelector = { --
                MENU_OFFSET = {xOffset = 8},
            },
            TokenFrame = { --
                MENU_OFFSET = {xOffset = -5},
            },

            ContainerFrame = {
                IsSearchBoxSpaceEnough = function(self)
                    return self:GetWidth() - self.BagFrame:GetWidth() -
                               (self.meta.profile.pluginButtons and self.PluginFrame:GetWidth() or 0) > 140
                end,
                PlaceSearchBox = function(self)
                    if not self.meta.profile.bagFrame or self.SearchBox:HasFocus() or Addon:GetSearch() or
                        self:IsSearchBoxSpaceEnough() then
                        self.SearchBox:Show()

                        if self.PluginFrame:IsShown() then
                            self.SearchBox:SetPoint('RIGHT', self.PluginFrame, 'LEFT', -8, 0)
                        else
                            self.SearchBox:SetPoint('RIGHT', self, 'TOPRIGHT', -20, -42)
                        end

                        if self.BagFrame:IsShown() then
                            self.SearchBox:SetPoint('LEFT', self.BagFrame, 'RIGHT', 15, 0)
                        else
                            self.SearchBox:SetPoint('LEFT', self, 'TOPLEFT', 74, -42)
                        end
                    else
                        self.SearchBox:Hide()
                    end
                end,
            },

            EquipFrame = {
                CENTER_TEMPLATE = 'tdBag2EquipContainerCenterFrameTemplate',

                UpdateBackground = function(self)
                    local ownerInfo = ns.Cache:GetOwnerInfo(self.meta.owner)
                    local texturePath = DressUpTexturePath(ownerInfo.race)

                    self.CenterFrame.BackgroundTopLeft:SetTexture(texturePath .. 1)
                    self.CenterFrame.BackgroundTopRight:SetTexture(texturePath .. 2)
                    self.CenterFrame.BackgroundBotLeft:SetTexture(texturePath .. 3)
                    self.CenterFrame.BackgroundBotRight:SetTexture(texturePath .. 4)
                end,
            },

            EquipContainer = {
                LAYOUT_OFFSETS = { --
                    LEFT = {x = -4, y = 6},
                    RIGHT = {x = 4, y = 6},
                    BOTTOM = {x = 0, y = 6},
                },
            },
        },

        hooks = {
            ContainerFrame = ns.BUILD_FOREVER and {Constructor = ApplyFlatPanel} or nil,

            EquipFrame = {
                Constructor = function(self)
                    self.CenterFrame.BackgroundTopLeft:SetDesaturated(true)
                    self.CenterFrame.BackgroundTopRight:SetDesaturated(true)
                    self.CenterFrame.BackgroundBotLeft:SetDesaturated(true)
                    self.CenterFrame.BackgroundBotRight:SetDesaturated(true)
                end,
            },

            EquipItem = {
                SetBagSlot = function(self, _, _, _, slot)
                    local anchors = ns.INV_ANCHORS[slot]
                    if not anchors then
                    elseif anchors.anchor == 'LEFT' then
                        local texture = self:CreateTexture(nil, 'BACKGROUND', 'Char-LeftSlot', -1)
                        texture:ClearAllPoints()
                        texture:SetPoint('TOPLEFT', -4, 0)
                    elseif anchors.anchor == 'RIGHT' then
                        local texture = self:CreateTexture(nil, 'BACKGROUND', 'Char-RightSlot', -1)
                        texture:ClearAllPoints()
                        texture:SetPoint('TOPRIGHT', 4, 0)
                    elseif anchors.anchor == 'BOTTOM' then
                        local texture = self:CreateTexture(nil, 'BACKGROUND', 'Char-BottomSlot', -1)
                        texture:ClearAllPoints()
                        texture:SetPoint('TOPLEFT', -4, 8)

                        if slot == 16 then
                            local texture2 = self:CreateTexture(nil, 'BACKGROUND', 'Char-Slot-Bottom-Left')
                            texture2:ClearAllPoints()
                            texture2:SetPoint('TOPRIGHT', texture, 'TOPLEFT')
                        elseif slot == 18 or (not ns.INV_ANCHORS[18] and slot == 17) then
                            local texture2 = self:CreateTexture(nil, 'BACKGROUND', 'Char-Slot-Bottom-Right')
                            texture2:ClearAllPoints()
                            texture2:SetPoint('TOPLEFT', texture, 'TOPRIGHT')
                        end
                    end
                end,
            },
        },
    })
end
