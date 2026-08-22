--------------------------------------------------------------------
-- 公会管家 - 界面层 (WoW 7.3.5)
--------------------------------------------------------------------
local GM = GuildManager
local UI = {}
GM.UI = UI

local ROW_H = 22
local CLASS_COLORS = RAID_CLASS_COLORS or CUSTOM_CLASS_COLORS or {}

local state = {
    tab = "roster",
    selectedClean = nil,      -- 成员页选中的角色名
    selectedPersona = nil,    -- 档案页选中的主号名
    sortCol = "name",
    sortAsc = true,
    search = "",
    filterOnline = false,
    filterClass = "ALL",
}

-- 成员列表列定义（名字最宽，职业/等级/职位按内容基准宽度并居中，次要列压缩）
local ROSTER_COLS = {
    { key = "name",    label = "名字",     x = 6,   w = 200 },
    { key = "class",   label = "职业",     x = 210, w = 72  },
    { key = "level",   label = "等级",     x = 286, w = 40  },
    { key = "status",  label = "状态",     x = 330, w = 64  },
    { key = "rank",    label = "职位",     x = 398, w = 96  },
    { key = "joined",  label = "加入时间", x = 498, w = 78  },
    { key = "note",    label = "备注",     x = 580, w = 60  },
    { key = "persona", label = "档案",     x = 644, w = 100 },
}

local DETAIL_W = 300

-- ============ 通用控件辅助 ============

local function CreateBackdrop(f, a)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 32, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0, 0, 0, a or 0.92)
    f:SetBackdropBorderColor(0.85, 0.72, 0.35, 0.7)
end

-- 金色按钮文字字体（Button 没有 SetTextColor，需通过字体对象着色）
local buttonGoldFont
local function GetGoldFont()
    if not buttonGoldFont then
        local f = CreateFont("GuildManagerButtonFont")
        f:SetFontObject("GameFontNormalSmall")
        f:SetTextColor(1, 0.85, 0.4)
        buttonGoldFont = f
    end
    return buttonGoldFont
end

local function AutoWidthButton(btn)
    if not btn.probe then return end
    local ok, tw = pcall(function() return btn.probe:GetStringWidth() end)
    if ok and type(tw) == "number" then
        btn:SetWidth(math.max(btn.baseW or 0, tw + 10))
    end
end

local function SetButtonText(btn, text)
    btn:SetText(text)
    if btn.probe then
        btn.probe:SetText(text)
        AutoWidthButton(btn)
    end
end

local function CreateButton(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b:SetText(text)
    b:SetNormalFontObject(GetGoldFont())
    b:SetHighlightFontObject("GameFontHighlightSmall")
    b:SetNormalTexture("Interface\\Buttons\\UI-Panel-Button-Up")
    b:SetPushedTexture("Interface\\Buttons\\UI-Panel-Button-Down")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
    -- 文字超出按钮时自动加宽，保证文字始终在框内
    b.baseW = w
    b.probe = b:CreateFontString(nil, "OVERLAY")
    b.probe:Hide()
    b.probe:SetFontObject(GetGoldFont())
    b.probe:SetText(text)
    AutoWidthButton(b)
    b:SetScript("OnClick", onClick)
    return b
end

local function CreateEditBox(parent, w, h, multi)
    local eb = CreateFrame("EditBox", nil, parent)
    eb:SetSize(w, h)
    eb:SetFontObject("GameFontNormalSmall")
    eb:SetTextColor(1, 0.9, 0.5)
    eb:SetAutoFocus(false)
    if multi then eb:SetMultiLine(true) end
    eb:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    eb:SetBackdropColor(0.04, 0.05, 0.08, 0.85)
    eb:SetBackdropBorderColor(0.4, 0.35, 0.2, 1)
    eb:SetTextInsets(4, 4, 3, 3)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return eb
end

-- 通用列表行
local function CreateRow(parent, w, h)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(w, h)
    row:EnableMouse(true)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.bg:SetAllPoints()
    row.sel = row:CreateTexture(nil, "OVERLAY")
    row.sel:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.sel:SetVertexColor(0.1, 0.35, 0.9, 0.28)
    row.sel:SetAllPoints()
    row.sel:Hide()
    row.hover = row:CreateTexture(nil, "ARTWORK")
    row.hover:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.hover:SetVertexColor(1, 1, 1, 0.06)
    row.hover:SetAllPoints()
    row.hover:Hide()
    row:SetScript("OnEnter", function(self)
        self.hover:Show()
        if self.data and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.data.clean, 1, 0.82, 0.2)
            if self.data.rank and self.data.rank ~= "" then
                GameTooltip:AddLine("职位: " .. self.data.rank)
            end
            local db = GM:GetDB()
            local rec = db and db.joined[self.data.clean]
            if rec then
                GameTooltip:AddLine("加入时间: " .. (rec.date or "未知"))
            else
                GameTooltip:AddLine("加入时间: 未记录（插件启用后自动记录新成员）", 0.55, 0.55, 0.5)
            end
            if self.data.note and self.data.note ~= "" then
                GameTooltip:AddLine("备注: " .. self.data.note, 1, 0.85, 0.5, true)
            end
            local persona = GM:GetPersonaOfChar(db, self.data.clean)
            if persona then
                GameTooltip:AddLine("档案: " .. persona.main, 0.4, 1, 0.9)
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Hide()
        if GameTooltip then GameTooltip:Hide() end
    end)
    row.texts = {}
    for i = 1, #ROSTER_COLS do
        row.texts[i] = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    end
    return row
end

-- 给滚动框添加右侧可拖动滚动条（覆盖在滚动框右缘，内容超出时自动出现）
function GM:AttachScrollBar(scroll)
    local slider = CreateFrame("Slider", nil, scroll:GetParent())
    slider:SetOrientation("VERTICAL")
    slider:SetSize(10, 100)
    slider:EnableMouse(true)
    slider:SetFrameLevel(200)
    slider:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -1, -2)
    slider:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", -1, 2)
    slider:SetMinMaxValues(0, 1)
    slider:SetValueStep(0.02)
    slider:SetValue(0)
    slider:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    slider:SetBackdropColor(0.08, 0.08, 0.1, 0.85)
    slider:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
    slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    local thumb = slider:GetThumbTexture()
    if thumb and thumb.SetWidth then thumb:SetWidth(10) end
    local function Num(v)
        return (type(v) == "number" and v) or 0
    end
    slider:SetScript("OnValueChanged", function(self, value, userInput)
        if not userInput then return end
        local range = math.max(Num(scroll:GetVerticalScrollRange()) - Num(scroll:GetHeight()), 0)
        if range > 0 then
            scroll:SetVerticalScroll(value * range)
        end
    end)
    local function UpdateScrollBar()
        local range = math.max(Num(scroll:GetVerticalScrollRange()) - Num(scroll:GetHeight()), 0)
        if range > 0 then
            slider:Show()
            slider:SetValue(Num(scroll:GetVerticalScroll()) / range)
        else
            slider:Hide()
        end
    end
    scroll.UpdateScrollBar = UpdateScrollBar
    scroll:SetScript("OnVerticalScroll", function() UpdateScrollBar() end)
    slider:Hide()
    return slider
end

