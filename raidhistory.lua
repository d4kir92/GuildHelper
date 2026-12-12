local _, GuildHelper = ...
local Theme, Sync, Groups, Members = GuildHelper.Theme, GuildHelper.Sync, GuildHelper.Groups, GuildHelper.Members
local Dashboard, Feedback, Recipes = GuildHelper.Dashboard, GuildHelper.Feedback, GuildHelper.Recipes
local RaidHistory = {
    MINQUALITY = 3,
    KEEPDAYS = 180,
    MAXRUNS = 100,
    MAXBOSSES = 40,
    MAXLOOT = 250,
    SESSIONGAP = 6 * 3600,
    BOSSLOOTWINDOW = 300,
    LOCALDEDUPE = 3,
    REMOTEDEDUPE = 30,
    SEQWINDOW = 60,
    REPLAYDAYS = 30,
    REPLAYMAXRUNS = 25,
    REQUESTCOOLDOWN = 120,
    LOGINREQUESTDELAY = 14,
    DELETEDKEEP = 30 * 86400,
    MINGUILDCOUNT = 5,
    MINGUILDMIN = 2,
    COLUMN = 330,
    RUNROW = 64,
    BOSSROW = 26,
    LOOTROW = 26,
    QUALITYFILTERS = {3, 4, 5},
    QUALITYLABELS = {[3] = "LID_RAIDHISTQ3", [4] = "LID_RAIDHISTQ4", [5] = "LID_RAIDHISTQ5"},
    CLASSCODES = {
        WARRIOR = "WA",
        PALADIN = "PA",
        HUNTER = "HU",
        ROGUE = "RO",
        PRIEST = "PR",
        DEATHKNIGHT = "DK",
        SHAMAN = "SH",
        MAGE = "MA",
        WARLOCK = "WL",
        MONK = "MO",
        DRUID = "DR",
        DEMONHUNTER = "DH",
        EVOKER = "EV"
    },
    QUALITYHEX = {
        ["9d9d9d"] = 0,
        ["ffffff"] = 1,
        ["1eff00"] = 2,
        ["0070dd"] = 3,
        ["a335ee"] = 4,
        ["ff8000"] = 5,
        ["e6cc80"] = 6,
        ["00ccff"] = 7
    },
    QUALITYCOLORS = {
        [3] = "|cff0070dd",
        [4] = "|cffa335ee",
        [5] = "|cffff8000",
        [6] = "|cffe6cc80",
        [7] = "|cff00ccff"
    },
    qualityFilter = 3,
    query = "",
    pendingSend = {},
    replay = {},
    recentLocal = {},
    raidSent = {},
    mergedInto = {},
    testRuns = {}
}

GuildHelper.RaidHistory = RaidHistory

RaidHistory.CODECLASSES = {}
for classFile, code in pairs(RaidHistory.CLASSCODES) do
    RaidHistory.CODECLASSES[code] = classFile
end

function RaidHistory:Now()
    return GetServerTime and GetServerTime() or time()
end

function RaidHistory:GetStore()
    local guild = Sync:GetGuildKey()
    if guild ~= self.guild then
        self.guild = guild
        self.activeRunId = nil
        self.lastBoss = nil
        self.inEncounter = nil
        self.pendingSend = {}
        self.replay = {}
        self.replayAt = nil
        self.lastRequest = nil
        self.selected = nil
        self.raidSent = {}
        self.mergedInto = {}
    end

    if not guild then return nil end
    GHTAB = GHTAB or {}
    GHTAB.RAIDHISTORY = GHTAB.RAIDHISTORY or {}
    local store = GHTAB.RAIDHISTORY[guild]
    if type(store) ~= "table" then
        store = {runs = {}, deleted = {}}
        GHTAB.RAIDHISTORY[guild] = store
    end

    store.runs = type(store.runs) == "table" and store.runs or {}
    store.deleted = type(store.deleted) == "table" and store.deleted or {}
    if self.pruned ~= guild then
        self.pruned = guild
        self:Prune(store)
    end

    return store
end

function RaidHistory:Prune(store)
    if not store then return end
    local now = self:Now()
    local deleteCutoff = now - self.DELETEDKEEP
    for id, stamp in pairs(store.deleted) do
        if type(stamp) ~= "number" or stamp < deleteCutoff then store.deleted[id] = nil end
    end

    local cutoff = now - self.KEEPDAYS * 86400
    local list = {}
    for id, run in pairs(store.runs) do
        if type(run) ~= "table" or type(run.started) ~= "number" or run.started < cutoff or store.deleted[id] then
            store.runs[id] = nil
        else
            run.bosses = type(run.bosses) == "table" and run.bosses or {}
            run.loot = type(run.loot) == "table" and run.loot or {}
            run.players = type(run.players) == "table" and run.players or {}
            if next(run.bosses) == nil and next(run.loot) == nil and now - (run.updated or run.started) > 3600 then
                store.runs[id] = nil
            else
                tinsert(list, {id = id, started = run.started})
            end
        end
    end

    if #list <= self.MAXRUNS then return end
    table.sort(list, function(a, b) return a.started > b.started end)
    for index = self.MAXRUNS + 1, #list do
        store.runs[list[index].id] = nil
    end
end

function RaidHistory:CleanField(text, limit)
    if type(text) ~= "string" then return "" end
    text = text:gsub("[~|%c\r\n]", " ")
    text = strtrim(text:gsub("%s+", " "))
    if limit and #text > limit then
        text = Feedback and Feedback.Cut and Feedback:Cut(text, limit) or strsub(text, 1, limit)
    end

    return text
end

function RaidHistory:CleanPlayerField(text, limit)
    if type(text) ~= "string" then return "" end
    text = text:gsub("[~|,:;%c\r\n]", " ")
    text = strtrim(text:gsub("%s+", " "))
    if limit and #text > limit then
        text = Feedback and Feedback.Cut and Feedback:Cut(text, limit) or strsub(text, 1, limit)
    end

    return text
end

function RaidHistory:EncodeClass(classFile)
    if type(classFile) ~= "string" or classFile == "" then return "" end
    if self.CLASSCODES[classFile] then return self.CLASSCODES[classFile] end
    if classFile:match("^%u+$") then return classFile end

    return ""
end

function RaidHistory:DecodeClass(code)
    if type(code) ~= "string" or code == "" then return nil end
    if self.CODECLASSES[code] then return self.CODECLASSES[code] end
    if code:match("^%u+$") then return code end

    return nil
end

function RaidHistory:GetInstance()
    if not IsInInstance or not GetInstanceInfo then return nil end
    local inInstance, instanceType = IsInInstance()
    if not GuildHelper:CanAccessValues(inInstance, instanceType) or not inInstance or instanceType ~= "raid" then return nil end
    local name, _, difficultyID, difficultyName, _, _, _, instanceID = GetInstanceInfo()
    if not GuildHelper:CanAccessValues(name, difficultyID, difficultyName, instanceID) then return nil end
    if type(instanceID) ~= "number" or instanceID <= 0 then return nil end

    return instanceID, type(name) == "string" and name or "", type(difficultyID) == "number" and difficultyID or 0, type(difficultyName) == "string" and difficultyName or ""
end

function RaidHistory:GetInstanceName(instanceID, fallback)
    if type(instanceID) == "number" and instanceID > 0 and GetRealZoneText then
        local ok, name = pcall(GetRealZoneText, instanceID)
        if ok and GuildHelper:CanAccessValue(name) and type(name) == "string" and name ~= "" then return name end
    end

    if type(fallback) == "string" and fallback ~= "" then return fallback end

    return "#" .. tostring(instanceID or 0)
end

function RaidHistory:GetDifficultyLabel(difficultyID)
    if type(difficultyID) ~= "number" or difficultyID <= 0 then return "" end
    if GetDifficultyInfo then
        local ok, name = pcall(GetDifficultyInfo, difficultyID)
        if ok and GuildHelper:CanAccessValue(name) and type(name) == "string" and name ~= "" then return name end
    end

    return ""
end

function RaidHistory:BuildPattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil end
    fmt = fmt:gsub("%%%d%$", "%%")
    fmt = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    fmt = fmt:gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)")

    return "^" .. fmt .. "$"
end

function RaidHistory:GetLootPatterns()
    if self.lootPatterns then return self.lootPatterns end
    local list = {}
    local sources = {
        {LOOT_ITEM_SELF_MULTIPLE, true},
        {LOOT_ITEM_SELF, true},
        {LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE, true},
        {LOOT_ITEM_BONUS_ROLL_SELF, true},
        {LOOT_ITEM_MULTIPLE, false},
        {LOOT_ITEM, false},
        {LOOT_ITEM_BONUS_ROLL_MULTIPLE, false},
        {LOOT_ITEM_BONUS_ROLL, false}
    }

    for _, info in ipairs(sources) do
        local pattern = self:BuildPattern(info[1])
        if pattern then tinsert(list, {pattern = pattern, self = info[2]}) end
    end

    self.lootPatterns = list

    return list
end

function RaidHistory:GetLinkQuality(link)
    if type(link) ~= "string" then return nil end
    local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
    if hex then return self.QUALITYHEX[strlower(hex)] end
    local iq = link:match("|cnIQ(%d)")
    if iq then return tonumber(iq) end

    return nil
end

function RaidHistory:GetItemQuality(link, itemID)
    local quality = self:GetLinkQuality(link)
    if quality ~= nil then return quality end
    if type(itemID) == "number" and itemID > 0 then
        if C_Item and C_Item.GetItemQualityByID then
            local ok, value = pcall(C_Item.GetItemQualityByID, itemID)
            if ok and GuildHelper:CanAccessValue(value) and type(value) == "number" then return value end
        end

        local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
        if getInfo then
            local ok, _, _, value = pcall(getInfo, link or itemID)
            if ok and GuildHelper:CanAccessValue(value) and type(value) == "number" then return value end
        end
    end

    return nil
end

function RaidHistory:QualityColor(quality)
    if ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] and ITEM_QUALITY_COLORS[quality].hex then
        return ITEM_QUALITY_COLORS[quality].hex
    end

    return self.QUALITYCOLORS[quality] or "|cff0070dd"
end

function RaidHistory:ShortPlayerName(name)
    if type(name) ~= "string" or not GuildHelper:CanAccessValue(name) then return nil end
    name = name:match("|h%[?([^%]|]+)%]?|h") or name
    name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%[%]]", "")
    local short = strsplit("-", name)
    short = strtrim(short or "")
    if short == "" then return nil end

    return short
end

function RaidHistory:OwnDisplayName()
    local own = Sync:GetOwnName()
    if own then return self:ShortPlayerName(own) end
    local name = UnitName and UnitName("player")

    return self:ShortPlayerName(name)
end

