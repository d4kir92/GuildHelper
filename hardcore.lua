local _, GuildHelper = ...
local Sync = GuildHelper.Sync
local Groups = GuildHelper.Groups
local Members = GuildHelper.Members
local Hardcore = {
    SELFFOUND_SPELL = 431567,
    SELFFOUND_FALLBACK_ICON = "Interface\\Icons\\INV_Shield_06",
    MAXDEATHS = 150,
    KEEPDEATHDAYS = 365,
    DEATHPINDAYS = 14,
    DANGERDAYS = 14,
    DANGERLEVELSPAN = 5,
    SOSTTL = 180,
    SOSCOOLDOWN = 20,
    REPLAYMAX = 40,
    REQUESTCOOLDOWN = 120,
    ANSWERCOOLDOWN = 300,
    DELETEDKEEP = 30 * 86400,
    MILESTONELEVELS = {20, 30, 40, 50, 60},
    ADDED = "2026-12-21",
    sos = {},
    warnedZones = {},
    pendingSend = {},
    replay = {},
    heardDeath = {},
    heardLineage = {},
    heardMilestone = {},
    mapPins = {},
    testMode = false,
    testSelfFound = false
}

GuildHelper.Hardcore = Hardcore

function Hardcore:Now()
    return GetServerTime and GetServerTime() or time()
end

function Hardcore:IsRealmHardcore()
    if self.realmHardcore ~= nil then return self.realmHardcore end
    local found = false
    if C_GameRules then
        if C_GameRules.IsHardcoreActive then
            local ok, active = pcall(C_GameRules.IsHardcoreActive)
            if ok and GuildHelper:CanAccessValue(active) and active == true then found = true end
        end

        if not found and C_GameRules.IsGameRuleActive and Enum and Enum.GameRule then
            local rule = Enum.GameRule.HardcoreRuleset
            if rule ~= nil then
                local ok, active = pcall(C_GameRules.IsGameRuleActive, rule)
                if ok and GuildHelper:CanAccessValue(active) and active == true then found = true end
            end
        end
    end

    if not found then
        local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
        if GuildHelper:CanAccessValue(realm) and type(realm) == "string" and strlower(realm):find("hardcore", 1, true) then
            found = true
        end
    end

    self.realmHardcore = found

    return found
end

function Hardcore:IsActive()
    return self.testMode == true or self:IsRealmHardcore()
end

function Hardcore:IsSelfFound()
    if self.testSelfFound == true then return true end
    if C_GameRules then
        if C_GameRules.IsSelfFoundActive then
            local ok, active = pcall(C_GameRules.IsSelfFoundActive)
            if ok and GuildHelper:CanAccessValue(active) and active == true then return true end
        end

        if C_GameRules.IsGameRuleActive and Enum and Enum.GameRule then
            for _, key in ipairs({"HardcoreSelfFound", "SelfFound", "SoloSelfFound"}) do
                local rule = Enum.GameRule[key]
                if rule ~= nil then
                    local ok, active = pcall(C_GameRules.IsGameRuleActive, rule)
                    if ok and GuildHelper:CanAccessValue(active) and active == true then return true end
                end
            end
        end
    end

    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, self.SELFFOUND_SPELL)
        if ok and GuildHelper:CanAccessValue(aura) and type(aura) == "table" then return true end
    end

    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
        for index = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", index)
            if not ok or not aura then break end
            if GuildHelper:CanAccessValue(aura) and type(aura) == "table" and GuildHelper:CanAccessValue(aura.spellId) and aura.spellId == self.SELFFOUND_SPELL then
                return true
            end
        end
    elseif UnitBuff then
        for index = 1, 40 do
            local ok, name, _, _, _, _, _, _, _, _, spellId = pcall(UnitBuff, "player", index)
            if not ok or not name then break end
            if GuildHelper:CanAccessValue(spellId) and spellId == self.SELFFOUND_SPELL then return true end
        end
    end

    return false
end

function Hardcore:GetStore()
    local guild = Sync:GetGuildKey()
    if guild ~= self.guild then
        self.guild = guild
        self.sos = {}
        self.warnedZones = {}
        self.pendingSend = {}
        self.replay = {}
        self.lastRequest = nil
        self.lastAnswer = nil
        self.lastLockoutBroadcast = nil
        self.lastSFBroadcast = nil
        self.selectedDeath = nil
    end

    if not guild then return nil end
    GHTAB = GHTAB or {}
    GHTAB.HARDCORE = GHTAB.HARDCORE or {}
    local store = GHTAB.HARDCORE[guild]
    if type(store) ~= "table" then
        store = {deaths = {}, deleted = {}, lineage = {}, selfFound = {}, lockouts = {}, milestones = {}}
        GHTAB.HARDCORE[guild] = store
    end

    store.deaths = type(store.deaths) == "table" and store.deaths or {}
    store.deleted = type(store.deleted) == "table" and store.deleted or {}
    store.lineage = type(store.lineage) == "table" and store.lineage or {}
    store.selfFound = type(store.selfFound) == "table" and store.selfFound or {}
    store.lockouts = type(store.lockouts) == "table" and store.lockouts or {}
    store.milestones = type(store.milestones) == "table" and store.milestones or {}

    return store
end

function Hardcore:CleanText(text, limit)
    if type(text) ~= "string" then return "" end
    text = strtrim(text:gsub("[~|;%c\r\n]", " "):gsub("%s+", " "))
    if limit and #text > limit then text = strsub(text, 1, limit) end

    return text
end

function Hardcore:OwnDisplayName()
    local own = Sync:GetOwnName()
    if type(own) == "string" and own ~= "" then
        local dash = own:find("-", 1, true)

        return dash and strsub(own, 1, dash - 1) or own
    end

    local name, surname = UnitName("player")
    if not GuildHelper:CanAccessValues(name, surname) or type(name) ~= "string" or name == "" then return "?" end
    if GuildHelper:IsForever() and not name:find(" ", 1, true) and type(surname) == "string" and surname ~= "" then
        return name .. " " .. surname
    end

    return name
end

function Hardcore:OwnKey()
    return Groups:Name(self:OwnDisplayName())
end

function Hardcore:MemberKey(memberOrName)
    if type(memberOrName) == "table" then
        if memberOrName.short then return Groups:Name(memberOrName.short) end
        if memberOrName.name then return Groups:Name(memberOrName.name) end
        if memberOrName.key then return strlower(memberOrName.key) end

        return nil
    end

    if type(memberOrName) == "string" and memberOrName ~= "" then return Groups:Name(memberOrName) end

    return nil
end

function Hardcore:IsMemberSelfFound(memberOrName)
    if not self:IsActive() then return false end
    if type(memberOrName) == "table" and Members and Members.IsSelf and Members:IsSelf(memberOrName) then
        return self:IsSelfFound()
    end

    local key = self:MemberKey(memberOrName)
    if not key then return false end
    if key == self:OwnKey() then return self:IsSelfFound() end
    local store = self:GetStore()

    return store ~= nil and store.selfFound[key] == true
end

