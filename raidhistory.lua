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
    SESSIONGAP_SPLIT = 2 * 3600,
    LOCKOUTWINDOW = 14 * 86400,
    LOCKOUTREQUESTCOOLDOWN = 5,
    FREEZEFALLBACK = 7 * 86400,
    FREEZEGRACE = 4 * 3600,
    ZTIMEOUT = 60,
    MTIMEOUT = 30,
    MAXZCHUNKS = 99,
    MAXZBUFFERS = 24,
    MAXMBUFFERS = 24,
    MAXMTOKENS = 64,
    MAXCOMPACTPLAYERS = 120,
    B36CHARS = "0123456789abcdefghijklmnopqrstuvwxyz",
    TRADEWINDOW = 4 * 3600,
    BOSSLOOTWINDOW = 300,
    LOCALDEDUPE = 3,
    REMOTEDEDUPE = 30,
    SEQWINDOW = 60,
    REPLAYDAYS = 30,
    REPLAYMAXRUNS = 25,
    REQUESTCOOLDOWN = 120,
    SAMEDIGESTCOOLDOWN = 180,
    ANSWERCOOLDOWN = 300,
    PRUNECOOLDOWN = 30,
    ROSTERCOOLDOWN = 1,
    LOGINREQUESTDELAY = 14,
    DELETEDKEEP = 30 * 86400,
    MINGUILDCOUNT = 5,
    MINGUILDMIN = 2,
    COLUMN = 330,
    RUNROW = 64,
    BOSSROW = 26,
    LOOTROW = 26,
    TRADEROW = 22,
    ATTENDROW = 28,
    ATTENDWINDOWS = {30, 60, 0},
    ATTENDLABELS = {[30] = "LID_RAIDHISTDAYS30", [60] = "LID_RAIDHISTDAYS60", [0] = "LID_FBALL"},
    QUALITYFILTERS = {3, 4, 5},
    QUALITYLABELS = {[3] = "LID_RAIDHISTQ3", [4] = "LID_RAIDHISTQ4", [5] = "LID_RAIDHISTQ5"},
    ROLECODES = {
        TANK = "T",
        HEALER = "H",
        DAMAGER = "D"
    },
    ROLEORDER = {
        TANK = 1,
        HEALER = 2,
        DAMAGER = 3
    },
    MASTERLOOTICON = "Interface\\GroupFrame\\UI-Group-MasterLooter",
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
    view = "runs",
    attendDays = 60,
    attendQuery = "",
    pendingSend = {},
    replay = {},
    recentLocal = {},
    raidSent = {},
    mergedInto = {},
    roleTracker = {},
    expandedLoot = {},
    pendingTrades = {},
    incomingM = {},
    incomingZ = {},
    normalizedRuns = setmetatable({}, {__mode = "k"}),
    memberIndexVersion = 0,
    testRuns = {}
}

GuildHelper.RaidHistory = RaidHistory

RaidHistory.CODECLASSES = {}
for classFile, code in pairs(RaidHistory.CLASSCODES) do
    RaidHistory.CODECLASSES[code] = classFile
end

RaidHistory.CODEROLES = {}
for role, code in pairs(RaidHistory.ROLECODES) do
    RaidHistory.CODEROLES[code] = role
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
        self.lastReplay = nil
        self.lastRequest = nil
        self.heardRemoteAt = nil
        self.heardSameDigestAt = nil
        self.catchupPending = nil
        self.catchupTarget = nil
        self.emptyFallbackPending = nil
        self.lastPrune = nil
        self.lastRosterSync = nil
        self.rosterSyncQueued = nil
        self.digestCache = nil
        self.selected = nil
        self.raidSent = {}
        self.mergedInto = {}
        self.roleTracker = {}
        self.expandedLoot = {}
        self.pendingTrades = {}
        self.incomingM = {}
        self.incomingZ = {}
        self.normalizedRuns = setmetatable({}, {__mode = "k"})
        self.activeTrade = nil
        self.pendingTrade = nil
        self.lastLockoutRequest = nil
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
    self.lastPrune = GetTime()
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
            self.digestCache = nil
        else
            run.bosses = type(run.bosses) == "table" and run.bosses or {}
            run.loot = type(run.loot) == "table" and run.loot or {}
            run.players = type(run.players) == "table" and run.players or {}
            self:NormalizeRunPlayers(run)
            if next(run.bosses) == nil and next(run.loot) == nil and now - (run.updated or run.started) > 3600 then
                store.runs[id] = nil
                self.digestCache = nil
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

    self.digestCache = nil
end

function RaidHistory:PruneIfNeeded(store, created)
    if not store then return end
    if created and self:CountMap(store.runs) > self.MAXRUNS then
        self:Prune(store)

        return
    end

    local now = GetTime()
    if not self.lastPrune or now - self.lastPrune >= self.PRUNECOOLDOWN then
        self:Prune(store)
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

function RaidHistory:EncodeRole(role)
    if type(role) ~= "string" then return "" end

    return self.ROLECODES[role] or ""
end

function RaidHistory:DecodeRole(code)
    if type(code) ~= "string" or code == "" then return nil end

    return self.CODEROLES[code] or (self.ROLECODES[code] and code) or nil
end

function RaidHistory:DominantRole(roles)
    if type(roles) ~= "table" then return nil end
    local bestRole, bestScore = nil, 0
    for _, role in ipairs({"TANK", "HEALER", "DAMAGER"}) do
        local score = tonumber(roles[role]) or 0
        if score > bestScore then
            bestRole, bestScore = role, score
        end
    end

    return bestRole
end

function RaidHistory:RoleIcon(role)
    local Specs = GuildHelper.Specs
    local info = role and Specs and Specs.GetRole and Specs:GetRole(role)
    if not info then return "" end

    return Specs:GetIconString(Specs.ROLEICONS, info.coords, 14)
end

function RaidHistory:MasterLootIcon()
    return format("|T%s:14:14:0:0|t ", self.MASTERLOOTICON)
end

function RaidHistory:ResolveUnitRole(unit, raidIndex)
    if UnitGroupRolesAssigned then
        local ok, role = pcall(UnitGroupRolesAssigned, unit)
        if ok and GuildHelper:CanAccessValue(role) and self.ROLECODES[role] then return role end
    end

    if raidIndex and GetRaidRosterInfo then
        local ok, _, _, _, _, _, _, _, _, _, raidRole, _, combatRole = pcall(GetRaidRosterInfo, raidIndex)
        if ok then
            if GuildHelper:CanAccessValue(combatRole) and self.ROLECODES[combatRole] then return combatRole end
            if GuildHelper:CanAccessValue(raidRole) and raidRole == "MAINTANK" then return "TANK" end
        end
    end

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
    if name:find("|", 1, true) or name:find("[", 1, true) then
        name = name:match("|h%[?([^%]|]+)%]?|h") or name
        name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%[%]]", "")
    end

    local dash = name:find("-", 1, true)
    local short = dash and strsub(name, 1, dash - 1) or name
    short = strtrim(short)
    if short == "" then return nil end

    return short
end

function RaidHistory:OwnDisplayName()
    local own = Sync:GetOwnName()
    if own then return self:ShortPlayerName(own) end
    local name = UnitName and UnitName("player")

    return self:ShortPlayerName(name)
end

function RaidHistory:GetUnitDisplayName(unit)
    local getName = UnitNameUnmodified or UnitName
    if not getName then return nil, nil end
    local ok, name, second = pcall(getName, unit)
    if not ok or not GuildHelper:CanAccessValues(name, second) or type(name) ~= "string" or name == "" then
        return nil, nil
    end

    if GuildHelper:IsForever() then
        if not name:find(" ", 1, true) and type(second) == "string" and second ~= "" then
            return name .. " " .. second, nil
        end

        return self:ShortPlayerName(name) or name, nil
    end

    local realm = type(second) == "string" and second ~= "" and second or nil
    local full = realm and (name .. "-" .. realm) or name

    return self:ShortPlayerName(name) or name, full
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
            local unitDisplay, unitFull = self:GetUnitDisplayName(unit)
            if unitDisplay then
                local unitKey = Groups:Name(unitFull or unitDisplay)
                if unitKey == key or unitDisplay == short then
                    local _, classFile = UnitClass(unit)
                    if GuildHelper:CanAccessValue(classFile) and type(classFile) == "string" and classFile ~= "" then return classFile end
                end
            end
        end
    end

    local member = self:FindGuildMember(short, guid)
    if member and member.classFile then return member.classFile end

    return nil
end

function RaidHistory:GetMemberIndex()
    local list = Members.list
    if #list == 0 and (not GetNumGuildMembers or (GetNumGuildMembers() or 0) > 0) then
        Members:ScanIfNeeded()
        list = Members.list
    end

    local nameIndex = Members.GetNameIndex and Members:GetNameIndex() or nil
    local count = #list
    local firstMember = list[1]
    local lastMember = list[count]
    local cached = self.memberIndex
    if cached and cached.source == nameIndex and cached.list == list and cached.count == count
        and cached.first == firstMember and cached.last == lastMember then
        return cached
    end

    local byGUID = {}
    local byKey = nameIndex and nameIndex.keys or {}
    local byFirstSingle = {}
    local byFirstMulti = {}
    local isForever = GuildHelper:IsForever()
    for index = 1, count do
        local member = list[index]
        local mGuid = member.guid
        if mGuid and GuildHelper:CanAccessValue(mGuid) then
            byGUID[mGuid] = member
        end

        if not nameIndex and member.name then
            local mKey = Groups:Name(member.name)
            if mKey and byKey[mKey] == nil then byKey[mKey] = member end
        end

        if isForever then
            local mShort = member.short or self:ShortPlayerName(member.name)
            local first = mShort and mShort:match("^%S+")
            if first then
                local fl = strlower(first)
                local prev = byFirstSingle[fl]
                if prev == nil then
                    byFirstSingle[fl] = member
                elseif prev == false then
                    tinsert(byFirstMulti[fl], member)
                elseif prev ~= member then
                    byFirstSingle[fl] = false
                    byFirstMulti[fl] = {prev, member}
                end
            end
        end
    end

    self.memberIndexVersion = (self.memberIndexVersion or 0) + 1
    local idx = {
        source = nameIndex,
        list = list,
        count = count,
        first = firstMember,
        last = lastMember,
        version = self.memberIndexVersion,
        byGUID = byGUID,
        byKey = byKey,
        byFirstSingle = byFirstSingle,
        byFirstMulti = byFirstMulti
    }

    self.memberIndex = idx

    return idx
end

function RaidHistory:FindGuildMemberByGUID(guid)
    if type(guid) ~= "string" or guid == "" or not GuildHelper:CanAccessValue(guid) then return nil end

    return self:GetMemberIndex().byGUID[guid]
end

function RaidHistory:FindGuildMember(name, guid, classFile)
    local idx = self:GetMemberIndex()
    if type(guid) == "string" and guid ~= "" and GuildHelper:CanAccessValue(guid) then
        local byGuid = idx.byGUID[guid]
        if byGuid then return byGuid end
    end

    local short = self:ShortPlayerName(name)
    local key = short and Groups:Name(short) or Groups:Name(name)
    if not key then return nil end
    local found = idx.byKey[key]
    if found then return found end
    if Members.FindByName and type(name) == "string" and name:find("-", 1, true) then
        found = Members:FindByName(name)
        if found then return found end
    end

    if GuildHelper:IsForever() and short and not short:find("%s") then
        local fl = strlower(short)
        local single = idx.byFirstSingle[fl]
        if single and single ~= false then return single end
        if single == false and type(classFile) == "string" and classFile ~= "" then
            local classMatch
            for _, member in ipairs(idx.byFirstMulti[fl]) do
                if member.classFile == classFile then
                    if classMatch then return nil end
                    classMatch = member
                end
            end

            if classMatch then return classMatch end
        end
    end

    return nil
end

function RaidHistory:ResolvePlayerName(name, guid, classFile, isSelf)
    local short = self:ShortPlayerName(name)
    local member = self:FindGuildMember(short or name, guid, classFile)
    if member and member.name then
        local memberShort = self:ShortPlayerName(member.name)
        if memberShort then return memberShort, member end
    end

    if isSelf then
        local own = self:OwnDisplayName()
        if own and (not short or (GuildHelper:IsForever() and own:find("%s") and not short:find("%s"))) then
            return own, nil
        end
    end

    return short, nil
end

function RaidHistory:GetMasterLooterInfo()
    local method, partyID, raidID
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        local ok, m, p, r = pcall(C_PartyInfo.GetLootMethod)
        if ok and GuildHelper:CanAccessValues(m, p, r) then
            method, partyID, raidID = m, p, r
        end
    elseif GetLootMethod then
        local ok, m, p, r = pcall(GetLootMethod)
        if ok and GuildHelper:CanAccessValues(m, p, r) then
            method, partyID, raidID = m, p, r
        end
    end

    local masterEnum = Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter or 2
    local isMaster = method == "master" or method == masterEnum
    if not isMaster then return false, nil, nil end

    local unit
    if type(raidID) == "number" and raidID >= 1 then
        unit = "raid" .. raidID
    elseif partyID == 0 then
        unit = "player"
    elseif type(partyID) == "number" and partyID >= 1 then
        unit = "party" .. partyID
    end

    if not unit and IsInRaid and IsInRaid() and GetRaidRosterInfo then
        local count = GetNumGroupMembers and GetNumGroupMembers() or 0
        for index = 1, count do
            local ok, _, _, _, _, _, _, _, _, _, _, isML = pcall(GetRaidRosterInfo, index)
            if ok and GuildHelper:CanAccessValue(isML) and isML == true then
                unit = "raid" .. index
                break
            end
        end
    end

    if not unit or not UnitExists or not UnitExists(unit) then return true, nil, nil end
    local mlGUID = UnitGUID and UnitGUID(unit)
    if not GuildHelper:CanAccessValue(mlGUID) then mlGUID = nil end
    local mlName = self:GetUnitDisplayName(unit)
    local isSelf = unit == "player" or (UnitIsUnit and UnitIsUnit(unit, "player"))
    local resolvedName = self:ResolvePlayerName(mlName, mlGUID, nil, isSelf)

    return true, resolvedName or mlName, mlGUID
end

function RaidHistory:IsMasterLooter(playerName, guid)
    local isMaster, mlName, mlGUID = self:GetMasterLooterInfo()
    if not isMaster then return false end
    if type(guid) == "string" and guid ~= "" and GuildHelper:CanAccessValue(guid) and type(mlGUID) == "string" and mlGUID ~= "" then
        return guid == mlGUID
    end

    if not mlName then return false end
    local mlKey = Groups:Name(mlName)
    local playerShort = self:ShortPlayerName(playerName) or playerName
    local playerKey = Groups:Name(playerShort)
    if mlKey and playerKey and mlKey == playerKey then return true end
    if GuildHelper:IsForever() and type(playerShort) == "string" then
        local mlFirst = mlName:match("^%S+")
        local pFirst = playerShort:match("^%S+")
        if mlFirst and pFirst and strlower(mlFirst) == strlower(pFirst) then
            local mlHasSpace = mlName:find("%s") ~= nil
            local pHasSpace = playerShort:find("%s") ~= nil
            if mlHasSpace ~= pHasSpace then return true end
        end
    end

    return false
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

    if type(guid) == "string" and GuildHelper:CanAccessValue(guid) and guid ~= "" and self:GetMemberIndex().byGUID[guid] then
        return true
    end

    if fullName and self:FindGuildMember(fullName) then return true end

    return false
end

function RaidHistory:ScanRaidComposition()
    local total, guildCount = 0, 0
    local seen, seenGUID, guildPlayers = {}, {}, {}
    local myGuild, myRealm = self:GetOwnGuildInfo()
    local byGUID = self:GetMemberIndex().byGUID

    local function inspectUnit(unit, raidIndex)
        if not UnitExists or not UnitExists(unit) then return end
        local unitDisplay, unitFull = self:GetUnitDisplayName(unit)
        local _, classFile = UnitClass(unit)
        if not unitDisplay or not GuildHelper:CanAccessValue(classFile) then return end
        local guid = UnitGUID and UnitGUID(unit)
        if not GuildHelper:CanAccessValue(guid) then guid = nil end
        if guid and seenGUID[guid] then return end
        local isSelf = unit == "player" or (UnitIsUnit and UnitIsUnit(unit, "player"))
        local member = guid and byGUID[guid] or nil
        local full = unitFull or unitDisplay
        local classValid = type(classFile) == "string" and classFile ~= "" and classFile or nil
        if not member then member = self:FindGuildMember(full, nil, classValid) end
        local displayName = (member and member.name and self:ShortPlayerName(member.name))
            or (isSelf and self:OwnDisplayName())
            or unitDisplay
        local key = Groups:Name(displayName)
        if not key or seen[key] then return end
        seen[key] = true
        if guid then seenGUID[guid] = true end
        total = total + 1
        if member or self:IsRaidUnitInGuild(unit, myGuild, myRealm, full, guid) then
            guildCount = guildCount + 1
            guildPlayers[key] = {
                name = displayName,
                class = classValid or (member and member.classFile) or nil,
                role = self:ResolveUnitRole(unit, raidIndex)
            }
        end
    end

    if IsInRaid and IsInRaid() then
        local count = GetNumGroupMembers and GetNumGroupMembers() or 0
        for index = 1, count do inspectUnit("raid" .. index, index) end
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

function RaidHistory:MergePlayerData(target, source)
    if not target or not source then return false end
    local changed = false
    if source.class and not target.class then
        target.class = source.class
        changed = true
    end

    if type(source.roles) == "table" and next(source.roles) ~= nil then
        target.roles = type(target.roles) == "table" and target.roles or {}
        for role, score in pairs(source.roles) do
            if self.ROLECODES[role] and type(score) == "number" and score > 0 then
                target.roles[role] = (target.roles[role] or 0) + score
                changed = true
            end
        end

        local dominant = self:DominantRole(target.roles)
        if dominant and dominant ~= target.role then
            target.role = dominant
            changed = true
        end
    elseif source.role and self.ROLECODES[source.role] and not target.role then
        target.role = source.role
        changed = true
    end

    return changed
