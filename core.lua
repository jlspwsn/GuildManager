--------------------------------------------------------------------
-- 公会管家 - 核心逻辑 v2
-- 变化检测与日志 / 加入时间 / 晋升降级历史 / 自定义备注 /
-- 档案管理 / 备注同步 / 备份恢复 / 统计
--------------------------------------------------------------------
local GM = GuildManager

-- ============ 工具 ============

function GM:CleanName(name)
    if not name then return nil end
    local clean = strmatch(name, "^([^%-]+)")
    return clean or name
end

-- 判断角色名是否包含中文字符（用于粗略区分外国/中国玩家）
-- UTF-8 汉字首字节为 \xE4-\xE9，后跟两个 \x80-\xBF 连续字节
function GM:IsChineseName(name)
    if not name then return false end
    return strfind(name, "[\228-\233][\128-\191][\128-\191]") ~= nil
end

-- 深拷贝（用于备份）
local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local copy = {}
    for k, v in pairs(t) do
        copy[DeepCopy(k)] = DeepCopy(v)
    end
    return copy
end
GM.DeepCopy = DeepCopy

-- 日志类型定义
GM.LOG_TYPES = {
    join     = { label = "加入",    r = 0.4, g = 1.0, b = 0.4 },
    leave    = { label = "离开",    r = 1.0, g = 0.4, b = 0.4 },
    promote  = { label = "晋升",    r = 1.0, g = 0.82,b = 0.2 },
    demote   = { label = "降级",    r = 1.0, g = 0.6, b = 0.3 },
    levelup  = { label = "升级",    r = 0.4, g = 0.7, b = 1.0 },
    note     = { label = "公共备注",r = 0.6, g = 0.6, b = 0.55 },
    onote    = { label = "官员备注",r = 0.8, g = 0.5, b = 1.0 },
    cnote    = { label = "自定义备注",r=0.4,g=1.0, b=0.9 },
    joindate = { label = "入会日期",r = 1.0, g = 0.9, b = 0.5 },
    system   = { label = "系统",    r = 0.7, g = 0.7, b = 0.7 },
}

-- 收集 roster 中出现的职业（用于筛选下拉）：按 classFile 去重并归一大小写
function GM:GetClassFilterList()
    local seen = {}
    local list = { { "全部职业", "ALL" } }
    if self.lastRoster then
        for _, m in pairs(self.lastRoster) do
            local cf = m.classFile
            if cf then
                local key = strlower(cf)
                if not seen[key] then
                    seen[key] = true
                    tinsert(list, { m.class or cf, cf })
                end
            end
        end
    end
    return list
end

-- 成员快照字段（用于检测变化）
local SNAPSHOT_KEYS = { "level", "rankIndex", "rank", "note", "officerNote" }

local function MakeSnapshot(m)
    if not m then return nil end
    local s = {}
    for _, k in ipairs(SNAPSHOT_KEYS) do s[k] = m[k] end
    return s
end

-- ============ 名单缓存 ============

function GM:BuildRoster()
    local roster = {}
    for i = 1, GetNumGuildMembers() do
        -- 7.3.5 GetGuildRosterInfo 签名（对照 GRM 源码验证）：
        -- name, rank, rankIndex, level, class, zone, note, officerNote,
        -- online, status, classFile, achievementPoints, ...（没有 connectedRealm）
        local name, rank, rankIndex, level, class, zone, note, officerNote,
              online, status, classFile = GetGuildRosterInfo(i)
        if name then
            -- tinsert 紧凑存储，避免空槽位产生 nil 空洞
            tinsert(roster, {
                index      = i,
                name       = name,
                clean      = self:CleanName(name),
                rank       = rank,
                rankIndex  = rankIndex,
                level      = level,
                class      = class,
                classFile  = classFile,
                zone       = zone,
                note       = note,
                officerNote = officerNote,
                -- online 在 7.3.5 可能是 1/0 数字（status 是第 10 个：0=活跃 1=离开 2=忙碌），
                -- Lua 中 0 为真，必须归一化为布尔，否则离线判断全错
                online     = online == true or online == 1,
                away       = status == 1,
            })
        end
    end
    return roster
end

-- ============ 日志 ============

function GM:AddLog(db, logType, text)
    if not db then return end
    db.log = db.log or {}
    local id = (db.logMaxId or 0) + 1
    db.logMaxId = id
    tinsert(db.log, {
        id   = id,
        t    = time(),
        date = date("%Y-%m-%d %H:%M"),
        type = logType,
        text = text,
    })
    -- 上限 1000 条
    while #db.log > 1000 do
        tremove(db.log, 1)
    end