function Hardcore:GetSelfFoundIcon()
    if self.sfIconCache then return self.sfIconCache end
    local tex
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, self.SELFFOUND_SPELL)
        if ok and GuildHelper:CanAccessValue(aura) and type(aura) == "table" and GuildHelper:CanAccessValue(aura.icon) and aura.icon then
            tex = aura.icon
        end
    end
    if not tex and C_Spell and C_Spell.GetSpellTexture then
        local ok, found = pcall(C_Spell.GetSpellTexture, self.SELFFOUND_SPELL)
        if ok and GuildHelper:CanAccessValue(found) and found then tex = found end
    elseif not tex and GetSpellTexture then
        local ok, found = pcall(GetSpellTexture, self.SELFFOUND_SPELL)
        if ok and GuildHelper:CanAccessValue(found) and found then tex = found end
    end
    if tex and tex ~= 0 then
        self.sfIconCache = tex

        return tex
    end

    return 5588107
end

function Hardcore:SelfFoundIconString(size)
    size = size or 14

    return format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", tostring(self:GetSelfFoundIcon()), size, size)
end

function Hardcore:SelfFoundTag(memberOrName, withText, size)
    if not self:IsMemberSelfFound(memberOrName) then return "" end
    local icon = self:SelfFoundIconString(size or 14)
    if withText then return icon .. " |cff66ccff[" .. GuildHelper:Trans("LID_HCSFSHORT") .. "]|r " end

    return icon .. " "
end

function Hardcore:SyncSelfFound(force)
    if not self:IsActive() or not IsInGuild() then return end
    local store = self:GetStore()
    local ownKey = self:OwnKey()
    if not store or not ownKey then return end
    local sf = self:IsSelfFound()
    store.selfFound[ownKey] = sf or nil
    if not force and self.lastSFBroadcast == sf then return end
    self.lastSFBroadcast = sf
    Sync:Send(format("HC~S~%d", sf and 1 or 0), "hc:S")
end

function Hardcore:FormatRemaining(seconds)
    seconds = max(0, floor(tonumber(seconds) or 0))
    local hours = floor(seconds / 3600)
    local mins = floor((seconds % 3600) / 60)
    if hours > 0 then return format("%dh %02dm", hours, mins) end

    return format("%dm", max(1, mins))
end

function Hardcore:FormatPlayed(seconds)
    seconds = floor(tonumber(seconds) or 0)
    if seconds <= 0 then return "–" end
    local days = floor(seconds / 86400)
    local hours = floor((seconds % 86400) / 3600)
    local mins = floor((seconds % 3600) / 60)
    if days > 0 then return format("%dd %dh", days, hours) end
    if hours > 0 then return format("%dh %dm", hours, mins) end

    return format("%dm", max(1, mins))
end

function Hardcore:GetOwnPlayed()
    local guild = Sync:GetGuildKey()
    local ownKey = self:OwnKey()
    local account = guild and GHTAB and GHTAB.ACCOUNTCHARS and GHTAB.ACCOUNTCHARS[guild]
    local entry = account and ownKey and account[ownKey]
    if entry and type(entry.played) == "number" and entry.played > 0 then return entry.played end

    return 0
end

function Hardcore:ReadSavedDungeon(index, now)
    local ok, name, _, reset, _, locked, extended, _, isRaid, maxPlayers, _, _, _, _, savedMapID = pcall(GetSavedInstanceInfo, index)
    if not ok or not GuildHelper:CanAccessValues(name, reset, locked, extended, isRaid, maxPlayers, savedMapID) then return nil end
    if type(name) ~= "string" or name == "" or type(reset) ~= "number" or reset <= 0 then return nil end
    if not (locked or extended) or isRaid == true or (type(maxPlayers) == "number" and maxPlayers > 5) then return nil end
    local mapID = type(savedMapID) == "number" and savedMapID or 0
    if mapID == 0 and GetSavedInstanceChatLink then
        local okL, link = pcall(GetSavedInstanceChatLink, index)
        if okL and GuildHelper:CanAccessValue(link) and type(link) == "string" then
            mapID = tonumber(link:match("|Hinstancelock:[^:]+:(%d+):")) or 0
        end
    end

    return {
        mapID = mapID,
        name = self:CleanText(name, 36),
        resetAt = floor((now + reset + 30) / 60) * 60
    }
end

function Hardcore:ScanOwnLockouts(forceBroadcast)
    if not self:IsActive() or not IsInGuild() then return {} end
    local store = self:GetStore()
    local ownKey = self:OwnKey()
    if not store or not ownKey then return {} end
    local list = {}
    local now = self:Now()
    local num = GetNumSavedInstances and GetSavedInstanceInfo and (GetNumSavedInstances() or 0) or 0
    if GuildHelper:CanAccessValue(num) and type(num) == "number" then
        for index = 1, num do
            local item = self:ReadSavedDungeon(index, now)
            if item then tinsert(list, item) end
        end
    end

    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end

        return a.resetAt < b.resetAt
    end)

    store.lockouts[ownKey] = #list > 0 and list or nil
    local encoded = self:EncodeLockouts(list)
    if forceBroadcast or encoded ~= self.lastLockoutBroadcast then
        self.lastLockoutBroadcast = encoded
        Sync:Send("HC~L~" .. encoded, "hc:L")
    end

    self:Changed()

    return list
end

function Hardcore:EncodeLockouts(list)
    local parts = {}
    local len = 5
    for _, item in ipairs(list or {}) do
        local chunk = format("%d;%d;%s", item.resetAt or 0, item.mapID or 0, self:CleanText(item.name or "", 30))
        if len + #chunk + 1 > 245 then break end
        tinsert(parts, chunk)
        len = len + #chunk + 1
    end

    return table.concat(parts, "|")
end

function Hardcore:DecodeLockouts(payload)
    local list = {}
    local now = self:Now()
    if type(payload) ~= "string" or payload == "" then return list end
    for entry in payload:gmatch("[^|]+") do
        local resetAt, mapID, name = entry:match("^(%d+);(%d+);(.+)$")
        resetAt, mapID = tonumber(resetAt), tonumber(mapID)
        if resetAt and resetAt > now and name and name ~= "" then
            tinsert(list, {resetAt = resetAt, mapID = mapID or 0, name = self:CleanText(name, 36)})
        end
    end

    return list
end

function Hardcore:GetMemberLockouts(memberOrName)
    if not self:IsActive() then return {} end
    local key = self:MemberKey(memberOrName)
    if not key then return {} end
    local store = self:GetStore()
    local raw = store and store.lockouts[key]
    if type(raw) ~= "table" then return {} end
    local now = self:Now()
    local active = {}
    for _, item in ipairs(raw) do
        if type(item) == "table" and type(item.resetAt) == "number" and item.resetAt > now then
            tinsert(active, item)
        end
    end

    if #active ~= #raw then store.lockouts[key] = #active > 0 and active or nil end

    return active
end

function Hardcore:IsMemberLockedFor(memberOrName, mapID, dungeonName)
    local list = self:GetMemberLockouts(memberOrName)
    local target = type(dungeonName) == "string" and strlower(strtrim(dungeonName)) or nil
    for _, item in ipairs(list) do
        if type(mapID) == "number" and mapID > 0 and item.mapID == mapID then return true, item end
        if target and target ~= "" then
            local nameLow = strlower(item.name or "")
            if nameLow == target or target:find(nameLow, 1, true) or nameLow:find(target, 1, true) then
                return true, item
            end
        end
    end

    return false, nil
end