function RaidHistory:ResolvePlayerClass(name, guid)
    if type(guid) == "string" and GuildHelper:CanAccessValue(guid) and GetPlayerInfoByGUID then
        local ok, _, classFile = pcall(GetPlayerInfoByGUID, guid)
        if ok and GuildHelper:CanAccessValue(classFile) and type(classFile) == "string" and classFile ~= "" then return classFile end
    end

    local short = self:ShortPlayerName(name)
    if not short then return nil end
    local key = Groups:Name(short)
    local units = {"player"}
    if IsInRaid and IsInRaid() then
        local count = GetNumGroupMembers and GetNumGroupMembers() or 40
        for index = 1, count do tinsert(units, "raid" .. index) end
    elseif IsInGroup and IsInGroup() then
        for index = 1, 4 do tinsert(units, "party" .. index) end
    end

    for _, unit in ipairs(units) do
        if UnitExists and UnitExists(unit) then
            local unitName = UnitName(unit)
            if GuildHelper:CanAccessValue(unitName) and unitName then
                local unitKey = Groups:Name(unitName)
                if unitKey == key or self:ShortPlayerName(unitName) == short then
                    local _, classFile = UnitClass(unit)
                    if GuildHelper:CanAccessValue(classFile) and type(classFile) == "string" and classFile ~= "" then return classFile end
                end
            end
        end
    end

    local member = self:FindGuildMember(short)
    if member and member.classFile then return member.classFile end

    return nil
end

function RaidHistory:FindGuildMember(name)
    local key = Groups:Name(name)
    if not key then return nil end
    if #Members.list == 0 then Members:ScanIfNeeded() end
    for _, member in ipairs(Members.list) do
        if Groups:Name(member.name) == key then return member end
    end

    return nil
end

function RaidHistory:ColorPlayer(name, classFile)
    local short = self:ShortPlayerName(name) or tostring(name or "?")
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if not color then
        local member = self:FindGuildMember(short)
        if member and member.classFile and RAID_CLASS_COLORS then color = RAID_CLASS_COLORS[member.classFile] end
    end

    if color then
        return format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, short)
    end

    return short
end

function RaidHistory:GetOwnGuildInfo()
    if not GetGuildInfo then return nil, nil end
    local ok, guildName, _, _, guildRealm = pcall(GetGuildInfo, "player")
    if not ok or not GuildHelper:CanAccessValues(guildName, guildRealm) or type(guildName) ~= "string" or guildName == "" then
        return nil, nil
    end

    return guildName, type(guildRealm) == "string" and guildRealm or ""
end

function RaidHistory:IsRaidUnitInGuild(unit, myGuild, myRealm, fullName, guid)
    if UnitIsUnit and UnitIsUnit(unit, "player") then return true end
    if UnitIsInMyGuild then
        local ok, inGuild = pcall(UnitIsInMyGuild, unit)
        if ok and GuildHelper:CanAccessValue(inGuild) and inGuild == true then return true end
    end

    if GetGuildInfo and myGuild then
        local ok, unitGuild, _, _, unitRealm = pcall(GetGuildInfo, unit)
        if ok and GuildHelper:CanAccessValues(unitGuild, unitRealm) and unitGuild == myGuild
            and (not myRealm or myRealm == "" or not unitRealm or unitRealm == "" or unitRealm == myRealm) then
            return true
        end
    end

    if type(guid) == "string" and GuildHelper:CanAccessValue(guid) and guid ~= "" then
        if #Members.list == 0 then Members:ScanIfNeeded() end
        for _, member in ipairs(Members.list) do
            if member.guid and member.guid == guid then return true end
        end
    end

    if fullName and self:FindGuildMember(fullName) then return true end

    return false
end

function RaidHistory:ScanRaidComposition()
    local total, guildCount = 0, 0
    local seen, guildPlayers = {}, {}
    local myGuild, myRealm = self:GetOwnGuildInfo()
    local function inspectUnit(unit)
        if not UnitExists or not UnitExists(unit) then return end
        local name, realm = UnitName(unit)
        local _, classFile = UnitClass(unit)
        if not GuildHelper:CanAccessValues(name, realm, classFile) or type(name) ~= "string" or name == "" then return end
        local full = realm and realm ~= "" and (name .. "-" .. realm) or name
        local key = Groups:Name(full)
        if not key or seen[key] then return end
        seen[key] = true
        total = total + 1
        local guid = UnitGUID and UnitGUID(unit)
        if self:IsRaidUnitInGuild(unit, myGuild, myRealm, full, guid) then
            guildCount = guildCount + 1
            guildPlayers[key] = {
                name = self:ShortPlayerName(name) or name,
                class = type(classFile) == "string" and classFile ~= "" and classFile or nil
            }
        end
    end

    if IsInRaid and IsInRaid() then
        local count = GetNumGroupMembers and GetNumGroupMembers() or 0
        for index = 1, count do inspectUnit("raid" .. index) end
        inspectUnit("player")
    elseif IsInGroup and IsInGroup() then
        inspectUnit("player")
        local count = GetNumGroupMembers and GetNumGroupMembers() or 0
        for index = 1, count - 1 do inspectUnit("party" .. index) end
    else
        inspectUnit("player")
    end

    return total, guildCount, guildPlayers
end

function RaidHistory:IsGuildRaid()
    local total, guildCount = self:ScanRaidComposition()

    return guildCount >= self.MINGUILDMIN and (guildCount >= self.MINGUILDCOUNT or guildCount * 2 >= total)
end

function RaidHistory:AddPlayerToRun(run, name, classFile)
    if not run then return false end
    local cleanName = self:CleanPlayerField(self:ShortPlayerName(name) or name, 40)
    local key = cleanName ~= "" and Groups:Name(cleanName) or nil
    if not key then return false end
    classFile = type(classFile) == "string" and classFile:match("^%u+$") and classFile or nil
    run.players = run.players or {}
    local existing = run.players[key]
    if not existing then
        run.players[key] = {name = cleanName, class = classFile}

        return true
    elseif classFile and not existing.class then
        existing.class = classFile

        return true
    end

    return false
end

function RaidHistory:CollectRaidPlayers(run)
    if not run then return false end
    local _, _, guildPlayers = self:ScanRaidComposition()
    local changed = false
    for _, player in pairs(guildPlayers) do
        if self:AddPlayerToRun(run, player.name, player.class) then changed = true end
    end

    return changed
end

function RaidHistory:CurrentGroupKeys()
    local set = {}
    local own = self:OwnDisplayName()
    local ownKey = own and Groups:Name(own)
    if ownKey then set[ownKey] = true end
    if IsInRaid and IsInRaid() then
        local count = GetNumGroupMembers and GetNumGroupMembers() or 0
        for index = 1, count do
            local name, realm = UnitName("raid" .. index)
            if GuildHelper:CanAccessValues(name, realm) and name then
                local key = Groups:Name(realm and realm ~= "" and (name .. "-" .. realm) or name)
                if key then set[key] = true end
            end
        end
    elseif IsInGroup and IsInGroup() then
        local count = GetNumGroupMembers and GetNumGroupMembers() or 0
        for index = 1, count - 1 do
            local name, realm = UnitName("party" .. index)
            if GuildHelper:CanAccessValues(name, realm) and name then
                local key = Groups:Name(realm and realm ~= "" and (name .. "-" .. realm) or name)
                if key then set[key] = true end
            end
        end
    end

    return set
end

function RaidHistory:SharesGroupMember(run, groupSet)
    if not run or not run.players then return false end
    for key in pairs(groupSet) do
        if run.players[key] then return true end
    end

    return false
end

function RaidHistory:FindActiveRun(store, instanceID, difficultyID, now)
    if not store then return nil end
    difficultyID = difficultyID or 0
    if self.activeRunId then
        local active = store.runs[self.activeRunId]
        if active and active.instanceID == instanceID and (active.difficultyID or 0) == difficultyID and now - (active.updated or active.started) <= self.SESSIONGAP then
            return active
        end
    end

    local groupSet = self:CurrentGroupKeys()
    local best
    for _, run in pairs(store.runs) do
        if run.instanceID == instanceID and (run.difficultyID or 0) == difficultyID and now - (run.updated or run.started) <= self.SESSIONGAP then
            local overlap = self:SharesGroupMember(run, groupSet)
            local recentBoss = false
            if not overlap then
                for _, boss in pairs(run.bosses or {}) do
                    if abs(now - (boss.time or 0)) <= 120 then
                        recentBoss = true
                        break
                    end
                end
            end

            if (overlap or recentBoss) and (not best or (run.updated or run.started) > (best.updated or best.started)) then
                best = run
            end
        end
    end

    if best then self.activeRunId = best.id end

    return best
end

function RaidHistory:MakeRunId(store, now, instanceID, difficultyID)
    local bucket = floor(now / 300)
    local base = format("%x-%d-%d", bucket, instanceID, difficultyID or 0)
    if not store.runs[base] and not store.deleted[base] then return base end
    for suffix = 2, 20 do
        local candidate = base .. "-" .. suffix
        if not store.runs[candidate] and not store.deleted[candidate] then return candidate end
    end

    return format("%x-%d-%d-%x", now, instanceID, difficultyID or 0, random(100, 999))
end

function RaidHistory:EnsureRun(instanceID, instanceName, difficultyID, now)
    local store = self:GetStore()
    if not store then return nil, false end
    local run = self:FindActiveRun(store, instanceID, difficultyID, now)
    if not run then
        if not self:IsGuildRaid() then return nil, false end
        local id = self:MakeRunId(store, now, instanceID, difficultyID)
        run = {
            id = id,
            instanceID = instanceID,
            instanceName = self:CleanField(instanceName, 64),
            difficultyID = difficultyID or 0,
            started = now,
            updated = now,
            bosses = {},
            loot = {},
            players = {}
        }

        store.runs[id] = run
        self.activeRunId = id
        self:AnnounceRaidRun(run)
    else
        if (not run.instanceName or run.instanceName == "") and instanceName and instanceName ~= "" then
            run.instanceName = self:CleanField(instanceName, 64)
        end

        if now > (run.updated or 0) then run.updated = now end
    end

    local playersChanged = self:CollectRaidPlayers(run)

    return run, playersChanged
end

function RaidHistory:AnnounceRaidRun(run)
    if not run or not IsInRaid or not IsInRaid() then return end
    if self.raidSent[run.id] and GetTime() - self.raidSent[run.id] < 30 then return end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
    self.raidSent[run.id] = GetTime()
    local message = format("RH~R~%s~%d~%d~%d", run.id, run.instanceID or 0, run.difficultyID or 0, run.started or self:Now())
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        pcall(C_ChatInfo.SendAddonMessage, Sync.PREFIX, message, "RAID")
    elseif SendAddonMessage then
        pcall(SendAddonMessage, Sync.PREFIX, message, "RAID")
    end
end

function RaidHistory:BossKey(bossId, bossName)
    if type(bossId) == "number" and bossId > 0 then return tostring(bossId) end

    return "0:" .. strlower(self:CleanField(bossName, 48))
end

function RaidHistory:LootKey(playerKey, itemID, seq, stamp)
    return format("%s:%d:%d:%d", playerKey, itemID, seq or 1, floor((stamp or 0) / 60))
