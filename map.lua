local _, GuildHelper = ...
if GuildHelper.CreateGuildMap == nil then return end

local function EnsureGuildPasswordTables()
    GHTAB = GHTAB or {}
    if type(GHTAB["GUILDPASSWORDS"]) ~= "table" then GHTAB["GUILDPASSWORDS"] = {} end
    if type(GHTAB["GUILDPASSWORDUSE"]) ~= "table" then GHTAB["GUILDPASSWORDUSE"] = {} end
    if type(GHTAB["GUILDPASSWORDACTIVE"]) ~= "table" then GHTAB["GUILDPASSWORDACTIVE"] = {} end

    return GHTAB["GUILDPASSWORDS"], GHTAB["GUILDPASSWORDUSE"], GHTAB["GUILDPASSWORDACTIVE"]
end

function GuildHelper:GetPositionShareMode()
    local db = type(GHTABPC) == "table" and GHTABPC or nil
    if db == nil then return "OFF" end
    if db["GUILDMEMBERSHAREMODE"] ~= nil then return GuildHelper:NormalizePositionShareMode(db["GUILDMEMBERSHAREMODE"]) end

    return GuildHelper:NormalizePositionShareMode(nil, db["GUILDMEMBERSHARE"] == true)
end

function GuildHelper:SetPositionShareMode(mode, fromShared)
    local norm = GuildHelper:NormalizePositionShareMode(mode)
    GuildHelper:SetConfig("GUILDMEMBERSHAREMODE", norm)
    GuildHelper:SetConfig("GUILDMEMBERSHARE", norm ~= "OFF")
    if not fromShared and GuildHelper.SetSharedSetting ~= nil then
        GuildHelper:SetSharedSetting("GUILDMEMBERSHAREMODE", norm)
        GuildHelper:SetSharedSetting("GUILDMEMBERSHARE", norm ~= "OFF")
    end

    if GuildHelper.GuildMap ~= nil then GuildHelper.GuildMap.Refresh() end
    if GuildHelper.Settings ~= nil and GuildHelper.Settings.UpdateMap ~= nil then GuildHelper.Settings:UpdateMap() end
end

function GuildHelper:GetGuildPasswordState(guildKey)
    guildKey = guildKey or GuildHelper:GetGuildPasswordKey()
    local isGM = GuildHelper:IsPlayerGuildMaster()
    if guildKey == nil then return "", false, nil, isGM, nil end
    local db = type(GHTAB) == "table" and GHTAB or nil
    local pwds = db ~= nil and type(db["GUILDPASSWORDS"]) == "table" and db["GUILDPASSWORDS"] or nil
    local uses = db ~= nil and type(db["GUILDPASSWORDUSE"]) == "table" and db["GUILDPASSWORDUSE"] or nil
    local actives = db ~= nil and type(db["GUILDPASSWORDACTIVE"]) == "table" and db["GUILDPASSWORDACTIVE"] or nil
    local pwd = pwds ~= nil and type(pwds[guildKey]) == "string" and pwds[guildKey] or ""
    local usePwd = uses ~= nil and uses[guildKey] == true or false
    local activeTag = nil
    if actives ~= nil then activeTag = actives[guildKey] end
    if isGM and pwd ~= "" then
        local gmTag = GuildHelper:ComputeGuildPasswordTag(guildKey, pwd)
        if gmTag ~= nil then activeTag = gmTag end
    end

    return pwd, usePwd, activeTag, isGM, guildKey
end

function GuildHelper:SaveGuildPassword(password, asGM, fromSync)
    local guildKey = GuildHelper:GetGuildPasswordKey()
    if guildKey == nil then return false end
    local clean = strtrim(tostring(password or ""))
    if #clean > 32 then clean = clean:sub(1, 32) end
    local pwds, uses, actives = EnsureGuildPasswordTables()
    if clean ~= "" then
        pwds[guildKey] = clean
    else
        pwds[guildKey] = nil
    end

    local gmMode = asGM == true and GuildHelper:IsPlayerGuildMaster()
    if gmMode then
        if clean ~= "" then
            actives[guildKey] = GuildHelper:ComputeGuildPasswordTag(guildKey, clean)
            if uses[guildKey] == nil then uses[guildKey] = true end
        else
            actives[guildKey] = false
            uses[guildKey] = false
        end
    else
        if clean ~= "" then
            if uses[guildKey] == nil then uses[guildKey] = true end
        else
            uses[guildKey] = false
        end
    end

    if not fromSync and GuildHelper.SyncGuildPassword ~= nil then
        GuildHelper:SyncGuildPassword("GuildHelper", guildKey, clean, uses[guildKey] == true, actives[guildKey], gmMode)
    end

    if GuildHelper.GuildMap ~= nil then GuildHelper.GuildMap.Refresh() end
    if GuildHelper.Settings ~= nil and GuildHelper.Settings.UpdateMap ~= nil then GuildHelper.Settings:UpdateMap() end

    return true