-- 通用可滚动列表容器
local function CreateList(parent, w, h, rowH)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetSize(w, h)
    scroll:SetClipsChildren(true)
    scroll:EnableMouseWheel(true)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(w)
    scroll:SetScrollChild(content)
    local rows = {}
    local list = { scroll = scroll, content = content, rows = rows, rowH = rowH }
    GM:AttachScrollBar(scroll)
    function list:SetData(n, fill)
        while #rows < n do
            local r = CreateRow(content, w, rowH)
            r:SetScript("OnClick", function(self, btn)
                if btn == "RightButton" then
                    if list.onRightClick then list.onRightClick(self) end
                else
                    if list.onClick then list.onClick(self) end
                end
            end)
            tinsert(rows, r)
        end
        content:SetHeight(math.max(n, 1) * rowH)
        for i = 1, n do
            local r = rows[i]
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowH))
            r:Show()
            if i % 2 == 0 then
                r.bg:SetVertexColor(1, 1, 1, 0.04)
            else
                r.bg:SetVertexColor(0, 0, 0, 0)
            end
            fill(r, i)
        end
        for i = n + 1, #rows do
            rows[i]:Hide()
        end
        scroll.UpdateScrollBar()
    end
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxV = self:GetVerticalScrollRange()
        local cur = self:GetVerticalScroll()
        self:SetVerticalScroll(Clamp(cur - delta * rowH * 4, 0, maxV))
    end)
    return list
end

-- 设置行内第 idx 个文本（justify 为可选对齐方式，默认左对齐）
local function SetRowText(row, idx, x, text, r, g, b, maxW, justify)
    local fs = row.texts[idx]
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", row, "LEFT", x, 0)
    fs:SetJustifyH(justify or "LEFT")
    if maxW then
        fs:SetWidth(maxW)
        fs:SetWordWrap(false)
    end
    fs:SetText(text)
    fs:SetTextColor(r or 0.78, g or 0.74, b or 0.6)
end

local function ClassColor(classFile)
    local c = CLASS_COLORS[classFile]
    if c then return c.r, c.g, c.b end
    return 0.78, 0.74, 0.6
end

local function LocalClass(classFile)
    if not classFile or classFile == "" or classFile == "UNKNOWN" then return "未知" end
    local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile]
    if name and name ~= "" then return name end
    return classFile
end

-- 下拉菜单（用于筛选、档案选择等）
-- 下拉菜单（用于筛选、档案选择等）：复用同一个菜单框架，
-- 每次只更新选项，避免连续打开时旧菜单残留导致选项看起来重复
local dropMenu
local dropMenuOptions, dropMenuPick, dropMenuCurrent
local function ShowDropMenu(anchor, options, onPick, current)
    dropMenuOptions, dropMenuPick, dropMenuCurrent = options, onPick, current
    if not dropMenu then
        dropMenu = CreateFrame("Frame", "GuildManagerDropMenu", anchor:GetParent(), "UIDropDownMenuTemplate")
        local A = GM.Aurora
        if A and A.DropDown then A.DropDown(dropMenu) end
        local function init(self, level)
            for _, o in ipairs(dropMenuOptions) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = o[1]
                info.func = function() dropMenuPick(o) end
                info.checked = (dropMenuCurrent and dropMenuCurrent == o[2])
                UIDropDownMenu_AddButton(info, level)
            end
        end
        UIDropDownMenu_Initialize(dropMenu, init, "MENU")
    end
    ToggleDropDownMenu(1, nil, dropMenu, anchor, 0, 0)
end

-- 收集 roster 中出现的职业（用于筛选）：按 classFile 去重并归一大小写
local function BuildClassList()
    return GM:GetClassFilterList()
end

-- ============ 右键菜单 ============

local function ShowRowMenu(m)
    local db = GM:GetDB()
    local menu = CreateFrame("Frame", nil, frame, "UIDropDownMenuTemplate")
    local persona = GM:GetPersonaOfChar(db, m.clean)

    local function AddSeparator(level)
        UIDropDownMenu_AddSeparator(level)
    end

    local function init(self, level)
        local info
        if persona then
            info = UIDropDownMenu_CreateInfo()
            info.text = format("所在档案：%s", persona.main)
            info.isTitle = true
            UIDropDownMenu_AddButton(info, level)
        else
            info = UIDropDownMenu_CreateInfo()
            info.text = "未分组"
            info.isTitle = true
            UIDropDownMenu_AddButton(info, level)
        end

        -- 加入档案（子菜单）
        info = UIDropDownMenu_CreateInfo()
        info.text = "加入档案"
        info.hasArrow = true
        info.menuList = "JOIN"
        UIDropDownMenu_AddButton(info, level)
        if level and level > 1 and UIDROPDOWNMENU_MENU_VALUE == "JOIN" then
            info = UIDropDownMenu_CreateInfo()
            info.text = "新建档案..."
            info.func = function() ShowNewPersonaDialog(m.clean) end
            UIDropDownMenu_AddButton(info, level)
            UIDropDownMenu_AddSeparator(level)
            for mainName in pairs(db.persona) do
                info = UIDropDownMenu_CreateInfo()
                info.text = mainName
                info.func = function()
                    GM:AssignToPersona(db, m.clean, mainName)
                    GM:Print(format("已将 %s 归入档案「%s」。", m.clean, mainName))
                    UI:UpdateAll()
                end
                UIDropDownMenu_AddButton(info, level)
            end
        end

        -- 设为主号（未分组时自动创建新档案）
        info = UIDropDownMenu_CreateInfo()
        info.text = "设为档案主号"
        info.func = function()
            local p = GM:GetPersonaOfChar(db, m.clean)
            if not p then
                p = GM:AssignToPersona(db, m.clean, m.clean)
                GM:Print(format("已将 %s 设为新档案「%s」的主号。", m.clean, m.clean))
            elseif p.main ~= m.clean then
                local old = p.main
                GM:SetAsMain(db, m.clean)
                GM:Print(format("「%s」已成为档案「%s」的主号。", m.clean, old))
            else
                GM:Print(format("「%s」已经是档案的主号。", m.clean))
            end
            UI:UpdateAll()
        end
        UIDropDownMenu_AddButton(info, level)

        if persona then
            -- 移出档案
            info = UIDropDownMenu_CreateInfo()
            info.text = "移出档案"
            info.func = function()
                GM:RemoveFromPersona(db, persona.main, m.clean)
                GM:Print(format("已将 %s 移出档案「%s」。", m.clean, persona.main))
                UI:UpdateAll()
            end
            UIDropDownMenu_AddButton(info, level)
        end

        AddSeparator(level)

        -- 设置官方备注
        info = UIDropDownMenu_CreateInfo()
        info.text = "将备注同步到同档案全部角色"
        info.func = function()
            local p = persona or GM:AssignToPersona(db, m.clean, m.clean)
            local count = GM:SyncPersonaNote(db, p.main, m.note or "")
            if count == -1 then
                GM:Print("无权限：修改官方备注需要会长或官员职位。")
            else
                GM:Print(format("已将备注同步到 %d 个角色。", count))
                GM:RequestRoster()
            end
            UI:UpdateAll()
        end
        UIDropDownMenu_AddButton(info, level)
    end

    UIDropDownMenu_Initialize(menu, init, "MENU")
    ToggleDropDownMenu(1, nil, menu, "cursor", 0, 0)
end

-- ============ 新建档案对话框 ============

