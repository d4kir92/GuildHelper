local _, GuildHelper = ...
if GuildHelper.SetInstanceGroupPosEnabled == nil or GuildHelper.RegisterSharedSettings == nil or GuildHelper.IsInstancePositionAvailable == nil or not GuildHelper:IsInstancePositionAvailable() then return end
local KEY = "INSTANCEGROUPPOS"
function GuildHelper:IsInstanceGroupPosEnabled()
    return GuildHelper:GetConfig(KEY, true) ~= false
end

function GuildHelper:ApplyInstanceGroupPos()
    GuildHelper:SetInstanceGroupPosEnabled(GuildHelper:IsInstanceGroupPosEnabled())
end

GuildHelper:RegisterSharedSettings({
    keys = {KEY},
    getDB = function()
        GHTABPC = GHTABPC or {}

        return GHTABPC
    end,
    get = function() return GuildHelper:IsInstanceGroupPosEnabled() end,
    set = function(key, value) GuildHelper:SetConfig(key, value ~= false) end,
    onChange = function()
        GuildHelper:ApplyInstanceGroupPos()
        if GuildHelper.Settings and GuildHelper.Settings.UpdateMap then GuildHelper.Settings:UpdateMap() end
    end
})

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function() GuildHelper:ApplyInstanceGroupPos() end)
