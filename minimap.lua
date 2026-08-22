--------------------------------------------------------------------
-- 公会管家 - 小地图按钮
-- 点击打开/关闭主窗口；按住拖动可贴着小地图边缘移动；位置自动保存
--------------------------------------------------------------------
local GM = GuildManager

local minimapButton = CreateFrame("Button", "GuildManagerMinimapButton", Minimap)
minimapButton:SetSize(34, 34)
minimapButton:SetFrameStrata("MEDIUM")
minimapButton:RegisterForClicks("LeftButtonUp")

-- 背景
local bg = minimapButton:CreateTexture(nil, "BACKGROUND")
bg:SetTexture("Interface\\Buttons\\WHITE8X8")
bg:SetVertexColor(0, 0, 0, 0.75)
bg:SetAllPoints()

-- 图标
local icon = minimapButton:CreateTexture(nil, "ARTWORK")
icon:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore")
icon:SetPoint("TOPLEFT", 4, -4)
icon:SetPoint("BOTTOMRIGHT", -4, 4)

-- 边框（经典小地图插件按钮边框）
local border = minimapButton:CreateTexture(nil, "OVERLAY")
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
border:SetAllPoints()

-- 悬停高亮
minimapButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
local highlight = minimapButton:GetHighlightTexture()
highlight:SetBlendMode("ADD")
highlight:SetAlpha(0.5)

-- 小地图形状（正方形/圆形决定按钮贴边算法）
local isSquare = false
local function UpdateShape()
    isSquare = (GetMinimapShape and GetMinimapShape() == "SQUARE") or false
end
UpdateShape()

-- 按钮中心到小地图中心的距离
local function GetRadius()
    return (Minimap:GetWidth() / 2) - 18
end

-- 根据角度放置按钮（正方形小地图需换算成贴合边缘的坐标）
local function SetPosition(angle)
    local x, y
    local r = GetRadius()
    if isSquare then
        local pos = angle * 2 / math.pi
        if pos > 2 then pos = 4 - pos end
        if pos <= 1 then
            x = pos * r
            y = r
        else
            x = r
            y = (2 - pos) * r
        end
        x = floor(x + 0.5)
        y = floor(y + 0.5)
    else
        x = cos(angle) * r
        y = sin(angle) * r
    end
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- 初始位置（默认放小地图左侧；记住上次位置）
local angle = (GuildManagerDB and GuildManagerDB.minimapAngle) or 180
SetPosition(angle)

-- 点击开关主窗口
minimapButton:SetScript("OnClick", function()
    if GM.UI then GM.UI:Toggle() end
end)

-- 拖动
minimapButton:RegisterForDrag("LeftButton")
minimapButton:SetScript("OnDragStart", function(self)
    self.dragging = true
end)
minimapButton:SetScript("OnDragStop", function(self)
    self.dragging = false
    if GuildManagerDB then
        GuildManagerDB.minimapAngle = angle
    end
end)
minimapButton:SetScript("OnUpdate", function(self)
    if self.dragging then
        local scale = Minimap:GetEffectiveScale()
        local cx, cy = Minimap:GetCenter()
        local x, y = GetCursorPosition()
        angle = atan2((y / scale) - cy, (x / scale) - cx)
        SetPosition(angle)
    end
end)

-- 工具提示
minimapButton:SetScript("OnEnter", function()
    GameTooltip:SetOwner(minimapButton, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cffffd100公会管家|r")
    GameTooltip:AddLine("左键点击 打开 / 关闭", 0.75, 0.75, 0.6)
    GameTooltip:AddLine("按住左键拖动 移动位置", 0.6, 0.6, 0.5)
    GameTooltip:Show()
end)
minimapButton:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)