StaticPopupDialogs["GM_NEW_PERSONA"] = {
    text = "为 %s 创建新档案，请输入主号名字：",
    button1 = "确定",
    button2 = "取消",
    hasEditBox = true,
    maxLetters = 24,
    OnAccept = function(self, data)
        local name = strtrim(self.editBox:GetText())
        if name ~= "" and data then
            local db = GM:GetDB()
            GM:AssignToPersona(db, data, name)
            GM:Print(format("已将 %s 归入新档案「%s」。", data, name))
            UI:UpdateAll()
        end
    end,
    EditBoxOnEnterPressed = function(self)
        local frame = self:GetParent()
        local dialog = StaticPopupDialogs and StaticPopupDialogs["GM_NEW_PERSONA"]
        if dialog and dialog.OnAccept then
            dialog.OnAccept(frame, frame.data)
        end
        StaticPopup_Hide("GM_NEW_PERSONA")
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

function ShowNewPersonaDialog(charName)
    StaticPopup_Show("GM_NEW_PERSONA", charName, nil, charName)
end

-- ============ 成员列表页 ============

local rosterList
local rosterToolbar
local rosterFooter
local headerButtons = {}
local detailTitle, detailInfo, detailLastSeen, detailJoin, detailPersona, detailRank

-- 相对时间显示（用于详情面板"上次上线"）
local function TimeAgo(t)
    if not t then return "未知" end
    local diff = time() - t
    if diff < 60 then return "现在" end
    if diff < 3600 then return format("%d 分钟前", floor(diff / 60)) end
    if diff < 86400 then return format("%d 小时前", floor(diff / 3600)) end
    if diff < 604800 then return format("%d 天前", floor(diff / 86400)) end
    return date("%Y-%m-%d", t)
end
local noteBox, saveNoteBtn, assignBtn, mainBtn
local hintText

-- 排序取值
local function SortValue(m)
    local db = GM:GetDB()
    local col = state.sortCol
    if col == "name" then return strlower(m.clean) end
    if col == "class" then return m.classFile or "" end
    if col == "level" then return m.level or 0 end
    if col == "status" then return m.online and 1 or 0 end
    if col == "rank" then return m.rankIndex or 0 end
    if col == "joined" then
        local rec = db and db.joined[m.clean]
        return rec and rec.t or 0
    end
    if col == "note" then return (m.note or ""):lower() end
    if col == "persona" then
        local p = db and GM:GetPersonaOfChar(db, m.clean)
        return p and p.main or ""
    end
    return m.clean
end

-- 构建可见行（筛选 + 排序）
local function BuildVisibleRows()
    local db = GM:GetDB()
    local rows = {}
    if GM.lastRoster then
        for _, m in pairs(GM.lastRoster) do
            if (not state.filterOnline or m.online) then
                if state.filterClass == "ALL" or strlower(m.classFile or "") == strlower(state.filterClass) then
                    if state.search == "" or strfind(m.clean, state.search, 1, true) then
                        tinsert(rows, m)
                    end
                end
            end
        end
    end
    sort(rows, function(a, b)
        local va, vb = SortValue(a), SortValue(b)
        if va == vb then return a.clean < b.clean end
        if state.sortAsc then return va < vb end
        return va > vb
    end)
    return rows
end

-- 行显示
local function FillRosterRow(row, m)
    local db = GM:GetDB()
    row.data = m
    local cr, cg, cb = ClassColor(m.classFile)
    -- 名字
    SetRowText(row, 1, ROSTER_COLS[1].x, m.clean, cr, cg, cb, ROSTER_COLS[1].w - 4, "CENTER")
    -- 职业
    SetRowText(row, 2, ROSTER_COLS[2].x, m.class or "", cr, cg, cb, ROSTER_COLS[2].w - 4, "CENTER")
    -- 等级
    SetRowText(row, 3, ROSTER_COLS[3].x, m.level or "", nil, nil, nil, ROSTER_COLS[3].w - 4, "CENTER")
    -- 状态
    if m.online then
        local status = m.away and "离开" or "在线"
        SetRowText(row, 4, ROSTER_COLS[4].x, status, m.away and 1 or 0.4, 1, 0.4, ROSTER_COLS[4].w - 4, "CENTER")
    else
        SetRowText(row, 4, ROSTER_COLS[4].x, "离线", 0.45, 0.45, 0.45, ROSTER_COLS[4].w - 4, "CENTER")
    end
    -- 职位
    SetRowText(row, 5, ROSTER_COLS[5].x, m.rank or "", 0.82, 0.82, 0.72, ROSTER_COLS[5].w - 4, "CENTER")
    -- 加入时间（列宽有限，列表只显示日期；完整时间在悬停提示/详情面板）
    local rec = db and db.joined[m.clean]
    local joinText = rec and rec.date and rec.date:sub(1, 10) or "未记录"
    SetRowText(row, 6, ROSTER_COLS[6].x, joinText, 0.65, 0.65, 0.55, ROSTER_COLS[6].w - 4, "CENTER")
    -- 备注
    local persona = GM:GetPersonaOfChar(db, m.clean)
    local noteText = m.note or ""
    if persona and persona.note ~= "" and noteText == persona.note then
        noteText = "★ " .. noteText
        SetRowText(row, 7, ROSTER_COLS[7].x, noteText, 1, 0.82, 0.4, ROSTER_COLS[7].w - 4)
    elseif noteText ~= "" then
        SetRowText(row, 7, ROSTER_COLS[7].x, noteText, 0.75, 0.72, 0.6, ROSTER_COLS[7].w - 4)
    else
        SetRowText(row, 7, ROSTER_COLS[7].x, "无", 0.4, 0.4, 0.4, ROSTER_COLS[7].w - 4)
    end
    -- 档案
    if persona then
        if persona.main == m.clean then
            SetRowText(row, 8, ROSTER_COLS[8].x, "主号", 1, 0.82, 0.2)
        else
            SetRowText(row, 8, ROSTER_COLS[8].x, persona.main .. " 的小号", 0.55, 0.75, 1)
        end
    else
        SetRowText(row, 8, ROSTER_COLS[8].x, "未分组", 0.4, 0.4, 0.4)
    end
    row.data = m
    row.sel:SetShown(state.selectedClean == m.clean)
end

function UI:UpdateRoster()
    if state.tab ~= "roster" or not rosterList then return end
    -- 表头排序箭头
    for i, col in ipairs(ROSTER_COLS) do
        local fs = headerButtons[i].btn.fs
        local arrow = ""
        if state.sortCol == col.key then
            arrow = state.sortAsc and " ▲" or " ▼"
        end
        fs:SetText(col.label .. arrow)
    end
    local rows = BuildVisibleRows()
    rosterList:SetData(#rows, function(row, i)
        FillRosterRow(row, rows[i])
    end)
    -- 底部统计
    local total = GM.lastRoster and #GM.lastRoster or 0
    local online = 0
    local assigned = 0
    local db = GM:GetDB()
    if GM.lastRoster then
        for _, m in pairs(GM.lastRoster) do
            if m.online then online = online + 1 end
            if GM:GetPersonaOfChar(db, m.clean) then assigned = assigned + 1 end
        end
    end
    rosterFooter:SetText(format("共 |cffffd100%d|r 名成员 · 在线 |cff7ee07e%d|r · 已归档 |cff8fb4e0%d|r / %d |cff808080（右键成员可快捷分组）|r", total, online, assigned, total))
    self:UpdateDetail()
end

-- 详情面板
function UI:UpdateDetail()
    local db = GM:GetDB()
    local m = state.selectedClean and GM:GetRosterEntry(state.selectedClean)
    if not m then
        detailTitle:SetText("未选择成员")
        detailTitle:SetTextColor(0.5, 0.5, 0.5)
        detailInfo:SetText("点击左侧成员查看详情")
        detailLastSeen:SetText("")
        detailRank:SetText("")
        detailJoin:SetText("")
        detailPersona:SetText("")
        noteBox:SetText("")
        saveNoteBtn:Disable()
        assignBtn:Disable()
        mainBtn:Disable()
        hintText:SetText("")
        return
    end
    local cr, cg, cb = ClassColor(m.classFile)
    detailTitle:SetText(format("%s  |cff808080%s · %s 级|r", m.clean, m.class or "", m.level or "?"))
    detailTitle:SetTextColor(cr, cg, cb)
    local statusText
    if m.online then
        statusText = format("|cff7ee07e在线|r  ·  %s", m.zone or "")
    else
        statusText = "|cff808080离线|r"
    end
    local lastSeen = db.lastOnline and db.lastOnline[m.clean]
    local lastSeenText
    if m.online then
        lastSeenText = "|cff7ee07e现在|r"
    elseif lastSeen then
        lastSeenText = "|cff8fb4e0" .. TimeAgo(lastSeen) .. "|r"
    else
        lastSeenText = "|cff808080未记录|r"
    end
    local rec = db.joined[m.clean]
    local joinText = rec and rec.date or "未记录"
    if rec and rec.first then joinText = joinText .. "*" end
    local persona = GM:GetPersonaOfChar(db, m.clean)
    local personaText = "未分组"
    if persona then
        if persona.main == m.clean then
            personaText = format("档案主号（含 %d 个角色）", GM:GetPersonaCount(persona))
        else
            personaText = format("「%s」的小号", persona.main)
        end
    end
    detailInfo:SetText("在线状态：" .. statusText)
    detailLastSeen:SetText("上次上线：" .. lastSeenText)
    -- 公会职位：只读显示
    detailRank:SetText(format("公会职位：|cffd0c8a0%s|r", m.rank or "未知"))
    detailJoin:SetText(format("加入时间：|cffffb06e%s|r", joinText))
    detailPersona:SetText(format("所在档案：|cff8fb4e0%s|r", personaText))
    noteBox:SetText(m.note or "")
    saveNoteBtn:Enable()
    assignBtn:Enable()
    mainBtn:Enable()
    -- 未分组成员创建新档案；已分组非主号则切换主号；当前主号隐藏按钮
    mainBtn:SetShown(not persona or persona.main ~= m.clean)
    hintText:SetText("提示：备注保存后会写入公会官方备注；「加入档案」可将该角色归入某人的小号分组。")
    if not GM:CanEditNotes() then
        hintText:SetText("|cffff6060提示：你当前的职位无权修改成员官方备注，需要会长或官员职位。|r")
    end
end

-- 保存当前成员备注
local function OnSaveNote()
    local m = state.selectedClean and GM:GetRosterEntry(state.selectedClean)
    if not m then return end
    local text = noteBox:GetText()
    if GM:SetMemberNote(m.clean, text) then
        GM:Print(format("已向服务器提交 %s 的备注。", m.clean))
        C_Timer.After(1, function() GM:RequestRoster() end)
    else
        GM:Print("写入失败：无权限或该角色不在名单中。")
    end
end

-- 构建成员页
local function BuildRosterPanel(parent, w, h)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(w, h)
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    CreateBackdrop(panel, 0.6)

    -- 工具栏
    rosterToolbar = CreateFrame("Frame", nil, panel)
    rosterToolbar:SetPoint("TOPLEFT", 4, -4)
    rosterToolbar:SetSize(w - 8, 36)

    local searchBox = CreateEditBox(rosterToolbar, 140, 20, false)
    searchBox:SetPoint("LEFT", 0, 0)
    searchBox:SetScript("OnTextChanged", function(self)
        state.search = self:GetText()
        UI:UpdateRoster()
    end)

    local filterBtn = CreateButton(rosterToolbar, "职业: 全部职业", 110, 20, function(self)
        ShowDropMenu(self, BuildClassList(), function(o)
            state.filterClass = o[2]
            SetButtonText(self, "职业: " .. o[1])
            UI:UpdateRoster()
        end, state.filterClass)
    end)
    filterBtn:SetPoint("LEFT", searchBox, "RIGHT", 8, 0)

    local onlineCb = CreateFrame("CheckButton", nil, rosterToolbar, "UICheckButtonTemplate")
    onlineCb:SetPoint("LEFT", filterBtn, "RIGHT", 14, 0)
    onlineCb:SetHitRectInsets(0, 0, 0, 0)
    onlineCb:SetScript("OnClick", function(self)
        state.filterOnline = not not self:GetChecked()
        UI:UpdateRoster()
    end)
    onlineCb.text:SetText("仅显示在线")
    onlineCb.text:SetPoint("LEFT", onlineCb, "RIGHT", 2, 0)

    local refreshBtn = CreateButton(rosterToolbar, "刷新", 56, 20, function()
        GM:RequestRoster()
    end)
    refreshBtn:SetPoint("RIGHT", -4, 0)

    -- 列头
    local header = CreateFrame("Frame", nil, panel)
    header:SetPoint("TOPLEFT", 4, -40)
    header:SetSize(w - 8, 24)
    for i, col in ipairs(ROSTER_COLS) do
        local btn = CreateFrame("Button", nil, header)
        btn:SetPoint("LEFT", col.x - 4, 0)
        btn:SetSize(col.w, 22)
        local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 2, 0)
        fs:SetWidth(col.w - 6)
        fs:SetJustifyH("CENTER")
        fs:SetWordWrap(false)
        fs:SetTextColor(1, 0.82, 0)
        btn.fs = fs
        btn:SetScript("OnClick", function()
            if state.sortCol == ROSTER_COLS[i].key then
                state.sortAsc = not state.sortAsc
            else
                state.sortCol = ROSTER_COLS[i].key
                state.sortAsc = true
            end
            UI:UpdateRoster()
        end)
        headerButtons[i] = { btn = btn, col = col }
    end

    -- 列表
    rosterList = CreateList(panel, w - 8 - DETAIL_W - 12, h - 36 - 24 - 30 - 22, ROW_H)
    rosterList.scroll:SetPoint("TOPLEFT", 4, -66)
    rosterList.onClick = function(row)
        state.selectedClean = row.data and row.data.clean
        UI:UpdateRoster()
    end
    rosterList.onRightClick = function(row)
        if row.data then
            ShowRowMenu(row.data)
        end
    end

    -- 底部
    rosterFooter = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rosterFooter:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 8, 8)
    rosterFooter:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", -8, 8)
    rosterFooter:SetJustifyH("LEFT")

    -- 右侧详情
    local detailW = DETAIL_W
    local detail = CreateFrame("Frame", nil, panel)
    detail:SetPoint("TOPLEFT", panel, "TOPLEFT", w - detailW, 0)
    detail:SetSize(detailW, h)
    detail:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    detail:SetBackdropColor(0.04, 0.04, 0.06, 0.85)
    detail:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)

    detailTitle = detail:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    detailTitle:SetPoint("TOPLEFT", 12, -12)
    detailTitle:SetPoint("TOPRIGHT", -12, -12)
    detailTitle:SetJustifyH("LEFT")

    -- 两列信息网格：行1 在线状态|上次上线，行2 加入时间|所在档案，行3 公会职位
    local function DetailCell(x, y, w)
        local fs = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetWidth(w)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    detailInfo     = DetailCell(12, -36, 138)
    detailLastSeen = DetailCell(160, -36, 128)
    detailJoin     = DetailCell(12, -56, 138)
    detailPersona  = DetailCell(160, -56, 128)
    detailRank     = DetailCell(12, -76, 276)

    local noteLabel = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    noteLabel:SetPoint("TOPLEFT", 12, -100)
    noteLabel:SetText("官方备注（保存后写入公会）：")
    noteLabel:SetTextColor(0.7, 0.7, 0.6)

    noteBox = CreateEditBox(detail, detailW - 24, 54, true)
    noteBox:SetPoint("TOPLEFT", 12, -118)
    noteBox:SetScript("OnEnterPressed", function() OnSaveNote() end)

    saveNoteBtn = CreateButton(detail, "保存备注", 90, 22, OnSaveNote)
    saveNoteBtn:SetPoint("TOPLEFT", 12, -180)

    assignBtn = CreateButton(detail, "加入档案", 90, 22, function(self)
        local m = state.selectedClean and GM:GetRosterEntry(state.selectedClean)
        if not m then return end
        local db = GM:GetDB()
        local options = { { "新建档案...", "NEW" } }
        for mainName in pairs(db.persona) do
            tinsert(options, { mainName, mainName })
        end
        ShowDropMenu(self, options, function(o)
            if o[2] == "NEW" then
                ShowNewPersonaDialog(m.clean)
            else
                GM:AssignToPersona(db, m.clean, o[2])
                GM:Print(format("已将 %s 归入档案「%s」。", m.clean, o[2]))
                UI:UpdateAll()
            end
        end, nil)
    end)
    assignBtn:SetPoint("TOPLEFT", saveNoteBtn, "TOPRIGHT", 8, 0)

    mainBtn = CreateButton(detail, "设为档案主号", 100, 22, function()
        local m = state.selectedClean and GM:GetRosterEntry(state.selectedClean)
        if not m then return end
        local db = GM:GetDB()
        local p = GM:GetPersonaOfChar(db, m.clean)
        if not p then
            p = GM:AssignToPersona(db, m.clean, m.clean)
            GM:Print(format("已将 %s 设为新档案「%s」的主号。", m.clean, m.clean))
        elseif p.main ~= m.clean then
            local old = p.main
            GM:SetAsMain(db, m.clean)
            GM:Print(format("「%s」已成为档案「%s」的主号。", m.clean, old))
        else
            GM:Print(format("「%s」已经是档案「%s」的主号。", m.clean, p.main))
        end
        UI:UpdateAll()
    end)
    mainBtn:SetPoint("TOPLEFT", assignBtn, "BOTTOMLEFT", 0, -4)
    mainBtn:SetFrameLevel(200)
    mainBtn:Hide()

    hintText = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hintText:SetPoint("TOPLEFT", 12, -236)
    hintText:SetPoint("TOPRIGHT", -12, -236)
    hintText:SetJustifyH("LEFT")
    hintText:SetTextColor(0.55, 0.55, 0.45)

    -- Aurora 皮肤
    local A = GM.Aurora
    if A then
        A.Panel(panel)
        A.Panel(detail)
        A.Input(searchBox)
        A.Button(filterBtn)
        A.Button(refreshBtn)
        A.Check(onlineCb)
        A.Input(noteBox)
        A.Button(saveNoteBtn)
        A.Button(assignBtn)
        A.Button(mainBtn)
    end

    UI:UpdateDetail()
    return panel