function Hardcore:GetDungeonLockoutSummary(mapID, dungeonName, minLevel, maxLevel)
    local free, locked = {}, {}
    if not self:IsActive() then return free, locked end
    for _, member in ipairs(Members and Members.list or {}) do
        if member.online and (member.level or 0) < 60 then
            local levelOk = (not minLevel or (member.level or 0) >= minLevel) and (not maxLevel or (member.level or 0) <= maxLevel)
            if levelOk then
                local isLocked, info = self:IsMemberLockedFor(member, mapID, dungeonName)
                if isLocked then
                    tinsert(locked, {member = member, info = info})
                else
                    tinsert(free, {member = member})
                end
            end
        end
    end

    table.sort(free, function(a, b)
        if a.member.level ~= b.member.level then return a.member.level > b.member.level end

        return a.member.key < b.member.key
    end)
    table.sort(locked, function(a, b) return (a.info.resetAt or 0) < (b.info.resetAt or 0) end)

    return free, locked
end

function Hardcore:GetOwnPosition()
    if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then return 0, 0, 0 end
    local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not okM or not GuildHelper:CanAccessValue(mapID) or type(mapID) ~= "number" or mapID <= 0 then return 0, 0, 0 end
    local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not okP or not GuildHelper:CanAccessValue(pos) or type(pos) ~= "table" or not pos.GetXY then return mapID, 0, 0 end
    local x, y = pos:GetXY()
    if not GuildHelper:CanAccessValues(x, y) or type(x) ~= "number" or type(y) ~= "number" then return mapID, 0, 0 end

    return mapID, floor(x * 1000 + 0.5) / 1000, floor(y * 1000 + 0.5) / 1000
end

function Hardcore:ObserveHostile(unit)
    if not self:IsActive() or not unit or not UnitExists or not UnitExists(unit) then return end
    if UnitIsPlayer and UnitIsPlayer(unit) then return end
    if UnitCanAttack and not UnitCanAttack("player", unit) then return end
    local name = UnitName and UnitName(unit)
    if not GuildHelper:CanAccessValue(name) or type(name) ~= "string" or name == "" then return end
    local level = UnitLevel and UnitLevel(unit)
    if not GuildHelper:CanAccessValue(level) or type(level) ~= "number" then level = 0 end
    self.lastHostile = {name = self:CleanText(name, 36), level = level, time = self:Now()}
end

function Hardcore:MakeDeathID(name, stamp)
    local key = self:MemberKey(name) or "x"
    local hash = 0
    for index = 1, #key do
        hash = (hash * 31 + strbyte(key, index)) % 1048576
    end

    return format("%x-%d", hash, floor((stamp or self:Now()) / 60))
end

function Hardcore:AddDeath(entry, fromRemote)
    local store = self:GetStore()
    if not store or type(entry) ~= "table" or type(entry.id) ~= "string" or entry.id == "" then return false end
    if store.deleted[entry.id] then return false end
    local existing = store.deaths[entry.id]
    if existing then
        if entry.killer and entry.killer ~= "" and (not existing.killer or existing.killer == "") then
            existing.killer = entry.killer
            self:Changed()

            return true
        end

        return false
    end

    store.deaths[entry.id] = {
        id = entry.id,
        name = self:CleanText(entry.name or "?", 40),
        class = type(entry.class) == "string" and entry.class:match("^%u+$") or nil,
        level = max(1, tonumber(entry.level) or 1),
        mapID = tonumber(entry.mapID) or 0,
        x = tonumber(entry.x) or 0,
        y = tonumber(entry.y) or 0,
        zone = self:CleanText(entry.zone or "", 40),
        killer = self:CleanText(entry.killer or "", 36),
        played = max(0, tonumber(entry.played) or 0),
        selfFound = entry.selfFound == true,
        time = tonumber(entry.time) or self:Now(),
        test = entry.test == true or nil
    }

    self:PruneDeaths(store)
    if not fromRemote then self:BroadcastDeath(store.deaths[entry.id]) end
    if not entry.test and GuildHelper.Log and GuildHelper.Log.RecordDeath then
        GuildHelper.Log:RecordDeath(store.deaths[entry.id])
    end

    self:RefreshMapPins()
    self:Changed()

    return true
end

function Hardcore:PruneDeaths(store)
    if not store then return end
    local now = self:Now()
    local cut = now - self.KEEPDEATHDAYS * 86400
    local delCut = now - self.DELETEDKEEP
    for id, stamp in pairs(store.deleted) do
        if type(stamp) ~= "number" or stamp < delCut then store.deleted[id] = nil end
    end

    local list = {}
    for id, death in pairs(store.deaths) do
        if type(death) ~= "table" or store.deleted[id] or (death.time or 0) < cut then
            store.deaths[id] = nil
        else
            tinsert(list, death)
        end
    end

    if #list > self.MAXDEATHS then
        table.sort(list, function(a, b) return (a.time or 0) > (b.time or 0) end)
        for index = self.MAXDEATHS + 1, #list do
            store.deaths[list[index].id] = nil
        end
    end
end

function Hardcore:BroadcastDeath(death)
    if not death or death.test or not IsInGuild() then return end
    local msg = format(
        "HC~D~%s~%s~%s~%d~%d~%d~%d~%d~%d~%d~%s~%s",
        death.id,
        self:CleanText(death.name or "", 36),
        death.class or "",
        death.level or 1,
        death.mapID or 0,
        floor((death.x or 0) * 1000 + 0.5),
        floor((death.y or 0) * 1000 + 0.5),
        death.time or self:Now(),
        death.selfFound and 1 or 0,
        death.played or 0,
        self:CleanText(death.zone or "", 32),
        self:CleanText(death.killer or "", 32)
    )

    if #msg <= 255 then Sync:Send(msg, "hc:D:" .. death.id) end
end

function Hardcore:DeleteDeath(deathId)
    local store = self:GetStore()
    if not store or not deathId or not store.deaths[deathId] then return end
    local death = store.deaths[deathId]
    if not death.test and not GuildHelper:IsGuildOfficer() then return end
    store.deaths[deathId] = nil
    if self.selectedDeath == deathId then self.selectedDeath = nil end
    if not death.test then
        local stamp = self:Now()
        store.deleted[deathId] = stamp
        Sync:Send(format("HC~X~%s~%d", deathId, stamp), "hc:X:" .. deathId)
    end

    self:RefreshMapPins()
    self:Changed()
end

function Hardcore:OnPlayerDead()
    if not self:IsActive() or not IsInGuild() then return end
    local now = self:Now()
    if self.lastOwnDeath and now - self.lastOwnDeath < 30 then return end
    self.lastOwnDeath = now
    local name = self:OwnDisplayName()
    local _, classFile = UnitClass("player")
    if not GuildHelper:CanAccessValue(classFile) then classFile = nil end
    local level = UnitLevel("player") or 1
    local mapID, x, y = self:GetOwnPosition()
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    if not GuildHelper:CanAccessValue(zone) then zone = "" end
    local killer = ""
    if self.lastHostile and now - self.lastHostile.time <= 30 then
        killer = self.lastHostile.name
    end

    local entry = {
        id = self:MakeDeathID(name, now),
        name = name,
        class = classFile,
        level = level,
        mapID = mapID,
        x = x,
        y = y,
        zone = zone,
        killer = killer,
        played = self:GetOwnPlayed(),
        selfFound = self:IsSelfFound(),
        time = now
    }

    self:AddDeath(entry, false)