end

function RaidHistory:CountMap(tbl)
    local count = 0
    for _ in pairs(tbl or {}) do count = count + 1 end

    return count
end

function RaidHistory:AddBossToRun(run, bossId, bossName, stamp)
    if not run then return nil, false end
    run.bosses = run.bosses or {}
    bossId = type(bossId) == "number" and bossId > 0 and bossId or 0
    bossName = self:CleanField(bossName, 48)
    if bossId == 0 and bossName == "" then return nil, false end
    local key = self:BossKey(bossId, bossName)
    local existing = run.bosses[key]
    if existing then
        local changed = false
        if stamp and (not existing.time or stamp < existing.time) then
            existing.time = stamp
            changed = true
        end

        if bossName ~= "" and (not existing.name or existing.name == "") then
            existing.name = bossName
            changed = true
        end

        return existing, changed
    end

    if self:CountMap(run.bosses) >= self.MAXBOSSES then return nil, false end
    local entry = {
        id = bossId,
        name = bossName ~= "" and bossName or ("#" .. tostring(bossId)),
        time = stamp or self:Now()
    }

    run.bosses[key] = entry
    if entry.time < (run.started or entry.time) then run.started = entry.time end
    if entry.time > (run.updated or 0) then run.updated = entry.time end

    return entry, true
end

function RaidHistory:FindMatchingLoot(run, playerKey, itemID, seq, stamp, window)
    for _, entry in pairs(run.loot or {}) do
        local entryPlayer = Groups:Name(entry.player)
        if entryPlayer == playerKey and entry.itemID == itemID and (entry.seq or 1) == (seq or 1) and abs((entry.time or 0) - (stamp or 0)) <= window then
            return entry
        end
    end

    return nil
end

function RaidHistory:AddLootToRun(run, data)
    if not run or type(data) ~= "table" then return nil, false end
    run.loot = run.loot or {}
    local itemID = tonumber(data.itemID)
    local quality = tonumber(data.quality) or 0
    local player = self:CleanField(self:ShortPlayerName(data.player) or data.player, 48)
    local playerKey = Groups:Name(player)
    if not itemID or itemID <= 0 or quality < self.MINQUALITY or not playerKey then return nil, false end
    local stamp = tonumber(data.time) or self:Now()
    local count = max(1, min(999, floor(tonumber(data.count) or 1)))
    local seq = max(1, min(99, floor(tonumber(data.seq) or 1)))
    local bossId = tonumber(data.bossId) or 0
    local bossName = self:CleanField(data.bossName or "", 48)
    local classFile = type(data.class) == "string" and data.class:match("^%u+$") and data.class or nil

    local existing = self:FindMatchingLoot(run, playerKey, itemID, seq, stamp, self.REMOTEDEDUPE)
    if existing then
        local changed = false
        if stamp < existing.time then
            existing.time = stamp
            changed = true
        end

        if count > (existing.count or 1) then
            existing.count = count
            changed = true
        end

        if bossId > 0 and (existing.bossId or 0) == 0 then
            existing.bossId = bossId
            changed = true
        end

        if bossName ~= "" and (not existing.bossName or existing.bossName == "") then
            existing.bossName = bossName
            changed = true
        end

        if classFile and not existing.class then
            existing.class = classFile
            changed = true
        end

        if data.link and not existing.link then
            existing.link = data.link
            changed = true
        end

        if quality > (existing.quality or 0) then
            existing.quality = quality
            changed = true
        end

        return existing, changed
    end

    if self:CountMap(run.loot) >= self.MAXLOOT then return nil, false end
    local key = self:LootKey(playerKey, itemID, seq, stamp)
    while run.loot[key] do
        seq = seq + 1
        key = self:LootKey(playerKey, itemID, seq, stamp)
    end

    local entry = {
        key = key,
        time = stamp,
        itemID = itemID,
        link = type(data.link) == "string" and data.link or nil,
        quality = quality,
        count = count,
        player = player,
        class = classFile,
        bossId = bossId,
        bossName = bossName,
        seq = seq
    }

    run.loot[key] = entry
    run.players = run.players or {}
    if run.players[playerKey] then
        if classFile and not run.players[playerKey].class then
            run.players[playerKey].class = classFile
        end
    elseif self:FindGuildMember(player) then
        run.players[playerKey] = {name = player, class = classFile}
    end

    if stamp < (run.started or stamp) then run.started = stamp end
    if stamp > (run.updated or 0) then run.updated = stamp end

    return entry, true
end

function RaidHistory:MergeRuns(store, keepId, dropId)
    if not store or not keepId or not dropId or keepId == dropId then return store and store.runs[keepId] end
    local keep = store.runs[keepId]
    local drop = store.runs[dropId]
    if not keep or not drop then return keep or drop end
    if drop.started and (not keep.started or drop.started < keep.started) then keep.started = drop.started end
    if drop.updated and (not keep.updated or drop.updated > keep.updated) then keep.updated = drop.updated end
    if (not keep.instanceName or keep.instanceName == "") and drop.instanceName then keep.instanceName = drop.instanceName end
    keep.players = keep.players or {}
    for pKey, pData in pairs(drop.players or {}) do
        if not keep.players[pKey] then
            keep.players[pKey] = pData
        elseif pData.class and not keep.players[pKey].class then
            keep.players[pKey].class = pData.class
        end
    end

    for _, boss in pairs(drop.bosses or {}) do
        self:AddBossToRun(keep, boss.id, boss.name, boss.time)
    end

    for _, item in pairs(drop.loot or {}) do
        self:AddLootToRun(keep, item)
    end

    store.runs[dropId] = nil
    self.mergedInto[dropId] = keepId
    if self.activeRunId == dropId then self.activeRunId = keepId end
    if self.selected == dropId then self.selected = keepId end

    return keep
end

function RaidHistory:FindMergeTarget(store, runId, instanceID, difficultyID, stamp, bossKey, lootData)
    difficultyID = difficultyID or 0
    for otherId, other in pairs(store.runs) do
        if otherId ~= runId and other.instanceID == instanceID and (other.difficultyID or 0) == difficultyID and abs((other.updated or other.started or 0) - stamp) <= self.SESSIONGAP then
            if bossKey and other.bosses and other.bosses[bossKey] and abs((other.bosses[bossKey].time or 0) - stamp) <= 120 then
                return otherId
            end

            if lootData then
                local pKey = Groups:Name(lootData.player)
                if pKey and self:FindMatchingLoot(other, pKey, lootData.itemID, lootData.seq or 1, stamp, self.REMOTEDEDUPE) then
                    return otherId
                end
            end
        end
    end

    return nil
end

function RaidHistory:PackHeader(run)
    local name = self:CleanField(run.instanceName or "", 64)

    return format("RH~H~%s~%d~%d~%d~%d~%s", run.id, run.instanceID or 0, run.difficultyID or 0, run.started or 0, run.updated or 0, name)
end

function RaidHistory:PackBoss(run, boss)
    local name = self:CleanField(boss.name or "", 48)

    return format("RH~B~%s~%d~%d~%d~%d~%s", run.id, run.instanceID or 0, run.difficultyID or 0, boss.id or 0, boss.time or 0, name)
end