end

-- ============ 小号档案页 ============

local personaList
local personaToolbar
local personaFooter
local pTitle, pAltList, pNoteBox, pSyncBtn, pAddBtn, pDeleteBtn, pHint
local altRows = {}

-- 左侧档案列表
local function FillPersonaRow(row, mainName)
    local db = GM:GetDB()
    local p = db.persona[mainName]
    local count = GM:GetPersonaCount(p)
    SetRowText(row, 1, 6, mainName, 1, 0.82, 0.2)
    SetRowText(row, 2, 170, format("%d 角色", count), 0.6, 0.6, 0.5)
    local summary = p.note ~= "" and p.note or "（未设置统一备注）"
    SetRowText(row, 3, 230, summary, 0.5, 0.5, 0.45)
    row.data = mainName
    row.sel:SetShown(state.selectedPersona == mainName)
end

function UI:UpdatePersonaList()
    if not personaList then return end
    local db = GM:GetDB()
    local q = state.personaSearch or ""
    local names = {}
    for mainName in pairs(db.persona) do
        local p = db.persona[mainName]
        if q == "" or strfind(mainName, q, 1, true) or strfind(p.note or "", q, 1, true) then
            tinsert(names, mainName)
        end
    end
    sort(names, function(a, b)
        local pa, pb = db.persona[a], db.persona[b]
        local ca, cb = GM:GetPersonaCount(pa), GM:GetPersonaCount(pb)
        if ca == cb then return a < b end
        return ca > cb
    end)
    personaList:SetData(#names, function(row, i)
        FillPersonaRow(row, names[i])
    end)
    local covered = 0
    local assigned = 0
    for _, p in pairs(db.persona) do
        covered = covered + GM:GetPersonaCount(p)
    end
    if GM.lastRoster then
        for _, m in pairs(GM.lastRoster) do
            if GM:GetPersonaOfChar(db, m.clean) then assigned = assigned + 1 end
        end
    end
    personaFooter:SetText(format("档案 |cffffd100%d|r · 覆盖角色 |cff8fb4e0%d|r · 未分组 |cff808080%d|r", #names, covered, (GM.lastRoster and #GM.lastRoster or 0) - assigned))
end

-- 档案详情：角色列表行
local function FillAltRow(row, m, mainName)
    local cr, cg, cb = ClassColor(m.classFile)
    local isMain = m.clean == mainName
    local nameText = isMain and ("★ " .. m.clean) or m.clean
    SetRowText(row, 1, 6, nameText, cr, cg, cb)
    SetRowText(row, 2, 170, m.class or "", cr, cg, cb)
    SetRowText(row, 3, 230, m.level or "")
    if m.online then
        SetRowText(row, 4, 280, "在线", 0.4, 1, 0.4)
    else
        SetRowText(row, 4, 280, "离线", 0.45, 0.45, 0.45)
    end
    local db = GM:GetDB()
    local rec = db and db.joined[m.clean]
    SetRowText(row, 5, 340, rec and rec.date or "", 0.55, 0.55, 0.5)
    row.data = m
end

function UI:UpdatePersona()
    if state.tab ~= "persona" or not personaList then return end
    local db = GM:GetDB()
    self:UpdatePersonaList()

    local mainName = state.selectedPersona
    local p = mainName and db.persona[mainName]
    if not p then
        -- 自动选中第一个档案
        local first
        for name in pairs(db.persona) do
            first = name
            break
        end
        p = first and db.persona[first]
        if p then
            state.selectedPersona = first
            mainName = first
        end
    end
    if not p then
        pTitle:SetText("还没有档案")
        pTitle:SetTextColor(0.5, 0.5, 0.5)
        if pAltList then pAltList:SetData(0, function() end) end
        pNoteBox:SetText("")
        pSyncBtn:Disable()
        pAddBtn:Disable()
        pDeleteBtn:Disable()
        pHint:SetText("在成员列表中右键成员，选择「加入档案」即可开始分组。")
        return
    end

    pTitle:SetText(format("档案：|cffffd100%s|r  |cff808080%d 个角色|r", mainName, GM:GetPersonaCount(p)))
    pTitle:SetTextColor(0.9, 0.9, 0.9)

    -- 角色列表
    local members = {}
    local mainEntry = GM:GetRosterEntry(mainName)
    if mainEntry then tinsert(members, mainEntry) end
    local sorted = {}
    for alt in pairs(p.alts) do tinsert(sorted, alt) end
    sort(sorted)
    for _, alt in ipairs(sorted) do
        local entry = GM:GetRosterEntry(alt)
        if entry then tinsert(members, entry) end
    end
    pAltList:SetData(#members, function(row, i)
        FillAltRow(row, members[i], mainName)
    end)

    pNoteBox:SetText(p.note or "")
    pSyncBtn:Enable()
    pAddBtn:Enable()
    pDeleteBtn:Enable()
    pHint:SetText("提示：统一备注会同步写入所有角色的官方备注；角色行右键可移出档案。")
    if not GM:CanEditNotes() then
        pHint:SetText("|cffff6060提示：你当前的职位无权修改成员官方备注，需要会长或官员职位。|r")
    end
end

-- 同步按钮
local function OnSyncPersona()
    local db = GM:GetDB()
    local mainName = state.selectedPersona
    if not mainName or not db.persona[mainName] then return end
    local note = pNoteBox:GetText()
    local count = GM:SyncPersonaNote(db, mainName, note)
    if count == -1 then
        GM:Print("无权限：修改官方备注需要会长或官员职位。")
    else
        GM:Print(format("已把统一备注同步到「%s」的 %d 个角色。", mainName, count))
        C_Timer.After(1, function()
            GM:RequestRoster()
            UI:UpdateAll()
        end)
    end
end

-- 添加角色（列出未分组角色）
local function OnAddToPersona(btn)
    local db = GM:GetDB()
    local mainName = state.selectedPersona
    if not mainName then return end
    local options = {}
    if GM.lastRoster then
        local names = {}
        for _, m in pairs(GM.lastRoster) do
            if not GM:GetPersonaOfChar(db, m.clean) then
                tinsert(names, m.clean)
            end
        end
        sort(names)
        for _, n in ipairs(names) do
            tinsert(options, { n, n })
        end
    end
    if #options == 0 then
        GM:Print("没有未分组的成员。")
        return
    end
    ShowDropMenu(btn, options, function(o)
        GM:AssignToPersona(db, o[2], mainName)
        GM:Print(format("已将 %s 加入档案「%s」。", o[2], mainName))
        UI:UpdateAll()
    end, nil)
end

local function BuildPersonaPanel(parent, w, h)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(w, h)
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    CreateBackdrop(panel, 0.6)

    -- 左列
    local leftW = 300
    local left = CreateFrame("Frame", nil, panel)
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetSize(leftW, h)
    left:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    left:SetBackdropColor(0.03, 0.03, 0.05, 0.8)
    left:SetBackdropBorderColor(0.25, 0.25, 0.25, 1)

    personaToolbar = CreateFrame("Frame", nil, left)
    personaToolbar:SetPoint("TOPLEFT", 4, -4)
    personaToolbar:SetSize(leftW - 8, 36)
    local pSearch = CreateEditBox(personaToolbar, leftW - 8 - 90 - 8, 20, false)
    pSearch:SetPoint("LEFT", 0, 0)
    pSearch:SetScript("OnTextChanged", function(self)
        state.personaSearch = self:GetText()
        UI:UpdatePersonaList()
    end)
    local newBtn = CreateButton(personaToolbar, "新建档案", 90, 20, function()
        local db = GM:GetDB()
        local first
        if GM.lastRoster then
            for _, m in pairs(GM.lastRoster) do
                if not GM:GetPersonaOfChar(db, m.clean) then
                    first = m.clean
                    break
                end
            end
        end
        ShowNewPersonaDialog(first or "新档案")
    end)
    newBtn:SetPoint("RIGHT", -2, 0)

    personaList = CreateList(left, leftW - 8, h - 36 - 24 - 4, ROW_H)
    personaList.scroll:SetPoint("TOPLEFT", 4, -42)
    personaList.onClick = function(row)
        state.selectedPersona = row.data
        UI:UpdatePersona()
    end
    personaList.onRightClick = function(row)
        state.selectedPersona = row.data
        -- 确认删除
        StaticPopup_Show("GM_DELETE_PERSONA", row.data, nil, row.data)
    end

    personaFooter = left:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    personaFooter:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 8, 8)
    personaFooter:SetPoint("TOPRIGHT", left, "BOTTOMRIGHT", -8, 8)
    personaFooter:SetJustifyH("LEFT")

    -- 右列
    local rightX = leftW + 8
    local rightW = w - leftW - 12
    local right = CreateFrame("Frame", nil, panel)
    right:SetPoint("TOPLEFT", rightX, 0)
    right:SetSize(rightW, h)
    CreateBackdrop(right, 0.5)

    pTitle = right:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pTitle:SetPoint("TOPLEFT", 12, -10)
    pTitle:SetPoint("TOPRIGHT", -12, -10)
    pTitle:SetJustifyH("LEFT")

    local altLabel = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    altLabel:SetPoint("TOPLEFT", 12, -36)
    altLabel:SetText("档案角色（右键行可移出档案）：")
    altLabel:SetTextColor(0.7, 0.7, 0.6)

    pAltList = CreateList(right, rightW - 24, 150, ROW_H)
    pAltList.scroll:SetPoint("TOPLEFT", 12, -52)
    pAltList.onRightClick = function(row)
        if not row.data then return end
        local db = GM:GetDB()
        local mainName = state.selectedPersona
        if mainName and db.persona[mainName] then
            GM:RemoveFromPersona(db, mainName, row.data.clean)
            GM:Print(format("已将 %s 移出档案「%s」。", row.data.clean, mainName))
            UI:UpdatePersona()
        end
    end

    local noteLabel = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    noteLabel:SetPoint("TOPLEFT", 12, -210)
    noteLabel:SetText("统一备注（同步到该档案所有角色的官方备注）：")
    noteLabel:SetTextColor(0.7, 0.7, 0.6)

    pNoteBox = CreateEditBox(right, rightW - 24, 52, true)
    pNoteBox:SetPoint("TOPLEFT", 12, -228)
    pNoteBox:SetScript("OnEnterPressed", function() OnSyncPersona() end)

    pSyncBtn = CreateButton(right, "同步备注到全部角色", 140, 22, OnSyncPersona)
    pSyncBtn:SetPoint("TOPLEFT", 12, -288)

    pAddBtn = CreateButton(right, "添加未分组角色", 120, 22, function(self)
        OnAddToPersona(self)
    end)
    pAddBtn:SetPoint("TOPLEFT", pSyncBtn, "TOPRIGHT", 8, 0)

    pDeleteBtn = CreateButton(right, "解散档案", 90, 22, function()
        local db = GM:GetDB()
        local mainName = state.selectedPersona
        if mainName then
            StaticPopup_Show("GM_DELETE_PERSONA", mainName, nil, mainName)
        end
    end)
    pDeleteBtn:SetPoint("TOPLEFT", pAddBtn, "TOPRIGHT", 8, 0)

    pHint = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pHint:SetPoint("TOPLEFT", 12, -320)
    pHint:SetPoint("TOPRIGHT", -12, -320)
    pHint:SetJustifyH("LEFT")
    pHint:SetTextColor(0.55, 0.55, 0.45)

    -- Aurora 皮肤
    local A = GM.Aurora
    if A then
        A.Panel(panel)
        A.Panel(left)
        A.Panel(right)
        A.Input(pSearch)
        A.Button(newBtn)
        A.Input(pNoteBox)
        A.Button(pSyncBtn)
        A.Button(pAddBtn)
        A.Button(pDeleteBtn)
    end

    return panel
end

StaticPopupDialogs["GM_DELETE_PERSONA"] = {
    text = "确定要解散档案「%s」吗？该玩家所有角色将回到未分组状态。",
    button1 = "解散",
    button2 = "取消",
    OnAccept = function(self, data)
        if not data then return end
        local db = GM:GetDB()
        GM:DeletePersona(db, data)
        state.selectedPersona = nil
        GM:Print(format("档案「%s」已解散。", data))
        UI:UpdateAll()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

-- ============ 统计页 ============

local statPanel
local statBig = {}
local statBars = { persona = {}, class = {}, level = {} }
local statMisc

local function CreateBarRow(parent, y, maxW)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", 10, y)
    label:SetWidth(90)
    label:SetJustifyH("LEFT")
    label:SetTextColor(0.7, 0.7, 0.6)
    local num = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    num:SetPoint("TOPLEFT", label, "TOPRIGHT", 4, 0)
    num:SetWidth(40)
    num:SetJustifyH("LEFT")
    num:SetTextColor(1, 0.82, 0.4)
    local bg = parent:CreateTexture(nil, "ARTWORK")
    bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    bg:SetVertexColor(0.1, 0.1, 0.1, 1)
    bg:SetPoint("TOPLEFT", num, "TOPRIGHT", 8, 0)
    bg:SetSize(maxW, 12)
    local fill = parent:CreateTexture(nil, "OVERLAY")
    fill:SetTexture("Interface\\Buttons\\WHITE8X8")
    fill:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    fill:SetSize(0, 12)
    return { label = label, num = num, bg = bg, fill = fill, maxW = maxW }
end

local function SetBar(bar, text, value, maxValue, r, g, b)
    bar.label:SetText(text or "")
    if value and value > 0 then
        bar.num:SetText(tostring(value))
        bar.label:SetTextColor(0.7, 0.7, 0.6)
        bar.bg:SetAlpha(1)
    else
        bar.num:SetText("")
        bar.label:SetTextColor(0.35, 0.35, 0.3)
        bar.bg:SetAlpha(0.3)
    end
    local ratio = (maxValue or 0) > 0 and math.min(1, (value or 0) / maxValue) or 0
    bar.fill:SetWidth(bar.maxW * ratio)
    bar.fill:SetColorTexture(r or 1, g or 0.82, b or 0.4, 1)
end

local function CreateStatCard(parent, x, y, w, h, title)
    local card = CreateFrame("Frame", nil, parent)
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(w, h)
    card:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    card:SetBackdropColor(0.03, 0.04, 0.06, 0.85)
    card:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
    local t = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t:SetPoint("TOPLEFT", 10, -8)
    t:SetText(title)
    t:SetTextColor(1, 0.82, 0)
    return card
end

local function BuildStatPanel(parent, w, h)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(w, h)
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    CreateBackdrop(panel, 0.5)

    local cardW = (w - 24) / 2
    local cardH = (h - 24) / 2
    -- 内容从 x=10 起：标签(90) + 间距4 + 数字(40) + 间距8 = 条起点 x=152，右留 10
    local barsW = cardW - 162

    -- 概览卡
    local overview = CreateStatCard(panel, 6, -6, cardW, cardH, "公会概况")
    local bigItems = { { "角色总数", "totalChars" }, { "真人玩家", "totalPersona" }, { "当前在线", "online" }, { "未分组", "unassigned" } }
    local gap = (cardW - 16) / #bigItems
    for i, item in ipairs(bigItems) do
        local wrap = CreateFrame("Frame", nil, overview)
        wrap:SetSize(gap, 60)
        wrap:SetPoint("TOPLEFT", 8 + (i - 1) * gap, -36)
        local n = wrap:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        n:SetPoint("TOP", wrap, "TOP", 0, -6)
        n:SetTextColor(1, 0.82, 0)
        local t = wrap:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t:SetPoint("TOP", n, "BOTTOM", 0, -2)
        t:SetText(item[1])
        t:SetTextColor(0.7, 0.7, 0.6)
        statBig[item[2]] = n
    end

    -- 第二行：外国玩家 / 中国玩家（按主号名是否含中文粗略区分）
    local nationItems = { { "外国玩家", "foreign" }, { "中国玩家", "chinese" } }
    local ngap = (cardW - 16) / #nationItems
    for i, item in ipairs(nationItems) do
        local wrap = CreateFrame("Frame", nil, overview)
        wrap:SetSize(ngap, 50)
        wrap:SetPoint("TOPLEFT", 8 + (i - 1) * ngap, -110)
        local n = wrap:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        n:SetPoint("TOP", wrap, "TOP", 0, -4)
        n:SetTextColor(0.7, 0.9, 1)
        local t = wrap:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t:SetPoint("TOP", n, "BOTTOM", 0, -2)
        t:SetText(item[1])
        t:SetTextColor(0.7, 0.7, 0.6)
        statBig[item[2]] = n
    end

    statMisc = overview:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statMisc:SetPoint("TOPLEFT", 10, -172)
    statMisc:SetTextColor(0.55, 0.55, 0.45)

    -- 小号分布卡
    local sizeCard = CreateStatCard(panel, 6, -6 - cardH - 8, cardW, cardH, "小号规模分布（真人玩家）")
    for i = 1, 4 do
        statBars.persona[i] = CreateBarRow(sizeCard, -34 - (i - 1) * 26, barsW)
    end

    -- 职业分布卡
    local classCard = CreateStatCard(panel, 6 + cardW + 8, -6, cardW, cardH, "职业分布")
    for i = 1, 12 do
        statBars.class[i] = CreateBarRow(classCard, -28 - (i - 1) * 19, barsW)
    end

    -- 等级分布卡
    local levelCard = CreateStatCard(panel, 6 + cardW + 8, -6 - cardH - 8, cardW, cardH, "等级分布")
    for i = 1, 3 do
        statBars.level[i] = CreateBarRow(levelCard, -34 - (i - 1) * 26, barsW)
    end

    -- Aurora 皮肤
    local A = GM.Aurora
    if A then
        A.Panel(panel)
        A.Card(overview)
        A.Card(sizeCard)
        A.Card(classCard)
        A.Card(levelCard)
    end

    return panel
end

function UI:UpdateStat()
    if state.tab ~= "stat" or not statPanel then return end
    local ok, err = pcall(function()
        local stats = GM:GetStats()
        if stats.totalChars == 0 then
            statBig.totalChars:SetText("--")
            statBig.totalPersona:SetText("--")
            statBig.online:SetText("--")
            statBig.unassigned:SetText("--")
            statBig.foreign:SetText("--")
            statBig.chinese:SetText("--")
            statMisc:SetText("正在获取公会名单，请稍候...")
            -- 名单还没拿到：主动请求一次（OnRosterUpdate 内部已有重试，这里只触发）
            GM:RequestRoster()
            return
        end
        statBig.totalChars:SetText(stats.totalChars)
        statBig.totalPersona:SetText(stats.totalPersona)
        statBig.online:SetText(stats.online)
        statBig.unassigned:SetText(stats.unassigned)
        -- 外国/中国玩家：按真人玩家统计（档案主号 + 未分组角色），名字含中文视为国人
        local foreign, chinese = 0, 0
        local db = GM:GetDB()
        local seen = {}
        for mainName in pairs(db.persona or {}) do
            seen[mainName] = true
            if GM:IsChineseName(mainName) then chinese = chinese + 1 else foreign = foreign + 1 end
        end
        for _, m in pairs(GM.lastRoster or {}) do
            if not seen[m.clean] then
                seen[m.clean] = true
                if GM:IsChineseName(m.clean) then chinese = chinese + 1 else foreign = foreign + 1 end
            end
        end
        statBig.foreign:SetText(foreign)
        statBig.chinese:SetText(chinese)
        statMisc:SetText(format("人均角色：%.1f 个 · 未分组占 %d%%", stats.totalChars / math.max(1, stats.totalPersona), math.floor(stats.unassigned / stats.totalChars * 100)))

        -- 小号分布
        local maxN = 0
        local sizeRows = {}
        for i = 1, 4 do
            local n = stats.personaSize[i] or 0
            tinsert(sizeRows, n)
        end
        local size4 = 0
        for k, v in pairs(stats.personaSize) do
            if k >= 4 then size4 = size4 + v end
        end
        sizeRows[4] = size4
        for _, v in ipairs(sizeRows) do
            if v > maxN then maxN = v end
        end
        local labels = { "1 个角色", "2 个角色", "3 个角色", "4+ 个角色" }
        local colors = { { 0.35, 0.35, 0.5 }, { 0.4, 0.55, 0.5 }, { 0.5, 0.55, 0.35 }, { 0.85, 0.65, 0.3 } }
        for i = 1, 4 do
            SetBar(statBars.persona[i], labels[i], sizeRows[i], maxN, colors[i][1], colors[i][2], colors[i][3])
        end

        -- 职业分布（显示全部出现的职业，最多 12 行）
        local classList = {}
        for cf, n in pairs(stats.classDist) do
            tinsert(classList, { cf, n })
        end
        sort(classList, function(a, b) return a[2] > b[2] end)
        local maxC = classList[1] and classList[1][2] or 0
        for i = 1, 12 do
            local item = classList[i]
            if item then
                local r, g, b = ClassColor(item[1])
                SetBar(statBars.class[i], LocalClass(item[1]), item[2], maxC, r, g, b)
            else
                SetBar(statBars.class[i], "", 0, 1, 1, 1, 1)
            end
        end

        -- 等级分布
        local lv110 = stats.levelDist[110] or 0
        local lvMid, lvLow = 0, 0
        for lv, n in pairs(stats.levelDist) do
            lv = tonumber(lv) or 0
            if lv >= 100 and lv < 110 then
                lvMid = lvMid + n
            elseif lv < 100 then
                lvLow = lvLow + n
            end
        end
        local maxL = math.max(lv110, lvMid, lvLow, 1)
        SetBar(statBars.level[1], "110 级", lv110, maxL, 1, 0.82, 0.2)
        SetBar(statBars.level[2], "100-109 级", lvMid, maxL, 0.75, 0.6, 0.3)
        SetBar(statBars.level[3], "1-99 级", lvLow, maxL, 0.5, 0.45, 0.35)
    end)
    if not ok then
        local errText = "统计渲染出错：" .. tostring(err)
        statMisc:SetText(errText)
        GM:Print(errText)
    end
end

-- ============ 主窗口 ============

local frame, contentFrame
local rosterPanel, personaPanel
local tabButtons = {}

function UI:UpdateTabs(activeBtn)
    for key, t in pairs(tabButtons) do
        if t.btn == activeBtn then
            t.fs:SetTextColor(1, 0.82, 0)
            t.btn:SetBackdropColor(1, 0.82, 0, 0.15)
        else
            t.fs:SetTextColor(0.65, 0.62, 0.5)
            t.btn:SetBackdropColor(0, 0, 0, 0.5)
        end
    end
end

local function BuildWindow()
    if frame then return end
    frame = CreateFrame("Frame", "GuildManagerFrame", UIParent)
    frame:SetSize(1080, 580)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("DIALOG")
    frame:Hide()
    CreateBackdrop(frame, 0.95)

    -- 标题栏
    local titleTex = frame:CreateTexture(nil, "BACKGROUND")
    titleTex:SetPoint("TOPLEFT", 0, 0)
    titleTex:SetPoint("TOPRIGHT", 0, 0)
    titleTex:SetHeight(26)
    titleTex:SetTexture("Interface\\Buttons\\WHITE8X8")
    titleTex:SetVertexColor(0.22, 0.18, 0.06, 1)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -4)
    local auroraState = GM.Aurora and "|cff00ff00[Aurora皮肤已启用]|r " or "|cffff4444[未检测到Aurora]|r "
    title:SetText(auroraState .. "|cffffd100公会管家|r  |cff807865GuildManager v" .. GM.version .. "|r")

    local closeBtn = CreateButton(frame, "X", 22, 20, function() frame:Hide() end)
    closeBtn:SetPoint("TOPRIGHT", -4, -3)

    -- 页签
    local tabs = {
        { key = "roster", label = "成员列表" },
        { key = "persona", label = "小号档案" },
        { key = "stat", label = "统计" },
    }
    for i, t in ipairs(tabs) do
        local btn = CreateFrame("Button", nil, frame)
        btn:SetSize(104, 24)
        btn:SetPoint("TOPLEFT", 6 + (i - 1) * 108, -28)
        btn:EnableMouse(true)
        local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("CENTER")
        fs:SetText(t.label)
        btn.fs = fs
        btn:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 8,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        btn:SetBackdropColor(0, 0, 0, 0.5)
        btn:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
        btn:SetScript("OnClick", function()
            state.tab = t.key
            UI:UpdateTabs(btn)
            UI:UpdateAll()
        end)
        tabButtons[t.key] = { btn = btn, fs = fs }
    end

    -- 内容容器
    contentFrame = CreateFrame("Frame", nil, frame)
    contentFrame:SetPoint("TOPLEFT", 4, -56)
    contentFrame:SetSize(1072, 520)

    rosterPanel = BuildRosterPanel(contentFrame, 1072, 520)
    personaPanel = BuildPersonaPanel(contentFrame, 1072, 520)
    statPanel = BuildStatPanel(contentFrame, 1072, 520)
    rosterPanel:Show()
    personaPanel:Hide()
    statPanel:Hide()

    -- Aurora 皮肤
    local A = GM.Aurora
    if A then
        A.Panel(frame)
        titleTex:SetTexture("")
        A.Close(closeBtn, "TOPRIGHT", frame, "TOPRIGHT", -4, -3)
        for _, t in ipairs(tabs) do
            A.Tab(tabButtons[t.key].btn)
        end
    end

    frame:SetScript("OnShow", function()
        UI:UpdateTabs(tabButtons[state.tab].btn)
        UI:UpdateAll()
        GM:RequestRoster()
    end)

    UI:UpdateTabs(tabButtons[state.tab].btn)
end

function UI:UpdateAll()
    if state.tab == "roster" then
        if rosterPanel then rosterPanel:Show() end
        if personaPanel then personaPanel:Hide() end
        if statPanel then statPanel:Hide() end
        self:UpdateRoster()
    elseif state.tab == "persona" then
        if rosterPanel then rosterPanel:Hide() end
        if personaPanel then personaPanel:Show() end
        if statPanel then statPanel:Hide() end
        self:UpdatePersona()
    elseif state.tab == "stat" then
        if rosterPanel then rosterPanel:Hide() end
        if personaPanel then personaPanel:Hide() end
        if statPanel then statPanel:Show() end
        self:UpdateStat()
    end
end

function UI:Toggle()
    BuildWindow()
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end

-- /gmgr sync：同步当前选中成员的档案备注
function UI:SyncSelected()
    BuildWindow()
    frame:Show()
    state.tab = "persona"
    self:UpdateTabs(tabButtons.persona.btn)
    self:UpdateAll()
    local mainName = state.selectedPersona
    if mainName and pNoteBox then
        OnSyncPersona()
    else
        GM:Print("请先在成员列表中选中一个成员，或在档案页选中一个档案。")
    end
end