end

function Hardcore:LinkSuccessor(fallenName, successorName, fromRemote, rev, isTest)
    local store = self:GetStore()
    local fallenKey = self:MemberKey(fallenName)
    local cleanSucc = self:CleanText(successorName or "", 40)
    if not store or not fallenKey then return false end
    local existing = store.lineage[fallenKey]
    local nextRev = rev or max(self:Now(), ((existing and existing.rev) or 0) + 1)
    if fromRemote and existing and (existing.rev or 0) >= nextRev then return false end
    if cleanSucc == "" then
        store.lineage[fallenKey] = {successor = nil, rev = nextRev, test = isTest == true or nil}
    else
        store.lineage[fallenKey] = {successor = cleanSucc, rev = nextRev, test = isTest == true or nil}
    end

    if not fromRemote and IsInGuild() then
        Sync:Send(format("HC~G~%d~%s~%s", nextRev, self:CleanText(fallenName, 36), cleanSucc), "hc:G:" .. fallenKey)
    end

    self:Changed()

    return true
end

function Hardcore:GetSuccessor(fallenName)
    local store = self:GetStore()
    local key = self:MemberKey(fallenName)
    local link = store and key and store.lineage[key]

    return link and link.successor or nil
end

function Hardcore:GetLineageChain(memberOrName)
    local store = self:GetStore()
    local key = self:MemberKey(memberOrName)
    if not store or not key then return {}, 1 end
    local predBySucc = {}
    local nameByKey = {}
    for _, death in pairs(store.deaths) do
        local dk = self:MemberKey(death.name)
        if dk then nameByKey[dk] = death.name end
    end

    for fallenKey, link in pairs(store.lineage) do
        if link and link.successor and link.successor ~= "" then
            local sk = self:MemberKey(link.successor)
            if sk and sk ~= fallenKey then
                predBySucc[sk] = fallenKey
                nameByKey[sk] = link.successor
            end
        end
    end

    local root = key
    local seen = {[root] = true}
    while predBySucc[root] and not seen[predBySucc[root]] do
        root = predBySucc[root]
        seen[root] = true
    end

    local chain = {}
    local cur = root
    local walkSeen = {}
    local lifeIndex = 1
    while cur and not walkSeen[cur] do
        walkSeen[cur] = true
        local deathEntry
        for _, death in pairs(store.deaths) do
            if self:MemberKey(death.name) == cur and (not deathEntry or (death.time or 0) > (deathEntry.time or 0)) then
                deathEntry = death
            end
        end

        tinsert(chain, {
            key = cur,
            name = (deathEntry and deathEntry.name) or nameByKey[cur] or cur,
            dead = deathEntry ~= nil,
            death = deathEntry,
            life = #chain + 1
        })

        if cur == key then lifeIndex = #chain end
        local link = store.lineage[cur]
        cur = link and link.successor and self:MemberKey(link.successor) or nil
    end

    return chain, lifeIndex
end

function Hardcore:GetDeaths(query)
    local store = self:GetStore()
    local list = {}
    local q = strlower(strtrim(query or ""))
    for _, death in pairs(store and store.deaths or {}) do
        if q == ""
            or strlower(death.name or ""):find(q, 1, true)
            or strlower(death.zone or ""):find(q, 1, true)
            or strlower(death.killer or ""):find(q, 1, true) then
            tinsert(list, death)
        end
    end

    table.sort(list, function(a, b)
        if (a.time or 0) ~= (b.time or 0) then return (a.time or 0) > (b.time or 0) end

        return tostring(a.id) > tostring(b.id)
    end)

    return list
end

function Hardcore:GetDeathStats()
    local deaths = self:GetDeaths("")
    local zones, killers = {}, {}
    local totalLevel = 0
    for _, death in ipairs(deaths) do
        totalLevel = totalLevel + (death.level or 1)
        if death.zone and death.zone ~= "" then
            zones[death.zone] = (zones[death.zone] or 0) + 1
        end

        if death.killer and death.killer ~= "" then
            killers[death.killer] = (killers[death.killer] or 0) + 1
        end
    end

    local function topList(map)
        local arr = {}
        for k, v in pairs(map) do tinsert(arr, {name = k, count = v}) end
        table.sort(arr, function(a, b)
            if a.count ~= b.count then return a.count > b.count end

            return a.name < b.name
        end)

        return arr
    end

    return {
        total = #deaths,
        avgLevel = #deaths > 0 and floor(totalLevel / #deaths + 0.5) or 0,
        zones = topList(zones),
        killers = topList(killers)
    }
end

function Hardcore:SendSOS(note, kind)
    if not self:IsActive() or not IsInGuild() then return false end
    local now = GetTime()
    if self.lastSOSSent and now - self.lastSOSSent < self.SOSCOOLDOWN then return false end
    self.lastSOSSent = now
    local mapID, x, y = self:GetOwnPosition()
    local level = UnitLevel("player") or 1
    local hp = UnitHealth and UnitHealth("player") or 0
    local hpMax = UnitHealthMax and UnitHealthMax("player") or 0
    local hpPct = 100
    if GuildHelper:CanAccessValues(hp, hpMax) and type(hp) == "number" and type(hpMax) == "number" and hpMax > 0 then
        hpPct = floor(hp * 100 / hpMax + 0.5)
    end

    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    if not GuildHelper:CanAccessValue(zone) then zone = "" end
    local cleanNote = self:CleanText(note or "", 60)
    local tag = kind == "E" and "E" or "S"
    local name = self:OwnDisplayName()
    local _, classFile = UnitClass("player")
    if not GuildHelper:CanAccessValue(classFile) then classFile = nil end
    local ownKey = self:OwnKey()
    if not ownKey then return false end
    self.sos[ownKey] = {
        key = ownKey,
        name = name,
        class = classFile,
        mapID = mapID,
        x = x,
        y = y,
        level = level,
        hpPct = hpPct,
        kind = tag,
        zone = self:CleanText(zone, 36),
        note = cleanNote,
        time = self:Now()
    }

    Sync:Send(format("HC~SOS~%d~%d~%d~%d~%d~%s~%s~%s", mapID, floor(x * 1000 + 0.5), floor(y * 1000 + 0.5), level, hpPct, tag, self:CleanText(zone, 32), cleanNote), "hc:SOS")
    self:SyncSOSTicker()
    self:RefreshMapPins()
    self:Changed()

    return true
end

function Hardcore:CancelSOS()
    local ownKey = self:OwnKey()
    if not ownKey or not self.sos[ownKey] then return end
    self.sos[ownKey] = nil
    if IsInGuild() then Sync:Send("HC~SOS~0", "hc:SOS") end
    self:SyncSOSTicker()
    self:RefreshMapPins()
    self:Changed()
end

function Hardcore:GetActiveSOS()
    local now = self:Now()
    local list = {}
    local expired = false
    for key, alert in pairs(self.sos) do
        if not alert.test and now - (alert.time or 0) > self.SOSTTL then
            self.sos[key] = nil
            expired = true
        else
            tinsert(list, alert)
        end
    end
    if expired then self:SyncSOSTicker() end

    table.sort(list, function(a, b) return (a.time or 0) > (b.time or 0) end)

    return list
