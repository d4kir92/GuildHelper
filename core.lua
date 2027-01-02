local _, GuildHelper = ...
function GuildHelper:GetConfig(key, value)
    GHTABPC = GHTABPC or {}
    if GHTABPC[key] == nil then GHTABPC[key] = value end

    return GHTABPC[key]
end

function GuildHelper:SetConfig(key, value)
    GHTABPC = GHTABPC or {}
    GHTABPC[key] = value
end

GuildHelper.LANGUAGECODES = {"enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "plPL", "ptBR", "ruRU", "trTR", "ukUA", "zhCN", "zhTW"}
function GuildHelper:GetLanguage()
    local lang = GHTABPC and GHTABPC.LANGUAGE
    if lang and lang ~= "auto" then return lang end

    return GetLocale()
end

function GuildHelper:SetLanguage(value)
    GuildHelper:SetConfig("LANGUAGE", value)
    GuildHelper.Theme:RefreshTexts()
    GuildHelper.Theme:Refresh()
    if GuildHelper.Settings and GuildHelper.Settings.whatsNew and GuildHelper.Settings.whatsNew.RefreshLanguage then
        GuildHelper.Settings.whatsNew:RefreshLanguage()
    end
end

local baseTrans = GuildHelper.Trans
function GuildHelper:Trans(key, lang, ...)
    return baseTrans(self, key, lang or GuildHelper:GetLanguage(), ...)
end

function GuildHelper:ToggleWindow()
    GuildHelper.Window:Toggle()
end

function GuildHelper:ToggleSettings()
    local window = GuildHelper.Window
    if window.frame == nil then return end
    if window.frame:IsShown() and window.current == "settings" then
        window.frame:Hide()
        return
    end

    window.frame:Show()
    window:SelectPage("settings")
end

function GuildHelper:GetMinimapTooltip(icon)
    return {{format("|T%s:16:16:0:0|t GuildHelper", icon), "v" .. (GuildHelper:GetVersion() or "")}, {GuildHelper:Trans("LID_LEFTCLICK"), GuildHelper:Trans("LID_OPENWINDOW")}, {GuildHelper:Trans("LID_RIGHTCLICK"), GuildHelper:Trans("LID_OPENSETTINGS")}, {GuildHelper:Trans("LID_SHIFTRIGHTCLICK"), GuildHelper:Trans("LID_HIDEMINIMAPBUTTON")}}
end

function GuildHelper:SetMinimapVisible(visible)
    GuildHelper:SetConfig("MMBTN", visible)
    if visible then
        GuildHelper:ShowMMBtn("GuildHelper")
    else
        GuildHelper:HideMMBtn("GuildHelper")
    end

    if GuildHelper.Settings then GuildHelper.Settings:Update() end
end

function GuildHelper:ApplyWindowKey()
    if InCombatLockdown() then
        GuildHelper.keyButton:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end

    GuildHelper.keyButton:UnregisterEvent("PLAYER_REGEN_ENABLED")
    ClearOverrideBindings(GuildHelper.keyButton)
    local key = GuildHelper:GetConfig("WINDOWKEY", "SHIFT-J")
    if key ~= "" then SetOverrideBindingClick(GuildHelper.keyButton, false, key, "GuildHelperKeyButton", "LeftButton") end
end

function GuildHelper:InitWindowKey()
    self.keyButton = CreateFrame("Button", "GuildHelperKeyButton", UIParent)
    self.keyButton:RegisterForClicks("AnyUp")
    self.keyButton:SetScript("OnClick", function() GuildHelper:ToggleWindow() end)
    self.keyButton:SetScript("OnEvent", function() GuildHelper:ApplyWindowKey() end)
    self:ApplyWindowKey()
end

function GuildHelper:InitMinimapButton()
    local icon = GuildHelper:GetAddonIcon()
    GuildHelper:GetConfig("MMBTN", true)
    local params = {
        ["name"] = "GuildHelper",
        ["icon"] = icon,
        ["dbtab"] = GHTABPC,
        ["vTT"] = GuildHelper:GetMinimapTooltip(icon),
        ["funcL"] = function() GuildHelper:ToggleWindow() end,
        ["funcR"] = function() GuildHelper:ToggleSettings() end,
        ["funcSR"] = function()
            GuildHelper:SetMinimapVisible(false)
        end,
        ["dbkey"] = "MMBTN"
    }

    GuildHelper:CreateMinimapButton(params)
    GuildHelper.Theme:OnRefresh(function() params.vTT = GuildHelper:GetMinimapTooltip(icon) end)
end

GuildHelper.VIEWRANKS = {
    {value = "", label = "LID_VIEWREAL"},
    {value = "leader", label = "LID_RANKLEADER"},
    {value = "officer", label = "LID_RANKOFFICER"},
    {value = "member", label = "LID_RANKMEMBER"}
}

function GuildHelper:IsDeveloper()
    return self.FeedbackShare ~= nil and self.FeedbackShare:IsDeveloper()
end

function GuildHelper:GetViewRank()
    if self.viewRank and self:IsDeveloper() then return self.viewRank end

    return nil
end

function GuildHelper:SetViewRank(rank)
    self.viewRank = rank ~= "" and rank or nil
    local window = self.Window
    if window and window.UpdateViewBar then window:UpdateViewBar() end
    if window and window.LayoutNav and window.frame then window:LayoutNav() end
    if window and window.frame and window.frame:IsShown() and window.current then window:SelectPage(window.current) end
end

function GuildHelper:IsGuildLeader()
    local view = self:GetViewRank()
    if view then return view == "leader" end
    if not IsInGuild() then return false end
    if IsGuildLeader then return IsGuildLeader() == true end
    local leader = self.Events and self.Events:GetLeader()

    return leader ~= nil and self.Groups:IsSelfName(leader)
end

function GuildHelper:IsGuildOfficer()
    local view = self:GetViewRank()
    if view then return view ~= "member" end
    if not IsInGuild() then return false end
    if self:IsGuildLeader() then return true end
    local _, _, rank = GetGuildInfo("player")
    if type(rank) ~= "number" or not self.Bridge then return false end

    return rank <= self.Bridge:GetOfficerRank()
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event)
    self:UnregisterEvent(event)
    GHTAB = GHTAB or {}
    GHTABPC = GHTABPC or {}
    if GuildHelper.Notifications and GuildHelper.Notifications.MigrateDefaults then
        GuildHelper.Notifications:MigrateDefaults()
    end
    GuildHelper:SetVersion()
    if GuildHelper.SetMinVersion and GuildHelper.Sync and GuildHelper.Sync.MIN_SYNC_MAJOR then
        GuildHelper:SetMinVersion(tostring(GuildHelper.Sync.MIN_SYNC_MAJOR) .. ".0.0", "SYNC")
    end
    GuildHelper.Window:Create()
    GuildHelper.Sync:Init()
    GuildHelper.Members:Init()
    GuildHelper.Layer:Init()
    GuildHelper:InitMinimapButton()
    GuildHelper:InitWindowKey()
    GuildHelper:AddSlash("guildhelper", GuildHelper.ToggleWindow)
    GuildHelper:AddSlash("guhe", GuildHelper.ToggleWindow)
    GuildHelper:AddSlash("gh", GuildHelper.ToggleWindow)
    GuildHelper:AddSlash("ghtestlead", function()
        if not GuildHelper:IsDeveloper() then
            GuildHelper.viewRank = nil
            return
        end
        GuildHelper:SetViewRank(GuildHelper.viewRank ~= "leader" and "leader" or nil)
        print("[GuildHelper]", GuildHelper.viewRank and "Testmodus Gildenleiter an" or "Testmodus Gildenleiter aus")
    end)
end)