end

function GuildHelper:SetUseGuildPassword(enabled, fromSync)
    local guildKey = GuildHelper:GetGuildPasswordKey()
    if guildKey == nil then return false end
    local pwds, uses, actives = EnsureGuildPasswordTables()
    local val = enabled == true
    uses[guildKey] = val
    if not fromSync and GuildHelper.SyncGuildPassword ~= nil then
        GuildHelper:SyncGuildPassword("GuildHelper", guildKey, pwds[guildKey] or "", val, actives[guildKey], false)
    end

    if GuildHelper.GuildMap ~= nil then GuildHelper.GuildMap.Refresh() end
    if GuildHelper.Settings ~= nil and GuildHelper.Settings.UpdateMap ~= nil then GuildHelper.Settings:UpdateMap() end

    return true
end

GuildHelper.GuildMap = GuildHelper:CreateGuildMap({
    owner = "GuildHelper",
    priority = 20,
    getClassColor = function(classFile) return GuildHelper.Theme:GetClassColor(classFile) end,
    getShareMode = function() return GuildHelper:GetPositionShareMode() end,
    getGuildPasswordConfig = function(guildKey)
        local pwd, usePwd, activeTag = GuildHelper:GetGuildPasswordState(guildKey)

        return pwd, usePwd, activeTag
    end,
    onGuildPasswordState = function(guildKey, activeTag)
        local _, uses, actives = EnsureGuildPasswordTables()
        local prev = actives[guildKey]
        actives[guildKey] = activeTag
        if activeTag == false and not GuildHelper:IsPlayerGuildMaster() then uses[guildKey] = false end
        if prev ~= activeTag and GuildHelper.Settings ~= nil and GuildHelper.Settings.UpdateMap ~= nil then
            GuildHelper.Settings:UpdateMap()
        end
    end,
    onGuildPasswordSync = function(guildKey, password, usePassword, activeTag)
        local pwds, uses, actives = EnsureGuildPasswordTables()
        pwds[guildKey] = (type(password) == "string" and password ~= "") and password or nil
        uses[guildKey] = usePassword == true
        if activeTag ~= nil then actives[guildKey] = activeTag end
        if GuildHelper.GuildMap ~= nil then GuildHelper.GuildMap.Refresh() end
        if GuildHelper.Settings ~= nil and GuildHelper.Settings.UpdateMap ~= nil then GuildHelper.Settings:UpdateMap() end
    end
})
if GuildHelper.GuildMap then
    GuildHelper.GuildMap.Send = function(message)
        if GuildHelper.Sync == nil or GuildHelper.Sync.disabled then return false end
        GuildHelper.Sync:Send(message, "map-position", GuildHelper.GuildMap.prefix)

        return true
    end
end
if GuildHelper.GuildMap then
    GuildHelper:RegisterSharedSettings({
        keys = {"GUILDMEMBERPINS", "GUILDMEMBERLEVEL", "GUILDMEMBERNAME", "GUILDMEMBERSHARE", "GUILDMEMBERZONES"},
        rawKeys = {"GUILDMEMBERSHAREMODE"},
        getDB = function()
            GHTABPC = GHTABPC or {}

            return GHTABPC
        end,
        get = function(key)
            if key == "GUILDMEMBERSHAREMODE" then return GuildHelper:GetPositionShareMode() end
            local value = GHTABPC[key]
            if value == nil and MAUTTAB then value = MAUTTAB[key] end
            if value == nil then value = key == "GUILDMEMBERPINS" or key == "GUILDMEMBERZONES" end
            GHTABPC[key] = value

            return value
        end,
        set = function(key, value)
            if key == "GUILDMEMBERSHAREMODE" then
                local norm = GuildHelper:NormalizePositionShareMode(value)
                GuildHelper:SetConfig("GUILDMEMBERSHAREMODE", norm)
                GuildHelper:SetConfig("GUILDMEMBERSHARE", norm ~= "OFF")

                return
            end

            GuildHelper:SetConfig(key, value)
            if key == "GUILDMEMBERSHARE" then
                if value == false then
                    GuildHelper:SetConfig("GUILDMEMBERSHAREMODE", "OFF")
                elseif GHTABPC["GUILDMEMBERSHAREMODE"] == nil or GHTABPC["GUILDMEMBERSHAREMODE"] == "OFF" then
                    GuildHelper:SetConfig("GUILDMEMBERSHAREMODE", "ALWAYS")
                end
            end
        end,
        onChange = function()
            GuildHelper.GuildMap.Refresh()
            GuildHelper.Settings:UpdateMap()
        end
    })
end