end

function Hardcore:GetNearbyGuildies()
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    if not GuildHelper:CanAccessValue(zone) then zone = "" end
    local zoneLow = strlower(zone)
    local list = {}
    if zoneLow == "" then return list, zone end
    for _, member in ipairs(Members and Members.list or {}) do
        if member.online and not Members:IsSelf(member) and strlower(member.zone or "") == zoneLow then
            tinsert(list, member)
        end
    end

    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level > b.level end

        return a.key < b.key
    end)

    return list, zone
end

function Hardcore:RecordMilestone(milestoneKey, name, classFile, stamp, sf, fromRemote, isTest)
    local store = self:GetStore()
    if not store or not milestoneKey or not name or name == "" then return false end
    stamp = tonumber(stamp)
    if not stamp or stamp <= 0 then
        if fromRemote then return false end
        stamp = self:Now()
    end
    local existing = store.milestones[milestoneKey]
    if existing and not existing.test and (existing.time or 0) <= stamp then return false end
    store.milestones[milestoneKey] = {
        key = milestoneKey,
        name = self:CleanText(name, 40),
        class = type(classFile) == "string" and classFile:match("^%u+$") or nil,
        time = stamp,
        selfFound = sf == true,
        test = isTest == true or nil
    }

    if not fromRemote and IsInGuild() then
        Sync:Send(format("HC~M~%s~%s~%s~%d~%d", milestoneKey, self:CleanText(name, 36), classFile or "", stamp, sf and 1 or 0), "hc:M:" .. milestoneKey)
    end

    self:Changed()

    return true
end

function Hardcore:CheckLevelMilestones(level)
    if not self:IsActive() or not IsInGuild() then return end
    level = tonumber(level) or (UnitLevel and UnitLevel("player")) or 1
    local name = self:OwnDisplayName()
    local _, classFile = UnitClass("player")
    if not GuildHelper:CanAccessValue(classFile) then classFile = nil end
    local sf = self:IsSelfFound()
    local now = self:Now()
    for _, target in ipairs(self.MILESTONELEVELS) do
        if level >= target then
            local key = "L" .. target
            local store = self:GetStore()
            if store and not store.milestones[key] then
                self:RecordMilestone(key, name, classFile, now, sf, false)
            end

            if target == 60 and sf and store and not store.milestones.SF60 then
                self:RecordMilestone("SF60", name, classFile, now, true, false)
            end
        end
    end
end

function Hardcore:GetRaceLeaderboard(onlySF, query)
    local q = strlower(strtrim(query or ""))
    local list = {}
    for _, member in ipairs(Members and Members.list or {}) do
        local sf = self:IsMemberSelfFound(member)
        if (not onlySF or sf) and (q == "" or strlower(member.short or member.name or ""):find(q, 1, true)) then
            local _, life = self:GetLineageChain(member)
            tinsert(list, {
                member = member,
                name = member.short or member.name,
                class = member.classFile,
                level = member.level or 1,
                zone = member.zone or "",
                online = member.online == true,
                selfFound = sf,
                life = life
            })
        end
    end

    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        if a.selfFound ~= b.selfFound then return a.selfFound end
        if a.online ~= b.online then return a.online end

        return strlower(a.name or "") < strlower(b.name or "")
    end)

    return list
end

function Hardcore:CheckZoneDanger()
    if not self:IsActive() or GuildHelper:GetConfig("HCDANGERWARN", true) ~= true then return end
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    if not GuildHelper:CanAccessValue(zone) or zone == "" then return end
    local zoneLow = strlower(zone)
    if self.warnedZones[zoneLow] then return end
    local ownLevel = UnitLevel and UnitLevel("player") or 1
    local cutoff = self:Now() - self.DANGERDAYS * 86400
    local latest
    for _, death in ipairs(self:GetDeaths("")) do
        if (death.time or 0) >= cutoff and strlower(death.zone or "") == zoneLow
            and abs((death.level or 1) - ownLevel) <= self.DANGERLEVELSPAN then
            latest = death
            break
        end
    end

    if not latest then return end
    self.warnedZones[zoneLow] = true
    if GuildHelper.Notifications and GuildHelper.Notifications.HardcoreAlert then
        local text = format(GuildHelper:Trans("LID_HCDANGERTEXT"), latest.name, latest.level, zone)
        if latest.killer and latest.killer ~= "" then
            text = text .. " (" .. latest.killer .. ")"
        end

        GuildHelper.Notifications:HardcoreAlert(GuildHelper:Trans("LID_HCDANGERTITLE"), text, "HCDANGERWARN")
    end
end

function Hardcore:GetMapPin(canvas, index)
    local pin = self.mapPins[index]
    if pin and pin:GetParent() == canvas then return pin end
    pin = CreateFrame("Button", nil, canvas)
    pin:SetSize(20, 20)
    pin:SetFrameLevel(canvas:GetFrameLevel() + 18)
    pin.ring = pin:CreateTexture(nil, "BACKGROUND")
    pin.ring:SetPoint("CENTER")
    pin.ring:SetSize(26, 26)
    pin.ring:SetTexture(GuildHelper.Theme.MEDIA .. "circle")
    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetPoint("CENTER")
    pin.icon:SetSize(16, 16)
    pin:SetScript("OnEnter", function(sel)
        if not sel.hcData then return end
        GameTooltip:SetOwner(sel, "ANCHOR_RIGHT")
        local data = sel.hcData
        if sel.hcKind == "sos" then
            local headerKey = data.kind == "E" and "LID_HCESCORTTITLE" or "LID_HCSOSTITLE"
            GameTooltip:SetText(GuildHelper:Trans(headerKey) .. " - " .. data.name, 1, 0.25, 0.25)
            GameTooltip:AddLine(format(GuildHelper:Trans("LID_HCSOSDETAIL"), data.level or 1, data.hpPct or 100, data.zone or ""), 1, 1, 1)
            if data.note and data.note ~= "" then GameTooltip:AddLine(data.note, 1, 0.85, 0.3, true) end
        else
            GameTooltip:SetText("† " .. data.name .. " (" .. format(GuildHelper:Trans("LID_LEVELNUM"), data.level or 1) .. ")", 1, 0.3, 0.3)
            if data.killer and data.killer ~= "" then
                GameTooltip:AddLine(format(GuildHelper:Trans("LID_HCKILLEDBY"), data.killer), 0.95, 0.8, 0.8)
            end

            if data.played and data.played > 0 then
                GameTooltip:AddLine(GuildHelper:Trans("LID_HCSURVIVAL") .. ": " .. self:FormatPlayed(data.played), 0.8, 0.8, 0.8)
            end

            GameTooltip:AddLine(date("%d.%m.%Y %H:%M", data.time or 0), 0.7, 0.7, 0.7)
        end

        GameTooltip:Show()
    end)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.mapPins[index] = pin

    return pin
end

function Hardcore:HideMapPins()
    for _, pin in ipairs(self.mapPins) do
        pin:Hide()
        pin.hcData = nil
    end
end

function Hardcore:GetDeathPinAlpha(death, now)
    if not death or not death.time then return nil end
    local age = max(0, (now or self:Now()) - death.time)
    if age >= self.DEATHPINDAYS * 86400 then return nil end
    if age >= 7 * 86400 then return 0.25 end
    if age >= 86400 then return 0.5 end

    return 1
