--------------------------------------------------------------------
-- 公会管家 - GRM 风格高级管理面板
-- 变更日志 / 晋升降级历史 / 自定义备注 / 入会日期 / 备份恢复
--------------------------------------------------------------------
local GM = GuildManager
local Advanced = {}
GM.AdvancedUI = Advanced

local window
local logScroll, logContent, logRows
local backupScroll, backupContent, backupRows
local selectedName
local detailTitle, customNoteBox, rankText, joinYear, joinMonth, joinDay
local autoJoinCheck, officerCheck

local function Backdrop(f)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 32, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.02, 0.02, 0.03, 0.96)
    f:SetBackdropBorderColor(0.85, 0.72, 0.35, 0.8)
end

local function Button(parent, text, w, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 120, 22)
    b:SetText(text)
    -- 文字超出按钮时自动加宽，保证文字始终在按钮框内
    b.baseW = w or 120
    b.probe = b:CreateFontString(nil, "OVERLAY")
    b.probe:Hide()
    b.probe:SetFontObject("GameFontNormalSmall")
    b.probe:SetText(text)
    local ok, tw = pcall(function() return b.probe:GetStringWidth() end)
    if ok and type(tw) == "number" and tw > b.baseW - 10 then
        b:SetWidth(tw + 10)
    end
    b:SetScript("OnClick", click)
    return b
end

local function Edit(parent, w, h)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, h or 22)
    e:SetAutoFocus(false)
    e:SetTextInsets(4, 4, 2, 2)
    return e
end

local function ClearRows(rows)
    for _, row in ipairs(rows) do row:Hide() end
end

local function MakeText(parent, text, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetText(text or "")
    fs:SetWidth(size or 500)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    return fs
end

local function BuildLogPanel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    local title = MakeText(panel, "完整变更日志（最多保留 1000 条）", 600)
    local info = MakeText(panel, "支持按关键词搜索：加入 / 晋升 / 降级 / 备注 / 离开 / 自定义备注", 600)
    info:SetPoint("TOPLEFT", 12, -24)
    title:SetPoint("TOPLEFT", 12, -10)
    local filter = Edit(panel, 170, 22)
    filter:SetPoint("TOPLEFT", 12, -34)
    filter:SetScript("OnTextChanged", function() Advanced:RefreshLog(filter:GetText()) end)
    local clear = Button(panel, "清空日志", 90, function()
        local db = GM:GetDB()
        if db then db.log = {} end
        Advanced:RefreshLog()
    end)
    clear:SetPoint("TOPRIGHT", -12, -34)
    logScroll = CreateFrame("ScrollFrame", nil, panel)
    logScroll:SetPoint("TOPLEFT", 12, -64)
    logScroll:SetPoint("BOTTOMRIGHT", -12, 12)
    logScroll:SetClipsChildren(true)
    logContent = CreateFrame("Frame", nil, logScroll)
    logContent:SetWidth(720)
    logContent:SetHeight(1)
    logScroll:SetScrollChild(logContent)
    logScroll:EnableMouseWheel(true)
    logScroll:SetScript("OnMouseWheel", function(self, d)
        self:SetVerticalScroll(Clamp(self:GetVerticalScroll() - d * 40, 0, self:GetVerticalScrollRange()))
    end)
    GM:AttachScrollBar(logScroll)
    logRows = {}

    -- Aurora 皮肤
    local A = GM.Aurora
    if A then
        A.Input(filter)
        A.AdvButton(clear)
    end
    return panel
end

function Advanced:RefreshLog(query)
    if not logContent then return end
    ClearRows(logRows)
    local db = GM:GetDB()
    local logs = db and db.log or {}
    local shown = 0
    local y = 0
    query = strlower(strtrim(query or ""))
    for i = #logs, 1, -1 do
        local entry = logs[i]
        if query == "" or strfind(strlower(entry.text or ""), query, 1, true) or strfind(strlower(entry.type or ""), query, 1, true) then
            shown = shown + 1
            local row = logRows[shown]
            if not row then
                row = MakeText(logContent, "", 700)
                logRows[shown] = row
            end
            local kind = GM.LOG_TYPES[entry.type] or GM.LOG_TYPES.system
            row:SetText(format("|cff808080%s|r  |cff%02x%02x%02x[%s]|r  %s", entry.date or "", kind.r * 255, kind.g * 255, kind.b * 255, kind.label, entry.text or ""))
            -- 长文本会换行，按实际文本高度动态设置行高，避免与下一行重叠
            local h = math.max(30, row:GetStringHeight() + 4)
            row:SetHeight(h)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 4, -y)
            row:Show()
            y = y + h + 2
        end
    end
    logContent:SetHeight(math.max(1, y))
    if logScroll.UpdateScrollBar then logScroll.UpdateScrollBar() end
end