end

-- ============ 变化检测（含新成员、晋升/降级、升级、备注变化、离开）============

function GM:CheckChanges(roster, db)
    local now = time()
    local nowStr = date("%Y-%m-%d %H:%M")
    local newOnes = {}
    local firstRun = not next(db.joined)
    if firstRun then db.firstRunAt = nowStr end

    if not db.lastSeen then db.lastSeen = {} end
    local lastSeenEmpty = not next(db.lastSeen)
    local seen = {}

    for _, m in pairs(roster) do
        if m.clean then
            seen[m.clean] = true
            local snap = db.lastSeen[m.clean]

            if not snap then
                -- 新成员（或首次运行 / 旧版升级）
                if not db.joined[m.clean] then
                    db.joined[m.clean] = {
                        date = nowStr,
                        t = firstRun and 0 or now,
                        first = firstRun,
                    }
                    tinsert(newOnes, m.clean)
                end
                -- 非首次运行 且 非旧版升级（lastSeen 非空）→ 写加入日志
                if not firstRun and not lastSeenEmpty then
                    self:AddLog(db, "join", format("|cff69ccf0%s|r 加入了公会", m.clean))
                    -- 若开启自动写入，把加入日期写进官方备注
                    self:AutoWriteJoinDate(db, m.clean, nowStr:sub(1, 10))
                end
                -- 初始化 rank 历史
                self:RecordRankHistory(db, m.clean, m.rank, m.rankIndex, now, nowStr)
                db.lastSeen[m.clean] = MakeSnapshot(m)

            else
                -- 检测 rank 变化（晋升/降级）
                if snap.rankIndex ~= m.rankIndex then
                    local oldRank = snap.rank or "未知"
                    local newRank = m.rank or "未知"
                    if (m.rankIndex or 99) < (snap.rankIndex or 99) then
                        self:AddLog(db, "promote", format("|cff69ccf0%s|r 晋升：%s → %s", m.clean, oldRank, newRank))
                    else
                        self:AddLog(db, "demote", format("|cff69ccf0%s|r 降级：%s → %s", m.clean, oldRank, newRank))
                    end
                    self:RecordRankHistory(db, m.clean, m.rank, m.rankIndex, now, nowStr)
                end
                -- 检测等级变化
                if snap.level ~= m.level then
                    self:AddLog(db, "levelup", format("|cff69ccf0%s|r 升到 %d 级", m.clean, m.level or 0))
                end
                -- 检测公共备注变化
                if snap.note ~= m.note then
                    self:AddLog(db, "note", format("|cff69ccf0%s|r 的公共备注：\"%s\" → \"%s\"", m.clean, snap.note or "", m.note or ""))
                end
                -- 检测官员备注变化
                if snap.officerNote ~= m.officerNote then
                    self:AddLog(db, "onote", format("|cff69ccf0%s|r 的官员备注已修改", m.clean))
                end
                -- 更新快照
                db.lastSeen[m.clean] = MakeSnapshot(m)
            end
        end
    end

    -- 检测离开的成员
    for name, snap in pairs(db.lastSeen) do
        if not seen[name] then
            self:AddLog(db, "leave", format("|cff69ccf0%s|r 离开了公会", name))
            db.lastSeen[name] = nil
            -- 保留 joined/persona 数据供日后参考
        end
    end

    return newOnes, firstRun
end

-- 保留旧名称兼容（现有测试用）
GM.CheckNewMembers = GM.CheckChanges

-- ============ 晋升/降级历史 ============

function GM:RecordRankHistory(db, name, rank, rankIndex, t, dateStr)
    if not db or not name then return end
    db.rankHistory = db.rankHistory or {}
    local h = db.rankHistory[name] or {}
    tinsert(h, { rank = rank, rankIndex = rankIndex, t = t or time(), date = dateStr or date("%Y-%m-%d %H:%M") })
    db.rankHistory[name] = h
end

function GM:GetRankHistory(db, name)
    if not db or not db.rankHistory then return {} end
    return db.rankHistory[name] or {}
end

-- ============ 事件处理 ============

function GM:OnEnterWorld()
    self:RequestRoster()
end

function GM:OnGuildChanged()
    self:RequestRoster()
    if self.UI then self.UI:UpdateAll() end
end

