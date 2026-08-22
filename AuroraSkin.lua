--------------------------------------------------------------------
-- AuroraSkin.lua - 公会管家 Aurora 皮肤适配
-- 检测 Aurora 皮肤插件，提供统一的皮肤函数，供 ui.lua/advanced.lua 调用
--------------------------------------------------------------------
local GM = GuildManager

-- 获取 Aurora 的 F 函数表
local function GetAuroraF()
    local A = _G.Aurora
    if A and A[1] and type(A[1].Reskin) == "function" then
        return A[1], A[2]  -- F, C
    end
    return nil
end

-- 用 pcall 包裹皮肤函数，单个控件皮肤失败不影响其他控件
local function Safe(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then
            GM:Print("Aurora 皮肤错误: " .. tostring(err))
        end
    end
end

-- 注册皮肤：如果 Aurora 已加载，构造皮肤函数表
local F, C = GetAuroraF()
if not F then
    GM.Aurora = nil
    GM:Print("公会管家：未检测到 Aurora 皮肤插件，界面保持默认样式。")
    return
end

-- 向 Aurora 注册（确保 Aurora 的配置/颜色已完全初始化）
-- 使用 Aurora 的 F.AddPlugin 机制，它在 Aurora 加载完成后执行
-- 注意：Aurora NDui MOD 有多个模块，ADDON_LOADED 会触发多次，
-- 用 initialized 标记防止重复构造 GM.Aurora 和重复打印
local initialized = false
local function Init()
    if initialized then return end
    initialized = true
    GM.Aurora = {
        -- 窗口/面板背景
        Panel = Safe(function(f)
            F.CreateBD(f)
            F.CreateSD(f)
        end),
        -- 按钮（CreateButton 风格）
        Button = Safe(function(f)
            F.Reskin(f)
        end),
        -- 关闭按钮
        Close = Safe(function(f)
            F.ReskinClose(f)
        end),
        -- 输入框（无名字版，手动隐藏所有纹理）
        Input = Safe(function(f)
            f:SetBackdrop(nil)
            for i = 1, f:GetNumRegions() do
                local region = select(i, f:GetRegions())
                if region and region:GetObjectType() == "Texture" then
                    region:Hide()
                end
            end
            local lvl = f:GetFrameLevel()
            local bd = CreateFrame("Frame", nil, f)
            bd:SetPoint("TOPLEFT", -2, 0)
            bd:SetPoint("BOTTOMRIGHT")
            bd:SetFrameLevel(lvl == 0 and 1 or lvl - 1)
            F.CreateBD(bd, 0)
            F.CreateSD(bd)
            local tex = F.CreateGradient(f)
            tex:SetPoint("TOPLEFT", bd, 1, -1)
            tex:SetPoint("BOTTOMRIGHT", bd, -1, 1)
        end),
        -- 复选框
        Check = Safe(function(f)
            F.ReskinCheck(f)
        end),
        -- 页签
        Tab = Safe(function(f)
            f:DisableDrawLayer("BACKGROUND")
            if f.GetBackdrop then f:SetBackdrop(nil) end
            local lvl = f:GetFrameLevel()
            local bg = CreateFrame("Frame", nil, f)
            bg:SetPoint("TOPLEFT", 8, -3)
            bg:SetPoint("BOTTOMRIGHT", -8, 0)
            bg:SetFrameLevel(lvl == 0 and 1 or lvl - 1)
            F.CreateBD(bg)
            F.CreateSD(bg)
            f:SetHighlightTexture(C.media.backdrop)
            local hl = f:GetHighlightTexture()
            if hl then
                hl:SetPoint("TOPLEFT", 9, -4)
                hl:SetPoint("BOTTOMRIGHT", -9, 1)
                hl:SetVertexColor(C.r, C.g, C.b, 0.25)
            end
        end),
        -- 下拉菜单
        DropDown = Safe(function(f)
            F.ReskinDropDown(f)
        end),
        -- 滚动条
        Scroll = Safe(function(f)
            F.ReskinScroll(f)
        end),
        -- 统计卡片背景
        Card = Safe(function(f)
            F.CreateBD(f)
            F.CreateSD(f)
        end),
        -- 高级面板：整窗
        Window = Safe(function(f)
            F.CreateBD(f)
            F.CreateSD(f)
        end),
        -- 高级面板按钮 (UIPanelButtonTemplate)
        AdvButton = Safe(function(f)
            F.Reskin(f)
        end),
    }
    GM:Print("公会管家：已检测到 Aurora 皮肤插件，已启用皮肤。")
end

if type(F.AddPlugin) == "function" then
    F.AddPlugin(Init)
else
    Init()
end