end

function Hardcore:IsAncestorMap(srcMapID, targetMapID)
    if not srcMapID or not targetMapID or srcMapID == targetMapID then return srcMapID == targetMapID end
    if not C_Map or not C_Map.GetMapInfo then return false end
    local cur = srcMapID
    for _ = 1, 8 do
        local info = C_Map.GetMapInfo(cur)
        local parent = info and info.parentMapID
        if not parent or parent == 0 or parent == cur then return false end
        if parent == targetMapID then return true end
        cur = parent
    end

    return false
end

function Hardcore:ProjectPointToMap(srcMapID, x, y, targetMapID)
    if not srcMapID or not targetMapID or (x or 0) <= 0 or (y or 0) <= 0 then return nil end
    if srcMapID == targetMapID then return x, y, false end
    if not C_Map or not C_Map.GetMapRectOnMap or not self:IsAncestorMap(srcMapID, targetMapID) then return nil end
    local left, right, top, bottom = C_Map.GetMapRectOnMap(srcMapID, targetMapID)
    if not left or not right or not top or not bottom or right <= left or bottom <= top then return nil end
    local px = left + (right - left) * x
    local py = top + (bottom - top) * y
    if px < 0 or px > 1 or py < 0 or py > 1 then return nil end

    return px, py, true
end

function Hardcore:RegisterMapUtilsCategory()
    local api = _G.MapUtilsAPI
    if not api or not api.RegisterPinCategory then return end
    self.mapUtilsRegistered = true
    api.RegisterPinCategory("GUILDHELPER_HCDEATHS", {
        label = GuildHelper:Trans("LID_HCDEATHS"),
        icon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
        defaultZone = true,
        defaultWorld = true,
        available = function() return Hardcore:IsActive() end,
        onChange = function() Hardcore:RefreshMapPins() end
    })
end

function Hardcore:RefreshMapUtilsToggle()
    if not self.mapUtilsRegistered then self:RegisterMapUtilsCategory() end
    local api = _G.MapUtilsAPI
    if api and api.RefreshPinCategory then api.RefreshPinCategory("GUILDHELPER_HCDEATHS") end
end

function Hardcore:IsDeathPinsShownOnMap(mapID)
    if GuildHelper:GetConfig("HCDEATHPINS", true) ~= true then return false end
    local api = _G.MapUtilsAPI
    if api and api.IsPinCategoryShown and self.mapUtilsRegistered then
        return api.IsPinCategoryShown("GUILDHELPER_HCDEATHS", mapID) == true
    end

    return true
end

function Hardcore:RefreshMapPins()
    if not WorldMapFrame or not WorldMapFrame:IsShown() or not WorldMapFrame.GetCanvas or not WorldMapFrame.GetMapID then
        self:HideMapPins()

        return
    end

    if not self:IsActive() then
        self:HideMapPins()

        return
    end

    local canvas = WorldMapFrame:GetCanvas()
    local mapID = WorldMapFrame:GetMapID()
    if not canvas or not mapID then
        self:HideMapPins()

        return
    end

    local width, height = canvas:GetWidth(), canvas:GetHeight()
    if not width or width <= 0 or not height or height <= 0 then
        self:HideMapPins()

        return
    end

    local count = 0
    local pulse = 0.45 + 0.55 * abs(math.sin(GetTime() * 4))
    for _, alert in ipairs(self:GetActiveSOS()) do
        local px, py, projected = self:ProjectPointToMap(alert.mapID, alert.x, alert.y, mapID)
        if px and py then
            count = count + 1
            local pin = self:GetMapPin(canvas, count)
            local iconSize = projected and 14 or 16
            pin.hcKind = "sos"
            pin.hcData = alert
            pin:SetAlpha(1)
            pin.ring:SetVertexColor(1, 0.15, 0.15, pulse)
            pin.ring:SetSize((projected and 20 or 24) + pulse * 8, (projected and 20 or 24) + pulse * 8)
            pin.ring:Show()
            pin.icon:SetSize(iconSize, iconSize)
            pin.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
            pin.icon:SetVertexColor(1, 0.9, 0.2)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", canvas, "TOPLEFT", width * px, -height * py)
            pin:Show()
        end
    end

    if self:IsDeathPinsShownOnMap(mapID) then
        local now = self:Now()
        for _, death in ipairs(self:GetDeaths("")) do
            local alpha = self:GetDeathPinAlpha(death, now)
            if alpha then
                local px, py, projected = self:ProjectPointToMap(death.mapID, death.x, death.y, mapID)
                if px and py then
                    count = count + 1
                    local pin = self:GetMapPin(canvas, count)
                    pin.hcKind = "death"
                    pin.hcData = death
                    pin:SetAlpha(alpha)
                    pin.ring:SetVertexColor(0.1, 0.1, 0.1, 0.75)
                    pin.ring:SetSize(projected and 16 or 20, projected and 16 or 20)
                    pin.ring:Show()
                    pin.icon:SetSize(projected and 13 or 16, projected and 13 or 16)
                    pin.icon:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
                    pin.icon:SetVertexColor(1, 1, 1)
                    pin:ClearAllPoints()
                    pin:SetPoint("CENTER", canvas, "TOPLEFT", width * px, -height * py)
                    pin:Show()
                end
            end
        end
    end

    for index = count + 1, #self.mapPins do
        self.mapPins[index]:Hide()
        self.mapPins[index].hcData = nil
    end
end

function Hardcore:HookWorldMap()
    if self.mapHooked or not WorldMapFrame then return end
    self.mapHooked = true
    WorldMapFrame:HookScript("OnShow", function() Hardcore:RefreshMapPins() end)
    WorldMapFrame:HookScript("OnHide", function() Hardcore:HideMapPins() end)
    if WorldMapFrame.OnMapChanged then
        hooksecurefunc(WorldMapFrame, "OnMapChanged", function() Hardcore:RefreshMapPins() end)
    end
end

function Hardcore:RequestSync()
    if not self:IsActive() or not IsInGuild() then return end
    local now = GetTime()
    if self.lastRequest and now - self.lastRequest < self.REQUESTCOOLDOWN then return end
    self.lastRequest = now
    Sync:Send("HC~Q", "hc:Q")
end