end

function RaidHistory:FindRunFullNameMatch(run, firstName, classFile)
    if not GuildHelper:IsForever() or not run or type(run.players) ~= "table" or type(firstName) ~= "string" or firstName == "" then
        return nil, nil
    end

    local targetFirst = strlower(firstName)
    local matchKey, matchEntry
    for pKey, pData in pairs(run.players) do
        local pName = type(pData) == "table" and pData.name
        if type(pName) == "string" and pName:find("%s") then
            local pFirst = pName:match("^%S+")
            if pFirst and strlower(pFirst) == targetFirst then
                local classOk = not classFile or not pData.class or pData.class == classFile
                if classOk then
                    if matchKey then return nil, nil end
                    matchKey, matchEntry = pKey, pData
                end
            end
        end
    end

    return matchKey, matchEntry
end

function RaidHistory:NormalizeRunPlayers(run)
    if not GuildHelper:IsForever() or not run or type(run.players) ~= "table" then return false end
    local idx = self:GetMemberIndex()
    if self.normalizedRuns and self.normalizedRuns[run] == idx.version then return false end
    local singleKeys = {}
    for pKey, pData in pairs(run.players) do
        local pName = type(pData) == "table" and pData.name
        if type(pName) == "string" and pName ~= "" and not pName:find("%s") then
            tinsert(singleKeys, pKey)
        end
    end

    if #singleKeys == 0 then
        if self.normalizedRuns then self.normalizedRuns[run] = idx.version end

        return false
    end

    local changed = false
    local tracker = self.roleTracker[run.id]
    for _, oldKey in ipairs(singleKeys) do
        local oldEntry = run.players[oldKey]
        if oldEntry then
            local resolved = self:ResolvePlayerName(oldEntry.name, nil, oldEntry.class)
            local targetKey, targetEntry
            if resolved and resolved:find("%s") then
                local cleanResolved = self:CleanPlayerField(resolved, 40)
                local resolvedKey = cleanResolved ~= "" and Groups:Name(cleanResolved) or nil
                if resolvedKey and resolvedKey ~= oldKey then
                    targetKey = resolvedKey
                    targetEntry = run.players[resolvedKey]
                    if not targetEntry then
                        targetEntry = {name = cleanResolved, class = oldEntry.class, role = oldEntry.role, roles = oldEntry.roles}
                        run.players[resolvedKey] = targetEntry
                    else
                        self:MergePlayerData(targetEntry, oldEntry)
                    end
                end
            end

            if not targetKey then
                local existingKey, existingEntry = self:FindRunFullNameMatch(run, oldEntry.name, oldEntry.class)
                if existingKey and existingKey ~= oldKey and existingEntry then
                    targetKey = existingKey
                    targetEntry = existingEntry
                    self:MergePlayerData(targetEntry, oldEntry)
                end
            end

            if targetKey and targetKey ~= oldKey then
                run.players[oldKey] = nil
                if tracker and tracker[oldKey] then
                    if not tracker[targetKey] then tracker[targetKey] = tracker[oldKey] end
                    tracker[oldKey] = nil
                end

                changed = true
            end
        end
    end

    if self.normalizedRuns then self.normalizedRuns[run] = idx.version end
    if changed then self.digestCache = nil end

    return changed
end

function RaidHistory:AddPlayerToRun(run, name, classFile, role, fromRemote)
    if not run then return false, nil end
    classFile = type(classFile) == "string" and classFile:match("^%u+$") and classFile or nil
    role = type(role) == "string" and self.ROLECODES[role] and role or nil
    local isForever = GuildHelper:IsForever()
    run.players = run.players or {}
    local quickShort = self:ShortPlayerName(name)
    local quickKey = quickShort and Groups:Name(quickShort)
    if quickKey and run.players[quickKey] and (not isForever or quickShort:find(" ", 1, true)) then
        local existing = run.players[quickKey]
        local changed = false
        if classFile and not existing.class then
            existing.class = classFile
            changed = true
        end

        if role then
            if not existing.role then
                existing.role = role
                changed = true
            elseif fromRemote and existing.role ~= role and (type(existing.roles) ~= "table" or next(existing.roles) == nil) then
                existing.role = role
                changed = true
            end
        end

        if changed then self.digestCache = nil end

        return changed, quickKey
    end

    local resolved = self:ResolvePlayerName(name, nil, classFile) or quickShort or name
    local cleanName = self:CleanPlayerField(resolved, 40)
    local key = cleanName ~= "" and Groups:Name(cleanName) or nil
    if not key then return false, nil end
    if isForever and not cleanName:find("%s") then
        local fullKey, fullEntry = self:FindRunFullNameMatch(run, cleanName, classFile)
        if fullKey and fullEntry then
            key = fullKey
            cleanName = fullEntry.name
        end
    end

    local changed = false
    if isForever and cleanName:find("%s") then
        local firstName = cleanName:match("^%S+")
        local firstKey = firstName and Groups:Name(firstName)
        local firstEntry = firstKey and firstKey ~= key and run.players[firstKey]
        if firstEntry and (not classFile or not firstEntry.class or firstEntry.class == classFile) then
            local target = run.players[key]
            if not target then
                target = {name = cleanName, class = classFile or firstEntry.class, role = firstEntry.role, roles = firstEntry.roles}
                run.players[key] = target
            else
                self:MergePlayerData(target, firstEntry)
            end

            run.players[firstKey] = nil
            local tracker = self.roleTracker[run.id]
            if tracker and tracker[firstKey] then
                if not tracker[key] then tracker[key] = tracker[firstKey] end
                tracker[firstKey] = nil
            end

            changed = true
        end
    end

    local existing = run.players[key]
    if not existing then
        run.players[key] = {name = cleanName, class = classFile, role = role}
        if self.normalizedRuns and isForever and not cleanName:find("%s") then
            self.normalizedRuns[run] = nil
        end

        self.digestCache = nil

        return true, key
    end

    if classFile and not existing.class then
        existing.class = classFile
        changed = true
    end

    if role then
        if not existing.role then
            existing.role = role
            changed = true
        elseif fromRemote and existing.role ~= role and (type(existing.roles) ~= "table" or next(existing.roles) == nil) then
            existing.role = role
            changed = true
        end
    end

    if changed then self.digestCache = nil end

    return changed, key
end

function RaidHistory:CollectRaidPlayers(run, bossBonus)
    if not run then return false end
    local _, _, guildPlayers = self:ScanRaidComposition()
    local changed = self:NormalizeRunPlayers(run)
    local now = self:Now()
    local tracker = self.roleTracker[run.id]
    if not tracker then
        tracker = {}
        self.roleTracker[run.id] = tracker
    end

    for _, player in pairs(guildPlayers) do
        local added, key = self:AddPlayerToRun(run, player.name, player.class)
        if added then changed = true end
        local entry = key and run.players and run.players[key]
        if entry then
            local prev = tracker[key]
            if prev and prev.role and self.ROLECODES[prev.role] then
                local dt = min(max(now - (prev.since or now), 0), 600)
                if dt > 0 then
                    entry.roles = type(entry.roles) == "table" and entry.roles or {}
                    entry.roles[prev.role] = (entry.roles[prev.role] or 0) + dt
                end
            end

            if player.role and self.ROLECODES[player.role] then
                entry.roles = type(entry.roles) == "table" and entry.roles or {}
                if (entry.roles[player.role] or 0) == 0 then entry.roles[player.role] = 1 end
                if bossBonus and bossBonus > 0 then
                    entry.roles[player.role] = (entry.roles[player.role] or 0) + bossBonus
                end

                tracker[key] = {role = player.role, since = now}
            else
                tracker[key] = {role = nil, since = now}
            end

            local dominant = self:DominantRole(entry.roles)
            if dominant and dominant ~= entry.role then
                entry.role = dominant
                changed = true
            end
        end
    end

    return changed
end

function RaidHistory:CurrentGroupKeys()
    local set = {}
    local own = self:OwnDisplayName()
    local ownKey = own and Groups:Name(own)
    if ownKey then set[ownKey] = true end
    local byGUID = self:GetMemberIndex().byGUID

    local function addUnit(unit)
        local unitDisplay, unitFull = self:GetUnitDisplayName(unit)
        if unitDisplay then
            local key = Groups:Name(unitFull or unitDisplay)
            if key then set[key] = true end
            local rawName = UnitName and UnitName(unit)
            if GuildHelper:CanAccessValue(rawName) and type(rawName) == "string" and rawName ~= "" then
                local rawKey = Groups:Name(rawName)
                if rawKey then set[rawKey] = true end
            end

            local guid = UnitGUID and UnitGUID(unit)
            local member = guid and GuildHelper:CanAccessValue(guid) and byGUID[guid]
            if member and member.name then
                local memberKey = Groups:Name(self:ShortPlayerName(member.name) or member.name)
                if memberKey then set[memberKey] = true end
            end
        end
    end

    if IsInRaid and IsInRaid() then
        local count = GetNumGroupMembers and GetNumGroupMembers() or 0
        for index = 1, count do addUnit("raid" .. index) end
    elseif IsInGroup and IsInGroup() then
        local count = GetNumGroupMembers and GetNumGroupMembers() or 0
        for index = 1, count - 1 do addUnit("party" .. index) end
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

function RaidHistory:GetCurrentLockout(instanceID, instanceName, difficultyID)
    if not GetNumSavedInstances or not GetSavedInstanceInfo then return nil, nil end
    local num = GetNumSavedInstances() or 0
    if not GuildHelper:CanAccessValue(num) or type(num) ~= "number" or num <= 0 then return nil, nil end
    local targetName = instanceName and instanceName ~= "" and strlower(instanceName) or nil
    local realName = instanceID and instanceID > 0 and self:GetInstanceName(instanceID) or nil
    local targetReal = realName and strlower(realName) or nil
    local now = self:Now()
    local fallbackId, fallbackReset
    for index = 1, num do
        local ok, name, id, reset, diff, locked, extended, _, _, _, _, _, _, _, savedMapID = pcall(GetSavedInstanceInfo, index)
        if ok and GuildHelper:CanAccessValues(name, id, reset, diff, locked, extended, savedMapID)
            and type(id) == "number" and id > 0
            and type(reset) == "number" and reset > 0
            and (locked or extended) then
            local linkMapID
            if GetSavedInstanceChatLink then
                local okL, link = pcall(GetSavedInstanceChatLink, index)
                if okL and GuildHelper:CanAccessValue(link) and type(link) == "string" then
                    linkMapID = tonumber(link:match("|Hinstancelock:[^:]+:(%d+):"))
                end
            end

            local mapMatch = (type(savedMapID) == "number" and savedMapID == instanceID)
                or (linkMapID ~= nil and linkMapID == instanceID)
            local nameLow = type(name) == "string" and strlower(name) or nil
            local nameMatch = nameLow ~= nil and (nameLow == targetName or nameLow == targetReal)
            if mapMatch or nameMatch then
                local diffMatch = (difficultyID or 0) == 0 or (diff or 0) == 0 or diff == difficultyID
                local roundedReset = floor((now + reset + 150) / 300) * 300
                if diffMatch then
                    return id, roundedReset
                elseif not fallbackId then
                    fallbackId, fallbackReset = id, roundedReset
                end
            end
        end
    end

    return fallbackId, fallbackReset
end

function RaidHistory:RequestLockoutInfo(force)
    if not RequestRaidInfo then return end
    local now = GetTime()
    if not force and self.lastLockoutRequest and now - self.lastLockoutRequest < self.LOCKOUTREQUESTCOOLDOWN then return end
    self.lastLockoutRequest = now
    pcall(RequestRaidInfo)
end

function RaidHistory:IsSameLockout(run, instanceID, difficultyID, lockoutId, now)
    if not run or type(lockoutId) ~= "number" or lockoutId <= 0 then return false end
    if run.instanceID ~= instanceID or (run.difficultyID or 0) ~= (difficultyID or 0) then return false end
    if run.lockoutId ~= lockoutId then return false end

    return abs(now - (run.updated or run.started or 0)) <= self.LOCKOUTWINDOW
end

function RaidHistory:FindRunByLockout(store, instanceID, difficultyID, lockoutId, now, excludeId)
    if not store or type(lockoutId) ~= "number" or lockoutId <= 0 then return nil end
    local best
    for id, run in pairs(store.runs or {}) do
        if id ~= excludeId and self:IsSameLockout(run, instanceID, difficultyID, lockoutId, now)
            and (not best or (run.started or 0) < (best.started or 0) or ((run.started or 0) == (best.started or 0) and id < best.id)) then
            best = run
        end
    end

    return best
end

function RaidHistory:AttachLockoutToRun(store, run, lockoutId, lockoutReset, now)
    if not store or not run or type(lockoutId) ~= "number" or lockoutId <= 0 then return run, false end
    local existing = self:FindRunByLockout(store, run.instanceID, run.difficultyID or 0, lockoutId, now, run.id)
    if existing then
        local keepId, dropId
        if (existing.started or now) < (run.started or now) or ((existing.started or now) == (run.started or now) and existing.id < run.id) then
            keepId, dropId = existing.id, run.id
        else
            keepId, dropId = run.id, existing.id
        end

        local merged = self:MergeRuns(store, keepId, dropId)
        merged.lockoutId = lockoutId
        if type(lockoutReset) == "number" and lockoutReset > (merged.lockoutReset or 0) then
            merged.lockoutReset = lockoutReset
        end

        return merged, true
    end

    local changed = false
    if run.lockoutId ~= lockoutId then
        run.lockoutId = lockoutId
        changed = true
    end

    if type(lockoutReset) == "number" and lockoutReset > (run.lockoutReset or 0) then
        run.lockoutReset = lockoutReset
        changed = true
    end

    if changed then self.digestCache = nil end

    return run, changed
end

function RaidHistory:GetRunSessions(run)
    if not run then return {} end
    local stamps = {}
    for _, boss in pairs(run.bosses or {}) do
        if type(boss.time) == "number" and boss.time > 0 then tinsert(stamps, boss.time) end
    end

    for _, item in pairs(run.loot or {}) do
        if type(item.time) == "number" and item.time > 0 then tinsert(stamps, item.time) end
    end

    for _, sess in ipairs(run.sessions or {}) do
        if type(sess) == "table" then
            if type(sess.started) == "number" and sess.started > 0 then tinsert(stamps, sess.started) end
            if type(sess.ended) == "number" and sess.ended > 0 then tinsert(stamps, sess.ended) end
        end
    end

    if #stamps == 0 then
        if type(run.started) == "number" and run.started > 0 then
            return {{started = run.started, ended = max(run.started, run.updated or run.started)}}
        end

        return {}
    end

    if type(run.started) == "number" and run.started > 0 then tinsert(stamps, run.started) end
    if type(run.updated) == "number" and run.updated > 0 then tinsert(stamps, run.updated) end
    table.sort(stamps)
    local sessions = {}
    local cur = {started = stamps[1], ended = stamps[1]}
    for index = 2, #stamps do
        local stamp = stamps[index]
        if stamp - cur.ended <= self.SESSIONGAP_SPLIT then
            if stamp > cur.ended then cur.ended = stamp end
        else
            tinsert(sessions, cur)
            cur = {started = stamp, ended = stamp}
        end
    end

    tinsert(sessions, cur)

    return sessions
end

function RaidHistory:FormatSession(session)
    if not session or not session.started then return "" end
    local startDay = date("%d.%m.%Y", session.started)
    local text = startDay .. " · " .. date("%H:%M", session.started)
    local ended = session.ended or session.started
    if ended > session.started + 60 then
        local endDay = date("%d.%m.%Y", ended)
        if endDay == startDay then
            text = text .. " – " .. date("%H:%M", ended)
        else
            text = text .. " – " .. date("%d.%m. %H:%M", ended)
        end
    end

    return text
end

