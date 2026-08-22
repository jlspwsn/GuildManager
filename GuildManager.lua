--------------------------------------------------------------------
-- 公会管家 GuildManager  (适配 WoW 7.3.5 / Legion)
--
-- 功能：
--   1. 小号档案：把同一个人拥有的多个角色绑定到同一"玩家档案"
--   2. 统一备注：设置一次备注，一键同步到档案内所有角色的官方备注
--   3. 自动加入时间：检测到新成员时自动记录加入时间
--   4. 公会统计：真人数量 / 职业分布 / 等级分布 / 小号规模
--------------------------------------------------------------------

local addonName, NS = ...
local GM = {}

GuildManager = GM
GM.version = "1.1.0"

-- 数据（SavedVariables 持久化）
GuildManagerDB = GuildManagerDB or {}
GuildManagerDB.profiles = GuildManagerDB.profiles or {}

-- 事件框架
local eventFrame = CreateFrame("Frame", "GuildManagerEventFrame")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
eventFrame:RegisterEvent("GUILD_MEMBERSHIP_UPDATE")
eventFrame:RegisterEvent("PLAYER_GUILD_UPDATE")

eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        GM:OnEnterWorld()
    elseif event == "GUILD_ROSTER_UPDATE" then
        GM:OnRosterUpdate()
    elseif event == "GUILD_MEMBERSHIP_UPDATE" or event == "PLAYER_GUILD_UPDATE" then
        GM:OnGuildChanged()
    end
end)

-- 聊天输出（带颜色前缀）
function GM:Print(msg)
    print("|cffffd100[公会管家]|r " .. tostring(msg))
end

-- ============ 命名空间与数据 ============

-- 命名空间 key：服务器-公会，确保不同服务器/公会的存档互不干扰
function GM:GetNamespaceKey()
    local guild = GetGuildInfo("player")
    if not guild then return nil end
    local realm = GetNormalizedRealmName()
    if not realm or realm == "" then
        realm = GetRealmName()
    end
    return format("%s-%s", realm, guild)
end

function GM:GetDB(key)
    key = key or self:GetNamespaceKey()
    if not key then return nil end
    local db = GuildManagerDB.profiles[key]
    if not db then
        db = {}
        GuildManagerDB.profiles[key] = db
    end
    if not db.joined then db.joined = {} end
    if not db.persona then db.persona = {} end
    if not db.config then db.config = {} end
    if not db.log then db.log = {} end
    if not db.rankHistory then db.rankHistory = {} end
    if not db.customNote then db.customNote = {} end
    if db.config.autoWriteJoinDate == nil then db.config.autoWriteJoinDate = false end
    if not db.config.joinDateDestination then db.config.joinDateDestination = "public" end
    return db
end

-- ============ 权限 ============

-- 是否有权修改成员官方备注（会长 / 官员）
function GM:CanEditNotes()
    if IsGuildLeader and IsGuildLeader() then return true end
    if IsGuildOfficer and IsGuildOfficer() then return true end
    local _, _, rankIndex = GetGuildInfo("player")
    if rankIndex then
        return rankIndex <= 1
    end
    return false
end

-- ============ 命令 ============

SLASH_GUILDMANAGER1 = "/gmgr"
SLASH_GUILDMANAGER2 = "/guildmanager"
SLASH_GUILDMANAGER3 = "/gmga"

SlashCmdList["GUILDMANAGER"] = function(msg)
    msg = strlower(strtrim(msg or ""))
    if msg == "advanced" or msg == "adv" then
        if GM.AdvancedUI then GM.AdvancedUI:Open("member") end
        return
    end
    if msg == "help" then
        GM:Print("命令：/gmgr 打开/关闭窗口 | /gmgr sync 同步当前选中档案备注 | /gmgr reset 重置存档")
    elseif msg == "sync" then
        if GM.UI and GM.UI.SyncSelected then
            GM.UI:SyncSelected()
        end
    elseif msg == "reset" then
        StaticPopup_Show("GM_RESET_CONFIRM")
    elseif msg == "debug" then
        GM:Debug()
    else
        if GM.UI then
            GM.UI:Toggle()
        end
    end
end

StaticPopupDialogs["GM_RESET_CONFIRM"] = {
    text = "确定要删除本服务器/本公会的全部公会管家存档吗？此操作不可恢复！",
    button1 = "删除",
    button2 = "取消",
    OnAccept = function()
        local key = GM:GetNamespaceKey()
        if key and GuildManagerDB.profiles then
            GuildManagerDB.profiles[key] = nil
            GM:Print("存档已删除。")
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

-- ============ 加载 ============

local loaded = false
local function OnPlayerLogin()
    if loaded then return end
    loaded = true
    -- UI 在首次使用时创建（懒加载），这里只保证事件就绪
    if IsInGuild() then
        GM:RequestRoster()
    end
    -- 保险轮询：名单为空时每 20 秒主动请求一次（GRM 同款策略：GuildRoster() 可重复调用）
    C_Timer.NewTicker(20, function()
        if IsInGuild() and (not GM.lastRoster or #GM.lastRoster == 0) then
            GM:RequestRoster()
        end
    end)
end

-- PLAYER_LOGIN 之后注册 UI
local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_LOGIN")
loginFrame:SetScript("OnEvent", function()
    OnPlayerLogin()
end)