local function BuildBackupPanel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    local title = MakeText(panel, "数据备份 / 恢复（每个公会最多 3 个备份点）", 600)
    title:SetPoint("TOPLEFT", 12, -10)
    local tip = MakeText(panel, "建议在大改动前手动创建备份；恢复后会重新扫描公会名单。", 640)
    tip:SetPoint("TOPLEFT", 12, -24)
    local create = Button(panel, "创建备份", 100, function()
        local ok, err = GM:CreateBackup()
        if not ok then GM:Print(err) end
        Advanced:RefreshBackups()
    end)
    create:SetPoint("TOPLEFT", 12, -40)
    backupScroll = CreateFrame("ScrollFrame", nil, panel)
    backupScroll:SetPoint("TOPLEFT", 12, -76)
    backupScroll:SetPoint("BOTTOMRIGHT", -12, 12)
    backupScroll:SetClipsChildren(true)
    backupContent = CreateFrame("Frame", nil, backupScroll)
    backupContent:SetWidth(700)
    backupContent:SetHeight(1)
    backupScroll:SetScrollChild(backupContent)
    backupRows = {}

    -- Aurora 皮肤
    local A = GM.Aurora
    if A then
        A.AdvButton(create)
    end
    return panel
end

function Advanced:RefreshBackups()
    if not backupContent then return end
    ClearRows(backupRows)
    local list = GM:GetBackupList()
    for i, b in ipairs(list) do
        local row = backupRows[i]
        if not row then
            row = CreateFrame("Frame", nil, backupContent)
            row:SetSize(700, 42)
            row.text = MakeText(row, "", 460)
            row.text:SetPoint("LEFT", 4, 0)
            row.restore = Button(row, "恢复", 70, function() GM:RestoreBackup(b.id) end)
            row.restore:SetPoint("RIGHT", -82, 0)
            row.remove = Button(row, "删除", 70, function() GM:RemoveBackup(b.id); Advanced:RefreshBackups() end)
            row.remove:SetPoint("RIGHT", -4, 0)
            local A = GM.Aurora
            if A then
                A.AdvButton(row.restore)
                A.AdvButton(row.remove)
            end
            backupRows[i] = row
        end
        row.text:SetText(format("备份 %d：%s  ·  ID: %s", i, b.date or "未知", tostring(b.id)))
        row:Show()
    end
    backupContent:SetHeight(math.max(1, #list * 44))
end

local function BuildMemberPanel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    local title = MakeText(panel, "成员资料：请从成员列表选中角色后，在此输入名字", 600)
    title:SetPoint("TOPLEFT", 12, -10)
    detailTitle = title
    local nameBox = Edit(panel, 180)
    nameBox:SetPoint("TOPLEFT", 12, -38)
    local load = Button(panel, "读取成员", 90, function()
        selectedName = GM:CleanName(nameBox:GetText())
        local m = GM:GetRosterEntry(selectedName)
        if not m then GM:Print("当前名单中找不到该成员") return end
        detailTitle:SetText("成员：" .. selectedName)
        local db = GM:GetDB()
        local n = GM:GetCustomNote(db, selectedName)
        customNoteBox:SetText(n and n.note or "")
        Advanced:RefreshRank()
    end)
    load:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)

    local noteLabel = MakeText(panel, "独立自定义备注（不写入公会官方备注，可记录 150 字）：", 500)
    noteLabel:SetPoint("TOPLEFT", 12, -78)
    customNoteBox = Edit(panel, 500, 60)
    customNoteBox:SetMultiLine(true)
    customNoteBox:SetPoint("TOPLEFT", 12, -98)
    local save = Button(panel, "保存自定义备注", 130, function()
        if selectedName then
            GM:SetCustomNote(GM:GetDB(), selectedName, customNoteBox:GetText())
            GM:Print("自定义备注已保存")
        end
    end)
    save:SetPoint("TOPLEFT", 12, -164)

    local configLabel = MakeText(panel, "自动管理设置：", 300)
    configLabel:SetPoint("TOPLEFT", 12, -188)
    autoJoinCheck = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    autoJoinCheck:SetPoint("TOPLEFT", 12, -208)
    autoJoinCheck.text:SetText("新成员加入时自动写入 Joined: 日期")
    autoJoinCheck:SetScript("OnClick", function(self)
        local db = GM:GetDB()
        db.config.autoWriteJoinDate = not not self:GetChecked()
        GM:Print(db.config.autoWriteJoinDate and "已开启自动写入入会日期" or "已关闭自动写入入会日期")
    end)
    officerCheck = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    officerCheck:SetPoint("TOPLEFT", 12, -232)
    officerCheck.text:SetText("自动日期写入官员备注（不勾选则写公共备注）")
    officerCheck:SetScript("OnClick", function(self)
        local db = GM:GetDB()
        db.config.joinDateDestination = self:GetChecked() and "officer" or "public"
    end)

    local joinLabel = MakeText(panel, "设置入会日期并写入官方备注：", 400)
    joinLabel:SetPoint("TOPLEFT", 12, -262)
    joinYear = Edit(panel, 70); joinYear:SetPoint("TOPLEFT", 12, -282); joinYear:SetText(date("%Y"))
    joinMonth = Edit(panel, 45); joinMonth:SetPoint("LEFT", joinYear, "RIGHT", 6, 0); joinMonth:SetText(date("%m"))
    joinDay = Edit(panel, 45); joinDay:SetPoint("LEFT", joinMonth, "RIGHT", 6, 0); joinDay:SetText(date("%d"))
    local setDate = Button(panel, "写入公共备注", 120, function()
        if selectedName then GM:SetJoinDate(GM:GetDB(), selectedName, joinYear:GetText(), joinMonth:GetText(), joinDay:GetText(), "public") end
    end)
    setDate:SetPoint("LEFT", joinDay, "RIGHT", 8, 0)
    local setOfficer = Button(panel, "写入官员备注", 120, function()
        if selectedName then GM:SetJoinDate(GM:GetDB(), selectedName, joinYear:GetText(), joinMonth:GetText(), joinDay:GetText(), "officer") end
    end)
    setOfficer:SetPoint("LEFT", setDate, "RIGHT", 8, 0)

    rankText = MakeText(panel, "晋升/降级历史：\n请先读取成员", 650)
    rankText:SetPoint("TOPLEFT", 12, -326)

    -- Aurora 皮肤
    local A = GM.Aurora
    if A then
        A.Input(nameBox)
        A.AdvButton(load)
        A.Input(customNoteBox)
        A.AdvButton(save)
        A.Check(autoJoinCheck)
        A.Check(officerCheck)
        A.Input(joinYear)
        A.Input(joinMonth)
        A.Input(joinDay)
        A.AdvButton(setDate)
        A.AdvButton(setOfficer)
    end
    return panel
end

function Advanced:RefreshRank()
    if not rankText or not selectedName then return end
    local history = GM:GetRankHistory(GM:GetDB(), selectedName)
    local lines = { "晋升/降级历史：" }
    local MAX = 10
    for i = 1, math.min(#history, MAX) do
        local h = history[i]
        tinsert(lines, format("%s  %s（等级索引 %s）", h.date or "", h.rank or "未知", tostring(h.rankIndex or "?")))
    end
    if #history == 0 then
        tinsert(lines, "暂无历史记录")
    elseif #history > MAX then
        tinsert(lines, format("... 共 %d 条，其余请查看完整日志", #history))
    end
    rankText:SetText(table.concat(lines, "\n"))
end

function Advanced:Open(tab)
    if not window then self:Build() end
    window:Show()
    local db = GM:GetDB()
    if autoJoinCheck then
        autoJoinCheck:SetChecked(db and db.config.autoWriteJoinDate or false)
        officerCheck:SetChecked(db and db.config.joinDateDestination == "officer" or false)
    end
    if tab == "log" then self:RefreshLog() end
    if tab == "backup" then self:RefreshBackups() end
end

function Advanced:Build()
    window = CreateFrame("Frame", "GuildManagerAdvancedFrame", UIParent)
    window:SetSize(740, 520)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    Backdrop(window)
    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -8)
    title:SetText("公会管家 · GRM 风格高级管理")
    local close = Button(window, "关闭", 70, function() window:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -6)
    local tabs = {
        { key = "member", text = "成员资料" },
        { key = "log", text = "完整日志" },
        { key = "backup", text = "备份恢复" },
    }
    local panels = {}
    for i, t in ipairs(tabs) do
        local b = Button(window, t.text, 100, function()
            for key, p in pairs(panels) do p:Hide() end
            panels[t.key]:Show()
            if t.key == "log" then self:RefreshLog() elseif t.key == "backup" then self:RefreshBackups() end
        end)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 108, -36)
        local A = GM.Aurora
        if A then A.AdvButton(b) end
    end
    local content = CreateFrame("Frame", nil, window)
    content:SetPoint("TOPLEFT", 8, -66)
    content:SetPoint("BOTTOMRIGHT", -8, 8)
    panels.member = BuildMemberPanel(content)
    panels.log = BuildLogPanel(content)
    panels.backup = BuildBackupPanel(content)
    panels.member:Show(); panels.log:Hide(); panels.backup:Hide()

    -- Aurora 皮肤
    local A = GM.Aurora
    if A then
        A.Window(window)
        A.AdvButton(close)
    end
end

SLASH_GUILDMANAGERADVANCED1 = "/gmgradvanced"
SlashCmdList["GUILDMANAGERADVANCED"] = function(msg)
    Advanced:Open(strlower(strtrim(msg or "")))
end
