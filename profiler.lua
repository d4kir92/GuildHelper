local _, GuildHelper = ...
if GuildHelper.LoadMark then GuildHelper.LoadMark("code start") end
GuildHelper:SetupProfiler({
    title = "GuildHelper",
    prefix = "GH",
    command = "/ghprofile",
    db = function()
        GHTAB = GHTAB or {}

        return GHTAB
    end,
    stateFlags = function(flags)
        local window = GuildHelper.Window
        if window ~= nil and window.frame ~= nil and window.frame:IsShown() then tinsert(flags, 1, "GH:" .. tostring(window.current or "?")) end
        if IsInGuild ~= nil and not IsInGuild() then tinsert(flags, "noguild") end
    end,
    skipTables = {"RecipeSkills", "LANGUAGES", "LANGUAGECODES"},
})

GuildHelper:AddSlash("ghprofile", function(args) GuildHelper:ProfilerCommand(args) end)