function RaidHistory:PackLoot(run, item)
    local player = self:CleanField(item.player or "", 48)
    local bossName = self:CleanField(item.bossName or "", 48)
    local classFile = item.class or ""
    local msg = format("RH~L~%s~%d~%d~%d~%d~%d~%d~%d~%d~%s~%s~%s",
        run.id, run.instanceID or 0, run.difficultyID or 0, item.time or 0,
        item.itemID or 0, item.quality or 3, item.count or 1, item.seq or 1,
        item.bossId or 0, classFile, player, bossName)
    if #msg > 250 then
        bossName = self:CleanField(bossName, max(0, #bossName - (#msg - 250)))
        msg = format("RH~L~%s~%d~%d~%d~%d~%d~%d~%d~%d~%s~%s~%s",
            run.id, run.instanceID or 0, run.difficultyID or 0, item.time or 0,
            item.itemID or 0, item.quality or 3, item.count or 1, item.seq or 1,
            item.bossId or 0, classFile, player, bossName)
    end

    return msg
end

function RaidHistory:PackPlayers(run)
    local messages = {}
    if not run or type(run.players) ~= "table" then return messages end
    local list = {}
    for _, player in pairs(run.players) do
        local name = self:CleanPlayerField(player.name or "", 40)
        local key = name ~= "" and Groups:Name(name) or nil
        if key then
            tinsert(list, {key = key, name = name, code = self:EncodeClass(player.class)})
        end
    end

    if #list == 0 then return messages end
    table.sort(list, function(a, b)
        if a.key ~= b.key then return a.key < b.key end

        return a.name < b.name
    end)

    local chunkIdx = 1
    local prefix = format("RH~P~%s~%d~%d~%d~%d~", run.id, run.instanceID or 0, run.difficultyID or 0, run.started or 0, chunkIdx)
    local buf = ""
    for _, entry in ipairs(list) do
        local token = entry.code ~= "" and (entry.name .. ":" .. entry.code) or entry.name
        local nextBuf = buf == "" and token or (buf .. "," .. token)
        if #prefix + #nextBuf > 250 and buf ~= "" then
            tinsert(messages, prefix .. buf)
            chunkIdx = chunkIdx + 1
            prefix = format("RH~P~%s~%d~%d~%d~%d~", run.id, run.instanceID or 0, run.difficultyID or 0, run.started or 0, chunkIdx)
            buf = token
        else
            buf = nextBuf
        end
    end

    if buf ~= "" then
        if #prefix + #buf > 250 then
            buf = self:CleanPlayerField(buf, max(1, 250 - #prefix))
        end

        tinsert(messages, prefix .. buf)
    end

    return messages
end

function RaidHistory:SchedulePlayersSend(run)
    for index, msg in ipairs(self:PackPlayers(run)) do
        self:ScheduleSend("P:" .. run.id .. ":" .. index, msg)
    end
end

function RaidHistory:ScheduleSend(sendKey, message)
    if not self.guild or type(message) ~= "string" or #message > 255 then return end
    local leader = UnitIsGroupLeader and UnitIsGroupLeader("player")
    local delay = leader and (1 + random(0, 15) / 10) or (3 + random(0, 60) / 10)
    local existing = self.pendingSend[sendKey]
    if existing then
        existing.message = message
    else
        self.pendingSend[sendKey] = {message = message, at = GetTime() + delay, guild = self.guild}
    end

    self:SchedulePump()
end

function RaidHistory:CancelPending(sendKey)
    if sendKey then
        self.pendingSend[sendKey] = nil
        self.replay[sendKey] = nil
    end
end

function RaidHistory:SchedulePump()
    if self.pumpScheduled then return end
    if next(self.pendingSend) == nil and not self.replayAt then return end
    self.pumpScheduled = true
    C_Timer.After(1, function()
        RaidHistory.pumpScheduled = nil
        RaidHistory:Pump()
    end)
end

function RaidHistory:Pump()
    self:GetStore()
    local now = GetTime()
    for sendKey, item in pairs(self.pendingSend) do
        if item.guild ~= self.guild then
            self.pendingSend[sendKey] = nil
        elseif now >= item.at then
            self.pendingSend[sendKey] = nil
            Sync:Send(item.message, "rh:" .. sendKey, nil, self.guild)
        end
    end

    if self.replayAt and now >= self.replayAt and #Sync.queue == 0 then
        local sendKey, message = next(self.replay)
        if not sendKey then
            self.replayAt = nil
        else
            self.replay[sendKey] = nil
            Sync:Send(message, "rh:" .. sendKey, nil, self.guild)
        end
    end

    self:SchedulePump()
end

function RaidHistory:ShareableRecords(store)
    local records = {}
    if not store then return records end
    local cutoff = self:Now() - self.REPLAYDAYS * 86400
    local runs = {}
    for _, run in pairs(store.runs) do
        if (run.started or 0) >= cutoff and (next(run.bosses or {}) ~= nil or next(run.loot or {}) ~= nil) then
            tinsert(runs, run)
        end
    end

    table.sort(runs, function(a, b) return (a.started or 0) > (b.started or 0) end)
    for index = 1, min(#runs, self.REPLAYMAXRUNS) do
        local run = runs[index]
        records["H:" .. run.id] = self:PackHeader(run)
        for bossKey, boss in pairs(run.bosses or {}) do
            records["B:" .. run.id .. ":" .. bossKey] = self:PackBoss(run, boss)
        end

        for _, item in pairs(run.loot or {}) do
            local pKey = Groups:Name(item.player) or ""
            records["L:" .. run.id .. ":" .. pKey .. ":" .. tostring(item.itemID) .. ":" .. tostring(item.seq or 1)] = self:PackLoot(run, item)
        end

        for pIndex, pMsg in ipairs(self:PackPlayers(run)) do
            records["P:" .. run.id .. ":" .. pIndex] = pMsg
        end
    end

    return records
end

function RaidHistory:Digest(store)
    local count, hash = 0, 0
    for _, message in pairs(self:ShareableRecords(store)) do
        count = count + 1
        hash = (hash + Feedback:Hash(message)) % 2147483647
    end

    return count .. "~" .. hash
end

function RaidHistory:Request()
    local store = self:GetStore()
    if not store then return end
    local now = GetTime()
    if self.lastRequest and now - self.lastRequest < self.REQUESTCOOLDOWN then return end
    self.lastRequest = now
    self:Prune(store)
    Sync:Send("RH~Q~" .. self:Digest(store), "RH~Q", nil, self.guild)
end

function RaidHistory:ScheduleLoginRequest()
    if self.loginRequestPending then return end
    self.loginRequestPending = true
    C_Timer.After(self.LOGINREQUESTDELAY, function()
        RaidHistory.loginRequestPending = nil
        RaidHistory:Request()
    end)
end

function RaidHistory:OnBossKill(encounterID, encounterName)
    local instanceID, instanceName, difficultyID = self:GetInstance()
    if not instanceID then return end
    local now = self:Now()
    local run, playersChanged = self:EnsureRun(instanceID, instanceName, difficultyID, now)
    if not run then return end
    local cleanName = self:CleanField(encounterName or "", 48)
    local boss, added = self:AddBossToRun(run, encounterID, cleanName, now)
    self.lastBoss = {
        id = type(encounterID) == "number" and encounterID or 0,
        name = boss and boss.name or cleanName,
        time = now,
        instanceID = instanceID
    }

    if added and boss then
        self:ScheduleSend("H:" .. run.id, self:PackHeader(run))
        self:ScheduleSend("B:" .. run.id .. ":" .. self:BossKey(boss.id, boss.name), self:PackBoss(run, boss))
        self:SchedulePlayersSend(run)
        self:Changed()
    elseif playersChanged and self:HasContent(run) then
        self:SchedulePlayersSend(run)
        self:Changed()
    end
end

function RaidHistory:FindBossName(run, encounterID)
    if type(encounterID) == "number" and encounterID > 0 then
        if run and run.bosses then
            local existing = run.bosses[tostring(encounterID)]
            if existing and existing.name and existing.name ~= "" then return existing.name end
        end

        if self.lastBoss and self.lastBoss.id == encounterID and self.lastBoss.name ~= "" then
            return self.lastBoss.name
        end

        if EJ_GetEncounterInfo then
            local ok, name = pcall(EJ_GetEncounterInfo, encounterID)
            if ok and GuildHelper:CanAccessValue(name) and type(name) == "string" and name ~= "" then return name end
        end
    end

    return ""
end

function RaidHistory:RecordLocalLoot(itemID, link, quality, count, playerName, classFile, bossId, bossName, source)
    local instanceID, instanceName, difficultyID = self:GetInstance()
    if not instanceID or type(itemID) ~= "number" or itemID <= 0 or (quality or 0) < self.MINQUALITY then return end
    local shortPlayer = self:ShortPlayerName(playerName)
    local playerKey = shortPlayer and Groups:Name(shortPlayer)
    if not playerKey then return end
    local now = self:Now()
    count = max(1, floor(tonumber(count) or 1))
    local run, playersChanged = self:EnsureRun(instanceID, instanceName, difficultyID, now)
    if not run then return end

    local dedupeKey = playerKey .. ":" .. itemID .. ":" .. count
    local recent = self.recentLocal[dedupeKey]
    if recent and recent.runId == run.id and recent.source ~= source and GetTime() - recent.at <= self.LOCALDEDUPE then
        local existing = run.loot and run.loot[recent.lootKey]
        if existing then
            local updated = false
            if (bossId or 0) > 0 and (existing.bossId or 0) == 0 then
                existing.bossId = bossId
                updated = true
            end

            if bossName and bossName ~= "" and (not existing.bossName or existing.bossName == "") then
                existing.bossName = self:CleanField(bossName, 48)
                updated = true
            end

            if link and not existing.link then
                existing.link = link
                updated = true
            end

            if classFile and not existing.class then
                existing.class = classFile
                updated = true
            end

            if updated then
                self:ScheduleSend("L:" .. run.id .. ":" .. playerKey .. ":" .. itemID .. ":" .. (existing.seq or 1), self:PackLoot(run, existing))
                self:Changed()
            end

            return
        end
    end

    local seq = 1
    for _, existing in pairs(run.loot or {}) do
        if Groups:Name(existing.player) == playerKey and existing.itemID == itemID and abs(now - (existing.time or 0)) <= self.SEQWINDOW then
            seq = max(seq, (existing.seq or 1) + 1)
        end
    end

    local entry, added = self:AddLootToRun(run, {
        time = now,
        itemID = itemID,
        link = link,
        quality = quality,
        count = count,
        player = shortPlayer,
        class = classFile,
        bossId = bossId or 0,
        bossName = bossName or "",
        seq = seq
    })

    if not entry then return end
    self.recentLocal[dedupeKey] = {runId = run.id, lootKey = entry.key, source = source, at = GetTime()}
    if added then
        self:ScheduleSend("H:" .. run.id, self:PackHeader(run))
        self:ScheduleSend("L:" .. run.id .. ":" .. playerKey .. ":" .. itemID .. ":" .. (entry.seq or 1), self:PackLoot(run, entry))
        self:SchedulePlayersSend(run)
        self:Changed()
    elseif playersChanged and self:HasContent(run) then
        self:SchedulePlayersSend(run)
        self:Changed()
    end
end

function RaidHistory:OnEncounterLoot(encounterID, itemID, itemLink, quantity, playerName, classFileName)
    if not GuildHelper:CanAccessValues(encounterID, itemID, itemLink, quantity, playerName, classFileName) then return end
    if type(itemID) ~= "number" or itemID <= 0 then return end
    local instanceID = self:GetInstance()
    if not instanceID then return end
    local quality = self:GetItemQuality(itemLink, itemID)
    if not quality or quality < self.MINQUALITY then return end
    local store = self:GetStore()
    local run = store and self.activeRunId and store.runs[self.activeRunId]
    local bossName = self:FindBossName(run, encounterID)
    local classFile = type(classFileName) == "string" and classFileName ~= "" and classFileName or self:ResolvePlayerClass(playerName)
    self:RecordLocalLoot(itemID, itemLink, quality, quantity or 1, playerName, classFile, encounterID or 0, bossName, "encounter")
end

function RaidHistory:OnChatLoot(msg, ...)
    if type(msg) ~= "string" or not GuildHelper:CanAccessValue(msg) then return end
    local instanceID = self:GetInstance()
    if not instanceID then return end
    local guid = select(11, ...)
    for _, info in ipairs(self:GetLootPatterns()) do
        local captures = {strmatch(msg, info.pattern)}
        if #captures > 0 then
            local link, winner, count = nil, nil, 1
            for _, capture in ipairs(captures) do
                local itemLink = capture:match("|c.-|Hitem:.-|h|r")
                if itemLink then
                    link = itemLink
                elseif tonumber(capture) == nil then
                    winner = capture
                else
                    count = tonumber(capture)
                end
            end

            if link then
                local itemID = tonumber(link:match("|Hitem:(%d+)"))
                if not itemID then return end
                local quality = self:GetItemQuality(link, itemID)
                if not quality or quality < self.MINQUALITY then return end
                if info.self then
                    winner = self:OwnDisplayName()
                    guid = UnitGUID and UnitGUID("player")
                end

                local classFile = self:ResolvePlayerClass(winner, guid)
                local bossId, bossName = 0, ""
                local now = self:Now()
                if self.lastBoss and self.lastBoss.instanceID == instanceID and now - self.lastBoss.time <= self.BOSSLOOTWINDOW then
                    bossId, bossName = self.lastBoss.id or 0, self.lastBoss.name or ""
                end

                self:RecordLocalLoot(itemID, link, quality, count or 1, winner, classFile, bossId, bossName, "chat")
            end

            return
        end
    end
end

function RaidHistory:OnRaidMessage(message, sender)
    if Groups:IsSelfName(sender) then return end
    if not self:FindGuildMember(sender) then return end
    local runId, instanceID, difficultyID, started = message:match("^RH~R~([^~]+)~(%d+)~(%d+)~(%d+)$")
    if not runId or #runId > 40 then return end
    instanceID, difficultyID, started = tonumber(instanceID), tonumber(difficultyID), tonumber(started)
    local currentInstance, currentName, currentDiff = self:GetInstance()
    if not currentInstance or currentInstance ~= instanceID or currentDiff ~= difficultyID then return end
    if not self:IsGuildRaid() then return end
    local store = self:GetStore()
    if not store or store.deleted[runId] then return end
    local now = self:Now()
    if not started or abs(now - started) > self.SESSIONGAP then return end
    local existing = self:FindActiveRun(store, instanceID, difficultyID, now)
    if existing and existing.id == runId then return end
    if existing then
        local keepId, dropId
        if started < (existing.started or now) or (started == (existing.started or now) and runId < existing.id) then
            keepId, dropId = runId, existing.id
            if not store.runs[keepId] then
                store.runs[keepId] = {
                    id = keepId,
                    instanceID = instanceID,
                    instanceName = existing.instanceName or self:CleanField(currentName, 64),
                    difficultyID = difficultyID,
                    started = started,
                    updated = max(started, existing.updated or started),
                    bosses = {},
                    loot = {},
                    players = {}
                }
            end
        else
            keepId, dropId = existing.id, runId
        end

        if store.runs[dropId] then self:MergeRuns(store, keepId, dropId) end
        self.activeRunId = keepId
        self:Changed()
    else
        if not store.runs[runId] then
            store.runs[runId] = {
                id = runId,
                instanceID = instanceID,
                instanceName = self:CleanField(currentName, 64),
                difficultyID = difficultyID,
                started = started,
                updated = now,
                bosses = {},
                loot = {},
                players = {}
            }
        end

        self.activeRunId = runId
        self:CollectRaidPlayers(store.runs[runId])
    end
end

function RaidHistory:GetOrCreateRemoteRun(store, runId, instanceID, difficultyID, stamp, instanceName)
    local run = store.runs[runId]
    if not run then
        run = {
            id = runId,
            instanceID = instanceID,
            instanceName = self:CleanField(instanceName or "", 64),
            difficultyID = difficultyID or 0,
            started = stamp,
            updated = stamp,
            bosses = {},
            loot = {},
            players = {}
        }

        store.runs[runId] = run
    else
        if stamp < (run.started or stamp) then run.started = stamp end
        if stamp > (run.updated or 0) then run.updated = stamp end
        if (not run.instanceName or run.instanceName == "") and instanceName and instanceName ~= "" then
            run.instanceName = self:CleanField(instanceName, 64)
        end
    end

    return run
end

function RaidHistory:IsValidStamp(stamp)
    local now = self:Now()

    return type(stamp) == "number" and stamp >= now - self.KEEPDAYS * 86400 and stamp <= now + 600
end

function RaidHistory:OnMessage(message, sender, channel)
    if type(message) ~= "string" or #message > 255 then return end
    if channel == "RAID" then
        if strsub(message, 1, 5) == "RH~R~" then self:OnRaidMessage(message, sender) end

        return
    end

    if Groups:IsSelfName(sender) then return end
    local store = self:GetStore()
    if not store then return end

    local digest = message:match("^RH~Q~(%d+~%d+)$")
    if digest then
        if not self.replayAt and digest ~= self:Digest(store) then
            local records = self:ShareableRecords(store)
            if next(records) ~= nil then
                self.replay = records
                self.replayAt = GetTime() + random(20, 90) / 10
                self:SchedulePump()
            end
        end

        return
    end

    local kind = strsub(message, 1, 5)
    if kind == "RH~D~" then
        local runId, stamp = message:match("^RH~D~([^~]+)~(%d+)$")
        stamp = tonumber(stamp)
        if not runId or #runId > 40 or not stamp or not self:IsValidStamp(stamp) then return end
        local Bridge = GuildHelper.Bridge
        if not (Bridge and Bridge:IsOfficerName(sender)) then return end
        store.deleted[runId] = stamp
        if store.runs[runId] then
            store.runs[runId] = nil
            if self.selected == runId then self.selected = nil end
            if self.activeRunId == runId then self.activeRunId = nil end
            self:Changed()
        end

        return
    end

    if kind == "RH~H~" then
        local runId, instanceID, difficultyID, started, updated, instanceName = message:match("^RH~H~([^~]+)~(%d+)~(%d+)~(%d+)~(%d+)~(.*)$")
        instanceID, difficultyID, started, updated = tonumber(instanceID), tonumber(difficultyID), tonumber(started), tonumber(updated)
        if not runId or #runId > 40 or not instanceID or instanceID <= 0 or not self:IsValidStamp(started) or not self:IsValidStamp(updated) then return end
        if store.deleted[runId] then return end
        runId = self.mergedInto[runId] or runId
        self:CancelPending("H:" .. runId)
        local run = self:GetOrCreateRemoteRun(store, runId, instanceID, difficultyID, started, instanceName)
        if updated > (run.updated or 0) then run.updated = updated end
        self:Prune(store)
        self:Changed()

        return
    end

    if kind == "RH~B~" then
        local runId, instanceID, difficultyID, bossId, stamp, bossName = message:match("^RH~B~([^~]+)~(%d+)~(%d+)~(%d+)~(%d+)~(.*)$")
        instanceID, difficultyID, bossId, stamp = tonumber(instanceID), tonumber(difficultyID), tonumber(bossId), tonumber(stamp)
        if not runId or #runId > 40 or not instanceID or instanceID <= 0 or not self:IsValidStamp(stamp) then return end
        if store.deleted[runId] then return end
        local bossKey = self:BossKey(bossId, bossName)
        self:CancelPending("B:" .. runId .. ":" .. bossKey)
        local mergeId = self:FindMergeTarget(store, runId, instanceID, difficultyID, stamp, bossKey)
        local targetId = mergeId or runId
        if mergeId and store.runs[runId] then
            local keepId, dropId = mergeId < runId and mergeId or runId, mergeId < runId and runId or mergeId
            self:MergeRuns(store, keepId, dropId)
            targetId = keepId
        elseif mergeId then
            self.mergedInto[runId] = mergeId
        end

        local run = self:GetOrCreateRemoteRun(store, targetId, instanceID, difficultyID, stamp)
        local _, changed = self:AddBossToRun(run, bossId, bossName, stamp)
        if changed then
            self:Prune(store)
            self:Changed()
        end

        return
    end

    if kind == "RH~L~" then
        local runId, instanceID, difficultyID, stamp, itemID, quality, count, seq, bossId, rest = message:match("^RH~L~([^~]+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(.*)$")
        if not runId or #runId > 40 or not rest then return end
        local classFile, player, bossName = rest:match("^([^~]*)~([^~]+)~(.*)$")
        if not player then return end
        instanceID, difficultyID, stamp = tonumber(instanceID), tonumber(difficultyID), tonumber(stamp)
        itemID, quality, count, seq, bossId = tonumber(itemID), tonumber(quality), tonumber(count), tonumber(seq), tonumber(bossId)
        if not instanceID or instanceID <= 0 or not itemID or itemID <= 0 or not quality or quality < self.MINQUALITY or not self:IsValidStamp(stamp) then return end
        if store.deleted[runId] then return end
        local pKey = Groups:Name(player)
        if not pKey then return end
        self:CancelPending("L:" .. runId .. ":" .. pKey .. ":" .. itemID .. ":" .. (seq or 1))
        local lootData = {
            time = stamp,
            itemID = itemID,
            quality = quality,
            count = count,
            seq = seq,
            bossId = bossId,
            bossName = bossName,
            class = classFile ~= "" and classFile or nil,
            player = player
        }

        local mergeId = self:FindMergeTarget(store, runId, instanceID, difficultyID, stamp, nil, lootData)
        local targetId = mergeId or runId
        if mergeId and store.runs[runId] then
            local keepId, dropId = mergeId < runId and mergeId or runId, mergeId < runId and runId or mergeId
            self:MergeRuns(store, keepId, dropId)
            targetId = keepId
        elseif mergeId then
            self.mergedInto[runId] = mergeId
        end

        local run = self:GetOrCreateRemoteRun(store, targetId, instanceID, difficultyID, stamp)
        local _, changed = self:AddLootToRun(run, lootData)
        if changed then
            self:Prune(store)
            self:Changed()
        end

        return
    end

    if kind == "RH~P~" then
        local runId, instanceID, difficultyID, started, chunkIdx, list = message:match("^RH~P~([^~]+)~(%d+)~(%d+)~(%d+)~(%d+)~(.+)$")
        instanceID, difficultyID, started, chunkIdx = tonumber(instanceID), tonumber(difficultyID), tonumber(started), tonumber(chunkIdx)
        if not runId or #runId > 40 or not instanceID or instanceID <= 0 or not chunkIdx or chunkIdx <= 0 or not self:IsValidStamp(started) then return end
        if store.deleted[runId] then return end
        local targetId = self.mergedInto[runId] or runId
        local keys = {"P:" .. runId .. ":" .. chunkIdx}
        if targetId ~= runId then tinsert(keys, "P:" .. targetId .. ":" .. chunkIdx) end
        for _, pKey in ipairs(keys) do
            self.replay[pKey] = nil
            local pending = self.pendingSend[pKey]
            if pending then
                local pendingList = pending.message:match("^RH~P~[^~]+~%d+~%d+~%d+~%d+~(.+)$")
                if pendingList == list then self.pendingSend[pKey] = nil end
            end
        end

        local run = self:GetOrCreateRemoteRun(store, targetId, instanceID, difficultyID, started)
        local changed = false
        for token in list:gmatch("[^,]+") do
            local name, code = token:match("^([^:]+):?(.*)$")
            if name and name ~= "" and self:AddPlayerToRun(run, name, self:DecodeClass(code)) then
                changed = true
            end
        end

        if changed then
            self:Prune(store)
            self:Changed()
        end
    end
end

function RaidHistory:DeleteRun(runId)
    if not runId then return end
    if self.testRuns[runId] then
        self.testRuns[runId] = nil
        if self.selected == runId then self.selected = nil end
        self:Changed()

        return
    end

    if not GuildHelper:IsGuildOfficer() then return end
    local store = self:GetStore()
    if not store or not store.runs[runId] then return end
    local stamp = self:Now()
    store.runs[runId] = nil
    store.deleted[runId] = stamp
    if self.selected == runId then self.selected = nil end
    if self.activeRunId == runId then self.activeRunId = nil end
    Sync:Send(format("RH~D~%s~%d", runId, stamp), "rh:D:" .. runId, nil, self.guild)
    self:Changed()
end

function RaidHistory:HasContent(run)
    return type(run) == "table" and (next(run.bosses or {}) ~= nil or next(run.loot or {}) ~= nil)
end

function RaidHistory:CountRuns()
    local store = self:GetStore()
    local count = 0
    for _, run in pairs(store and store.runs or {}) do
        if self:HasContent(run) then count = count + 1 end
    end

    for _, run in pairs(self.testRuns) do
        if self:HasContent(run) then count = count + 1 end
    end

    return count
end

function RaidHistory:GetItemDisplay(item)
    local itemID = item.itemID
    local link = item.link
    local name, icon
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if getInfo then
        local ok, infoName, infoLink, infoQuality, _, _, _, _, _, _, infoIcon = pcall(getInfo, link or itemID)
        if ok and GuildHelper:CanAccessValues(infoName, infoLink, infoIcon) then
            if type(infoName) == "string" and infoName ~= "" then name = infoName end
            if type(infoLink) == "string" and infoLink ~= "" and not link then link = infoLink end
            if infoIcon then icon = infoIcon end
            if type(infoQuality) == "number" and infoQuality >= self.MINQUALITY and not item.quality then
                item.quality = infoQuality
            end
        end
    end

    if not name and C_Item and C_Item.RequestLoadItemDataByID and itemID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end

    if not icon and itemID then
        if C_Item and C_Item.GetItemIconByID then
            local ok, value = pcall(C_Item.GetItemIconByID, itemID)
            if ok and value then icon = value end
        elseif GetItemIcon then
            local ok, value = pcall(GetItemIcon, itemID)
            if ok and value then icon = value end
        end
    end

    if not name and type(link) == "string" then
        name = link:match("%[(.-)%]")
    end

    return name or (Recipes and Recipes.ItemName and Recipes:ItemName(itemID)) or ("#" .. tostring(itemID)),
        link or ("item:" .. tostring(itemID)),
        icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function RaidHistory:GetRunTitle(run)
    local name = self:GetInstanceName(run.instanceID, run.instanceName)
    local diff = self:GetDifficultyLabel(run.difficultyID)
    if diff ~= "" then return name .. " (" .. diff .. ")" end

    return name
end

function RaidHistory:MatchesQuery(run, query)
    if not query or query == "" then return true, false end
    local title = strlower(self:GetRunTitle(run))
    if title:find(query, 1, true) then return true, false end
    for _, boss in pairs(run.bosses or {}) do
        if strlower(boss.name or ""):find(query, 1, true) then return true, true end
    end

    for _, item in pairs(run.loot or {}) do
        if (item.quality or 0) >= self.qualityFilter then
            if strlower(item.player or ""):find(query, 1, true) then return true, true end
            if strlower(item.bossName or ""):find(query, 1, true) then return true, true end
            local itemName = self:GetItemDisplay(item)
            if strlower(itemName or ""):find(query, 1, true) then return true, true end
        end
    end

    for _, player in pairs(run.players or {}) do
        if strlower(player.name or ""):find(query, 1, true) then return true, false end
    end

    return false, false
end

function RaidHistory:GetFilteredRuns()
    local store = self:GetStore()
    local list = {}
    local query = strlower(strtrim(self.query or ""))
    for _, source in ipairs({store and store.runs or {}, self.testRuns}) do
        for _, run in pairs(source) do
            if self:HasContent(run) and self:MatchesQuery(run, query) then tinsert(list, run) end
        end
    end

    table.sort(list, function(a, b)
        if (a.started or 0) ~= (b.started or 0) then return (a.started or 0) > (b.started or 0) end

        return tostring(a.id) > tostring(b.id)
    end)

    return list
end

function RaidHistory:CountRunLoot(run, minQuality)
    local count = 0
    local threshold = minQuality or self.MINQUALITY
    for _, item in pairs(run.loot or {}) do
        if (item.quality or 0) >= threshold then count = count + 1 end
    end

    return count
end

function RaidHistory:BuildDetailRows(run, query)
    local rows = {}
    if not run then return rows end
    local _, filterDetail = self:MatchesQuery(run, query)
    local bossList = {}
    local bossById, bossByName = {}, {}
    for _, boss in pairs(run.bosses or {}) do
        local group = {id = boss.id or 0, name = boss.name or "?", time = boss.time or run.started or 0, items = {}}
        tinsert(bossList, group)
        if group.id > 0 then bossById[group.id] = group end
        if group.name ~= "" then bossByName[strlower(group.name)] = group end
    end

    table.sort(bossList, function(a, b)
        if a.time ~= b.time then return a.time < b.time end

        return a.name < b.name
    end)

    local trash = {id = 0, name = GuildHelper:Trans("LID_RAIDHISTTRASH"), time = nil, items = {}, trash = true}
    for _, item in pairs(run.loot or {}) do
        if (item.quality or 0) >= self.qualityFilter then
            local target = (item.bossId and item.bossId > 0 and bossById[item.bossId])
                or (item.bossName and item.bossName ~= "" and bossByName[strlower(item.bossName)])
                or nil
            if not target and item.bossName and item.bossName ~= "" then
                target = {id = item.bossId or 0, name = item.bossName, time = item.time or run.started or 0, items = {}}
                tinsert(bossList, target)
                if target.id > 0 then bossById[target.id] = target end
                bossByName[strlower(target.name)] = target
            end

            tinsert((target or trash).items, item)
        end
    end

    local function itemMatches(item)
        if not filterDetail or query == "" then return true end
        if strlower(item.player or ""):find(query, 1, true) then return true end
        if strlower(item.bossName or ""):find(query, 1, true) then return true end
        local itemName = self:GetItemDisplay(item)

        return strlower(itemName or ""):find(query, 1, true) ~= nil
    end

    local function appendSection(section)
        local bossMatch = not filterDetail or query == "" or strlower(section.name or ""):find(query, 1, true) ~= nil
        local shownItems = {}
        for _, item in ipairs(section.items) do
            if bossMatch or itemMatches(item) then tinsert(shownItems, item) end
        end

        if section.trash and #shownItems == 0 then return end
        if filterDetail and not bossMatch and #shownItems == 0 then return end
        table.sort(shownItems, function(a, b)
            if (a.quality or 0) ~= (b.quality or 0) then return (a.quality or 0) > (b.quality or 0) end
            if (a.time or 0) ~= (b.time or 0) then return (a.time or 0) < (b.time or 0) end

            return (a.itemID or 0) < (b.itemID or 0)
        end)

        tinsert(rows, {kind = "boss", name = section.name, time = section.time, count = #shownItems, trash = section.trash})
        for _, item in ipairs(shownItems) do
            tinsert(rows, {kind = "loot", item = item})
        end
    end

    for _, section in ipairs(bossList) do appendSection(section) end
    appendSection(trash)

    return rows
end

function RaidHistory:Changed()
    if self.refreshQueued then return end
    self.refreshQueued = true
    C_Timer.After(0.15, function()
        RaidHistory.refreshQueued = nil
        if Groups.content and Groups.content:IsVisible() and Groups:GetPageForMode(Groups.mode) == "raids" then
            Groups:Refresh()
        end
    end)
end

function RaidHistory:ShowPlayersTooltip(owner, run)
    if not run then return end
    local list = {}
    for _, player in pairs(run.players or {}) do
        tinsert(list, player)
    end

    if #list == 0 then return end
    table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(format(GuildHelper:Trans("LID_RAIDHISTPLAYERS"), #list))
    if #list > 15 and GameTooltip.AddDoubleLine then
        local half = ceil(#list / 2)
        for index = 1, half do
            local left = self:ColorPlayer(list[index].name, list[index].class)
            local rightPlayer = list[index + half]
            local right = rightPlayer and self:ColorPlayer(rightPlayer.name, rightPlayer.class) or ""
            GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
        end
    else
        for _, player in ipairs(list) do
            GameTooltip:AddLine(self:ColorPlayer(player.name, player.class), 1, 1, 1)
        end
    end

    GameTooltip:Show()
end

function RaidHistory:ConfirmDelete(run)
    if not run then return end
    StaticPopupDialogs = StaticPopupDialogs or {}
    StaticPopupDialogs.GUILDHELPER_DELETE_RAIDHIST = {
        text = format(GuildHelper:Trans("LID_RAIDHISTDELETECONFIRM"), self:GetRunTitle(run), date("%d.%m.%Y %H:%M", run.started or 0)),
        button1 = YES or OKAY,
        button2 = NO or CANCEL,
        OnAccept = function() RaidHistory:DeleteRun(run.id) end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3
    }

    StaticPopup_Show("GUILDHELPER_DELETE_RAIDHIST")
end

function RaidHistory:Build(content)
    local Window = GuildHelper.Window
    local panel = CreateFrame("Frame", nil, content)
    panel:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -84)
    panel:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.MARGIN, 12)
    panel:Hide()
    self.panel = panel

    local left = Dashboard:CreateCard(panel, "LID_RAIDHISTRUNS")
    left:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    left:SetWidth(self.COLUMN)
    self.runsCard = left

    local search = Theme:FlatNative(CreateFrame("EditBox", nil, left, "InputBoxTemplate"))
    search:SetPoint("TOPLEFT", left, "TOPLEFT", 12, -32)
    search:SetPoint("TOPRIGHT", left, "TOPRIGHT", -12, -32)
    search:SetHeight(24)
    search:SetAutoFocus(false)
    search:SetMaxLetters(60)
    local placeholder = Theme:Text(search, 11, "muted")
    placeholder:SetPoint("LEFT", search, "LEFT", 6, 0)
    Theme:SetTrans(placeholder, "LID_RAIDHISTSEARCH")
    search:SetScript("OnTextChanged", function(sel)
        local text = sel:GetText() or ""
        placeholder:SetShown(text == "")
        if self.query == text then return end
        self.query = text
        self:Refresh()
    end)
    search:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
    search:SetScript("OnEscapePressed", function(sel)
        sel:SetText("")
        sel:ClearFocus()
    end)
    self.searchBox = search

    local runScroll = CreateFrame("ScrollFrame", nil, left)
    runScroll:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -64)
    runScroll:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -16, 8)
    local runBody = CreateFrame("Frame", nil, runScroll)
    runBody:SetSize(max(1, runScroll:GetWidth()), 1)
    runScroll:SetScrollChild(runBody)
    runScroll:EnableMouseWheel(true)
    runScroll:SetScript("OnMouseWheel", function(sel, delta)
        sel:SetVerticalScroll(min(max(sel:GetVerticalScroll() - delta * 40, 0), sel:GetVerticalScrollRange()))
    end)
    runScroll:SetScript("OnSizeChanged", function(_, width) runBody:SetWidth(max(1, width)) end)
    runScroll:SetScript("OnScrollRangeChanged", function(sel)
        sel:SetVerticalScroll(min(sel:GetVerticalScroll(), sel:GetVerticalScrollRange()))
    end)
    Feedback:AddThumb(runScroll, -4)
    self.runScroll = runScroll
    self.runBody = runBody
    self.runRows = {}

    self.runsEmpty = Theme:Text(left, 12, "muted")
    self.runsEmpty:SetPoint("TOPLEFT", left, "TOPLEFT", 14, -76)
    self.runsEmpty:SetPoint("RIGHT", left, "RIGHT", -14, 0)
    self.runsEmpty:SetJustifyH("LEFT")
    self.runsEmpty:SetWordWrap(true)
    Theme:SetTrans(self.runsEmpty, "LID_RAIDHISTEMPTY")

    local right = Dashboard:CreateCard(panel, "LID_RAIDHISTDETAIL")
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
    right:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    self.detailCard = right

    local header = CreateFrame("Frame", nil, right)
    header:SetPoint("TOPLEFT", right, "TOPLEFT", 12, -30)
    header:SetPoint("TOPRIGHT", right, "TOPRIGHT", -12, -30)
    header:SetHeight(76)
    self.detailHeader = header

    local art = header:CreateTexture(nil, "ARTWORK")
    art:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -4)
    art:SetSize(88, 52)
    self.detailArt = art

    local deleteBtn = Members:CreateButton(right, "LID_FBDELETE")
    deleteBtn:SetPoint("TOPRIGHT", right, "TOPRIGHT", -10, -6)
    deleteBtn:SetSize(84, 22)
    deleteBtn:SetScript("OnClick", function()
        local run = self:FindSelected()
        if run then self:ConfirmDelete(run) end
    end)
    deleteBtn:Hide()
    self.deleteBtn = deleteBtn

    local title = Theme:Text(header, 15, "text")
    title:SetPoint("TOPLEFT", header, "TOPLEFT", 98, -2)
    title:SetPoint("RIGHT", header, "RIGHT", -8, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    self.detailTitle = title

    local sub = Theme:Text(header, 12, "muted")
    sub:SetPoint("TOPLEFT", header, "TOPLEFT", 98, -24)
    sub:SetPoint("RIGHT", header, "RIGHT", -8, 0)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(false)
    self.detailSub = sub

    local meta = Theme:Text(header, 12, "accent")
    meta:SetPoint("TOPLEFT", header, "TOPLEFT", 98, -44)
    meta:SetJustifyH("LEFT")
    self.detailMeta = meta

    local playersBtn = CreateFrame("Button", nil, header)
    playersBtn:SetPoint("LEFT", meta, "RIGHT", 14, 0)
    playersBtn:SetHeight(18)
    playersBtn.text = Theme:Text(playersBtn, 12, "muted")
    playersBtn.text:SetPoint("LEFT", playersBtn, "LEFT", 0, 0)
    playersBtn:SetScript("OnEnter", function(sel)
        local run = self:FindSelected()
        if run then self:ShowPlayersTooltip(sel, run) end
    end)
    playersBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.playersBtn = playersBtn

    self.qualityPills = {}
    local previous
    for index = #self.QUALITYFILTERS, 1, -1 do
        local quality = self.QUALITYFILTERS[index]
        local pill = Members:CreatePill(header, GuildHelper:Trans(self.QUALITYLABELS[quality]))
        pill.quality = quality
        pill.labelKey = self.QUALITYLABELS[quality]
        if previous then
            pill:SetPoint("RIGHT", previous, "LEFT", -6, 0)
        else
            pill:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 2)
        end

        pill:SetScript("OnClick", function()
            self.qualityFilter = quality
            self:Refresh()
        end)
        self.qualityPills[quality] = pill
        previous = pill
    end

    local divider = Theme:Line(right, "divider")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", right, "TOPLEFT", 12, -110)
    divider:SetPoint("TOPRIGHT", right, "TOPRIGHT", -12, -110)

    local detailScroll = CreateFrame("ScrollFrame", nil, right)
    detailScroll:SetPoint("TOPLEFT", right, "TOPLEFT", 10, -116)
    detailScroll:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -16, 8)
    local detailBody = CreateFrame("Frame", nil, detailScroll)
    detailBody:SetSize(max(1, detailScroll:GetWidth()), 1)
    detailScroll:SetScrollChild(detailBody)
    detailScroll:EnableMouseWheel(true)
    detailScroll:SetScript("OnMouseWheel", function(sel, delta)
        sel:SetVerticalScroll(min(max(sel:GetVerticalScroll() - delta * 40, 0), sel:GetVerticalScrollRange()))
    end)
    detailScroll:SetScript("OnSizeChanged", function(_, width) detailBody:SetWidth(max(1, width)) end)
    detailScroll:SetScript("OnScrollRangeChanged", function(sel)
        sel:SetVerticalScroll(min(sel:GetVerticalScroll(), sel:GetVerticalScrollRange()))
    end)
    Feedback:AddThumb(detailScroll, -4)
    self.detailScroll = detailScroll
    self.detailBody = detailBody
    self.bossRows = {}
    self.lootRows = {}

    self.detailEmpty = Theme:Text(right, 12, "muted")
    self.detailEmpty:SetPoint("TOPLEFT", right, "TOPLEFT", 14, -126)
    self.detailEmpty:SetPoint("RIGHT", right, "RIGHT", -14, 0)
    self.detailEmpty:SetJustifyH("LEFT")
    self.detailEmpty:SetWordWrap(true)
    Theme:SetTrans(self.detailEmpty, "LID_RAIDHISTSELECT")
end

function RaidHistory:FindSelected()
    if not self.selected then return nil end
    if self.testRuns[self.selected] then return self.testRuns[self.selected] end
    local store = self:GetStore()

    return store and store.runs[self.selected] or nil
end

function RaidHistory:GetRunRow(index)
    local row = self.runRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.runBody)
    row:SetPoint("TOPLEFT", self.runBody, "TOPLEFT", 0, -(index - 1) * self.RUNROW)
    row:SetPoint("TOPRIGHT", self.runBody, "TOPRIGHT", 0, -(index - 1) * self.RUNROW)
    row:SetHeight(self.RUNROW - 4)
    row.selectedBg = Theme:Round(row, "rowSelected", 6)
    row.selectedBg:SetShown(false)
    row.hoverBg = Theme:Round(row, "rowHover", 6)
    row.hoverBg:SetShown(false)
    row.art = row:CreateTexture(nil, "ARTWORK")
    row.art:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.art:SetSize(68, 44)
    row.title = Theme:Text(row, 13, "text")
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 82, -7)
    row.title:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)
    row.date = Theme:Text(row, 11, "muted")
    row.date:SetPoint("TOPLEFT", row, "TOPLEFT", 82, -25)
    row.date:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.date:SetJustifyH("LEFT")
    row.date:SetWordWrap(false)
    row.summary = Theme:Text(row, 11, "accent")
    row.summary:SetPoint("TOPLEFT", row, "TOPLEFT", 82, -41)
    row.summary:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.summary:SetJustifyH("LEFT")
    row.summary:SetWordWrap(false)
    row:SetScript("OnEnter", function(sel) if sel.runId ~= self.selected then sel.hoverBg:SetShown(true) end end)
    row:SetScript("OnLeave", function(sel) sel.hoverBg:SetShown(false) end)
    row:SetScript("OnClick", function(sel)
        self.selected = sel.runId
        self:Refresh()
    end)

    self.runRows[index] = row

    return row
end

function RaidHistory:GetBossRow(index)
    local row = self.bossRows[index]
    if row then return row end
    row = CreateFrame("Frame", nil, self.detailBody)
    row:SetHeight(self.BOSSROW)
    row.bg = Theme:Round(row, "control", 4)
    row.name = Theme:Text(row, 12, "accent")
    row.name:SetPoint("LEFT", row, "LEFT", 10, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.right = Theme:Text(row, 11, "muted")
    row.right:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.right:SetJustifyH("RIGHT")
    row.name:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
    self.bossRows[index] = row

    return row
end

function RaidHistory:GetLootRow(index)
    local row = self.lootRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.detailBody)
    row:SetHeight(self.LOOTROW)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.hoverBg = Theme:Round(row, "rowHover", 4)
    row.hoverBg:SetShown(false)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", row, "LEFT", 12, 0)
    row.icon:SetSize(18, 18)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.time = Theme:Text(row, 11, "muted")
    row.time:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.time:SetJustifyH("RIGHT")
    row.time:SetWidth(42)
    row.player = Theme:Text(row, 12, "text")
    row.player:SetPoint("RIGHT", row.time, "LEFT", -10, 0)
    row.player:SetJustifyH("RIGHT")
    row.player:SetWidth(150)
    row.player:SetWordWrap(false)
    row.itemText = Theme:Text(row, 12, "text")
    row.itemText:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.itemText:SetPoint("RIGHT", row.player, "LEFT", -10, 0)
    row.itemText:SetJustifyH("LEFT")
    row.itemText:SetWordWrap(false)
    row:SetScript("OnEnter", function(sel)
        sel.hoverBg:SetShown(true)
        if sel.itemLink then
            GameTooltip:SetOwner(sel, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetHyperlink, GameTooltip, sel.itemLink)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(sel)
        sel.hoverBg:SetShown(false)
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(sel, button)
        if button == "RightButton" and sel.playerName then
            local member = self:FindGuildMember(sel.playerName)
            if member then Members:OpenPlayerMenu(member, sel) end

            return
        end

        if IsModifiedClick and IsModifiedClick("CHATLINK") and sel.itemLink then
            if HandleModifiedItemClick then
                HandleModifiedItemClick(sel.itemLink)
            elseif ChatEdit_InsertLink then
                ChatEdit_InsertLink(sel.itemLink)
            end
        end
    end)

    self.lootRows[index] = row

    return row
end

function RaidHistory:Show(content)
    if not self.panel then self:Build(content) end
    self.panel:Show()
end

function RaidHistory:Hide()
    if self.panel then self.panel:Hide() end
end

function RaidHistory:ClearFocus()
    if self.searchBox then self.searchBox:ClearFocus() end
end

function RaidHistory:Refresh()
    if not self.panel or not self.panel:IsVisible() then return end
    for _, quality in ipairs(self.QUALITYFILTERS) do
        local pill = self.qualityPills[quality]
        if pill then
            Members:SetPillText(pill, GuildHelper:Trans(pill.labelKey))
            Members:SetPillActive(pill, self.qualityFilter == quality)
        end
    end

    local runs = self:GetFilteredRuns()
    local selectedRun
    for _, run in ipairs(runs) do
        if run.id == self.selected then
            selectedRun = run
            break
        end
    end

    if not selectedRun then
        selectedRun = runs[1]
        self.selected = selectedRun and selectedRun.id or nil
    end

    for index, run in ipairs(runs) do
        local row = self:GetRunRow(index)
        row.runId = run.id
        local texture, texCoords = Groups:GetDungeonArt(nil, run.instanceID)
        row.art:SetTexture(texture)
        row.art:SetTexCoord(unpack(texCoords or {0, 1, 0, 1}))
        row.art:SetShown(texture ~= nil)
        local left = texture and 82 or 10
        row.title:SetPoint("TOPLEFT", row, "TOPLEFT", left, -7)
        row.date:SetPoint("TOPLEFT", row, "TOPLEFT", left, -25)
        row.summary:SetPoint("TOPLEFT", row, "TOPLEFT", left, -41)
        row.title:SetText(self:GetRunTitle(run))
        row.date:SetText(date("%d.%m.%Y %H:%M", run.started or 0))
        local bossCount = self:CountMap(run.bosses)
        local lootCount = self:CountRunLoot(run, self.qualityFilter)
        row.summary:SetText(format(GuildHelper:Trans("LID_RAIDHISTSUMMARY"), bossCount, lootCount))
        row.selectedBg:SetShown(run.id == self.selected)
        row.hoverBg:SetShown(false)
        row:Show()
    end

    for index = #runs + 1, #self.runRows do self.runRows[index]:Hide() end
    self.runBody:SetHeight(max(1, #runs * self.RUNROW))
    self.runsEmpty:SetShown(#runs == 0)

    self:RefreshDetail(selectedRun)
end

function RaidHistory:RefreshDetail(run)
    local hasRun = run ~= nil
    self.detailArt:SetShown(false)
    self.deleteBtn:SetShown(hasRun and (run.test == true or GuildHelper:IsGuildOfficer()))
    self.playersBtn:SetShown(false)
    if not hasRun then
        self.detailTitle:SetText("")
        self.detailSub:SetText("")
        self.detailMeta:SetText("")
        for _, row in ipairs(self.bossRows) do row:Hide() end
        for _, row in ipairs(self.lootRows) do row:Hide() end
        self.detailBody:SetHeight(1)
        Theme:SetTrans(self.detailEmpty, "LID_RAIDHISTSELECT")
        self.detailEmpty:Show()

        return
    end

    local texture, texCoords = Groups:GetDungeonArt(nil, run.instanceID)
    self.detailArt:SetTexture(texture)
    self.detailArt:SetTexCoord(unpack(texCoords or {0, 1, 0, 1}))
    self.detailArt:SetShown(texture ~= nil)
    local textLeft = texture and 98 or 0
    self.detailTitle:SetPoint("TOPLEFT", self.detailHeader, "TOPLEFT", textLeft, -2)
    self.detailSub:SetPoint("TOPLEFT", self.detailHeader, "TOPLEFT", textLeft, -24)
    self.detailMeta:SetPoint("TOPLEFT", self.detailHeader, "TOPLEFT", textLeft, -44)
    self.detailTitle:SetText(self:GetRunTitle(run))

    local started = run.started or 0
    local updated = run.updated or started
    local timeText = date("%d.%m.%Y · %H:%M", started)
    if updated > started + 60 then
        timeText = timeText .. " – " .. date("%H:%M", updated)
    end

    self.detailSub:SetText(timeText)
    local bossCount = self:CountMap(run.bosses)
    local lootCount = self:CountRunLoot(run, self.qualityFilter)
    self.detailMeta:SetText(format(GuildHelper:Trans("LID_RAIDHISTSUMMARY"), bossCount, lootCount))

    local playerCount = self:CountMap(run.players)
    if playerCount > 0 then
        self.playersBtn.text:SetText(format(GuildHelper:Trans("LID_RAIDHISTPLAYERS"), playerCount))
        self.playersBtn:SetWidth(max(60, self.playersBtn.text:GetStringWidth() + 4))
        self.playersBtn:Show()
    end

    local query = strlower(strtrim(self.query or ""))
    local entries = self:BuildDetailRows(run, query)
    local y, bossSlot, lootSlot = 0, 0, 0
    for _, entry in ipairs(entries) do
        if entry.kind == "boss" then
            if y > 0 then y = y + 6 end
            bossSlot = bossSlot + 1
            local row = self:GetBossRow(bossSlot)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self.detailBody, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", self.detailBody, "TOPRIGHT", 0, -y)
            row.name:SetText(entry.name)
            local rightParts = {}
            if entry.count > 0 then tinsert(rightParts, format(GuildHelper:Trans("LID_RAIDHISTITEMS"), entry.count)) end
            if entry.time then tinsert(rightParts, date("%H:%M", entry.time)) end
            row.right:SetText(table.concat(rightParts, " · "))
            row:Show()
            y = y + self.BOSSROW + 2
        else
            lootSlot = lootSlot + 1
            local row = self:GetLootRow(lootSlot)
            local item = entry.item
            local itemName, itemLink, icon = self:GetItemDisplay(item)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self.detailBody, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", self.detailBody, "TOPRIGHT", 0, -y)
            row.itemLink = itemLink
            row.playerName = item.player
            row.icon:SetTexture(icon)
            local prefix = (item.count or 1) > 1 and (item.count .. "x ") or ""
            row.itemText:SetText(self:QualityColor(item.quality or 3) .. prefix .. "[" .. itemName .. "]|r")
            row.player:SetText(self:ColorPlayer(item.player, item.class))
            row.time:SetText(date("%H:%M", item.time or started))
            row.hoverBg:SetShown(false)
            row:Show()
            y = y + self.LOOTROW
        end
    end

    for index = bossSlot + 1, #self.bossRows do self.bossRows[index]:Hide() end
    for index = lootSlot + 1, #self.lootRows do self.lootRows[index]:Hide() end
    self.detailBody:SetHeight(max(1, y + 6))
    if #entries == 0 then
        Theme:SetTrans(self.detailEmpty, "LID_RAIDHISTNOLOOT")
        self.detailEmpty:Show()
    else
        self.detailEmpty:Hide()
    end
end

function RaidHistory:ToggleTestRuns()
    if next(self.testRuns) ~= nil then
        wipe(self.testRuns)
        self.selected = nil
        self:Changed()

        return false
    end

    local now = self:Now()
    local own = self:OwnDisplayName() or "Player"
    local _, ownClass = UnitClass and UnitClass("player")
    ownClass = GuildHelper:CanAccessValue(ownClass) and ownClass or "WARRIOR"
    local hyjalId = GuildHelper:IsForever() and 2981 or 409
    local run1 = {
        id = "test-1",
        test = true,
        instanceID = 249,
        instanceName = self:GetInstanceName(249, GuildHelper:Trans("LID_RAIDONYXIA")),
        difficultyID = 0,
        started = now - 7200,
        updated = now - 6600,
        players = {
            [Groups:Name(own) or "player"] = {name = own, class = ownClass},
            ["thrall"] = {name = "Thrall", class = "SHAMAN"},
            ["jaina"] = {name = "Jaina", class = "MAGE"}
        },
        bosses = {
            ["1084"] = {id = 1084, name = "Onyxia", time = now - 6900}
        },
        loot = {}
    }

    self:AddLootToRun(run1, {time = now - 6880, itemID = 16909, quality = 4, count = 1, player = own, class = ownClass, bossId = 1084, bossName = "Onyxia", seq = 1})
    self:AddLootToRun(run1, {time = now - 6870, itemID = 18423, quality = 4, count = 1, player = "Thrall", class = "SHAMAN", bossId = 1084, bossName = "Onyxia", seq = 1})
    self:AddLootToRun(run1, {time = now - 6860, itemID = 17966, quality = 3, count = 1, player = "Jaina", class = "MAGE", bossId = 1084, bossName = "Onyxia", seq = 1})

    local run2 = {
        id = "test-2",
        test = true,
        instanceID = hyjalId,
        instanceName = self:GetInstanceName(hyjalId, GuildHelper:Trans("LID_RAIDHYJAL")),
        difficultyID = 0,
        started = now - 90000,
        updated = now - 84000,
        players = {
            [Groups:Name(own) or "player"] = {name = own, class = ownClass},
            ["sylvanas"] = {name = "Sylvanas", class = "HUNTER"}
        },
        bosses = {
            ["663"] = {id = 663, name = "Lucifron", time = now - 88000},
            ["672"] = {id = 672, name = "Ragnaros", time = now - 84500}
        },
        loot = {}
    }

    self:AddLootToRun(run2, {time = now - 87950, itemID = 16800, quality = 4, count = 1, player = own, class = ownClass, bossId = 663, bossName = "Lucifron", seq = 1})
    self:AddLootToRun(run2, {time = now - 84450, itemID = 19019, quality = 5, count = 1, player = "Sylvanas", class = "HUNTER", bossId = 672, bossName = "Ragnaros", seq = 1})
    self:AddLootToRun(run2, {time = now - 86000, itemID = 17010, quality = 3, count = 2, player = own, class = ownClass, bossId = 0, bossName = "", seq = 1})

    self.testRuns[run1.id] = run1
    self.testRuns[run2.id] = run2
    self.selected = run1.id
    self:Changed()

    return true
end

GuildHelper:AddSlash("ghraidtest", function()
    if not GuildHelper.FeedbackShare or not GuildHelper.FeedbackShare:IsDeveloper() then return end
    local on = RaidHistory:ToggleTestRuns()
    print("|cff33ff99[GuildHelper RaidHistory]|r Test data " .. (on and "added" or "cleared"))
end)

GuildHelper.Window:OnRebuild(function() RaidHistory.panel = nil end)
GuildHelper.Theme:OnRefresh(function() RaidHistory:Refresh() end)

RaidHistory.events = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_GUILD_UPDATE", "GROUP_ROSTER_UPDATE", "CHAT_MSG_LOOT", "GET_ITEM_INFO_RECEIVED", "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "ENCOUNTER_LOOT_RECEIVED"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then
        RaidHistory.events:RegisterEvent(event)
    end
end

RaidHistory.events:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5, arg6, ...)
    if event == "ENCOUNTER_START" then
        local instanceID = RaidHistory:GetInstance()
        if instanceID and GuildHelper:CanAccessValues(arg1, arg2) then
            RaidHistory.inEncounter = {id = arg1, name = arg2, instanceID = instanceID, time = RaidHistory:Now()}
        end
    elseif event == "ENCOUNTER_END" then
        RaidHistory.inEncounter = nil
        if GuildHelper:CanAccessValues(arg1, arg2, arg5) and (arg5 == 1 or arg5 == true) then
            RaidHistory:OnBossKill(arg1, arg2)
        end
    elseif event == "BOSS_KILL" then
        if GuildHelper:CanAccessValues(arg1, arg2) then
            RaidHistory:OnBossKill(arg1, arg2)
        end
    elseif event == "ENCOUNTER_LOOT_RECEIVED" then
        RaidHistory:OnEncounterLoot(arg1, arg2, arg3, arg4, arg5, arg6)
    elseif event == "CHAT_MSG_LOOT" then
        RaidHistory:OnChatLoot(arg1, arg2, arg3, arg4, arg5, arg6, ...)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if RaidHistory.panel and RaidHistory.panel:IsVisible() then RaidHistory:Changed() end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        local instanceID, _, difficultyID = RaidHistory:GetInstance()
        if not instanceID then
            RaidHistory.lastBoss = nil
            RaidHistory.inEncounter = nil
        else
            local store = RaidHistory:GetStore()
            local existing = store and RaidHistory:FindActiveRun(store, instanceID, difficultyID, RaidHistory:Now())
            if existing then
                local changed = RaidHistory:CollectRaidPlayers(existing)
                RaidHistory:AnnounceRaidRun(existing)
                if changed and RaidHistory:HasContent(existing) then
                    RaidHistory:SchedulePlayersSend(existing)
                    RaidHistory:Changed()
                end
            end
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        local instanceID, _, difficultyID = RaidHistory:GetInstance()
        if instanceID then
            local store = RaidHistory:GetStore()
            local existing = store and RaidHistory:FindActiveRun(store, instanceID, difficultyID, RaidHistory:Now())
            if existing and RaidHistory:CollectRaidPlayers(existing) and RaidHistory:HasContent(existing) then
                RaidHistory:SchedulePlayersSend(existing)
                RaidHistory:Changed()
            end
        end
    elseif event == "PLAYER_GUILD_UPDATE" or event == "PLAYER_LOGIN" then
        RaidHistory:GetStore()
        RaidHistory:ScheduleLoginRequest()
    end
end)