-- 自动把加入日期写入公会官方备注，格式与 GRM 7.3.5 一致。
function GM:AutoWriteJoinDate(db, name, dateStr)
    if not db or not db.config or not db.config.autoWriteJoinDate then return false end
    if not self:CanEditNotes() then return false end
    local index = self:FindRosterIndex(name)
    if not index then return false end
    local note = "Joined: " .. dateStr
    if db.config.joinDateDestination == "officer" then
        GuildRosterSetOfficerNote(index, note)
    else
        GuildRosterSetPublicNote(index, note)
    end
    return true
end

function GM:RequestRoster()
    if InCombatLockdown() then
        C_Timer.After(2, function() self:RequestRoster() end)
        return
    end
    if GetGuildInfo("player") then
        GuildRoster()
    end
end

function GM:OnRosterUpdate()
    local db = self:GetDB()
    if not db then
        if self.UI then self.UI:UpdateAll() end
        return
    end
    -- 名单请求发出后，数据未就绪时也会触发 GUILD_ROSTER_UPDATE。
    -- 用 _scanPending 防止重复扫描；若扫描时数据仍未就绪则延迟重试，
    -- 避免"首次事件被节流吞掉、lastRoster 永远为空"导致统计/列表空白。
    if self._scanPending then return end
    self._scanPending = true
    C_Timer.After(1, function()
        self._scanPending = false
        if not GetGuildInfo("player") then
            -- 公会信息还没就绪（登录初期常见），延迟重试而不是放弃
            C_Timer.After(2, function() self:OnRosterUpdate() end)
            return
        end
        local roster = self:BuildRoster()
        if not roster or #roster == 0 then
            C_Timer.After(2, function() self:OnRosterUpdate() end)
            return
        end
        local newOnes, firstRun = self:CheckChanges(roster, db)
        self.lastRoster = roster
        -- 记录在线成员的最后在线时间（离线成员保留历史记录），用于详情面板"上次上线"
        -- 注意：db.lastSeen 是角色状态快照（存 rank/level/note 表），不能复用，
        -- 必须用独立的 db.lastOnline 存时间戳
        if db.lastOnline == nil then db.lastOnline = {} end
        for _, m in ipairs(roster) do
            if m.online then
                db.lastOnline[m.clean] = time()
            end
        end
        if #newOnes > 0 then
            if firstRun then
                self:Print(format("首次运行：已记录 %d 名成员作为基准名单，今后新成员将自动记录加入时间。", #roster))
            else
                for _, m in ipairs(newOnes) do
                    local rec = db.joined[m]
                    self:Print(format("发现新成员 |cff69ccf0%s|r，加入时间已记录：|cffffd100%s|r", m, rec and rec.date or ""))
                end
            end
        end
        if self.UI then self.UI:UpdateAll() end
    end)
end

-- ============ 诊断（/gmgr debug）============

function GM:Debug()
    local g = GetGuildInfo("player")
    local num = GetNumGuildMembers()
    self:Print("--- 诊断信息 ---")
    self:Print(string.format("GetGuildInfo(player): %s | 成员数(实时): %d", tostring(g), num or 0))
    self:Print(string.format("lastRoster: %s", tostring(self.lastRoster)))
    if self.lastRoster then
        self:Print(string.format("lastRoster 数量: %d", #self.lastRoster))
        local m = self.lastRoster[1]
        if m then
            self:Print(string.format("首个成员: %s 职业=%s 等级=%s 在线=%s",
                tostring(m.clean), tostring(m.classFile), tostring(m.level), tostring(m.online)))
        end
    end
    local s = self:GetStats()
    self:Print(string.format("GetStats: 角色=%d 真人=%d 在线=%d 未分组=%d",
        s.totalChars, s.totalPersona, s.online, s.unassigned))
    if num and num > 0 and (not self.lastRoster or #self.lastRoster == 0) then
        self:Print("提示: 名单接口有数据但 lastRoster 为空，正在重新请求名单…")
        self:RequestRoster()
    end
end

-- ============ 成员查找 ============

function GM:GetRosterEntry(cleanName)
    local roster = self.lastRoster
    if not roster then return nil end
    for _, m in pairs(roster) do
        if m.clean == cleanName then return m end
    end
    return nil
end

function GM:FindRosterIndex(cleanName)
    for i = 1, GetNumGuildMembers() do
        local name = GetGuildRosterInfo(i)
        if name and self:CleanName(name) == cleanName then
            return i
        end
    end
    return nil
end

-- ============ 会阶（公会职位）调整 ============

-- 获取公会全部职位名，下标从 0 开始（0 = 会长）
function GM:GetRankNames()
    local names = {}
    if GuildControlGetNumRanks then
        local n = GuildControlGetNumRanks()
        for i = 0, n - 1 do
            names[i] = GuildControlGetRankName(i)
        end
    end
    if next(names) then return names end
    -- 回退：从当前名单收集职位名
    if self.lastRoster then
        for _, m in ipairs(self.lastRoster) do
            if m.rank and m.rankIndex ~= nil then
                names[m.rankIndex] = m.rank
            end
        end
    end
    return names
end

-- 将成员会阶调整为 targetRankIndex（通过逐级晋升/降级到达目标等级）
-- ============ 档案（小号分组）管理 ============

function GM:GetPersonaOfChar(db, charName)
    if not db or not db.persona then return nil end
    for _, p in pairs(db.persona) do
        if p.main == charName then return p end
        if p.alts and p.alts[charName] then return p end
    end
    return nil
end

function GM:GetPersonaCount(p)
    if not p then return 0 end
    local n = 1
    if p.alts then
        for _ in pairs(p.alts) do n = n + 1 end
    end
    return n
end

function GM:AssignToPersona(db, charName, mainName)
    if not charName or not mainName then return nil end
    local old = self:GetPersonaOfChar(db, charName)
    if old then
        if old.alts then old.alts[charName] = nil end
        if self:GetPersonaCount(old) <= 1 then
            db.persona[old.main] = nil
        end
    end
    local p = db.persona[mainName]
    if not p then
        p = { main = mainName, note = "", alts = {} }
        db.persona[mainName] = p
    end
    if charName ~= mainName then
        p.alts[charName] = true
    end
    return p
end

function GM:RemoveFromPersona(db, mainName, charName)
    local p = db.persona[mainName]
    if not p then return end
    if p.alts then p.alts[charName] = nil end
    if self:GetPersonaCount(p) <= 1 then
        db.persona[mainName] = nil
    end
end

function GM:DeletePersona(db, mainName)
    if db.persona then db.persona[mainName] = nil end
end

function GM:SetAsMain(db, charName)
    local p = self:GetPersonaOfChar(db, charName)
    if not p or p.main == charName then return nil end
    local oldMain = p.main
    db.persona[oldMain] = nil
    p.alts[charName] = nil
    p.alts[oldMain] = true
    p.main = charName
    db.persona[charName] = p
    return p
end

-- ============ 官方备注 ============

function GM:SyncPersonaNote(db, mainName, note)
    local p = db.persona[mainName]
    if not p then return 0 end
    p.note = note or ""
    if not self:CanEditNotes() then return -1 end
    local targets = { [p.main] = true }
    if p.alts then
        for alt in pairs(p.alts) do targets[alt] = true end
    end
    local count = 0
    for i = 1, GetNumGuildMembers() do
        local name = GetGuildRosterInfo(i)
        if name then
            local clean = self:CleanName(name)
            if targets[clean] then
                GuildRosterSetPublicNote(i, note or "")
                count = count + 1
            end
        end
    end
    return count
end

function GM:SetMemberNote(cleanName, note)
    if not self:CanEditNotes() then return false end
    local index = self:FindRosterIndex(cleanName)
    if index then
        GuildRosterSetPublicNote(index, note)
        return true
    end
    return false
end

-- ============ 自定义备注 ============

function GM:SetCustomNote(db, name, note)
    if not db or not name then return end
    db.customNote = db.customNote or {}
    local old = db.customNote[name]
    local oldNote = old and old.note or ""
    note = strtrim(note or "")
    if note == "" then
        if old then
            db.customNote[name] = nil
            self:AddLog(db, "cnote", format("清除了 |cff69ccf0%s|r 的自定义备注", name))
        end
    else
        db.customNote[name] = {
            note = note,
            setBy = UnitName("player"),
            setAt = time(),
            setAtStr = date("%Y-%m-%d %H:%M"),
        }
        self:AddLog(db, "cnote", format("|cff69ccf0%s|r 的自定义备注：\"%s\" → \"%s\"", name, oldNote, note))
    end
end

function GM:GetCustomNote(db, name)
    if not db or not db.customNote then return nil end
    return db.customNote[name]
end

-- ============ 设置入会日期（写入官方备注）============

function GM:SetJoinDate(db, name, year, month, day, dest)
    if not db or not name then return false end
    year = tonumber(year) or 0
    month = tonumber(month) or 0
    day = tonumber(day) or 0
    if year < 2000 or month < 1 or month > 12 or day < 1 or day > 31 then
        return false
    end
    local dateStr = format("Joined: %04d-%02d-%02d", year, month, day)
    -- 写入官方备注
    local wroteToNote = false
    if self:CanEditNotes() then
        local index = self:FindRosterIndex(name)
        if index then
            if dest == "officer" then
                GuildRosterSetOfficerNote(index, dateStr)
            else
                GuildRosterSetPublicNote(index, dateStr)
            end
            wroteToNote = true
        end
    end
    -- 本地记录
    db.joined[name] = { date = dateStr, t = time(), manual = true }
    self:AddLog(db, "joindate", format("|cff69ccf0%s|r 的入会日期已设置为 %04d-%02d-%02d", name, year, month, day))
    self:Print(format("已设置 %s 的入会日期为 %04d-%02d-%02d%s", name, year, month, day, wroteToNote and "（已写入官方备注）" or ""))
    return true
end

-- ============ 备份 / 恢复 ============

function GM:CreateBackup()
    local key = self:GetNamespaceKey()
    if not key then return false, "没有公会数据" end
    local db = self:GetDB(key)
    GuildManagerDB.backups = GuildManagerDB.backups or {}
    local list = GuildManagerDB.backups[key] or {}
    if #list >= 3 then
        return false, "最多保留 3 个备份点，请先删除旧备份"
    end
    tinsert(list, {
        id   = time(),
        date = date("%Y-%m-%d %H:%M"),
        data = DeepCopy(db),
    })
    GuildManagerDB.backups[key] = list
    self:Print("已创建备份点。")
    return true
end

function GM:GetBackupList()
    local key = self:GetNamespaceKey()
    if not key then return {} end
    GuildManagerDB.backups = GuildManagerDB.backups or {}
    return GuildManagerDB.backups[key] or {}
end

function GM:RemoveBackup(id)
    local key = self:GetNamespaceKey()
    if not key then return end
    GuildManagerDB.backups = GuildManagerDB.backups or {}
    local list = GuildManagerDB.backups[key] or {}
    for i, b in ipairs(list) do
        if b.id == id then
            tremove(list, i)
            self:Print("备份点已删除。")
            return
        end
    end
end

function GM:RestoreBackup(id)
    local key = self:GetNamespaceKey()
    if not key then return false end
    local list = GuildManagerDB.backups[key] or {}
    for _, b in ipairs(list) do
        if b.id == id then
            GuildManagerDB.profiles[key] = DeepCopy(b.data)
            self.lastRoster = nil
            self:Print("已从备份恢复数据。")
            if self.UI then self.UI:UpdateAll() end
            self:RequestRoster()
            return true
        end
    end
    return false
end

-- ============ 统计 ============

function GM:GetStats()
    local db = self:GetDB()
    local stats = {
        totalChars = 0,
        totalPersona = 0,
        online = 0,
        unassigned = 0,
        levelDist = {},
        classDist = {},
        personaSize = {},
        logCount = 0,
        customNoteCount = 0,
    }
    if not db or not self.lastRoster then return stats end

    local personaOf = {}
    local personaCount = {}
    for mainName, p in pairs(db.persona) do
        if p and p.main then personaOf[p.main] = p end
        personaCount[mainName] = self:GetPersonaCount(p)
        if p and p.alts then
            for alt in pairs(p.alts) do personaOf[alt] = p end
        end
    end
    for _, n in pairs(personaCount) do
        stats.personaSize[n] = (stats.personaSize[n] or 0) + 1
    end

    for _, m in pairs(self.lastRoster) do
        stats.totalChars = stats.totalChars + 1
        if m.online then stats.online = stats.online + 1 end
        -- level 可能是 nil 或字符串，统一转数字，避免 levelDist 键类型混乱导致渲染崩溃
        local lv = tonumber(m.level) or 0
        stats.levelDist[lv] = (stats.levelDist[lv] or 0) + 1
        local cf = m.classFile
        if not cf or cf == "" then cf = "UNKNOWN" end
        stats.classDist[cf] = (stats.classDist[cf] or 0) + 1
        if not personaOf[m.clean] then stats.unassigned = stats.unassigned + 1 end
    end

    for _ in pairs(db.persona) do stats.totalPersona = stats.totalPersona + 1 end
    if db.log then stats.logCount = #db.log end
    if db.customNote then
        for _ in pairs(db.customNote) do stats.customNoteCount = stats.customNoteCount + 1 end
    end
    return stats
end