function Hardcore:AnswerQuery(asked)
    if not self:IsActive() or not IsInGuild() then return end
    local now = GetTime()
    if self.lastAnswer and now - self.lastAnswer < self.ANSWERCOOLDOWN then return end
    self.lastAnswer = now
    if self:IsSelfFound() then self:SyncSelfFound(true) end
    local ownKey = self:OwnKey()
    local store = self:GetStore()
    if not store then return end
    local ownLockouts = ownKey and self:GetMemberLockouts(ownKey) or {}
    local realLockouts = {}
    for _, item in ipairs(ownLockouts) do
        if not item.test then tinsert(realLockouts, item) end
    end
    if #realLockouts > 0 then
        local encoded = self:EncodeLockouts(realLockouts)
        if encoded ~= "" then
            self.lastLockoutBroadcast = encoded
            Sync:Send("HC~L~" .. encoded, "hc:L")
        end
    end
    local deaths = self:GetDeaths("")
    local limit = min(#deaths, self.REPLAYMAX)
    for index = 1, limit do
        local d = deaths[index]
        if not d.test and (self.heardDeath[d.id] or 0) < (asked or 0) then
            self:BroadcastDeath(d)
        end
    end

    for fallenKey, link in pairs(store.lineage) do
        if link and not link.test and link.rev and link.successor and (self.heardLineage[fallenKey] or 0) < (asked or 0) then
            Sync:Send(format("HC~G~%d~%s~%s", link.rev, fallenKey, link.successor), "hc:G:" .. fallenKey)
        end
    end

    for key, ms in pairs(store.milestones) do
        if ms and not ms.test and (ms.time or 0) > 0 and (self.heardMilestone[key] or 0) < (asked or 0) then
            Sync:Send(format("HC~M~%s~%s~%s~%d~%d", key, ms.name or "", ms.class or "", ms.time, ms.selfFound and 1 or 0), "hc:M:" .. key)
        end
    end
end

function Hardcore:OnMessage(message, sender)
    if not self:IsActive() or type(message) ~= "string" then return end
    local store = self:GetStore()
    if not store then return end
    local senderKey = self:MemberKey(sender)
    if message == "HC~Q" then
        local now = GetTime()
        if self.answerPending or (self.lastAnswer and now - self.lastAnswer < self.ANSWERCOOLDOWN) then return end
        self.answerPending = true
        local asked = now
        local delay = Sync and Sync.ScaleJitter and Sync:ScaleJitter(3, 18, 0.4, 60) or random(3, 18)
        C_Timer.After(delay, function()
            Hardcore.answerPending = nil
            Hardcore:AnswerQuery(asked)
        end)

        return
    end

    local sf = message:match("^HC~S~([01])$")
    if sf and senderKey then
        store.selfFound[senderKey] = sf == "1" or nil
        self:Changed()

        return
    end

    if strsub(message, 1, 5) == "HC~L~" and senderKey then
        local list = self:DecodeLockouts(strsub(message, 6))
        store.lockouts[senderKey] = #list > 0 and list or nil
        self:Changed()

        return
    end

    if message == "HC~SOS~0" and senderKey then
        if self.sos[senderKey] then
            self.sos[senderKey] = nil
            self:SyncSOSTicker()
            self:RefreshMapPins()
            self:Changed()
        end

        return
    end

    local sMap, sX, sY, sLvl, sHp, sKind, sZone, sNote = message:match("^HC~SOS~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~([SE])~([^~]*)~(.*)$")
    if sMap and senderKey then
        local short = Members and Members.ShortName and Members:ShortName(sender) or sender
        local member = Members and Members.FindByName and Members:FindByName(short)
        local alert = {
            key = senderKey,
            name = (member and member.short) or short,
            class = member and member.classFile or nil,
            mapID = tonumber(sMap) or 0,
            x = (tonumber(sX) or 0) / 1000,
            y = (tonumber(sY) or 0) / 1000,
            level = tonumber(sLvl) or 1,
            hpPct = tonumber(sHp) or 100,
            kind = sKind,
            zone = self:CleanText(sZone, 36),
            note = self:CleanText(sNote, 60),
            time = self:Now()
        }

        self.sos[senderKey] = alert
        self:SyncSOSTicker()
        self:RefreshMapPins()
        self:Changed()
        if senderKey ~= self:OwnKey() and GuildHelper.Notifications and GuildHelper.Notifications.HardcoreAlert then
            local titleKey = sKind == "E" and "LID_HCESCORTTITLE" or "LID_HCSOSTITLE"
            local body = format("%s (Lvl %d · %d%% HP) — %s", alert.name, alert.level, alert.hpPct, alert.zone)
            if alert.note ~= "" then body = body .. "\n" .. alert.note end
            GuildHelper.Notifications:HardcoreAlert(GuildHelper:Trans(titleKey), body, "NOTIFYHCSOS", alert.name)
        end

        return
    end

    local dId, dName, dClass, dLvl, dMap, dX, dY, dTime, dSf, dPlayed, dZone, dKiller =
        message:match("^HC~D~([^~]+)~([^~]+)~([^~]*)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~([01])~(%d+)~([^~]*)~(.*)$")
    if dId then
        self.heardDeath[dId] = GetTime()
        self:AddDeath({
            id = dId,
            name = dName,
            class = dClass,
            level = tonumber(dLvl),
            mapID = tonumber(dMap),
            x = (tonumber(dX) or 0) / 1000,
            y = (tonumber(dY) or 0) / 1000,
            time = tonumber(dTime),
            selfFound = dSf == "1",
            played = tonumber(dPlayed),
            zone = dZone,
            killer = dKiller
        }, true)

        return
    end

    local xId, xStamp = message:match("^HC~X~([^~]+)~(%d+)$")
    if xId and GuildHelper.Bridge and GuildHelper.Bridge:IsOfficerName(sender) then
        store.deaths[xId] = nil
        store.deleted[xId] = tonumber(xStamp) or self:Now()
        if self.selectedDeath == xId then self.selectedDeath = nil end
        self:RefreshMapPins()
        self:Changed()

        return
    end

    local gRev, gFallen, gSucc = message:match("^HC~G~(%d+)~([^~]+)~(.*)$")
    if gRev and gFallen then
        local gKey = self:MemberKey(gFallen)
        if gKey then self.heardLineage[gKey] = GetTime() end
        self:LinkSuccessor(gFallen, gSucc, true, tonumber(gRev))

        return
    end

    local mKey, mName, mClass, mTime, mSf = message:match("^HC~M~([^~]+)~([^~]+)~([^~]*)~(%d+)~([01])$")
    if mKey then
        self.heardMilestone[mKey] = GetTime()
        self:RecordMilestone(mKey, mName, mClass, tonumber(mTime), mSf == "1", true)
    end
end

function Hardcore:ToggleTestMode(arg)
    if not GuildHelper:IsDeveloper() then return end
    arg = strlower(strtrim(arg or ""))
    if arg == "sf" then
        self.testSelfFound = not self.testSelfFound
        self:SyncSelfFound(true)
        GuildHelper:MSG("Hardcore Test Self-Found: " .. (self.testSelfFound and "ON" or "OFF"))
        self:Changed()

        return
    end

    self.testMode = not self.testMode
    local store = self:GetStore()
    if self.testMode and store then
        local now = self:Now()
        local mapID, x, y = self:GetOwnPosition()
        if mapID == 0 then mapID, x, y = 1429, 0.45, 0.52 end
        self:AddDeath({
            id = "test-hc-1",
            name = "Baelor Eisenfaust",
            class = "WARRIOR",
            level = 34,
            mapID = mapID,
            x = x,
            y = y,
            zone = (GetRealZoneText and GetRealZoneText()) or "Stranglethorn Vale",
            killer = "King Bangalash",
            played = 42 * 3600 + 1800,
            selfFound = true,
            time = now - 3600 * 5,
            test = true
        }, true)
        self:AddDeath({
            id = "test-hc-2",
            name = "Mirella Mondlicht",
            class = "PRIEST",
            level = 22,
            mapID = mapID,
            x = min(0.95, x + 0.04),
            y = min(0.95, y + 0.03),
            zone = "Duskwood",
            killer = "Stitches",
            played = 16 * 3600,
            selfFound = false,
            time = now - 86400 * 2,
            test = true
        }, true)
        self:AddDeath({
            id = "test-hc-3",
            name = "Grimbald Steinbart",
            class = "HUNTER",
            level = 41,
            mapID = mapID,
            x = max(0.05, x - 0.04),
            y = min(0.95, y + 0.04),
            zone = "Tanaris",
            killer = "Wastewander Bandit",
            played = 58 * 3600,
            selfFound = true,
            time = now - 86400 * 9,
            test = true
        }, true)
        self:LinkSuccessor("Baelor Eisenfaust", self:OwnDisplayName(), true, now, true)
        store.lockouts[self:OwnKey() or "player"] = {
            {mapID = 36, name = "The Deadmines", resetAt = now + 14 * 3600, test = true},
            {mapID = 189, name = "Scarlet Monastery", resetAt = now + 21 * 3600, test = true}
        }
        self.sos["test-sos"] = {
            key = "test-sos",
            name = "Torin Schildbrecher",
            class = "PALADIN",
            mapID = mapID,
            x = max(0.05, x - 0.03),
            y = max(0.05, y - 0.03),
            level = 37,
            hpPct = 28,
            kind = "S",
            zone = (GetRealZoneText and GetRealZoneText()) or "Stranglethorn Vale",
            note = "3 Mobs gepullt!",
            time = now,
            test = true
        }
        self:RecordMilestone("L60", self:OwnDisplayName(), select(2, UnitClass("player")), now - 86400, true, true, true)
        self:RecordMilestone("SF60", self:OwnDisplayName(), select(2, UnitClass("player")), now - 86400, true, true, true)
    elseif store then
        self.testSelfFound = false
        for id, death in pairs(store.deaths) do
            if death.test then store.deaths[id] = nil end
        end
        for key, link in pairs(store.lineage) do
            if link and link.test then store.lineage[key] = nil end
        end
        for key, ms in pairs(store.milestones) do
            if ms and ms.test then store.milestones[key] = nil end
        end
        for key, lockList in pairs(store.lockouts) do
            if type(lockList) == "table" then
                local kept = {}
                for _, item in ipairs(lockList) do
                    if not item.test then tinsert(kept, item) end
                end
                store.lockouts[key] = #kept > 0 and kept or nil
            end
        end

        self.sos["test-sos"] = nil
        if self:IsActive() then self:ScanOwnLockouts(false) end
    end

    self:SyncSOSTicker()
    if GuildHelper.Window and GuildHelper.Window.LayoutNav then GuildHelper.Window:LayoutNav() end
    self:RefreshMapUtilsToggle()
    self:RefreshMapPins()
    self:Changed()
    GuildHelper:MSG("Hardcore Test-Modus: " .. (self.testMode and "AN" or "AUS"))
end

function Hardcore:Changed()
    if GuildHelper.HardcorePage and GuildHelper.HardcorePage.Refresh then GuildHelper.HardcorePage:Refresh() end
    if GuildHelper.Members and GuildHelper.Members.ApplyFilter then GuildHelper.Members:ApplyFilter() end
    if GuildHelper.Groups and GuildHelper.Groups.Refresh then GuildHelper.Groups:Refresh() end
    if GuildHelper.Bank and GuildHelper.Bank.Refresh then GuildHelper.Bank:Refresh() end
    if GuildHelper.Orders and GuildHelper.Orders.Refresh then GuildHelper.Orders:Refresh() end
    if GuildHelper.RequestPage and GuildHelper.RequestPage.Refresh then GuildHelper.RequestPage:Refresh() end
end

GuildHelper:AddSlash("ghhctest", function(args) Hardcore:ToggleTestMode(args) end)
GuildHelper:AddSlash("ghsos", function(args)
    if not Hardcore:IsActive() then
        GuildHelper:MSG(GuildHelper:Trans("LID_HCNOTACTIVE"))

        return
    end

    if Hardcore:SendSOS(args, "S") then
        GuildHelper:MSG(GuildHelper:Trans("LID_HCSOSSENT"))
    else
        GuildHelper:MSG(GuildHelper:Trans("LID_HCSOSCOOLDOWN"))
    end
end)

Hardcore.events = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_GUILD_UPDATE",
    "PLAYER_DEAD",
    "PLAYER_LEVEL_UP",
    "PLAYER_TARGET_CHANGED",
    "UPDATE_MOUSEOVER_UNIT",
    "UPDATE_INSTANCE_INFO",
    "ZONE_CHANGED_NEW_AREA"
}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then
        pcall(Hardcore.events.RegisterEvent, Hardcore.events, event)
    end