function RaidHistory:FormatRunListDate(run, sessions)
    sessions = sessions or self:GetRunSessions(run)
    if #sessions <= 1 then
        return date("%d.%m.%Y %H:%M", (sessions[1] and sessions[1].started) or run.started or 0)
    end

    local first, last = sessions[1], sessions[#sessions]
    local firstDay = date("%d.%m.%Y", first.started)
    local lastDay = date("%d.%m.%Y", last.ended or last.started)
    local countLabel = format(GuildHelper:Trans("LID_RAIDHISTSESSIONS"), #sessions)
    if firstDay == lastDay then
        return firstDay .. " · " .. countLabel
    end

    return date("%d.%m.", first.started) .. " – " .. lastDay .. " · " .. countLabel
end

function RaidHistory:IsMultiDayRun(sessions)
    if not sessions or #sessions <= 1 then return false end
    local firstDay = date("%d.%m.%Y", sessions[1].started)
    for index = 2, #sessions do
        if date("%d.%m.%Y", sessions[index].started) ~= firstDay then return true end
        if sessions[index].ended and date("%d.%m.%Y", sessions[index].ended) ~= firstDay then return true end
    end

    return false
end

function RaidHistory:FindActiveRun(store, instanceID, difficultyID, now, instanceName)
    if not store then return nil end
    difficultyID = difficultyID or 0
    local lockoutId = self:GetCurrentLockout(instanceID, instanceName, difficultyID)
    if lockoutId then
        local byLockout = self:FindRunByLockout(store, instanceID, difficultyID, lockoutId, now)
        if byLockout then
            self.activeRunId = byLockout.id

            return byLockout
        end
    end

    if self.activeRunId then
        local active = store.runs[self.activeRunId]
        if active and active.instanceID == instanceID and (active.difficultyID or 0) == difficultyID
            and ((lockoutId and active.lockoutId == lockoutId) or (not lockoutId and now - (active.updated or active.started) <= self.SESSIONGAP) or (lockoutId and not active.lockoutId and now - (active.updated or active.started) <= self.SESSIONGAP)) then
            return active
        end
    end

    local groupSet = self:CurrentGroupKeys()
    local best
    for _, run in pairs(store.runs) do
        local lockoutConflict = lockoutId and run.lockoutId and run.lockoutId ~= lockoutId
        if not lockoutConflict and run.instanceID == instanceID and (run.difficultyID or 0) == difficultyID and now - (run.updated or run.started) <= self.SESSIONGAP then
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

function RaidHistory:EnsureRun(instanceID, instanceName, difficultyID, now, bossBonus)
    local store = self:GetStore()
    if not store then return nil, false end
    local lockoutId, lockoutReset = self:GetCurrentLockout(instanceID, instanceName, difficultyID)
    local run = self:FindActiveRun(store, instanceID, difficultyID, now, instanceName)
    if not run then
        if not self:IsGuildRaid() then return nil, false end
        local id = self:MakeRunId(store, now, instanceID, difficultyID)
        run = {
            id = id,
            instanceID = instanceID,
            instanceName = self:CleanField(instanceName, 64),
            difficultyID = difficultyID or 0,
            lockoutId = lockoutId,
            lockoutReset = lockoutReset,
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

        if lockoutId then
            run = self:AttachLockoutToRun(store, run, lockoutId, lockoutReset, now)
        end

        if now > (run.updated or 0) then run.updated = now end
    end

    local playersChanged = self:CollectRaidPlayers(run, bossBonus)

    return run, playersChanged
end

function RaidHistory:AnnounceRaidRun(run)
    if not run or not IsInRaid or not IsInRaid() then return end
    if Sync.IsDisabled and Sync:IsDisabled() then return end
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

        if changed then self.digestCache = nil end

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
    self.digestCache = nil

    return entry, true
end

function RaidHistory:FindMatchingLoot(run, playerKey, itemID, seq, stamp, window)
    local targetSeq = seq or 1
    local targetStamp = stamp or 0
    for _, entry in pairs(run.loot or {}) do
        if entry.itemID == itemID and (entry.seq or 1) == targetSeq and abs((entry.time or 0) - targetStamp) <= window
            and Groups:Name(entry.player) == playerKey then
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
    local classFile = type(data.class) == "string" and data.class:match("^%u+$") and data.class or nil
    local resolvedPlayer, member = self:ResolvePlayerName(data.player, nil, classFile)
    local player = self:CleanField(resolvedPlayer or self:ShortPlayerName(data.player) or data.player, 48)
    local playerKey = Groups:Name(player)
    if not itemID or itemID <= 0 or quality < self.MINQUALITY or not playerKey then return nil, false end
    local stamp = tonumber(data.time) or self:Now()
    local count = max(1, min(999, floor(tonumber(data.count) or 1)))
    local seq = max(1, min(99, floor(tonumber(data.seq) or 1)))
    local bossId = tonumber(data.bossId) or 0
    local bossName = self:CleanField(data.bossName or "", 48)
    local masterLoot = data.masterLoot and true or nil
    classFile = classFile or (member and member.classFile) or nil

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

        if masterLoot and not existing.masterLoot then
            existing.masterLoot = true
            changed = true
        end

        if type(data.tradedTo) == "string" and data.tradedTo ~= "" then
            local incomingAt = tonumber(data.tradedAt) or 0
            if (not existing.tradedTo or incomingAt > (existing.tradedAt or 0))
                and self:ApplyTradeToLoot(run, existing, data.tradedTo, data.tradedToClass, incomingAt > 0 and incomingAt or stamp) then
                changed = true
            end
        end

        if changed then self.digestCache = nil end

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
        seq = seq,
        masterLoot = masterLoot
    }

    run.loot[key] = entry
    if type(data.tradedTo) == "string" and data.tradedTo ~= "" then
        self:ApplyTradeToLoot(run, entry, data.tradedTo, data.tradedToClass, tonumber(data.tradedAt) or stamp)
    end

    self:ApplyPendingTrades(run, entry)
    run.players = run.players or {}
    if run.players[playerKey] then
        if classFile and not run.players[playerKey].class then
            run.players[playerKey].class = classFile
        end
    elseif member or self:FindGuildMember(player, nil, classFile) then
        self:AddPlayerToRun(run, player, classFile)
    end

    if stamp < (run.started or stamp) then run.started = stamp end
    if stamp > (run.updated or 0) then run.updated = stamp end
    self.digestCache = nil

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
    if drop.lockoutId and (not keep.lockoutId or keep.lockoutId == 0) then keep.lockoutId = drop.lockoutId end
    if drop.lockoutReset and drop.lockoutReset > (keep.lockoutReset or 0) then keep.lockoutReset = drop.lockoutReset end
    if type(drop.sessions) == "table" and #drop.sessions > 0 then
        keep.sessions = type(keep.sessions) == "table" and keep.sessions or {}
        for _, sess in ipairs(drop.sessions) do tinsert(keep.sessions, sess) end
    end
    keep.players = keep.players or {}
    for _, pData in pairs(drop.players or {}) do
        if type(pData) == "table" and pData.name then
            local _, pKey = self:AddPlayerToRun(keep, pData.name, pData.class, pData.role)
            if pKey and keep.players[pKey] then
                self:MergePlayerData(keep.players[pKey], pData)
            end
        end
    end

    if self.normalizedRuns then self.normalizedRuns[keep] = nil end
    self:NormalizeRunPlayers(keep)
    self.digestCache = nil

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
        if otherId ~= runId and other.instanceID == instanceID and (other.difficultyID or 0) == difficultyID
            and stamp >= (other.started or 0) - 120 and stamp <= (other.updated or other.started or 0) + 120 then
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

function RaidHistory:PackLockout(run)
    if not run or type(run.lockoutId) ~= "number" or run.lockoutId <= 0 then return nil end

    return format("RH~I~%s~%d~%d~%d~%d", run.id, run.instanceID or 0, run.difficultyID or 0, run.lockoutId, run.lockoutReset or 0)
end

function RaidHistory:PackBoss(run, boss)
    local name = self:CleanField(boss.name or "", 48)

    return format("RH~B~%s~%d~%d~%d~%d~%s", run.id, run.instanceID or 0, run.difficultyID or 0, boss.id or 0, boss.time or 0, name)
end

function RaidHistory:PackLoot(run, item)
    local player = self:CleanField(item.player or "", 48)
    local bossName = self:CleanField(item.bossName or "", 48)
    local classFile = item.class or ""
    local classField = item.masterLoot and (classFile .. ":M") or classFile
    local msg = format("RH~L~%s~%d~%d~%d~%d~%d~%d~%d~%d~%s~%s~%s",
        run.id, run.instanceID or 0, run.difficultyID or 0, item.time or 0,
        item.itemID or 0, item.quality or 3, item.count or 1, item.seq or 1,
        item.bossId or 0, classField, player, bossName)
    if #msg > 250 then
        bossName = self:CleanField(bossName, max(0, #bossName - (#msg - 250)))
        msg = format("RH~L~%s~%d~%d~%d~%d~%d~%d~%d~%d~%s~%s~%s",
            run.id, run.instanceID or 0, run.difficultyID or 0, item.time or 0,
            item.itemID or 0, item.quality or 3, item.count or 1, item.seq or 1,
            item.bossId or 0, classField, player, bossName)
    end

    return msg
end

function RaidHistory:PackTrade(run, item)
    local origPlayer = self:CleanField(item.player or "", 40)
    local toPlayer = self:CleanField((item.tradedTo and item.tradedTo ~= "" and item.tradedTo) or item.player or "", 40)
    local toClass = self:EncodeClass(item.tradedTo and item.tradedTo ~= "" and item.tradedToClass or item.class)
    local tradedAt = item.tradedAt or self:Now()
    local msg = format("RH~T~%s~%d~%d~%d~%d~%d~%d~%s~%s~%s",
        run.id, run.instanceID or 0, run.difficultyID or 0,
        item.time or 0, item.itemID or 0, item.seq or 1,
        tradedAt, toClass, origPlayer, toPlayer)

    return #msg <= 250 and msg or nil
end

function RaidHistory:ApplyTradeToLoot(run, entry, toName, toClass, tradedAt, toGUID)
    if not run or not entry or type(toName) ~= "string" or toName == "" then return false end
    local validClass = type(toClass) == "string" and toClass:match("^%u+$") and toClass or nil
    local resolvedTo, member = self:ResolvePlayerName(toName, toGUID, validClass)
    local cleanTo = self:CleanField(resolvedTo or self:ShortPlayerName(toName) or toName, 48)
    local toKey = Groups:Name(cleanTo)
    if not toKey then return false end
    validClass = validClass or (member and member.classFile) or nil
    local stamp = tonumber(tradedAt) or self:Now()
    local origKey = Groups:Name(entry.player)
    if toKey == origKey then
        if entry.tradedTo ~= nil and stamp >= (entry.tradedAt or 0) then
            entry.tradedTo = nil
            entry.tradedToClass = nil
            entry.tradedAt = nil
            self.digestCache = nil

            return true
        end

        return false
    end

    if entry.tradedTo and (entry.tradedAt or 0) > stamp then return false end
    local prevKey = entry.tradedTo and Groups:Name(entry.tradedTo)
    if prevKey == toKey then
        local changed = false
        if validClass and not entry.tradedToClass then
            entry.tradedToClass = validClass
            changed = true
        end

        if cleanTo ~= entry.tradedTo and GuildHelper:IsForever() and cleanTo:find("%s") and not entry.tradedTo:find("%s") then
            entry.tradedTo = cleanTo
            changed = true
        end

        if changed then self.digestCache = nil end

        return changed
    end

    entry.tradedTo = cleanTo
    entry.tradedToClass = validClass
    entry.tradedAt = stamp
    if member or self:FindGuildMember(cleanTo, toGUID, validClass) then
        self:AddPlayerToRun(run, cleanTo, validClass)
    end

    self.digestCache = nil

    return true
end

function RaidHistory:ApplyPendingTrades(run, entry)
    if not run or not entry then return end
    local pending = self.pendingTrades[run.id]
    if type(pending) ~= "table" or #pending == 0 then return end
    local origKey = Groups:Name(entry.player)
    if not origKey then return end
    for index = #pending, 1, -1 do
        local item = pending[index]
        if item.origKey == origKey and item.itemID == entry.itemID and (item.seq or 1) == (entry.seq or 1) and abs((entry.time or 0) - (item.lootTime or 0)) <= self.REMOTEDEDUPE then
            self:ApplyTradeToLoot(run, entry, item.toPlayer, item.toClass, item.tradedAt)
            tremove(pending, index)
        end
    end

    if #pending == 0 then self.pendingTrades[run.id] = nil end
end

function RaidHistory:ScoreTradeEntry(run, entry, fromKey, toKey, toInGuild, itemID, count, now)
    if entry.itemID ~= itemID or (entry.time or 0) > now + 60 or now - (entry.time or 0) > self.TRADEWINDOW then return nil end
    local holderKey = Groups:Name(entry.tradedTo or entry.player)
    if holderKey ~= fromKey then return nil end
    local allowed = entry.masterLoot == true or entry.tradedTo ~= nil or toInGuild or (run.players and run.players[toKey] ~= nil)
    if not allowed then return nil end
    local score = 0
    if entry.masterLoot then score = score + 100 end
    if not entry.tradedTo then score = score + 50 end
    if (entry.count or 1) == (count or 1) then score = score + 10 end

    return score
end

function RaidHistory:FindTradeLootTarget(store, fromName, toName, itemID, count, now)
    if not store or type(itemID) ~= "number" or itemID <= 0 then return nil, nil end
    local fromKey = Groups:Name(fromName)
    local toKey = Groups:Name(toName)
    if not fromKey or not toKey or fromKey == toKey then return nil, nil end
    local runs = {}
    for _, run in pairs(store.runs or {}) do
        if self:HasContent(run) and now - (run.updated or run.started or 0) <= self.TRADEWINDOW then
            tinsert(runs, run)
        end
    end

    table.sort(runs, function(a, b)
        local aActive = a.id == self.activeRunId
        local bActive = b.id == self.activeRunId
        if aActive ~= bActive then return aActive end

        return (a.updated or a.started or 0) > (b.updated or b.started or 0)
    end)

    local toInGuild = self:FindGuildMember(toName) ~= nil
    for _, run in ipairs(runs) do
        local best, bestScore
        for _, entry in pairs(run.loot or {}) do
            local score = self:ScoreTradeEntry(run, entry, fromKey, toKey, toInGuild, itemID, count, now)
            if score and (not best or score > bestScore
                or (score == bestScore and (entry.time or 0) < (best.time or 0))
                or (score == bestScore and (entry.time or 0) == (best.time or 0) and (entry.seq or 1) < (best.seq or 1))) then
                best, bestScore = entry, score
            end
        end

        if best then return run, best end
    end

    return nil, nil
end

function RaidHistory:OnTradeShow()
    local partnerName = self:GetUnitDisplayName("npc")
    if (not partnerName or partnerName == "") and TradeFrameRecipientNameText and TradeFrameRecipientNameText.GetText then
        local ok, text = pcall(TradeFrameRecipientNameText.GetText, TradeFrameRecipientNameText)
        if ok and GuildHelper:CanAccessValue(text) and type(text) == "string" and text ~= "" then
            partnerName = self:ShortPlayerName(text) or text
        end
    end

    local partnerGUID = UnitGUID and UnitGUID("npc")
    if not GuildHelper:CanAccessValue(partnerGUID) then partnerGUID = nil end
    local _, partnerClass = UnitClass and UnitClass("npc")
    if not GuildHelper:CanAccessValue(partnerClass) or type(partnerClass) ~= "string" or partnerClass == "" then partnerClass = nil end
    local resolvedName, member = self:ResolvePlayerName(partnerName, partnerGUID, partnerClass)
    partnerClass = partnerClass or (member and member.classFile) or nil
    self.activeTrade = {
        partner = resolvedName or self:ShortPlayerName(partnerName),
        partnerGUID = partnerGUID,
        partnerClass = partnerClass,
        playerItems = {},
        targetItems = {}
    }

    self.pendingTrade = nil
end

function RaidHistory:ReadTradeSlot(getLink, getInfo, slot)
    local okL, link = pcall(getLink, slot)
    if not okL or not GuildHelper:CanAccessValue(link) or type(link) ~= "string" then return nil end
    local itemID = tonumber(link:match("|Hitem:(%d+)"))
    if not itemID or itemID <= 0 then return nil end
    local quantity, quality = 1, nil
    if getInfo then
        local okI, _, _, qty, qual = pcall(getInfo, slot)
        if okI then
            if GuildHelper:CanAccessValue(qty) and type(qty) == "number" then quantity = qty end
            if GuildHelper:CanAccessValue(qual) and type(qual) == "number" then quality = qual end
        end
    end

    local itemQuality = self:GetItemQuality(link, itemID) or quality
    if not itemQuality or itemQuality < self.MINQUALITY then return nil end

    return {
        itemID = itemID,
        link = link,
        count = max(1, floor(quantity or 1)),
        quality = itemQuality
    }
end

function RaidHistory:ReadTradeSide(isPlayer)
    local items = {}
    local getLink = isPlayer and GetTradePlayerItemLink or GetTradeTargetItemLink
    local getInfo = isPlayer and GetTradePlayerItemInfo or GetTradeTargetItemInfo
    if not getLink then return items end
    for slot = 1, 6 do
        local entry = self:ReadTradeSlot(getLink, getInfo, slot)
        if entry then tinsert(items, entry) end
    end

    return items
end

function RaidHistory:SnapshotTrade()
    if not self.activeTrade then self:OnTradeShow() end
    if not self.activeTrade or not self.activeTrade.partner then return end
    self.activeTrade.playerItems = self:ReadTradeSide(true)
    self.activeTrade.targetItems = self:ReadTradeSide(false)
end

function RaidHistory:OnTradeClosed()
    if self.activeTrade then
        self.activeTrade.closedAt = GetTime()
        self.pendingTrade = self.activeTrade
        self.activeTrade = nil
    end
end

function RaidHistory:OnTradeCancel()
    self.activeTrade = nil
    self.pendingTrade = nil
end

function RaidHistory:OnUIInfoMessage(arg1, arg2)
    local msg = type(arg2) == "string" and arg2 or (type(arg1) == "string" and arg1 or nil)
    if not msg or not GuildHelper:CanAccessValue(msg) or not ERR_TRADE_COMPLETE or msg ~= ERR_TRADE_COMPLETE then return end
    local trade = self.activeTrade or self.pendingTrade
    self.activeTrade = nil
    self.pendingTrade = nil
    if not trade or not trade.partner then return end
    if trade.closedAt and GetTime() - trade.closedAt > 5 then return end
    self:OnTradeComplete(trade)
end

function RaidHistory:OnTradeComplete(trade)
    local store = self:GetStore()
    if not store or not trade or not trade.partner then return end
    local ownGUID = UnitGUID and UnitGUID("player")
    if not GuildHelper:CanAccessValue(ownGUID) then ownGUID = nil end
    local _, ownClass = UnitClass and UnitClass("player")
    if not GuildHelper:CanAccessValue(ownClass) or type(ownClass) ~= "string" or ownClass == "" then ownClass = nil end
    local ownName = self:ResolvePlayerName(self:OwnDisplayName(), ownGUID, ownClass, true) or self:OwnDisplayName()
    if not ownName then return end
    local now = self:Now()
    local transfers = {}
    for _, item in ipairs(trade.playerItems or {}) do
        tinsert(transfers, {
            from = ownName,
            to = trade.partner,
            toGUID = trade.partnerGUID,
            toClass = trade.partnerClass,
            itemID = item.itemID,
            count = item.count
        })
    end

    for _, item in ipairs(trade.targetItems or {}) do
        tinsert(transfers, {
            from = trade.partner,
            to = ownName,
            toGUID = ownGUID,
            toClass = ownClass,
            itemID = item.itemID,
            count = item.count
        })
    end

    local anyChanged = false
    for _, transfer in ipairs(transfers) do
        local run, entry = self:FindTradeLootTarget(store, transfer.from, transfer.to, transfer.itemID, transfer.count, now)
        if run and entry and self:ApplyTradeToLoot(run, entry, transfer.to, transfer.toClass, now, transfer.toGUID) then
            local origKey = Groups:Name(entry.player) or ""
            local msg = self:PackTrade(run, entry)
            if msg then
                self:ScheduleSend("T:" .. run.id .. ":" .. origKey .. ":" .. entry.itemID .. ":" .. (entry.seq or 1), msg)
            end

            anyChanged = true
        end
    end

    if anyChanged then self:Changed() end
end

function RaidHistory:PackPlayers(run)
    local messages = {}
    if not run or type(run.players) ~= "table" then return messages end
    self:NormalizeRunPlayers(run)
    local list = {}
    for _, player in pairs(run.players) do
        local name = self:CleanPlayerField(player.name or "", 40)
        local key = name ~= "" and Groups:Name(name) or nil
        if key then
            tinsert(list, {
                key = key,
                name = name,
                code = self:EncodeClass(player.class),
                roleCode = self:EncodeRole(player.role)
            })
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
        local token
        if entry.roleCode ~= "" then
            token = entry.name .. ":" .. entry.code .. ":" .. entry.roleCode
        elseif entry.code ~= "" then
            token = entry.name .. ":" .. entry.code
        else
            token = entry.name
        end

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

function RaidHistory:BackoffReplay(sender)
    if not self.replayAt then return end
    if next(self.replay) == nil then
        self.replayAt = nil

        return
    end

    local now = GetTime()
    if now < self.replayAt then
        self.replayAt = max(self.replayAt, now + random(50, 120) / 10)
    elseif Sync:ShouldYieldReplay(sender) then
        self.replayAt = now + random(80, 160) / 10
    end
end

function RaidHistory:CancelPending(sendKey, sender)
    if sendKey then
        self.pendingSend[sendKey] = nil
        self.replay[sendKey] = nil
    end

    self:BackoffReplay(sender)
end

function RaidHistory:NextReplay()
    local bestKey
    for key in pairs(self.replay) do
        if not bestKey or key < bestKey then bestKey = key end
    end
    if not bestKey then return nil, nil end

    return bestKey, self.replay[bestKey]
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
        local sendKey, message = self:NextReplay()
        if not sendKey then
            self.replayAt = nil
        else
            self.replay[sendKey] = nil
            Sync:Send(message, "rh:" .. sendKey, nil, self.guild)
        end
    end

    self:SchedulePump()
end

function RaidHistory:IsModernSender(sender)
    return Sync and Sync.IsModernSender and Sync:IsModernSender(sender) or false
end

function RaidHistory:ToBase36(value)
    value = floor(tonumber(value) or 0)
    if value == 0 then return "0" end
    local neg = value < 0
    if neg then value = -value end
    local chars = self.B36CHARS
    local out = {}
    while value > 0 do
        local rem = value % 36
        tinsert(out, strsub(chars, rem + 1, rem + 1))
        value = floor(value / 36)
    end
    local rev = {}
    for index = #out, 1, -1 do
        tinsert(rev, out[index])
    end
    local text = table.concat(rev)

    return neg and ("-" .. text) or text
end

function RaidHistory:FromBase36(text)
    if type(text) ~= "string" or text == "" then return nil end
    local neg = strsub(text, 1, 1) == "-"
    local body = neg and strsub(text, 2) or text
    if not body:match("^[0-9a-zA-Z]+$") then return nil end
    local num = tonumber(body, 36)
    if not num then return nil end

    return neg and -num or num
end

function RaidHistory:EscapeCompact(text)
    if type(text) ~= "string" or text == "" then return "" end

    return (text:gsub("[%%,:;~|\r\n]", function(ch)
        return format("%%%02X", strbyte(ch))
    end))
end

function RaidHistory:UnescapeCompact(text)
    if type(text) ~= "string" or text == "" then return "" end

    return (text:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end))
end

function RaidHistory:SplitCompact(text, sep)
    local out = {}
    if type(text) ~= "string" or text == "" then return out end
    local start = 1
    local len = #text
    while start <= len + 1 do
        local pos = text:find(sep, start, true)
        if pos then
            tinsert(out, strsub(text, start, pos - 1))
            start = pos + 1
        else
            tinsert(out, strsub(text, start))
            break
        end
    end

    return out
end

function RaidHistory:IsRunFrozen(run, now)
    if type(run) ~= "table" then return false end
    now = now or self:Now()
    local reset = type(run.lockoutReset) == "number" and run.lockoutReset > 0 and run.lockoutReset or ((run.started or 0) + self.FREEZEFALLBACK)

    return now >= reset + self.FREEZEGRACE
end

function RaidHistory:GetShareableRuns(store, now)
    local runs = {}
    if not store then return runs end
    now = now or self:Now()
    local cutoff = now - self.REPLAYDAYS * 86400
    for _, run in pairs(store.runs or {}) do
        if type(run) == "table" and type(run.id) == "string" and run.id ~= "" and #run.id <= 40
            and not run.id:find("[~,:;!]")
            and (run.started or 0) >= cutoff and (next(run.bosses or {}) ~= nil or next(run.loot or {}) ~= nil) then
            tinsert(runs, run)
        end
    end

    table.sort(runs, function(a, b)
        if (a.started or 0) ~= (b.started or 0) then return (a.started or 0) > (b.started or 0) end

        return tostring(a.id or "") < tostring(b.id or "")
    end)

    local capped = {}
    for index = 1, min(#runs, self.REPLAYMAXRUNS) do
        tinsert(capped, runs[index])
    end

    return capped
end

function RaidHistory:RunState(run, now)
    local hash = Feedback:Hash(format("H:%s:%d:%d", run.id, run.instanceID or 0, run.difficultyID or 0)) % 2147483647
    if type(run.lockoutId) == "number" and run.lockoutId > 0 then
        hash = (hash + Feedback:Hash(format("I:%s:%d", run.id, run.lockoutId))) % 2147483647
    end

    local score = 0
    for bossKey in pairs(run.bosses or {}) do
        score = score + 1
        hash = (hash + Feedback:Hash("B:" .. run.id .. ":" .. bossKey)) % 2147483647
    end

    for _, item in pairs(run.loot or {}) do
        score = score + 1
        local pKey = Groups:Name(item.player) or ""
        local itemId = tostring(item.itemID or 0)
        local seq = tostring(item.seq or 1)
        hash = (hash + Feedback:Hash("L:" .. run.id .. ":" .. pKey .. ":" .. itemId .. ":" .. seq .. ":" .. tostring(item.count or 1))) % 2147483647
        if item.tradedTo and item.tradedTo ~= "" then
            score = score + 1
            hash = (hash + Feedback:Hash("T:" .. run.id .. ":" .. pKey .. ":" .. itemId .. ":" .. seq .. ":" .. (Groups:Name(item.tradedTo) or ""))) % 2147483647
        end
    end

    local seenPlayers = {}
    for _, player in pairs(run.players or {}) do
        local pName = self:CleanPlayerField(player.name or "", 40)
        local pKey = pName ~= "" and Groups:Name(pName) or nil
        if pKey and not seenPlayers[pKey] then
            seenPlayers[pKey] = true
            hash = (hash + Feedback:Hash("P:" .. run.id .. ":" .. pKey)) % 2147483647
        end
    end

    local hash4 = self:ToBase36(hash % 1679616)
    local frozen = self:IsRunFrozen(run, now)
    local token = frozen and (run.id .. "!" .. self:ToBase36(score)) or (run.id .. ":" .. hash4)

    return {
        id = run.id,
        run = run,
        frozen = frozen,
        score = score,
        hash = hash4,
        token = token
    }
end

function RaidHistory:BuildManifest(store)
    local idx = self:GetMemberIndex()
    local now = self:Now()
    local hour = floor(now / 3600)
    local cached = self.digestCache
    if cached and cached.store == store and cached.guild == self.guild and cached.version == idx.version
        and cached.manifest and cached.manifestHour == hour then
        return cached.manifest
    end

    local runs = self:GetShareableRuns(store, now)
    local list = {}
    local byId = {}
    local sigTokens = {}
    for _, run in ipairs(runs) do
        local state = self:RunState(run, now)
        tinsert(list, state)
        byId[state.id] = state
        tinsert(sigTokens, state.token)
    end

    table.sort(sigTokens)
    local sig = table.concat(sigTokens, ",")
    local chunks = {}
    local maxBody = 250 - #"RH~M~9~9~"
    local buf = ""
    for _, state in ipairs(list) do
        local nextBuf = buf == "" and state.token or (buf .. "," .. state.token)
        if #nextBuf > maxBody and buf ~= "" then
            tinsert(chunks, buf)
            buf = state.token
        else
            buf = nextBuf
        end
    end
    if buf ~= "" or #chunks == 0 then
        tinsert(chunks, buf)
    end

    local messages = {}
    local total = #chunks
    for part = 1, total do
        tinsert(messages, format("RH~M~%d~%d~%s", part, total, chunks[part]))
    end

    local manifest = {
        list = list,
        byId = byId,
        sig = sig,
        messages = messages
    }

    if cached and cached.store == store and cached.guild == self.guild and cached.version == idx.version then
        cached.manifest = manifest
        cached.manifestHour = hour
    else
        self.digestCache = {
            store = store,
            guild = self.guild,
            version = idx.version,
            manifest = manifest,
            manifestHour = hour
        }
    end

    return manifest
end

function RaidHistory:PackCompactRun(run, runHash)
    if type(run) ~= "table" or type(run.id) ~= "string" or run.id == "" or #run.id > 40 or run.id:find("[~,:;!]") then return {} end
    self:NormalizeRunPlayers(run)
    local started = floor(tonumber(run.started) or 0)
    local updated = max(started, floor(tonumber(run.updated) or started))
    local lockId = type(run.lockoutId) == "number" and run.lockoutId > 0 and floor(run.lockoutId) or 0
    local lockResetOff = type(run.lockoutReset) == "number" and run.lockoutReset > 0 and self:ToBase36(floor(run.lockoutReset) - started) or ""
    local header = table.concat({
        self:EscapeCompact(run.id),
        self:ToBase36(run.instanceID or 0),
        self:ToBase36(run.difficultyID or 0),
        self:ToBase36(started),
        self:ToBase36(updated - started),
        lockId > 0 and self:ToBase36(lockId) or "",
        lockResetOff,
        self:EscapeCompact(self:CleanField(run.instanceName or "", 64))
    }, ",")

    local pList = {}
    for _, player in pairs(run.players or {}) do
        local name = self:CleanPlayerField(player.name or "", 40)
        local key = name ~= "" and Groups:Name(name) or nil
        if key then
            tinsert(pList, {
                key = key,
                name = name,
                cc = self:EncodeClass(player.class),
                rc = self:EncodeRole(player.role)
            })
        end
    end

    table.sort(pList, function(a, b)
        if a.key ~= b.key then return a.key < b.key end

        return a.name < b.name
    end)

    local pIdxByKey = {}
    local pParts = {}
    for index, entry in ipairs(pList) do
        pIdxByKey[entry.key] = index
        local escName = self:EscapeCompact(entry.name)
        if entry.rc ~= "" then
            tinsert(pParts, escName .. "," .. entry.cc .. "," .. entry.rc)
        elseif entry.cc ~= "" then
            tinsert(pParts, escName .. "," .. entry.cc)
        else
            tinsert(pParts, escName)
        end
    end

    local bList = {}
    for bossKey, boss in pairs(run.bosses or {}) do
        tinsert(bList, {
            key = bossKey,
            id = tonumber(boss.id) or 0,
            time = tonumber(boss.time) or started,
            name = self:CleanField(boss.name or "", 48)
        })
    end

    table.sort(bList, function(a, b)
        if a.time ~= b.time then return a.time < b.time end

        return a.key < b.key
    end)

    local bIdxByKey = {}
    local bParts = {}
    for index, boss in ipairs(bList) do
        bIdxByKey[boss.key] = index
        tinsert(bParts, self:ToBase36(boss.id) .. "," .. self:ToBase36(boss.time - started) .. "," .. self:EscapeCompact(boss.name))
    end

    local lList = {}
    for _, item in pairs(run.loot or {}) do
        tinsert(lList, item)
    end

    table.sort(lList, function(a, b)
        if (a.time or 0) ~= (b.time or 0) then return (a.time or 0) < (b.time or 0) end
        if (a.itemID or 0) ~= (b.itemID or 0) then return (a.itemID or 0) < (b.itemID or 0) end
        if (a.seq or 1) ~= (b.seq or 1) then return (a.seq or 1) < (b.seq or 1) end

        return (Groups:Name(a.player) or "") < (Groups:Name(b.player) or "")
    end)

    local lParts = {}
    for _, item in ipairs(lList) do
        local pKey = Groups:Name(item.player) or ""
        local pRef
        if pIdxByKey[pKey] then
            pRef = self:ToBase36(pIdxByKey[pKey])
        else
            local cc = self:EncodeClass(item.class)
            local escP = self:EscapeCompact(self:CleanField(item.player or "", 48))
            pRef = "@" .. escP .. (cc ~= "" and (":" .. cc) or "")
        end

        local bRef = ""
        if (item.bossId or 0) > 0 or (item.bossName and item.bossName ~= "") then
            local bKey = self:BossKey(item.bossId or 0, item.bossName or "")
            if bIdxByKey[bKey] then
                bRef = self:ToBase36(bIdxByKey[bKey])
            else
                bRef = "@" .. self:ToBase36(item.bossId or 0) .. ":" .. self:EscapeCompact(self:CleanField(item.bossName or "", 48))
            end
        end

        local dt = self:ToBase36((item.time or started) - started)
        local qFlags = tostring(item.quality or 3) .. (item.masterLoot and "M" or "")
        local cnt = (item.count and item.count > 1) and self:ToBase36(item.count) or ""
        local seq = (item.seq and item.seq > 1) and self:ToBase36(item.seq) or ""
        local tRef, tDt = "", ""
        if item.tradedTo and item.tradedTo ~= "" then
            local tKey = Groups:Name(item.tradedTo) or ""
            if pIdxByKey[tKey] then
                tRef = self:ToBase36(pIdxByKey[tKey])
            else
                local tcc = self:EncodeClass(item.tradedToClass)
                local escT = self:EscapeCompact(self:CleanField(item.tradedTo, 40))
                tRef = "@" .. escT .. (tcc ~= "" and (":" .. tcc) or "")
            end
            tDt = self:ToBase36((item.tradedAt or item.time or started) - started)
        end

        local fields = {self:ToBase36(item.itemID or 0), pRef, bRef, dt, qFlags, cnt, seq, tRef, tDt}
        while #fields > 5 and fields[#fields] == "" do
            tremove(fields)
        end
        tinsert(lParts, table.concat(fields, ","))
    end

    local payload = "H~" .. header .. "~P~" .. table.concat(pParts, ";") .. "~B~" .. table.concat(bParts, ";") .. "~L~" .. table.concat(lParts, ";")
    runHash = runHash or self:RunState(run).hash
    local overhead = #format("RH~Z~%s~%s~99~99~", run.id, runHash)
    local maxSlice = 250 - overhead
    if maxSlice < 40 then return {} end
    local total = max(1, ceil(#payload / maxSlice))
    if total > self.MAXZCHUNKS then return {} end

    local messages = {}
    for index = 1, total do
        local slice = strsub(payload, (index - 1) * maxSlice + 1, index * maxSlice)
        tinsert(messages, format("RH~Z~%s~%s~%d~%d~%s", run.id, runHash, index, total, slice))
    end

    return messages
end

function RaidHistory:ResolveCompactPlayerRef(ref, players)
    if type(ref) ~= "string" or ref == "" then return nil, nil end
    if strsub(ref, 1, 1) == "@" then
        local rest = strsub(ref, 2)
        local nameRaw, cc = rest:match("^([^:]+):?(.*)$")
        if not nameRaw or nameRaw == "" then return nil, nil end

        return self:UnescapeCompact(nameRaw), self:DecodeClass(cc)
    end

    local idx = self:FromBase36(ref)
    local entry = idx and players[idx]
    if not entry then return nil, nil end

    return entry.name, entry.class
end

function RaidHistory:ResolveCompactBossRef(bRef, bosses)
    if type(bRef) ~= "string" or bRef == "" then return 0, "" end
    if strsub(bRef, 1, 1) == "@" then
        local bIdRaw, bNameRaw = strsub(bRef, 2):match("^([^:]+):?(.*)$")

        return self:FromBase36(bIdRaw or "0") or 0, self:UnescapeCompact(bNameRaw or "")
    end

    local bIdx = self:FromBase36(bRef)
    local bEntry = bIdx and bosses[bIdx]
    if not bEntry then return 0, "" end

    return bEntry.id, bEntry.name
end

function RaidHistory:ApplyCompactRun(store, payload, expectedRunId)
    if type(store) ~= "table" or type(payload) ~= "string" or payload == "" then return false end
    local hSec, pSec, bSec, lSec = payload:match("^H~([^~]*)~P~([^~]*)~B~([^~]*)~L~(.*)$")
    if not hSec then return false end
    local hf = self:SplitCompact(hSec, ",")
    local runId = self:UnescapeCompact(hf[1] or "")
    if expectedRunId and runId ~= expectedRunId then return false end
    local instanceID = self:FromBase36(hf[2] or "")
    local difficultyID = self:FromBase36(hf[3] or "0") or 0
    local started = self:FromBase36(hf[4] or "")
    local updatedOff = self:FromBase36(hf[5] or "0") or 0
    local lockoutId = hf[6] and hf[6] ~= "" and self:FromBase36(hf[6]) or nil
    local lockResetOff = hf[7] and hf[7] ~= "" and self:FromBase36(hf[7]) or nil
    local instanceName = self:UnescapeCompact(hf[8] or "")
    if runId == "" or #runId > 40 or runId:find("[~,:;!]") or not instanceID or instanceID <= 0 or not started then return false end
    local updated = started + max(0, updatedOff)
    if not self:IsValidStamp(started) or not self:IsValidStamp(updated) then return false end
    if store.deleted[runId] then return false end
    local lockoutReset = lockResetOff and (started + lockResetOff) or nil
    if lockoutReset and (lockoutReset <= started or lockoutReset > started + self.LOCKOUTWINDOW + 86400) then
        lockoutReset = nil
    end

    local players = {}
    if pSec ~= "" then
        for _, token in ipairs(self:SplitCompact(pSec, ";")) do
            if #players >= self.MAXCOMPACTPLAYERS then break end
            if token ~= "" then
                local pf = self:SplitCompact(token, ",")
                local name = self:UnescapeCompact(pf[1] or "")
                if name ~= "" then
                    tinsert(players, {
                        name = name,
                        class = self:DecodeClass(pf[2] or ""),
                        role = self:DecodeRole(pf[3] or "")
                    })
                end
            end
        end
    end

    local bosses = {}
    if bSec ~= "" then
        for _, token in ipairs(self:SplitCompact(bSec, ";")) do
            if #bosses >= self.MAXBOSSES then break end
            if token ~= "" then
                local bf = self:SplitCompact(token, ",")
                local bossId = self:FromBase36(bf[1] or "0") or 0
                local dt = self:FromBase36(bf[2] or "0") or 0
                local bossName = self:UnescapeCompact(bf[3] or "")
                local stamp = started + dt
                if (bossId > 0 or bossName ~= "") and self:IsValidStamp(stamp) then
                    tinsert(bosses, {id = bossId, time = stamp, name = bossName})
                end
            end
        end
    end

    local lootItems = {}
    if lSec ~= "" then
        for _, token in ipairs(self:SplitCompact(lSec, ";")) do
            if #lootItems >= self.MAXLOOT then break end
            if token ~= "" then
                local lf = self:SplitCompact(token, ",")
                local itemID = self:FromBase36(lf[1] or "")
                local pName, pClass = self:ResolveCompactPlayerRef(lf[2] or "", players)
                local bossId, bossName = self:ResolveCompactBossRef(lf[3] or "", bosses)

                local dt = self:FromBase36(lf[4] or "0") or 0
                local stamp = started + dt
                local qRaw = lf[5] or ""
                local masterLoot = strsub(qRaw, -1) == "M"
                local quality = tonumber(masterLoot and strsub(qRaw, 1, -2) or qRaw)
                local count = lf[6] and lf[6] ~= "" and self:FromBase36(lf[6]) or 1
                local seq = lf[7] and lf[7] ~= "" and self:FromBase36(lf[7]) or 1
                local tradedTo, tradedToClass, tradedAt
                if lf[8] and lf[8] ~= "" then
                    tradedTo, tradedToClass = self:ResolveCompactPlayerRef(lf[8], players)
                    local tDt = lf[9] and lf[9] ~= "" and self:FromBase36(lf[9]) or dt
                    tradedAt = started + tDt
                    if not self:IsValidStamp(tradedAt) then tradedAt = stamp end
                end

                if itemID and itemID > 0 and pName and quality and quality >= self.MINQUALITY and self:IsValidStamp(stamp) then
                    tinsert(lootItems, {
                        time = stamp,
                        itemID = itemID,
                        quality = quality,
                        count = count,
                        seq = seq,
                        bossId = bossId,
                        bossName = bossName,
                        class = pClass,
                        player = pName,
                        masterLoot = masterLoot,
                        tradedTo = tradedTo,
                        tradedToClass = tradedToClass,
                        tradedAt = tradedAt
                    })
                end
            end
        end
    end

    local now = self:Now()
    local targetId = self.mergedInto[runId] or runId
    if not store.runs[targetId] then
        local mergeId
        if lockoutId and lockoutId > 0 then
            local byLock = self:FindRunByLockout(store, instanceID, difficultyID, lockoutId, now)
            if byLock then mergeId = byLock.id end
        end
        if not mergeId then
            for _, boss in ipairs(bosses) do
                mergeId = self:FindMergeTarget(store, runId, instanceID, difficultyID, boss.time, self:BossKey(boss.id, boss.name))
                if mergeId then break end
            end
        end
        if not mergeId then
            for _, item in ipairs(lootItems) do
                mergeId = self:FindMergeTarget(store, runId, instanceID, difficultyID, item.time, nil, item)
                if mergeId then break end
            end
        end
        if mergeId then
            self.mergedInto[runId] = mergeId
            targetId = mergeId
        end
    end

    local run, created, changed = self:GetOrCreateRemoteRun(store, targetId, instanceID, difficultyID, started, instanceName)
    if updated > (run.updated or 0) then
        run.updated = updated
        changed = true
    end

    if lockoutId and lockoutId > 0 then
        local merged, lockChanged = self:AttachLockoutToRun(store, run, lockoutId, lockoutReset, now)
        if merged then run = merged end
        if lockChanged then changed = true end
    end

    for _, player in ipairs(players) do
        if self:AddPlayerToRun(run, player.name, player.class, player.role, true) then changed = true end
    end

    for _, boss in ipairs(bosses) do
        local _, bChanged = self:AddBossToRun(run, boss.id, boss.name, boss.time)
        if bChanged then changed = true end
    end

    for _, item in ipairs(lootItems) do
        local _, lChanged = self:AddLootToRun(run, item)
        if lChanged then changed = true end
    end

    if created or changed then
        self:PruneIfNeeded(store, created)
        self:Changed()
    end

    return created or changed
end

function RaidHistory:ScheduleCatchupRequest(targetRunId, targetRem)
    if self.catchupPending then return end
    local now = GetTime()
    if self.lastRequest and now - self.lastRequest < self.REQUESTCOOLDOWN then return end
    self.catchupPending = true
    local scheduledAt = now
    local requestedGuild = self.guild
    self.catchupTarget = targetRunId and {id = targetRunId, rem = targetRem} or nil
    local online = Sync and Sync.GetOnlineGuildCount and Sync:GetOnlineGuildCount() or 0
    local maxDelay = min(75, max(35, floor(online * 0.6)))
    C_Timer.After(15 + random() * (maxDelay - 15), function()
        local target = RaidHistory.catchupTarget
        RaidHistory.catchupPending = nil
        RaidHistory.catchupTarget = nil
        if RaidHistory.guild ~= requestedGuild then return end
        if (RaidHistory.heardSameDigestAt or 0) >= scheduledAt then return end
        local store = RaidHistory:GetStore()
        if not store then return end
        if target then
            local resolvedId = RaidHistory.mergedInto[target.id] or target.id
            if store.deleted[target.id] or store.deleted[resolvedId] then return end
            local run = store.runs[resolvedId]
            if run then
                local state = RaidHistory:RunState(run)
                local rem = target.rem
                if rem and rem.frozen and state.frozen and state.score >= (rem.score or 0) then return end
                if rem and not rem.frozen and not state.frozen and state.hash == rem.hash then return end
            end
        end
        RaidHistory:Request(true)
    end)
end

function RaidHistory:ClearReplayForRun(runId)
    if not runId or next(self.replay) == nil then return end
    local prefix = "Z:" .. runId .. ":"
    local prefixLen = #prefix
    for key in pairs(self.replay) do
        if strsub(key, 1, prefixLen) == prefix then
            self.replay[key] = nil
        end
    end
    if self.replayAt and next(self.replay) == nil then self.replayAt = nil end
end

function RaidHistory:OnManifestMessage(store, message, sender)
    local part, total, entries = message:match("^RH~M~(%d+)~(%d+)~(.*)$")
    part, total = tonumber(part), tonumber(total)
    if not part or not total or part < 1 or total < 1 or total > 6 or part > total then return end
    local now = GetTime()
    local combined = entries
    if total > 1 then
        local senderKey = Groups:Name(sender) or tostring(sender)
        local activeM = 0
        for key, item in pairs(self.incomingM) do
            if now - item.at > self.MTIMEOUT then
                self.incomingM[key] = nil
            else
                activeM = activeM + 1
            end
        end
        local buf = self.incomingM[senderKey]
        if not buf then
            if activeM >= self.MAXMBUFFERS then return end
            buf = {total = total, parts = {}, count = 0, at = now}
            self.incomingM[senderKey] = buf
        elseif buf.total ~= total then
            buf = {total = total, parts = {}, count = 0, at = now}
            self.incomingM[senderKey] = buf
        end
        if not buf.parts[part] then buf.count = buf.count + 1 end
        buf.parts[part] = entries
        buf.at = now
        if buf.count < total then return end
        self.incomingM[senderKey] = nil
        local merged = {}
        for index = 1, total do
            if buf.parts[index] and buf.parts[index] ~= "" then tinsert(merged, buf.parts[index]) end
        end
        combined = table.concat(merged, ",")
    end

    local remoteMap = {}
    local remoteSigTokens = {}
    local tokenCount = 0
    if combined ~= "" then
        for token in combined:gmatch("[^,]+") do
            if tokenCount >= self.MAXMTOKENS then break end
            local rId, scoreB36 = token:match("^([^!:]+)!([0-9a-zA-Z]+)$")
            if rId then
                local score = self:FromBase36(scoreB36)
                if score and #rId <= 40 then
                    remoteMap[rId] = {frozen = true, score = score}
                    tinsert(remoteSigTokens, token)
                    tokenCount = tokenCount + 1
                end
            else
                local aId, hash4 = token:match("^([^!:]+):([0-9a-zA-Z]+)$")
                if aId and #aId <= 40 then
                    remoteMap[aId] = {frozen = false, hash = hash4}
                    tinsert(remoteSigTokens, token)
                    tokenCount = tokenCount + 1
                end
            end
        end
    end

    table.sort(remoteSigTokens)
    local remoteSig = table.concat(remoteSigTokens, ",")
    local myManifest = self:BuildManifest(store)
    if remoteSig == myManifest.sig then
        self.heardSameDigestAt = now

        return
    end

    local neededRuns = {}
    for _, state in ipairs(myManifest.list) do
        local rem = remoteMap[state.id]
        if not rem then
            tinsert(neededRuns, state)
        elseif state.frozen then
            if not rem.frozen or (rem.score or 0) < state.score then
                tinsert(neededRuns, state)
            end
        elseif rem.frozen or rem.hash ~= state.hash then
            tinsert(neededRuns, state)
        end
    end

    local neededDeletes = {}
    if GuildHelper:IsGuildOfficer() then
        for rId in pairs(remoteMap) do
            local delStamp = store.deleted[rId]
            if type(delStamp) == "number" and self:IsValidStamp(delStamp) then
                tinsert(neededDeletes, {id = rId, stamp = delStamp})
            end
        end
    end

    local catchupId, catchupRem
    for rId, rem in pairs(remoteMap) do
        if not store.deleted[rId] then
            local targetId = self.mergedInto[rId] or rId
            local mine = myManifest.byId[targetId]
            if not mine and not store.runs[targetId] then
                catchupId, catchupRem = rId, rem
                break
            elseif mine then
                if mine.frozen and rem.frozen and (rem.score or 0) > mine.score then
                    catchupId, catchupRem = rId, rem
                    break
                elseif not mine.frozen and (rem.frozen or rem.hash ~= mine.hash) then
                    catchupId, catchupRem = rId, rem
                    break
                end
            end
        end
    end

    if catchupId then self:ScheduleCatchupRequest(catchupId, catchupRem) end
    if #neededRuns == 0 and #neededDeletes == 0 then return end
    if self.replayAt or (self.lastReplay and now - self.lastReplay < self.ANSWERCOOLDOWN) then return end

    local queue = {}
    for _, state in ipairs(neededRuns) do
        local chunks = self:PackCompactRun(state.run, state.hash)
        for index, chunkMsg in ipairs(chunks) do
            queue["Z:" .. state.id .. ":" .. format("%03d", index)] = chunkMsg
        end
    end

    for _, del in ipairs(neededDeletes) do
        queue["D:" .. del.id] = format("RH~D~%s~%d", del.id, del.stamp)
    end

    if next(queue) == nil then return end
    self.replay = queue
    self.replayAt = now + random(25, 140) / 10
    self.lastReplay = now
    self:SchedulePump()
end

function RaidHistory:OnCompactChunk(store, message, sender)
    local runId, runHash, idx, total, slice = message:match("^RH~Z~([^~]+)~([^~]+)~(%d+)~(%d+)~(.*)$")
    idx, total = tonumber(idx), tonumber(total)
    if not runId or #runId > 40 or runId:find("[~,:;!]") or not runHash or not idx or not total or idx < 1 or total < 1 or total > self.MAXZCHUNKS or idx > total then return end
    local targetId = self.mergedInto[runId] or runId
    local chunkSuffix = format("%03d", idx)
    self:CancelPending("Z:" .. runId .. ":" .. chunkSuffix, sender)
    if targetId ~= runId then self:CancelPending("Z:" .. targetId .. ":" .. chunkSuffix, sender) end
    if idx == total then
        self:ClearReplayForRun(runId)
        if targetId ~= runId then self:ClearReplayForRun(targetId) end
    end
    if store.deleted[runId] then return end

    local existing = store.runs[targetId]
    if existing then
        local state = self:RunState(existing)
        local hasLockReset = type(existing.lockoutReset) == "number" and existing.lockoutReset > 0
        if state.hash == runHash and (state.frozen or hasLockReset) then return end
    end

    if total == 1 then
        self:ApplyCompactRun(store, slice, runId)

        return
    end

    local now = GetTime()
    local activeCount = 0
    for key, buf in pairs(self.incomingZ) do
        if now - buf.at > self.ZTIMEOUT then
            self.incomingZ[key] = nil
        else
            activeCount = activeCount + 1
        end
    end

    local bufKey = runId .. ":" .. runHash
    local buf = self.incomingZ[bufKey]
    if not buf then
        if activeCount >= self.MAXZBUFFERS then return end
        buf = {total = total, parts = {}, count = 0, at = now}
        self.incomingZ[bufKey] = buf
    elseif buf.total ~= total then
        buf = {total = total, parts = {}, count = 0, at = now}
        self.incomingZ[bufKey] = buf
    end

    if not buf.parts[idx] then buf.count = buf.count + 1 end
    buf.parts[idx] = slice
    buf.at = now
    if buf.count < total then return end
    self.incomingZ[bufKey] = nil
    local payload = table.concat(buf.parts, "", 1, total)
    self:ApplyCompactRun(store, payload, runId)
end

function RaidHistory:ShareableRecords(store)
    local records = {}
    local canonTokens = {}
    if not store then return records, canonTokens end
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
        tinsert(canonTokens, format("H:%s:%d:%d", run.id, run.instanceID or 0, run.difficultyID or 0))
        local lockMsg = self:PackLockout(run)
        if lockMsg then
            records["I:" .. run.id] = lockMsg
            tinsert(canonTokens, format("I:%s:%d", run.id, run.lockoutId or 0))
        end
        for bossKey, boss in pairs(run.bosses or {}) do
            records["B:" .. run.id .. ":" .. bossKey] = self:PackBoss(run, boss)
            tinsert(canonTokens, "B:" .. run.id .. ":" .. bossKey)
        end

        for _, item in pairs(run.loot or {}) do
            local pKey = Groups:Name(item.player) or ""
            local itemId = tostring(item.itemID or 0)
            local seq = tostring(item.seq or 1)
            records["L:" .. run.id .. ":" .. pKey .. ":" .. itemId .. ":" .. seq] = self:PackLoot(run, item)
            tinsert(canonTokens, "L:" .. run.id .. ":" .. pKey .. ":" .. itemId .. ":" .. seq .. ":" .. tostring(item.count or 1))
            if item.tradedTo and item.tradedTo ~= "" then
                local tradeMsg = self:PackTrade(run, item)
                if tradeMsg then
                    records["T:" .. run.id .. ":" .. pKey .. ":" .. itemId .. ":" .. seq] = tradeMsg
                    tinsert(canonTokens, "T:" .. run.id .. ":" .. pKey .. ":" .. itemId .. ":" .. seq .. ":" .. (Groups:Name(item.tradedTo) or ""))
                end
            end
        end

        for pIndex, pMsg in ipairs(self:PackPlayers(run)) do
            records["P:" .. run.id .. ":" .. pIndex] = pMsg
        end

        local seenPlayers = {}
        for _, player in pairs(run.players or {}) do
            local pName = self:CleanPlayerField(player.name or "", 40)
            local pKey = pName ~= "" and Groups:Name(pName) or nil
            if pKey and not seenPlayers[pKey] then
                seenPlayers[pKey] = true
                tinsert(canonTokens, "P:" .. run.id .. ":" .. pKey)
            end
        end
    end

    return records, canonTokens
end

function RaidHistory:Digest(store)
    local idx = self:GetMemberIndex()
    local cached = self.digestCache
    if cached and cached.store == store and cached.guild == self.guild and cached.version == idx.version and cached.digest then
        return cached.digest, cached.records, cached.legacyDigest
    end

    local records, canonTokens = self:ShareableRecords(store)
    local canonCount, canonHash = 0, 0
    for _, token in ipairs(canonTokens) do
        canonCount = canonCount + 1
        canonHash = (canonHash + Feedback:Hash(token)) % 2147483647
    end

    local legacyCount, legacyHash = 0, 0
    for _, message in pairs(records) do
        legacyCount = legacyCount + 1
        legacyHash = (legacyHash + Feedback:Hash(message)) % 2147483647
    end

    local digest = canonCount .. "~" .. canonHash
    local legacyDigest = legacyCount .. "~" .. legacyHash
    if cached and cached.store == store and cached.guild == self.guild and cached.version == idx.version then
        cached.digest = digest
        cached.legacyDigest = legacyDigest
        cached.records = records
    else
        self.digestCache = {
            store = store,
            guild = self.guild,
            version = idx.version,
            digest = digest,
            legacyDigest = legacyDigest,
            records = records
        }
    end

    return digest, records, legacyDigest
end

function RaidHistory:Request(force)
    local store = self:GetStore()
    if not store then return end
    local now = GetTime()
    if self.lastRequest and now - self.lastRequest < self.REQUESTCOOLDOWN then return end
    if not force and self.heardSameDigestAt and now - self.heardSameDigestAt < self.SAMEDIGESTCOOLDOWN then return end
    self.lastRequest = now
    self:Prune(store)
    local manifest = self:BuildManifest(store)
    for index, msg in ipairs(manifest.messages) do
        Sync:Send(msg, "RH~M~" .. index, nil, self.guild)
    end

    if next(store.runs) == nil and not self.emptyFallbackPending then
        self.emptyFallbackPending = true
        local requestedAt = now
        local requestedGuild = self.guild
        C_Timer.After(18, function()
            RaidHistory.emptyFallbackPending = nil
            if RaidHistory.guild ~= requestedGuild then return end
            if (RaidHistory.heardRemoteAt or 0) >= requestedAt then return end
            local current = RaidHistory:GetStore()
            if not current or next(current.runs) ~= nil then return end
            Sync:Send("RH~Q2~0~0", "RH~Q", nil, requestedGuild)
        end)
    end
end

function RaidHistory:ScheduleLoginRequest()
    if self.loginRequestPending then return end
    self.loginRequestPending = true
    local scheduledAt = GetTime()
    C_Timer.After(random(30, 60), function()
        RaidHistory.loginRequestPending = nil
        if (RaidHistory.heardRemoteAt or 0) >= scheduledAt or (RaidHistory.heardSameDigestAt or 0) >= scheduledAt then return end
        RaidHistory:Request()
    end)
end

function RaidHistory:OnBossKill(encounterID, encounterName)
    local instanceID, instanceName, difficultyID = self:GetInstance()
    if not instanceID then return end
    local now = self:Now()
    local run, playersChanged = self:EnsureRun(instanceID, instanceName, difficultyID, now, 60)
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
        local lockMsg = self:PackLockout(run)
        if lockMsg then self:ScheduleSend("I:" .. run.id, lockMsg) end
        self:ScheduleSend("B:" .. run.id .. ":" .. self:BossKey(boss.id, boss.name), self:PackBoss(run, boss))
        self:SchedulePlayersSend(run)
        self:Changed()
    elseif playersChanged and self:HasContent(run) then
        self:SchedulePlayersSend(run)
        self:Changed()
    end

    self:RequestLockoutInfo(true)
    C_Timer.After(1.5, function()
        if RaidHistory:GetInstance() then RaidHistory:RequestLockoutInfo(true) end
    end)
end

function RaidHistory:OnInstanceInfoUpdate()
    local instanceID, instanceName, difficultyID = self:GetInstance()
    if not instanceID then return end
    local lockoutId, lockoutReset = self:GetCurrentLockout(instanceID, instanceName, difficultyID)
    if not lockoutId then return end
    local store = self:GetStore()
    if not store then return end
    local now = self:Now()
    local active = self.activeRunId and store.runs[self.activeRunId]
    if active and (active.instanceID ~= instanceID or (active.difficultyID or 0) ~= difficultyID) then
        active = nil
    end

    if active then
        local merged, changed = self:AttachLockoutToRun(store, active, lockoutId, lockoutReset, now)
        if merged then self.activeRunId = merged.id end
        if changed and merged and self:HasContent(merged) then
            local lockMsg = self:PackLockout(merged)
            if lockMsg then self:ScheduleSend("I:" .. merged.id, lockMsg) end
            self:ScheduleSend("H:" .. merged.id, self:PackHeader(merged))
            self:SchedulePlayersSend(merged)
            self:Changed()
        end

        return
    end

    local existing = self:FindRunByLockout(store, instanceID, difficultyID, lockoutId, now)
    if existing then
        self.activeRunId = existing.id
        local changed = self:CollectRaidPlayers(existing)
        self:AnnounceRaidRun(existing)
        if changed and self:HasContent(existing) then
            self:SchedulePlayersSend(existing)
            self:Changed()
        end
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

function RaidHistory:RecordLocalLoot(itemID, link, quality, count, playerName, classFile, bossId, bossName, source, guid)
    local instanceID, instanceName, difficultyID = self:GetInstance()
    if not instanceID or type(itemID) ~= "number" or itemID <= 0 or (quality or 0) < self.MINQUALITY then return end
    local isSelf = (guid and UnitGUID and guid == UnitGUID("player")) or Groups:IsSelfName(playerName)
    local shortPlayer = self:ResolvePlayerName(playerName, guid, classFile, isSelf) or self:ShortPlayerName(playerName)
    local playerKey = shortPlayer and Groups:Name(shortPlayer)
    if not playerKey then return end
    local now = self:Now()
    count = max(1, floor(tonumber(count) or 1))
    local run, playersChanged = self:EnsureRun(instanceID, instanceName, difficultyID, now)
    if not run then return end
    local masterLoot = self:IsMasterLooter(shortPlayer, guid)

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

            if masterLoot and not existing.masterLoot then
                existing.masterLoot = true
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
        seq = seq,
        masterLoot = masterLoot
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

                self:RecordLocalLoot(itemID, link, quality, count or 1, winner, classFile, bossId, bossName, "chat", guid)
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
    if not started or abs(now - started) > self.LOCKOUTWINDOW then return end
    local existing = self:FindActiveRun(store, instanceID, difficultyID, now, currentName)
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
        self.digestCache = nil

        return run, true, true
    end

    local changed = false
    if stamp < (run.started or stamp) then
        run.started = stamp
        changed = true
    end

    if stamp > (run.updated or 0) then
        run.updated = stamp
        changed = true
    end

    if (not run.instanceName or run.instanceName == "") and instanceName and instanceName ~= "" then
        run.instanceName = self:CleanField(instanceName, 64)
        changed = true
    end

    if changed then self.digestCache = nil end

    return run, false, changed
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

    local kind = strsub(message, 1, 5)
    if kind == "RH~M~" then
        self:OnManifestMessage(store, message, sender)

        return
    end

    local qKind, digest = message:match("^RH~(Q2?)~(%d+~%d+)$")
    if qKind then
        if qKind == "Q" and not self:IsModernSender(sender) then return end
        local now = GetTime()
        local myDigest, records, legacyDigest = self:Digest(store)
        if digest == myDigest or digest == legacyDigest then
            self.heardSameDigestAt = now

            return
        end
        if not self.replayAt and (not self.lastReplay or now - self.lastReplay >= self.ANSWERCOOLDOWN) and next(records) ~= nil then
            local copy = {}
            for k, v in pairs(records) do copy[k] = v end
            self.replay = copy
            self.replayAt = now + random(25, 140) / 10
            self.lastReplay = now
            self:SchedulePump()
        end

        return
    end

    self.heardRemoteAt = GetTime()

    if kind == "RH~Z~" then
        self:OnCompactChunk(store, message, sender)

        return
    end
    if kind == "RH~D~" then
        local runId, stamp = message:match("^RH~D~([^~]+)~(%d+)$")
        stamp = tonumber(stamp)
        if not runId or #runId > 40 or not stamp or not self:IsValidStamp(stamp) then return end
        local Bridge = GuildHelper.Bridge
        if not (Bridge and Bridge:IsOfficerName(sender)) then return end
        self:CancelPending("D:" .. runId, sender)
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
        self:CancelPending("H:" .. runId, sender)
        local run, created, changed = self:GetOrCreateRemoteRun(store, runId, instanceID, difficultyID, started, instanceName)
        if updated > (run.updated or 0) then
            run.updated = updated
            changed = true
        end

        if created or changed then
            self:PruneIfNeeded(store, created)
            self:Changed()
        end

        return
    end

    if kind == "RH~I~" then
        local runId, instanceID, difficultyID, lockoutId, lockoutReset = message:match("^RH~I~([^~]+)~(%d+)~(%d+)~(%d+)~(%d+)$")
        instanceID, difficultyID = tonumber(instanceID), tonumber(difficultyID)
        lockoutId, lockoutReset = tonumber(lockoutId), tonumber(lockoutReset)
        if not runId or #runId > 40 or not instanceID or instanceID <= 0 or not lockoutId or lockoutId <= 0 then return end
        if store.deleted[runId] then return end
        local targetId = self.mergedInto[runId] or runId
        self:CancelPending("I:" .. runId, sender)
        if targetId ~= runId then self:CancelPending("I:" .. targetId, sender) end
        local run = store.runs[targetId]
        if not run then return end
        local _, changed = self:AttachLockoutToRun(store, run, lockoutId, lockoutReset, self:Now())
        if changed then
            self:PruneIfNeeded(store, false)
            self:Changed()
        end

        return
    end

    if kind == "RH~B~" then
        local runId, instanceID, difficultyID, bossId, stamp, bossName = message:match("^RH~B~([^~]+)~(%d+)~(%d+)~(%d+)~(%d+)~(.*)$")
        instanceID, difficultyID, bossId, stamp = tonumber(instanceID), tonumber(difficultyID), tonumber(bossId), tonumber(stamp)
        if not runId or #runId > 40 or not instanceID or instanceID <= 0 or not self:IsValidStamp(stamp) then return end
        if store.deleted[runId] then return end
        local bossKey = self:BossKey(bossId, bossName)
        self:CancelPending("B:" .. runId .. ":" .. bossKey, sender)
        local mergeId = self:FindMergeTarget(store, runId, instanceID, difficultyID, stamp, bossKey)
        local targetId = mergeId or runId
        if mergeId and store.runs[runId] then
            local keepId, dropId = mergeId < runId and mergeId or runId, mergeId < runId and runId or mergeId
            self:MergeRuns(store, keepId, dropId)
            targetId = keepId
        elseif mergeId then
            self.mergedInto[runId] = mergeId
        end

        local run, created = self:GetOrCreateRemoteRun(store, targetId, instanceID, difficultyID, stamp)
        local _, changed = self:AddBossToRun(run, bossId, bossName, stamp)
        if created or changed then
            self:PruneIfNeeded(store, created)
            self:Changed()
        end

        return
    end

    if kind == "RH~L~" then
        local runId, instanceID, difficultyID, stamp, itemID, quality, count, seq, bossId, rest = message:match("^RH~L~([^~]+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(.*)$")
        if not runId or #runId > 40 or not rest then return end
        local classFile, player, bossName = rest:match("^([^~]*)~([^~]+)~(.*)$")
        if not player then return end
        local masterLoot = false
        if classFile:sub(-2) == ":M" then
            masterLoot = true
            classFile = classFile:sub(1, -3)
        end

        instanceID, difficultyID, stamp = tonumber(instanceID), tonumber(difficultyID), tonumber(stamp)
        itemID, quality, count, seq, bossId = tonumber(itemID), tonumber(quality), tonumber(count), tonumber(seq), tonumber(bossId)
        if not instanceID or instanceID <= 0 or not itemID or itemID <= 0 or not quality or quality < self.MINQUALITY or not self:IsValidStamp(stamp) then return end
        if store.deleted[runId] then return end
        local resolvedPlayer = self:ResolvePlayerName(player, nil, classFile ~= "" and classFile or nil) or player
        local pKey = Groups:Name(resolvedPlayer)
        if not pKey then return end
        self:CancelPending("L:" .. runId .. ":" .. pKey .. ":" .. itemID .. ":" .. (seq or 1), sender)
        local lootData = {
            time = stamp,
            itemID = itemID,
            quality = quality,
            count = count,
            seq = seq,
            bossId = bossId,
            bossName = bossName,
            class = classFile ~= "" and classFile or nil,
            player = resolvedPlayer,
            masterLoot = masterLoot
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

        local run, created = self:GetOrCreateRemoteRun(store, targetId, instanceID, difficultyID, stamp)
        local _, changed = self:AddLootToRun(run, lootData)
        if created or changed then
            self:PruneIfNeeded(store, created)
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

        self:BackoffReplay(sender)
        local run, created = self:GetOrCreateRemoteRun(store, targetId, instanceID, difficultyID, started)
        local changed = false
        for token in list:gmatch("[^,]+") do
            local name, rest = token:match("^([^:]+):?(.*)$")
            local code, roleCode = "", ""
            if rest and rest ~= "" then
                local c, r = rest:match("^([^:]*):?(.*)$")
                code = c or ""
                roleCode = r or ""
            end

            if name and name ~= "" and self:AddPlayerToRun(run, name, self:DecodeClass(code), self:DecodeRole(roleCode), true) then
                changed = true
            end
        end

        if created or changed then
            self:PruneIfNeeded(store, created)
            self:Changed()
        end

        return
    end

    if kind == "RH~T~" then
        local runId, instanceID, difficultyID, lootTime, itemID, seq, tradedAt, rest =
            message:match("^RH~T~([^~]+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~(.*)$")
        if not runId or #runId > 40 or not rest then return end
        local toClassCode, origPlayer, toPlayer = rest:match("^([^~]*)~([^~]+)~([^~]+)$")
        if not origPlayer or not toPlayer then return end
        instanceID, difficultyID, lootTime = tonumber(instanceID), tonumber(difficultyID), tonumber(lootTime)
        itemID, seq, tradedAt = tonumber(itemID), tonumber(seq), tonumber(tradedAt)
        if not instanceID or instanceID <= 0 or not itemID or itemID <= 0 or not self:IsValidStamp(lootTime) or not self:IsValidStamp(tradedAt) then return end
        if store.deleted[runId] then return end
        local targetId = self.mergedInto[runId] or runId
        local origResolved = self:ResolvePlayerName(origPlayer) or origPlayer
        local origKey = Groups:Name(origResolved)
        if not origKey then return end
        self:CancelPending("T:" .. runId .. ":" .. origKey .. ":" .. itemID .. ":" .. (seq or 1), sender)
        if targetId ~= runId then
            self:CancelPending("T:" .. targetId .. ":" .. origKey .. ":" .. itemID .. ":" .. (seq or 1), sender)
        end

        local toClass = self:DecodeClass(toClassCode)
        local run = store.runs[targetId]
        local entry = run and self:FindMatchingLoot(run, origKey, itemID, seq or 1, lootTime, self.REMOTEDEDUPE)
        if entry then
            if self:ApplyTradeToLoot(run, entry, toPlayer, toClass, tradedAt) then
                self:Changed()
            end
        else
            local queue = self.pendingTrades[targetId] or {}
            if #queue < 50 then
                tinsert(queue, {
                    origKey = origKey,
                    itemID = itemID,
                    seq = seq or 1,
                    lootTime = lootTime,
                    toPlayer = toPlayer,
                    toClass = toClass,
                    tradedAt = tradedAt
                })

                self.pendingTrades[targetId] = queue
            end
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
            if strlower(item.tradedTo or ""):find(query, 1, true) then return true, true end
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
        local at = max(a.updated or 0, a.started or 0)
        local bt = max(b.updated or 0, b.started or 0)
        if at ~= bt then return at > bt end

        return tostring(a.id) > tostring(b.id)
    end)

    return list
end

function RaidHistory:CalculateAttendance(days, query)
    local store = self:GetStore()
    local span = days ~= nil and days or self.attendDays
    local now = self:Now()
    local cutoff = type(span) == "number" and span > 0 and (now - span * 86400) or 0
    local runs = {}
    for _, source in ipairs({store and store.runs or {}, self.testRuns}) do
        for _, run in pairs(source) do
            local stamp = max(run.updated or 0, run.started or 0)
            if self:HasContent(run) and stamp >= cutoff and type(run.players) == "table" and next(run.players) ~= nil then
                tinsert(runs, run)
            end
        end
    end

    table.sort(runs, function(a, b)
        local at = max(a.updated or 0, a.started or 0)
        local bt = max(b.updated or 0, b.started or 0)
        if at ~= bt then return at > bt end

        return tostring(a.id) > tostring(b.id)
    end)

    local byKey = {}
    for _, run in ipairs(runs) do
        self:NormalizeRunPlayers(run)
        local stamp = max(run.updated or 0, run.started or 0)
        local runTitle = self:GetRunTitle(run)
        local runTime = run.started or stamp
        for pKey, pData in pairs(run.players) do
            if type(pData) == "table" then
                local entry = byKey[pKey]
                if not entry then
                    entry = {
                        key = pKey,
                        name = pData.name or pKey,
                        class = pData.class,
                        count = 0,
                        lastTime = 0,
                        roleCounts = {},
                        runs = {}
                    }

                    byKey[pKey] = entry
                end

                if type(pData.name) == "string" and pData.name ~= ""
                    and (not entry.name or (GuildHelper:IsForever() and pData.name:find(" ", 1, true) and not entry.name:find(" ", 1, true))) then
                    entry.name = pData.name
                end

                if pData.class and not entry.class then entry.class = pData.class end
                entry.count = entry.count + 1
                if stamp > entry.lastTime then entry.lastTime = stamp end
                if pData.role and self.ROLECODES[pData.role] then
                    entry.roleCounts[pData.role] = (entry.roleCounts[pData.role] or 0) + 1
                end

                tinsert(entry.runs, {id = run.id, title = runTitle, time = runTime})
            end
        end
    end

    local filter = strlower(strtrim(query ~= nil and query or self.attendQuery or ""))
    local totalRuns = #runs
    local players = {}
    for _, entry in pairs(byKey) do
        local nameMatch = filter == "" or strlower(entry.name or ""):find(filter, 1, true) ~= nil
        if nameMatch then
            entry.pct = totalRuns > 0 and floor(entry.count * 100 / totalRuns + 0.5) or 0
            entry.role = self:DominantRole(entry.roleCounts)
            tinsert(players, entry)
        end
    end

    table.sort(players, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        if a.lastTime ~= b.lastTime then return a.lastTime > b.lastTime end

        return strlower(a.name or "") < strlower(b.name or "")
    end)

    return players, totalRuns
end

function RaidHistory:ShowAttendanceTooltip(owner, entry)
    if not entry then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(self:ColorPlayer(entry.name, entry.class))
    GameTooltip:AddLine(format(GuildHelper:Trans("LID_RAIDHISTATTENDRATIO"), entry.count, self.attendTotalRuns or entry.count, entry.pct), 0.85, 0.85, 0.85)
    if entry.runs and #entry.runs > 0 then
        GameTooltip:AddLine(" ")
        local limit = min(#entry.runs, 15)
        for index = 1, limit do
            local item = entry.runs[index]
            GameTooltip:AddDoubleLine(item.title, date("%d.%m.%Y", item.time or 0), 1, 1, 1, 0.7, 0.7, 0.7)
        end

        if #entry.runs > limit then
            GameTooltip:AddLine(format(GuildHelper:Trans("LID_GROUPCHATMORE"), #entry.runs - limit), 0.7, 0.7, 0.7)
        end
    end

    GameTooltip:Show()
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
        if strlower(item.tradedTo or ""):find(query, 1, true) then return true end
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
            if item.tradedTo and item.tradedTo ~= "" and self.expandedLoot[run.id .. ":" .. (item.key or "")] then
                tinsert(rows, {kind = "trade", item = item})
            end
        end
    end

    for _, section in ipairs(bossList) do appendSection(section) end
    appendSection(trash)

    return rows
end

function RaidHistory:Changed()
    self.digestCache = nil
    if self.refreshQueued then return end
    self.refreshQueued = true
    C_Timer.After(0.15, function()
        RaidHistory.refreshQueued = nil
        if Groups.content and Groups.content:IsVisible() and Groups:GetPageForMode(Groups.mode) == "raids" then
            Groups:Refresh()
        end
    end)
end

function RaidHistory:SyncActiveRoster()
    local instanceID, instanceName, difficultyID = self:GetInstance()
    if not instanceID then return end
    local store = self:GetStore()
    local existing = store and self:FindActiveRun(store, instanceID, difficultyID, self:Now(), instanceName)
    if existing and self:CollectRaidPlayers(existing) and self:HasContent(existing) then
        self:SchedulePlayersSend(existing)
        self:Changed()
    end
end

function RaidHistory:OnRosterEvent()
    if not self:GetInstance() then return end
    local now = GetTime()
    if not self.lastRosterSync or now - self.lastRosterSync >= self.ROSTERCOOLDOWN then
        self.lastRosterSync = now
        self:SyncActiveRoster()

        return
    end

    if self.rosterSyncQueued then return end
    self.rosterSyncQueued = true
    C_Timer.After(self.ROSTERCOOLDOWN, function()
        RaidHistory.rosterSyncQueued = nil
        RaidHistory.lastRosterSync = GetTime()
        RaidHistory:SyncActiveRoster()
    end)
end

function RaidHistory:ShowPlayersTooltip(owner, run)
    if not run then return end
    self:NormalizeRunPlayers(run)
    local list = {}
    for _, player in pairs(run.players or {}) do
        tinsert(list, player)
    end

    if #list == 0 then return end
    table.sort(list, function(a, b)
        local ra = self.ROLEORDER[a.role] or 4
        local rb = self.ROLEORDER[b.role] or 4
        if ra ~= rb then return ra < rb end

        return (a.name or "") < (b.name or "")
    end)

    local function formatEntry(player)
        return self:RoleIcon(player.role) .. self:ColorPlayer(player.name, player.class)
    end

    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(format(GuildHelper:Trans("LID_RAIDHISTPLAYERS"), #list))
    if #list > 15 and GameTooltip.AddDoubleLine then
        local half = ceil(#list / 2)
        for index = 1, half do
            local left = formatEntry(list[index])
            local rightPlayer = list[index + half]
            local right = rightPlayer and formatEntry(rightPlayer) or ""
            GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
        end
    else
        for _, player in ipairs(list) do
            GameTooltip:AddLine(formatEntry(player), 1, 1, 1)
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

    self.viewPills = {}
    local viewOrder = {
        {key = "runs", label = "LID_RAIDHISTRUNS"},
        {key = "attendance", label = "LID_RAIDHISTATTENDANCE"}
    }
    local prevView
    for _, item in ipairs(viewOrder) do
        local pill = Members:CreatePill(panel, GuildHelper:Trans(item.label))
        pill.viewKey = item.key
        pill.labelKey = item.label
        if prevView then
            pill:SetPoint("LEFT", prevView, "RIGHT", 6, 0)
        else
            pill:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
        end

        pill:SetScript("OnClick", function()
            self.view = item.key
            self:Refresh()
        end)
        self.viewPills[item.key] = pill
        prevView = pill
    end

    local left = Dashboard:CreateCard(panel, "LID_RAIDHISTRUNS")
    left:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -34)
    left:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    left:SetWidth(self.COLUMN)
    self.runsCard = left

    local search = Groups:CreateBox(left, 60)
    search:SetPoint("TOPLEFT", left, "TOPLEFT", 12, -32)
    search:SetPoint("TOPRIGHT", left, "TOPRIGHT", -12, -32)
    search:SetHeight(26)
    local placeholder = Theme:Text(search, 11.5, "muted")
    placeholder:SetPoint("LEFT", search, "LEFT", Theme:IsNative() and 6 or 9, 0)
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

    local subBtn = CreateFrame("Frame", nil, header)
    subBtn:SetPoint("TOPLEFT", header, "TOPLEFT", 98, -24)
    subBtn:SetPoint("RIGHT", header, "RIGHT", -8, 0)
    subBtn:SetHeight(16)
    subBtn:EnableMouse(true)
    subBtn:SetScript("OnEnter", function(sel)
        local run = self:FindSelected()
        if not run then return end
        local sessions = self:GetRunSessions(run)
        if #sessions <= 4 then return end
        GameTooltip:SetOwner(sel, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText(format(GuildHelper:Trans("LID_RAIDHISTSESSIONS"), #sessions))
        for _, sess in ipairs(sessions) do
            GameTooltip:AddLine(self:FormatSession(sess), 0.85, 0.85, 0.85)
        end

        GameTooltip:Show()
    end)
    subBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.detailSubBtn = subBtn

    local sub = Theme:Text(subBtn, 12, "muted")
    sub:SetPoint("TOPLEFT", subBtn, "TOPLEFT", 0, 0)
    sub:SetPoint("BOTTOMRIGHT", subBtn, "BOTTOMRIGHT", 0, 0)
    sub:SetJustifyH("LEFT")
    sub:SetJustifyV("TOP")
    sub:SetWordWrap(true)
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

    local lockoutText = Theme:Text(header, 11, "muted")
    lockoutText:SetPoint("LEFT", playersBtn, "RIGHT", 12, 0)
    lockoutText:SetJustifyH("LEFT")
    lockoutText:Hide()
    self.detailLockout = lockoutText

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
    self.detailDivider = divider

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
    self.tradeRows = {}

    self.detailEmpty = Theme:Text(right, 12, "muted")
    self.detailEmpty:SetPoint("TOPLEFT", right, "TOPLEFT", 14, -126)
    self.detailEmpty:SetPoint("RIGHT", right, "RIGHT", -14, 0)
    self.detailEmpty:SetJustifyH("LEFT")
    self.detailEmpty:SetWordWrap(true)
    Theme:SetTrans(self.detailEmpty, "LID_RAIDHISTSELECT")

    local attend = Dashboard:CreateCard(panel, "LID_RAIDHISTATTENDANCE")
    attend:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -34)
    attend:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    attend:Hide()
    self.attendCard = attend

    local attendSummary = Theme:Text(attend, 12, "muted")
    attendSummary:SetPoint("LEFT", attend.title, "RIGHT", 14, 0)
    self.attendSummary = attendSummary

    self.attendPills = {}
    local prevWindow
    for index = #self.ATTENDWINDOWS, 1, -1 do
        local span = self.ATTENDWINDOWS[index]
        local pill = Members:CreatePill(attend, GuildHelper:Trans(self.ATTENDLABELS[span]))
        pill.span = span
        pill.labelKey = self.ATTENDLABELS[span]
        if prevWindow then
            pill:SetPoint("RIGHT", prevWindow, "LEFT", -6, 0)
        else
            pill:SetPoint("TOPRIGHT", attend, "TOPRIGHT", -12, -8)
        end

        pill:SetScript("OnClick", function()
            self.attendDays = span
            self:Refresh()
        end)
        self.attendPills[span] = pill
        prevWindow = pill
    end

    local attendSearch = Groups:CreateBox(attend, 50)
    attendSearch:SetPoint("TOPLEFT", attend, "TOPLEFT", 12, -36)
    attendSearch:SetSize(240, 26)
    local attendPlaceholder = Theme:Text(attendSearch, 11.5, "muted")
    attendPlaceholder:SetPoint("LEFT", attendSearch, "LEFT", Theme:IsNative() and 6 or 9, 0)
    Theme:SetTrans(attendPlaceholder, "LID_RAIDHISTATTENDSEARCH")
    attendSearch:SetScript("OnTextChanged", function(sel)
        local text = sel:GetText() or ""
        attendPlaceholder:SetShown(text == "")
        if self.attendQuery == text then return end
        self.attendQuery = text
        self:RefreshAttendance()
    end)
    attendSearch:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
    attendSearch:SetScript("OnEscapePressed", function(sel)
        sel:SetText("")
        sel:ClearFocus()
    end)
    self.attendSearchBox = attendSearch

    local headerRow = CreateFrame("Frame", nil, attend)
    headerRow:SetPoint("TOPLEFT", attend, "TOPLEFT", 12, -68)
    headerRow:SetPoint("TOPRIGHT", attend, "TOPRIGHT", -24, -68)
    headerRow:SetHeight(20)
    local hPlayer = Theme:Text(headerRow, 11, "muted")
    hPlayer:SetPoint("LEFT", headerRow, "LEFT", 8, 0)
    Theme:SetTrans(hPlayer, "LID_NAME", true)
    local hLast = Theme:Text(headerRow, 11, "muted")
    hLast:SetPoint("RIGHT", headerRow, "RIGHT", -8, 0)
    hLast:SetWidth(96)
    hLast:SetJustifyH("RIGHT")
    Theme:SetTrans(hLast, "LID_RAIDHISTLASTRAID", true)
    local hRate = Theme:Text(headerRow, 11, "muted")
    hRate:SetPoint("RIGHT", hLast, "LEFT", -12, 0)
    hRate:SetWidth(90)
    hRate:SetJustifyH("RIGHT")
    Theme:SetTrans(hRate, "LID_RAIDHISTATTENDRATE", true)
    local hRuns = Theme:Text(headerRow, 11, "muted")
    hRuns:SetPoint("RIGHT", hRate, "LEFT", -12, 0)
    hRuns:SetWidth(86)
    hRuns:SetJustifyH("RIGHT")
    Theme:SetTrans(hRuns, "LID_RAIDS", true)

    local attendDivider = Theme:Line(attend, "divider")
    attendDivider:SetHeight(1)
    attendDivider:SetPoint("TOPLEFT", attend, "TOPLEFT", 12, -88)
    attendDivider:SetPoint("TOPRIGHT", attend, "TOPRIGHT", -12, -88)

    local attendScroll = CreateFrame("ScrollFrame", nil, attend)
    attendScroll:SetPoint("TOPLEFT", attend, "TOPLEFT", 12, -92)
    attendScroll:SetPoint("BOTTOMRIGHT", attend, "BOTTOMRIGHT", -16, 8)
    local attendBody = CreateFrame("Frame", nil, attendScroll)
    attendBody:SetSize(max(1, attendScroll:GetWidth()), 1)
    attendScroll:SetScrollChild(attendBody)
    attendScroll:EnableMouseWheel(true)
    attendScroll:SetScript("OnMouseWheel", function(sel, delta)
        sel:SetVerticalScroll(min(max(sel:GetVerticalScroll() - delta * 40, 0), sel:GetVerticalScrollRange()))
    end)
    attendScroll:SetScript("OnSizeChanged", function(_, width) attendBody:SetWidth(max(1, width)) end)
    attendScroll:SetScript("OnScrollRangeChanged", function(sel)
        sel:SetVerticalScroll(min(sel:GetVerticalScroll(), sel:GetVerticalScrollRange()))
    end)
    Feedback:AddThumb(attendScroll, -4)
    self.attendScroll = attendScroll
    self.attendBody = attendBody
    self.attendRows = {}

    self.attendEmpty = Theme:Text(attend, 12, "muted")
    self.attendEmpty:SetPoint("TOPLEFT", attend, "TOPLEFT", 16, -104)
    self.attendEmpty:SetPoint("RIGHT", attend, "RIGHT", -16, 0)
    self.attendEmpty:SetJustifyH("LEFT")
    self.attendEmpty:SetWordWrap(true)
    Theme:SetTrans(self.attendEmpty, "LID_RAIDHISTATTENDEMPTY")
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
    row.arrow = Theme:Icon(row, "arrowdown", 10, "muted")
    row.arrow:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.arrow:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", row, "LEFT", 18, 0)
    row.icon:SetSize(18, 18)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.time = Theme:Text(row, 11, "muted")
    row.time:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.time:SetJustifyH("RIGHT")
    row.time:SetWidth(84)
    row.player = Theme:Text(row, 12, "text")
    row.player:SetPoint("RIGHT", row.time, "LEFT", -10, 0)
    row.player:SetJustifyH("RIGHT")
    row.player:SetWidth(180)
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
            if sel.hasTrade and GameTooltip.AddLine then
                local fromText = (sel.masterLoot and self:MasterLootIcon() or "") .. self:ColorPlayer(sel.origPlayerName, sel.origPlayerClass)
                local line = format(GuildHelper:Trans("LID_RAIDHISTTRADEDFROM"), fromText)
                if sel.tradedAt then line = line .. " · " .. date("%H:%M", sel.tradedAt) end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(line, 0.78, 0.78, 0.78)
            elseif sel.masterLoot and GameTooltip.AddLine then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(self:MasterLootIcon() .. (MASTER_LOOTER or LOOT_MASTER_LOOTER or "Master Looter"), 1, 0.82, 0)
            end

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

            return
        end

        if button == "LeftButton" and sel.hasTrade and sel.expandKey then
            if self.expandedLoot[sel.expandKey] then
                self.expandedLoot[sel.expandKey] = nil
            else
                self.expandedLoot[sel.expandKey] = true
            end

            self:RefreshDetail(self:FindSelected())
        end
    end)

    self.lootRows[index] = row

    return row
end

function RaidHistory:GetTradeRow(index)
    local row = self.tradeRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.detailBody)
    row:SetHeight(self.TRADEROW)
    row:RegisterForClicks("RightButtonUp")
    row.bgFrame = CreateFrame("Frame", nil, row)
    row.bgFrame:SetPoint("TOPLEFT", row, "TOPLEFT", 28, -1)
    row.bgFrame:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 1)
    row.bg = Theme:Round(row.bgFrame, "control", 4)
    row.accent = Theme:Line(row.bgFrame, "accent")
    row.accent:SetWidth(2)
    row.accent:SetPoint("TOPLEFT", row.bgFrame, "TOPLEFT", 0, -2)
    row.accent:SetPoint("BOTTOMLEFT", row.bgFrame, "BOTTOMLEFT", 0, 2)
    row.time = Theme:Text(row.bgFrame, 11, "muted")
    row.time:SetPoint("RIGHT", row.bgFrame, "RIGHT", -6, 0)
    row.time:SetJustifyH("RIGHT")
    row.time:SetWidth(84)
    row.text = Theme:Text(row.bgFrame, 11, "muted")
    row.text:SetPoint("LEFT", row.bgFrame, "LEFT", 10, 0)
    row.text:SetPoint("RIGHT", row.time, "LEFT", -10, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row:SetScript("OnClick", function(sel, button)
        if button == "RightButton" and sel.origPlayerName then
            local member = self:FindGuildMember(sel.origPlayerName)
            if member then Members:OpenPlayerMenu(member, sel) end
        end
    end)

    self.tradeRows[index] = row

    return row
end

function RaidHistory:Show(content)
    if not self.panel then self:Build(content) end
    self.panel:Show()
end

function RaidHistory:Hide()
    if self.panel then self.panel:Hide() end
end

function RaidHistory:GetAttendRow(index)
    local row = self.attendRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.attendBody)
    row:SetPoint("TOPLEFT", self.attendBody, "TOPLEFT", 0, -(index - 1) * self.ATTENDROW)
    row:SetPoint("TOPRIGHT", self.attendBody, "TOPRIGHT", 0, -(index - 1) * self.ATTENDROW)
    row:SetHeight(self.ATTENDROW - 2)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints(row)
    row.stripe:SetColorTexture(0.5, 0.5, 0.5, 0.06)
    row.stripe:SetShown(index % 2 == 0)
    row.hoverBg = Theme:Round(row, "rowHover", 5)
    row.hoverBg:SetShown(false)
    row.last = Theme:Text(row, 12, "muted")
    row.last:SetPoint("RIGHT", row, "RIGHT", -16, 0)
    row.last:SetWidth(96)
    row.last:SetJustifyH("RIGHT")
    row.rate = Theme:Text(row, 12.5, "text")
    row.rate:SetPoint("RIGHT", row.last, "LEFT", -12, 0)
    row.rate:SetWidth(90)
    row.rate:SetJustifyH("RIGHT")
    row.runs = Theme:Text(row, 12, "muted")
    row.runs:SetPoint("RIGHT", row.rate, "LEFT", -12, 0)
    row.runs:SetWidth(86)
    row.runs:SetJustifyH("RIGHT")
    row.name = Theme:Text(row, 12.5, "text")
    row.name:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.name:SetPoint("RIGHT", row.runs, "LEFT", -10, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row:SetScript("OnEnter", function(sel)
        sel.hoverBg:SetShown(true)
        if sel.entry then self:ShowAttendanceTooltip(sel, sel.entry) end
    end)
    row:SetScript("OnLeave", function(sel)
        sel.hoverBg:SetShown(false)
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(sel)
        if not sel.entry then return end
        local member = self:FindGuildMember(sel.entry.name, nil, sel.entry.class)
        if member then Members:Focus(member) end
    end)
    self.attendRows[index] = row

    return row
end

function RaidHistory:RefreshAttendance()
    if not self.attendCard or not self.attendCard:IsVisible() then return end
    for _, span in ipairs(self.ATTENDWINDOWS) do
        local pill = self.attendPills and self.attendPills[span]
        if pill then
            Members:SetPillText(pill, GuildHelper:Trans(pill.labelKey))
            Members:SetPillActive(pill, self.attendDays == span)
        end
    end

    local players, totalRuns = self:CalculateAttendance(self.attendDays, self.attendQuery)
    self.attendTotalRuns = totalRuns
    if self.attendSummary then
        self.attendSummary:SetText(format(GuildHelper:Trans("LID_RAIDHISTATTENDSUMMARY"), totalRuns, #players))
    end

    for index, entry in ipairs(players) do
        local row = self:GetAttendRow(index)
        row.entry = entry
        local icon = entry.role and self:RoleIcon(entry.role) or ""
        row.name:SetText((icon ~= "" and (icon .. " ") or "") .. self:ColorPlayer(entry.name, entry.class))
        row.runs:SetText(format("%d / %d", entry.count, totalRuns))
        local colorKey = entry.pct >= 75 and "online" or (entry.pct >= 50 and "accent" or "muted")
        Theme:SetKey(row.rate, colorKey)
        row.rate:SetTextColor(Theme:GetColor(colorKey))
        row.rate:SetText(format("%d%%", entry.pct))
        row.last:SetText(entry.lastTime > 0 and date("%d.%m.%Y", entry.lastTime) or "–")
        row.hoverBg:SetShown(false)
        row:Show()
    end

    for index = #players + 1, #self.attendRows do
        self.attendRows[index].entry = nil
        self.attendRows[index]:Hide()
    end

    self.attendBody:SetHeight(max(1, #players * self.ATTENDROW))
    self.attendEmpty:SetShown(#players == 0)
end

function RaidHistory:ClearFocus()
    if self.searchBox then self.searchBox:ClearFocus() end
    if self.attendSearchBox then self.attendSearchBox:ClearFocus() end
end

function RaidHistory:Refresh()
    if not self.panel or not self.panel:IsVisible() then return end
    for key, pill in pairs(self.viewPills or {}) do
        Members:SetPillText(pill, GuildHelper:Trans(pill.labelKey))
        Members:SetPillActive(pill, self.view == key)
    end

    local attendanceView = self.view == "attendance"
    if self.runsCard then self.runsCard:SetShown(not attendanceView) end
    if self.detailCard then self.detailCard:SetShown(not attendanceView) end
    if self.attendCard then self.attendCard:SetShown(attendanceView) end
    if attendanceView then
        self:RefreshAttendance()

        return
    end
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
        row.date:SetText(self:FormatRunListDate(run))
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
    if self.detailLockout then self.detailLockout:Hide() end
    if not hasRun then
        self.detailHeader:SetHeight(76)
        if self.detailSubBtn then self.detailSubBtn:SetHeight(16) end
        if self.detailDivider then
            self.detailDivider:SetPoint("TOPLEFT", self.detailCard, "TOPLEFT", 12, -110)
            self.detailDivider:SetPoint("TOPRIGHT", self.detailCard, "TOPRIGHT", -12, -110)
        end

        self.detailScroll:SetPoint("TOPLEFT", self.detailCard, "TOPLEFT", 10, -116)
        self.detailEmpty:SetPoint("TOPLEFT", self.detailCard, "TOPLEFT", 14, -126)
        self.detailTitle:SetText("")
        self.detailSub:SetText("")
        self.detailMeta:SetText("")
        for _, row in ipairs(self.bossRows) do row:Hide() end
        for _, row in ipairs(self.lootRows) do row:Hide() end
        for _, row in ipairs(self.tradeRows) do row:Hide() end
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
    local sessions = self:GetRunSessions(run)
    local multiDay = self:IsMultiDayRun(sessions)
    local lines = {}
    if #sessions <= 4 then
        for _, sess in ipairs(sessions) do tinsert(lines, self:FormatSession(sess)) end
    else
        for index = 1, 3 do tinsert(lines, self:FormatSession(sessions[index])) end
        tinsert(lines, format("+%d (%s)", #sessions - 3, format(GuildHelper:Trans("LID_RAIDHISTSESSIONS"), #sessions)))
    end

    if #lines == 0 then
        local started = run.started or 0
        tinsert(lines, self:FormatSession({started = started, ended = run.updated or started}))
    end

    local lineCount = #lines
    local extraH = max(0, lineCount - 1) * 16
    self.detailHeader:SetHeight(76 + extraH)
    self.detailTitle:SetPoint("TOPLEFT", self.detailHeader, "TOPLEFT", textLeft, -2)
    if self.detailSubBtn then
        self.detailSubBtn:SetPoint("TOPLEFT", self.detailHeader, "TOPLEFT", textLeft, -24)
        self.detailSubBtn:SetHeight(18 + extraH)
    else
        self.detailSub:SetPoint("TOPLEFT", self.detailHeader, "TOPLEFT", textLeft, -24)
    end

    self.detailMeta:SetPoint("TOPLEFT", self.detailHeader, "TOPLEFT", textLeft, -(44 + extraH))
    if self.detailDivider then
        self.detailDivider:SetPoint("TOPLEFT", self.detailCard, "TOPLEFT", 12, -(110 + extraH))
        self.detailDivider:SetPoint("TOPRIGHT", self.detailCard, "TOPRIGHT", -12, -(110 + extraH))
    end

    self.detailScroll:SetPoint("TOPLEFT", self.detailCard, "TOPLEFT", 10, -(116 + extraH))
    self.detailEmpty:SetPoint("TOPLEFT", self.detailCard, "TOPLEFT", 14, -(126 + extraH))

    self.detailTitle:SetText(self:GetRunTitle(run))
    self.detailSub:SetText(table.concat(lines, "\n"))
    local started = run.started or 0
    local bossCount = self:CountMap(run.bosses)
    local lootCount = self:CountRunLoot(run, self.qualityFilter)
    self.detailMeta:SetText(format(GuildHelper:Trans("LID_RAIDHISTSUMMARY"), bossCount, lootCount))

    self:NormalizeRunPlayers(run)
    local playerCount = self:CountMap(run.players)
    if playerCount > 0 then
        self.playersBtn.text:SetText(format(GuildHelper:Trans("LID_RAIDHISTPLAYERS"), playerCount))
        self.playersBtn:SetWidth(max(60, self.playersBtn.text:GetStringWidth() + 4))
        self.playersBtn:Show()
    end

    if self.detailLockout and type(run.lockoutId) == "number" and run.lockoutId > 0 then
        self.detailLockout:ClearAllPoints()
        if playerCount > 0 then
            self.detailLockout:SetPoint("LEFT", self.playersBtn, "RIGHT", 12, 0)
        else
            self.detailLockout:SetPoint("LEFT", self.detailMeta, "RIGHT", 14, 0)
        end

        self.detailLockout:SetText("ID " .. tostring(run.lockoutId))
        self.detailLockout:Show()
    end

    local query = strlower(strtrim(self.query or ""))
    local entries = self:BuildDetailRows(run, query)
    local y, bossSlot, lootSlot, tradeSlot = 0, 0, 0, 0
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
            if entry.time then tinsert(rightParts, date(multiDay and "%d.%m. %H:%M" or "%H:%M", entry.time)) end
            row.right:SetText(table.concat(rightParts, " · "))
            row:Show()
            y = y + self.BOSSROW + 2
        elseif entry.kind == "trade" then
            tradeSlot = tradeSlot + 1
            local row = self:GetTradeRow(tradeSlot)
            local item = entry.item
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self.detailBody, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", self.detailBody, "TOPRIGHT", 0, -y)
            row.origPlayerName = item.player
            local fromText = (item.masterLoot and self:MasterLootIcon() or "") .. self:ColorPlayer(item.player, item.class)
            row.text:SetText(format(GuildHelper:Trans("LID_RAIDHISTTRADEDFROM"), fromText))
            local tradeTime = ""
            if item.tradedAt then
                local diffDay = item.time and date("%d.%m.%Y", item.tradedAt) ~= date("%d.%m.%Y", item.time)
                tradeTime = date(diffDay and "%d.%m. %H:%M" or "%H:%M", item.tradedAt)
            end

            row.time:SetText(tradeTime)
            row:Show()
            y = y + self.TRADEROW
        else
            lootSlot = lootSlot + 1
            local row = self:GetLootRow(lootSlot)
            local item = entry.item
            local itemName, itemLink, icon = self:GetItemDisplay(item)
            local hasTrade = item.tradedTo ~= nil and item.tradedTo ~= ""
            local expandKey = run.id .. ":" .. (item.key or "")
            local expanded = hasTrade and self.expandedLoot[expandKey] == true
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self.detailBody, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", self.detailBody, "TOPRIGHT", 0, -y)
            row.itemLink = itemLink
            row.hasTrade = hasTrade
            row.expandKey = expandKey
            row.origPlayerName = item.player
            row.origPlayerClass = item.class
            row.tradedAt = item.tradedAt
            row.masterLoot = item.masterLoot and true or false
            row.arrow:SetShown(hasTrade)
            if hasTrade then
                row.arrow:SetTexture(Theme.MEDIA .. (expanded and "arrowup" or "arrowdown"))
            end

            row.icon:SetTexture(icon)
            local prefix = (item.count or 1) > 1 and (item.count .. "x ") or ""
            local winner = hasTrade and item.tradedTo or item.player
            local srTag = (GuildHelper.RaidLoot and GuildHelper.RaidLoot:IsItemSoftReservedBy(item.id, winner, itemName)) and " |cff00ff96[SR]|r" or ""
            row.itemText:SetText(self:QualityColor(item.quality or 3) .. prefix .. "[" .. itemName .. "]|r" .. srTag)
            if hasTrade then
                row.playerName = item.tradedTo
                row.player:SetText(self:ColorPlayer(item.tradedTo, item.tradedToClass))
            else
                row.playerName = item.player
                local playerText = self:ColorPlayer(item.player, item.class)
                if item.masterLoot then
                    playerText = self:MasterLootIcon() .. playerText
                end

                row.player:SetText(playerText)
            end

            row.time:SetText(date("%H:%M", item.time or started))
            row.hoverBg:SetShown(false)
            row:Show()
            y = y + self.LOOTROW
        end
    end

    for index = bossSlot + 1, #self.bossRows do self.bossRows[index]:Hide() end
    for index = lootSlot + 1, #self.lootRows do self.lootRows[index]:Hide() end
    for index = tradeSlot + 1, #self.tradeRows do self.tradeRows[index]:Hide() end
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
            [Groups:Name(own) or "player"] = {name = own, class = ownClass, role = "TANK"},
            ["thrall"] = {name = "Thrall", class = "SHAMAN", role = "HEALER"},
            ["jaina"] = {name = "Jaina", class = "MAGE", role = "DAMAGER"}
        },
        bosses = {
            ["1084"] = {id = 1084, name = "Onyxia", time = now - 6900}
        },
        loot = {}
    }

    self:AddLootToRun(run1, {time = now - 6880, itemID = 16909, quality = 4, count = 1, player = own, class = ownClass, bossId = 1084, bossName = "Onyxia", seq = 1, masterLoot = true})
    self:AddLootToRun(run1, {time = now - 6870, itemID = 18423, quality = 4, count = 1, player = own, class = ownClass, bossId = 1084, bossName = "Onyxia", seq = 1, masterLoot = true, tradedTo = "Thrall", tradedToClass = "SHAMAN", tradedAt = now - 6620})
    self:AddLootToRun(run1, {time = now - 6860, itemID = 17966, quality = 3, count = 1, player = "Jaina", class = "MAGE", bossId = 1084, bossName = "Onyxia", seq = 1})

    local run2 = {
        id = "test-2",
        test = true,
        instanceID = hyjalId,
        instanceName = self:GetInstanceName(hyjalId, GuildHelper:Trans("LID_RAIDHYJAL")),
        difficultyID = 0,
        lockoutId = 4829103,
        started = now - 172800,
        updated = now - 82800,
        players = {
            [Groups:Name(own) or "player"] = {name = own, class = ownClass, role = "TANK"},
            ["sylvanas"] = {name = "Sylvanas", class = "HUNTER", role = "DAMAGER"}
        },
        bosses = {
            ["663"] = {id = 663, name = "Lucifron", time = now - 171000},
            ["672"] = {id = 672, name = "Ragnaros", time = now - 84500}
        },
        loot = {}
    }

    self:AddLootToRun(run2, {time = now - 170950, itemID = 16800, quality = 4, count = 1, player = own, class = ownClass, bossId = 663, bossName = "Lucifron", seq = 1})
    self:AddLootToRun(run2, {time = now - 84450, itemID = 19019, quality = 5, count = 1, player = "Sylvanas", class = "HUNTER", bossId = 672, bossName = "Ragnaros", seq = 1})
    self:AddLootToRun(run2, {time = now - 83200, itemID = 17010, quality = 3, count = 2, player = own, class = ownClass, bossId = 0, bossName = "", seq = 1})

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
for _, event in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_GUILD_UPDATE", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "UPDATE_INSTANCE_INFO", "CHAT_MSG_LOOT", "GET_ITEM_INFO_RECEIVED", "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "ENCOUNTER_LOOT_RECEIVED", "TRADE_SHOW", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED", "TRADE_REQUEST_CANCEL", "UI_INFO_MESSAGE"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then
        RaidHistory.events:RegisterEvent(event)
    end
end

RaidHistory.events:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5, arg6, ...)
    if event == "ENCOUNTER_START" then
        local instanceID, instanceName, difficultyID = RaidHistory:GetInstance()
        if instanceID and GuildHelper:CanAccessValues(arg1, arg2) then
            RaidHistory.inEncounter = {id = arg1, name = arg2, instanceID = instanceID, time = RaidHistory:Now()}
            local store = RaidHistory:GetStore()
            local existing = store and RaidHistory:FindActiveRun(store, instanceID, difficultyID, RaidHistory:Now(), instanceName)
            if existing and RaidHistory:CollectRaidPlayers(existing) and RaidHistory:HasContent(existing) then
                RaidHistory:SchedulePlayersSend(existing)
                RaidHistory:Changed()
            end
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
    elseif event == "TRADE_SHOW" then
        RaidHistory:OnTradeShow()
    elseif event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_TARGET_ITEM_CHANGED" or event == "TRADE_ACCEPT_UPDATE" then
        RaidHistory:SnapshotTrade()
    elseif event == "TRADE_CLOSED" then
        RaidHistory:OnTradeClosed()
    elseif event == "TRADE_REQUEST_CANCEL" then
        RaidHistory:OnTradeCancel()
    elseif event == "UI_INFO_MESSAGE" then
        RaidHistory:OnUIInfoMessage(arg1, arg2)
    elseif event == "UPDATE_INSTANCE_INFO" then
        RaidHistory:OnInstanceInfoUpdate()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if RaidHistory.panel and RaidHistory.panel:IsVisible() then RaidHistory:Changed() end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        local instanceID, instanceName, difficultyID = RaidHistory:GetInstance()
        if not instanceID then
            if RaidHistory.activeRunId then RaidHistory.roleTracker[RaidHistory.activeRunId] = nil end
            RaidHistory.lastBoss = nil
            RaidHistory.inEncounter = nil
        else
            RaidHistory:RequestLockoutInfo()
            local store = RaidHistory:GetStore()
            local existing = store and RaidHistory:FindActiveRun(store, instanceID, difficultyID, RaidHistory:Now(), instanceName)
            if existing then
                local changed = RaidHistory:CollectRaidPlayers(existing)
                RaidHistory:AnnounceRaidRun(existing)
                if changed and RaidHistory:HasContent(existing) then
                    RaidHistory:SchedulePlayersSend(existing)
                    RaidHistory:Changed()
                end
            end
        end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" then
        RaidHistory:OnRosterEvent()
    elseif event == "PLAYER_GUILD_UPDATE" then
        if arg1 == nil or arg1 == "player" then
            local prevGuild = RaidHistory.guild
            RaidHistory:GetStore()
            if RaidHistory.guild and RaidHistory.guild ~= prevGuild then
                RaidHistory:ScheduleLoginRequest()
            end
        end
    elseif event == "PLAYER_LOGIN" then
        RaidHistory:GetStore()
        RaidHistory:ScheduleLoginRequest()
    end
end)