end
if Hardcore.events.RegisterUnitEvent then
    pcall(Hardcore.events.RegisterUnitEvent, Hardcore.events, "UNIT_AURA", "player")
else
    pcall(Hardcore.events.RegisterEvent, Hardcore.events, "UNIT_AURA")
end

Hardcore.events:SetScript("OnEvent", function(_, event, arg1)
    if event == "UNIT_AURA" then
        if arg1 == "player" and Hardcore:IsActive() then Hardcore:SyncSelfFound(false) end

        return
    end

    if event == "PLAYER_TARGET_CHANGED" then
        Hardcore:ObserveHostile("target")

        return
    end

    if event == "UPDATE_MOUSEOVER_UNIT" then
        Hardcore:ObserveHostile("mouseover")

        return
    end

    if event == "PLAYER_DEAD" then
        Hardcore:OnPlayerDead()

        return
    end

    if event == "PLAYER_LEVEL_UP" then
        Hardcore:CheckLevelMilestones(arg1)

        return
    end

    if event == "UPDATE_INSTANCE_INFO" then
        Hardcore:ScanOwnLockouts(false)

        return
    end

    if event == "ZONE_CHANGED_NEW_AREA" then
        Hardcore:CheckZoneDanger()
        Hardcore:RefreshMapPins()

        return
    end

    if event == "PLAYER_GUILD_UPDATE" and arg1 and arg1 ~= "player" then return end
    Hardcore:HookWorldMap()
    Hardcore:RegisterMapUtilsCategory()
    if Hardcore:IsActive() then
        Hardcore:GetStore()
        Hardcore:SyncSelfFound(false)
        if RequestRaidInfo then pcall(RequestRaidInfo) end
        Hardcore:ScanOwnLockouts(false)
        Hardcore:CheckLevelMilestones()
        if event == "PLAYER_LOGIN" or event == "PLAYER_GUILD_UPDATE" then
            C_Timer.After(15, function() Hardcore:RequestSync() end)
        end
    end

    if GuildHelper.Window and GuildHelper.Window.LayoutNav then GuildHelper.Window:LayoutNav() end
end)

function Hardcore:SyncSOSTicker()
    if next(self.sos) ~= nil then
        if not self.sosTicker and C_Timer and C_Timer.NewTicker then
            self.sosTicker = C_Timer.NewTicker(0.35, function()
                if next(Hardcore.sos) == nil then
                    Hardcore:SyncSOSTicker()

                    return
                end
                if Hardcore:IsActive() and WorldMapFrame and WorldMapFrame:IsShown() then
                    Hardcore:RefreshMapPins()
                end
            end)
        end
    elseif self.sosTicker then
        self.sosTicker:Cancel()
        self.sosTicker = nil
    end
end
