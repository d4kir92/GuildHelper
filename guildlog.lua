local _, GuildHelper = ...
local Theme, Groups, Sync, Dashboard = GuildHelper.Theme, GuildHelper.Groups, GuildHelper.Sync, GuildHelper.Dashboard
local Log = {
    KEEP = 5000,
    KEEPDAYS = 365,
    SCANDELAY = 3,
    MAXAGE = 86400 * 30,
    LEVELS = {
        CLASSIC = {40, 60},
        TBC = {30, 60, 70},
        WRATH = {20, 40, 60, 70, 80},
        CATA = {20, 40, 60, 70, 80, 85},
        MISTS = {20, 40, 60, 70, 80, 85, 90}
    },
    TESTACHIEVEMENT = 6,
    LEGACYFLAG = 134217728,
    PROFESSIONCAPS = {CLASSIC = 300, TBC = 375, WRATH = 450, CATA = 525, MISTS = 600},
    CLEARWINDOW = 900,
    CLEARNOTIFYWINDOW = 60,
    CLEARNOTIFYDELAY = 2,
    FINALNPCS = {
        CATA = {
            [645] = {39705},
            [643] = {44566},
            [725] = {42333},
            [657] = {43875},
            [670] = {40484},
            [644] = {39378},
            [755] = {44819},
            [36] = {49541},
            [33] = {46964},
            [568] = {23863},
            [859] = {52155},
            [938] = {54432},
            [939] = {54969},
            [940] = {54938}
        },
        CLASSIC = {
        [389] = {11519},
        [36] = {639},
        [43] = {3654},
        [33] = {4275},
        [48] = {4829},
        [34] = {1716},
        [90] = {7800},
        [47] = {4421},
        [129] = {7358},
        [70] = {2748},
        [209] = {7267},
        [349] = {12201},
        [109] = {8443, 5709},
        [230] = {9019},
        [229] = {9568, 10363},
        [289] = {1853}
        }
    },
    WINGS = {
        [189] = {
            {id = 189001, label = "LID_WING_GRAVEYARD", npcs = {4543}, encounters = {445}},
            {id = 189002, label = "LID_WING_LIBRARY", npcs = {6487}, encounters = {447}},
            {id = 189003, label = "LID_WING_ARMORY", npcs = {3975}, encounters = {448}},
            {id = 189004, label = "LID_WING_CATHEDRAL", npcs = {3977}, encounters = {450}}
        },
        [429] = {
            {id = 429003, label = "LID_WING_EAST", npcs = {11492}, encounters = {346}},
            {id = 429002, label = "LID_WING_WEST", npcs = {11486}, encounters = {361}},
            {id = 429001, label = "LID_WING_NORTH", npcs = {11501}, encounters = {368}}
        },
        [329] = {
            {id = 329001, label = "LID_WING_LIVING", npcs = {10813}, encounters = {478}},
            {id = 329002, label = "LID_WING_UNDEAD", npcs = {10440}, encounters = {484}}
        }
    },
    FINALNPCLAYERS = {CLASSIC = {"CLASSIC"}, TBC = {"CLASSIC"}, WRATH = {"CLASSIC"}, CATA = {"CLASSIC", "CATA"}, MISTS = {"CLASSIC", "CATA"}},
    types = {},
    order = {},
    testEntries = {}
}

GuildHelper.Log = Log

function Log:Now()
    return GetServerTime and GetServerTime() or time()
end

function Log:RegisterType(kind, definition)
    if self.types[kind] == nil then tinsert(self.order, kind) end
    definition.kind = kind
    self.types[kind] = definition
end

function Log:GetStore()
    local guild = Sync:GetGuildKey()
    if not guild then return nil end
    GHTAB = GHTAB or {}
    GHTAB.GUILDLOG = GHTAB.GUILDLOG or {}
    local store = GHTAB.GUILDLOG[guild] or {}
    GHTAB.GUILDLOG[guild] = store
    store.entries = store.entries or {}
    store.levels = nil
    store.roster = store.roster or {}
    store.profs = store.profs or {}
    if self.pruned ~= guild then
        self.pruned = guild
        self:Prune(store)
    end

    return store
end

function Log:Key(kind, name, value, run)
    local key = kind .. ":" .. name .. ":" .. tostring(value)
    if run then key = key .. ":" .. tostring(run) end

    return key
end

function Log:Add(kind, name, value, stamp, exact, extra)
    local store = self:GetStore()
    local definition = self.types[kind]
    local raw = name
    local display = type(name) == "string" and strsplit("-", name) or nil
    name = Groups:Name(name)
    if not store or not definition or not name then return false end
    extra = extra or {}
    if display and display ~= "" then extra.display, extra.full = display, raw end
    exact = exact and true or nil
    local key = self:Key(kind, name, value, extra.run)
    local entry = store.entries[key]
    if not entry and definition.group then
        for _, existing in pairs(store.entries) do
            if existing.kind == kind and existing.name == name and existing.value == value and abs(existing.time - stamp) <= self.CLEARWINDOW then
                if existing.exact or not exact then
                    if extra.instanceName and not existing.instanceName then existing.instanceName = extra.instanceName end
                    if extra.class and not existing.class then existing.class = extra.class end

                    return false
                end
                entry = existing
                break
            end
        end
    end
    if entry then
        if entry.exact and not exact then return false end
        if entry.exact == exact and entry.time <= stamp then return false end
        entry.time, entry.exact = stamp, exact
    else
        entry = {kind = kind, name = name, value = value, time = stamp, exact = exact}
        store.entries[key] = entry
        entry.isNew = true
    end
    if extra then
        for field, data in pairs(extra) do entry[field] = data end
    end
    if entry.isNew then
        entry.isNew = nil
        self:AnnounceMaxLevelChat(entry)
        self:Notify(entry)
    end
    self:Prune(store)
    self:Refresh()

    return true
end

function Log:GetNotifyOptions()
    local list = {}
    for _, filter in ipairs(self.FILTERS) do
        if not filter.available or filter.available() then
            tinsert(list, {key = "NOTIFYLOG" .. strupper(filter.key), default = false, label = filter.label, display = true, added = GuildHelper.Notifications.ADDED})
        end
    end

    return list
end

function Log:GetChatOptions()
    local list = {}
    for _, filter in ipairs(self.FILTERS) do
        if not filter.available or filter.available() then
            tinsert(list, {key = "CHATLOG" .. strupper(filter.key), default = false, label = filter.label, display = true, added = GuildHelper.Notifications.MUTEADDED})
        end
    end

    return list
end

function Log:NotifyGroupClear(entry, setting, chatSetting, popupOn, chatOn)
    local Notifications = GuildHelper.Notifications
    local guild = Sync:GetGuildKey() or ""
    local groupKey = guild .. ":" .. entry.kind .. ":" .. tostring(entry.value)
    self.clearPending = self.clearPending or {}
    self.clearNotified = self.clearNotified or {}
    if self.clearPending[groupKey] then return end
    local recent = self.clearNotified[groupKey]
    if recent then
        if recent.time and abs(entry.time - recent.time) <= self.CLEARNOTIFYWINDOW then return end
        if recent.members and recent.members[entry.name] and abs(entry.time - recent.members[entry.name]) <= self.CLEARWINDOW then return end
    end
    self.clearPending[groupKey] = true
    C_Timer.After(self.CLEARNOTIFYDELAY, function()
        self.clearPending[groupKey] = nil
        if (Sync:GetGuildKey() or "") ~= guild then return end
        local store, list = self:GetStore(), {}
        local latest = self.clearNotified[groupKey]
        local hasSelf = false
        for _, other in pairs(store and store.entries or {}) do
            local notifiedAt = latest and latest.members and latest.members[other.name]
            local alreadyNotified = notifiedAt and abs(other.time - notifiedAt) <= self.CLEARWINDOW
            if not alreadyNotified and other.kind == entry.kind and other.value == entry.value and abs(other.time - entry.time) <= self.CLEARNOTIFYWINDOW then
                if Groups:IsSelfName(other.name) then hasSelf = true end
                tinsert(list, other)
            end
        end
        if #list == 0 then return end
        table.sort(list, function(a, b) return a.time > b.time end)
        local view = self:MergeClears(list)[1] or entry
        local members = {}
        if latest and latest.members then
            for memberName, stamp in pairs(latest.members) do
                if abs(view.time - stamp) <= self.CLEARWINDOW then members[memberName] = stamp end
            end
        end
        for _, member in ipairs(view.members or {view}) do
            members[member.name] = view.time
        end
        self.clearNotified[groupKey] = {time = view.time, members = members}
        if hasSelf then return end
        local text = self:FormatEntry(view)
        if chatOn then Notifications:PrintChat(chatSetting, text) end
        if popupOn then Notifications:LogEntry(text, setting, self:CongratsText(view)) end
    end)
end

function Log:Notify(entry)
    local definition = self.types[entry.kind]
    local Notifications = GuildHelper.Notifications
    if not definition or not entry.exact or not Notifications or entry.time < Notifications.started or entry.time < self:Now() - 600 then return end
    local isMaxLevel = entry.kind == "level" and entry.value == self:GetMaxLevel()
    local suffix = strupper(definition.filter or entry.kind)
    local setting = isMaxLevel and "NOTIFYMAXLEVEL" or ("NOTIFYLOG" .. suffix)
    local chatSetting = "CHATLOG" .. suffix
    local popupOn = Notifications:IsEnabled(setting)
    local chatOn = not isMaxLevel and Notifications:IsChatEnabled(chatSetting)
    if not popupOn and not chatOn then return end
    if definition.group then
        self:NotifyGroupClear(entry, setting, chatSetting, popupOn, chatOn)

        return
    end
    if Groups:IsSelfName(entry.name) then return end
    local seenKey = "log:" .. entry.kind .. ":" .. tostring(entry.value) .. ":" .. entry.name
    if Notifications.seen[seenKey] then return end
    Notifications.seen[seenKey] = true
    C_Timer.After(1, function()
        local text = self:FormatEntry(entry)
        if chatOn then Notifications:PrintChat(chatSetting, text) end
        if popupOn then Notifications:LogEntry(text, setting, self:CongratsText(entry)) end
    end)
end

function Log:Prune(store)
    local list = {}
    local cutoff = self:Now() - self.KEEPDAYS * 86400
    for key, entry in pairs(store.entries) do
        if entry.time < cutoff or (entry.kind == "profession" and not Sync:IsCraftingProfession(entry.value)) then
            store.entries[key] = nil
        else
            tinsert(list, {key = key, time = entry.time})
        end
    end
    if #list <= self.KEEP then return end
    table.sort(list, function(a, b) return a.time > b.time end)
    for index = self.KEEP + 1, #list do store.entries[list[index].key] = nil end
end

function Log:GetEntries()
    local store = self:GetStore()
    local list = {}
    if not store then return list end
    for _, source in ipairs({store.entries, self.testEntries}) do
        for _, entry in pairs(source) do
            local definition = self.types[entry.kind]
            if definition and not self:IsHidden(definition.filter or entry.kind)
                and (not self.rangeFrom or entry.time >= self.rangeFrom) and (not self.rangeTo or entry.time <= self.rangeTo) then
                tinsert(list, entry)
            end
        end
    end
    table.sort(list, function(a, b)
        if a.time ~= b.time then return a.time > b.time end
        if (a.order or 0) ~= (b.order or 0) then return (a.order or 0) > (b.order or 0) end
        if a.name ~= b.name then return a.name < b.name end
        return tostring(a.value) > tostring(b.value)
    end)

    return self:MergeClears(list)
end

function Log:MergeClears(list)
    local result, groups = {}, {}
    for _, entry in ipairs(list) do
        local definition = self.types[entry.kind]
        if definition.group then
            local groupKey = entry.kind .. ":" .. tostring(entry.value)
            local group = groups[groupKey]
            if group and group.time - entry.time <= self.CLEARWINDOW then
                if not group.names[entry.name] then
                    group.names[entry.name] = true
                    tinsert(group.members, entry)
                end
                group.exact = group.exact or entry.exact
                group.instanceName = group.instanceName or entry.instanceName
            else
                group = {kind = entry.kind, value = entry.value, time = entry.time, exact = entry.exact, order = entry.order,
                    name = entry.name, instanceName = entry.instanceName, members = {entry}, names = {[entry.name] = true}}
                groups[groupKey] = group
                tinsert(result, group)
            end
        else
            tinsert(result, entry)
        end
    end

    return result
end

function Log:Send(kind, value, stamp)
    Sync:Send(table.concat({"GL", kind, value, stamp}, "~"), "log:" .. kind .. ":" .. value)
end

function Log:OnMessage(message, sender)
    if #message > 250 or Groups:IsSelfName(sender) then return end
    local kind, value, stamp, names = message:match("^GL~(%a+)~(%d+)~(%d+)~(.+)$")
    if kind then
        self:ReceiveMembers(kind, tonumber(value), tonumber(stamp), names)
        return
    end
    kind, value, stamp = message:match("^GL~(%a+)~(%d+)~(%d+)$")
    local definition = kind and self.types[kind]
    if not definition or not definition.receive then return end
    value, stamp = tonumber(value), tonumber(stamp)
    local now = self:Now()
    if not value or not stamp or stamp > now + 300 or stamp < now - self.MAXAGE then return end
    definition.receive(self, sender, value, stamp)
end

function Log:ReceiveMembers(kind, value, stamp, names)
    local definition = self.types[kind]
    local now = self:Now()
    if not definition or not definition.group or not value or not stamp or stamp > now + 300 or stamp < now - self.MAXAGE then return end
    for name in names:gmatch("[^,]+") do
        local level, classFile, member = self:RosterMember(name)
        if level then self:Add(kind, member, value, stamp, true, {class = classFile, run = stamp}) end
    end
end

function Log:GetInstance()
    if not GetInstanceInfo then return nil end
    local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    local kind = instanceType == "party" and "dungeon" or (instanceType == "raid" and "raid" or nil)
    if not kind or type(instanceID) ~= "number" then return nil end

    return kind, instanceID, name
end

function Log:FindWing(instanceID, field, value)
    for _, wing in ipairs(self.WINGS[instanceID] or {}) do
        for _, id in ipairs(wing[field]) do
            if id == value then return wing end
        end
    end
end

function Log:GetWing(value)
    local instanceID = floor((tonumber(value) or 0) / 1000)
    for _, wing in ipairs(self.WINGS[instanceID] or {}) do
        if wing.id == value then return wing, instanceID end
    end
end

function Log:ClearName(entry)
    local wing, instanceID = self:GetWing(entry.value)
    if not wing then return entry.instanceName or self:InstanceName(entry.value) end

    return format("%s (%s)", entry.instanceName or self:InstanceName(instanceID), GuildHelper:Trans(wing.label))
end

function Log:InstanceName(instanceID)
    if GetRealZoneText then
        local ok, name = pcall(GetRealZoneText, instanceID)
        if ok and type(name) == "string" and name ~= "" then return name end
    end

    return "#" .. tostring(instanceID)
end

function Log:IsFinalBoss(instanceID, encounterID)
    if not EJ_GetInstanceForMap or not EJ_GetEncounterInfoByIndex or not C_Map or not C_Map.GetBestMapForUnit then return false end
    local mapID = C_Map.GetBestMapForUnit("player")
    local okInstance, journal = pcall(EJ_GetInstanceForMap, mapID or 0)
    if not okInstance or type(journal) ~= "number" or journal <= 0 then return false end
    local last
    for index = 1, 40 do
        local ok, name, _, _, _, _, _, dungeonEncounterID = pcall(EJ_GetEncounterInfoByIndex, index, journal)
        if not ok or not name then break end
        last = dungeonEncounterID
    end

    return last ~= nil and last == encounterID
end

function Log:GetGroupGuildMembers()
    local list = {}
    local count = GetNumGroupMembers and GetNumGroupMembers() or 0
    local prefix = IsInRaid and IsInRaid() and "raid" or "party"
    for index = 1, prefix == "raid" and count or count - 1 do
        local unit = prefix .. index
        local name, realm = UnitName(unit)
        if GuildHelper:CanAccessValues(name, realm) and name then
            local level, classFile, member = self:RosterMember(realm and realm ~= "" and (name .. "-" .. realm) or name)
            if level and not Groups:IsSelfName(member) then tinsert(list, {name = member, class = classFile}) end
        end
    end

    return list
end

function Log:OnEncounterEnd(encounterID, encounterName, success)
    if not GuildHelper:CanAccessValues(encounterID, encounterName, success) then return end
    if success ~= 1 and success ~= true then
        self:Debug("ENCOUNTER_END ohne Erfolg, ignoriert")
        return
    end
    local kind, instanceID, instanceName = self:GetInstance()
    if not kind or type(encounterID) ~= "number" then
        self:Debug("ENCOUNTER_END ignoriert: keine Dungeon-/Raid-Instanz oder ID unlesbar", kind, instanceID)
        return
    end
    self:CollectEncounter(kind, instanceID, instanceName, encounterID, encounterName)
    if GuildHelper.FinalEncounters then
        local value = GuildHelper.FinalEncounters[encounterID]
        self:Debug("Endboss-Daten:", encounterID, value and ("-> Endboss, Wert " .. value) or "-> kein Endboss")
        if value then self:RecordClear(kind, value, instanceName) end
        return
    end
    self:Debug("Keine Endboss-Datei geladen, prüfe Flügel/Encounter Journal")
    if self.WINGS[instanceID] then
        local wing = self:FindWing(instanceID, "encounters", encounterID)
        if wing then self:RecordClear(kind, wing.id, instanceName) end
        return
    end
    if not self:IsFinalBoss(instanceID, encounterID) then return end
    self:RecordClear(kind, instanceID, instanceName)
end

function Log:GetNpcID(guid)
    if type(guid) ~= "string" or not GuildHelper:CanAccessValue(guid) then return nil end
    local unitType, _, _, _, _, npcID = strsplit("-", guid)
    if unitType ~= "Creature" and unitType ~= "Vehicle" then return nil end

    return tonumber(npcID)
end

function Log:GetFinalNPCs(instanceID)
    local finals
    for _, layer in ipairs(self.FINALNPCLAYERS[GuildHelper:GetWoWBuild()] or {}) do
        finals = self.FINALNPCS[layer][instanceID] or finals
    end

    return finals
end

function Log:OnUnitDied(guid)
    if GuildHelper:IsForever() then return end
    local npcID = self:GetNpcID(guid)
    if not npcID then return end
    local kind, instanceID, instanceName = self:GetInstance()
    if kind then self:Debug("Kampflog UNIT_DIED NPC", npcID, "in", instanceID) end
    if kind and self.WINGS[instanceID] then
        local wing = self:FindWing(instanceID, "npcs", npcID)
        if wing then self:RecordClear(kind, wing.id, instanceName) end
        return
    end
    local finals = kind and self:GetFinalNPCs(instanceID)
    if not finals then return end
    for _, finalID in ipairs(finals) do
        if finalID == npcID then
            self:RecordClear(kind, instanceID, instanceName)
            return
        end
    end
end

function Log:RecordClear(kind, instanceID, instanceName)
    local stamp = self:Now()
    self.lastClear = self.lastClear or {}
    if self.lastClear[instanceID] and stamp - self.lastClear[instanceID] < self.CLEARWINDOW then
        self:Debug("Clear übersprungen (schon erfasst):", kind, instanceID)
        return
    end
    self.lastClear[instanceID] = stamp
    local own = self:OwnName()
    if not own then
        self:Debug("Clear übersprungen: eigener Name unbekannt")
        return
    end
    self:Debug("Clear erfasst:", kind, instanceID, instanceName, "als", own)
    local _, classFile = UnitClass("player")
    self:Add(kind, own, instanceID, stamp, true, {class = classFile, run = stamp, instanceName = instanceName})
    self:Send(kind, instanceID, stamp)
    local names = {}
    for _, member in ipairs(self:GetGroupGuildMembers()) do
        self:Add(kind, member.name, instanceID, stamp, true, {class = member.class, run = stamp, instanceName = instanceName})
        tinsert(names, member.name)
    end
    local head = table.concat({"GL", kind, instanceID, stamp}, "~") .. "~"
    local chunk, part = {}, 0
    local function flush()
        if #chunk == 0 then return end
        part = part + 1
        Sync:Send(head .. table.concat(chunk, ","), "logmembers:" .. stamp .. ":" .. part)
        chunk = {}
    end
    for _, name in ipairs(names) do
        if #head + #table.concat(chunk, ",") + #name + 1 > 200 then flush() end
        tinsert(chunk, name)
    end
    flush()
end

function Log:CollectEncounter(kind, instanceID, instanceName, encounterID, encounterName)
    if not GuildHelper.FeedbackShare or not GuildHelper.FeedbackShare:IsDeveloper() then return end
    GHTAB.ENCOUNTERS = GHTAB.ENCOUNTERS or {}
    local build = GuildHelper:IsForever() and "FOREVER" or GuildHelper:GetWoWBuild()
    GHTAB.ENCOUNTERS[build] = GHTAB.ENCOUNTERS[build] or {}
    local instances = GHTAB.ENCOUNTERS[build]
    local instance = instances[instanceID] or {bosses = {}, count = 0}
    instances[instanceID] = instance
    instance.name, instance.kind = instanceName, kind
    local boss = instance.bosses[encounterID]
    if not boss then
        instance.count = instance.count + 1
        boss = {order = instance.count, kills = 0}
        instance.bosses[encounterID] = boss
    end
    boss.name, boss.kills, boss.last = encounterName, boss.kills + 1, self:Now()
    instance.lastKill = encounterID
    print("[GuildHelper]", "Boss erfasst:", tostring(encounterName), encounterID, "in", tostring(instanceName), instanceID, (GuildHelper.FinalEncounters and GuildHelper.FinalEncounters[encounterID] or (not GuildHelper.FinalEncounters and self:IsFinalBoss(instanceID, encounterID))) and "(Endboss)" or "")
end

function Log:GetMaxLevel()
    if GuildHelper:IsForever() then return 60 end
    if GetMaxLevelForPlayerExpansion then
        local level = GetMaxLevelForPlayerExpansion()
        if type(level) == "number" and level > 0 then return level end
    end
    if GetMaxPlayerLevel then
        local level = GetMaxPlayerLevel()
        if type(level) == "number" and level > 0 then return level end
    end
    local list = self:GetLevelList()

    return list[#list] or 60
end

function Log:PrintMaxLevelChat(display, level)
    local text = format("|cffffff00[GuildHelper] %s|r", format(GuildHelper:Trans("LID_LOGLEVEL"), display or "?", level or self:GetMaxLevel()))
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(text, 1, 1, 0)
    else
        print(text)
    end
end

function Log:AnnounceMaxLevelChat(entry)
    if not entry or entry.kind ~= "level" or not entry.exact then return end
    if GuildHelper:GetConfig("MAXLEVELCHAT", true) ~= true then return end
    local maxLevel = self:GetMaxLevel()
    if entry.value ~= maxLevel then return end
    local Notifications = GuildHelper.Notifications
    if Notifications and entry.time < Notifications.started then return end
    if entry.time < self:Now() - 600 then return end
    self.maxLevelAnnounced = self.maxLevelAnnounced or {}
    local seenKey = (entry.name or "") .. ":" .. tostring(maxLevel)
    if self.maxLevelAnnounced[seenKey] then return end
    self.maxLevelAnnounced[seenKey] = true
    local display = entry.display or strsplit("-", entry.full or entry.name or "")
    self:PrintMaxLevelChat(display, maxLevel)
end

function Log:GetLevelList()
    if GuildHelper:IsForever() then return self.LEVELS.CLASSIC end

    return self.LEVELS[GuildHelper:GetWoWBuild()] or self.LEVELS.CLASSIC
end

function Log:GetLevelMilestones()
    if self.milestones then return self.milestones end
    local list = {}
    for _, level in ipairs(self:GetLevelList()) do list[level] = true end
    list[self:GetMaxLevel()] = true
    self.milestones = list

    return list
end

function Log:RosterMember(name)
    local key = Groups:Name(name)
    if not key then return nil end
    for index = 1, GetNumGuildMembers() or 0 do
        local member, _, _, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(index)
        if member and GuildHelper:CanAccessValues(member, level) and Groups:Name(member) == key then return level, classFile, member end
    end
end

function Log:ScanRoster()
    local store = self:GetStore()
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    if not store or total == 0 then return end
    local milestones = self:GetLevelMilestones()
    local now = self:Now()
    local exact = self.live
    local baseline = next(store.roster) ~= nil
    self.scanSeen = self.scanSeen or {}
    local seen, complete = self.scanSeen, true
    wipe(seen)
    local realm = GetRealmName and GetRealmName() or ""
    local names = Groups.nameCacheRealm == realm and Groups.nameCache or nil
    local byShort = {}
    for index = 1, total do
        local name, rankName, rankIndex, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(index)
        local key = false
        if not GuildHelper:AnySecret(name, rankName, rankIndex, level) or GuildHelper:CanAccessValues(name, rankName, rankIndex, level) then
            if name then
                local short = strsplit("-", name)
                if not byShort[short] then byShort[short] = {name, classFile} end
            end
            local cached = names and name ~= nil and names[name]
            if cached == nil then
                key = Groups:Name(name)
                names = Groups.nameCache
            else
                key = cached
            end
        end
        if key and type(level) == "number" and level > 0 and type(rankIndex) == "number" then
            seen[key] = true
            local previous = store.roster[key]
            if previous then
                if previous.level < level then
                    for milestone = previous.level + 1, level do
                        if milestones[milestone] then self:Add("level", name, milestone, now, exact, {class = classFile}) end
                    end
                end
                if previous.rank ~= rankIndex and rankName then
                    self:Add(rankIndex < previous.rank and "promote" or "demote", name, now, now, exact, {class = classFile, rank = rankName})
                end
                previous.level = level
                previous.rank = rankIndex
                previous.class = classFile
                previous.display = name
            else
                if baseline then self:Add("join", name, now, now, exact, {class = classFile}) end
                store.roster[key] = {level = level, rank = rankIndex, class = classFile, display = name}
            end
        else
            complete = false
        end
    end
    self.fullNameCache = {total = total, guild = Sync:GetGuildKey(), byShort = byShort}
    local missing = {}
    for key in pairs(store.roster) do
        if not seen[key] then tinsert(missing, key) end
    end
    local showOffline = not GetGuildRosterShowOffline or GetGuildRosterShowOffline()
    if complete and showOffline and #missing <= max(3, floor(total * 0.1)) then
        for _, key in ipairs(missing) do
            self:Add("leave", store.roster[key].display or key, now, now, exact, {class = store.roster[key].class})
            store.roster[key] = nil
        end
    end
    self.live = true
end

function Log:FullName(shortName)
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    local guild = Sync:GetGuildKey()
    local cache = self.fullNameCache
    if not cache or cache.total ~= total or cache.guild ~= guild then
        local byShort = {}
        for index = 1, total do
            local name, _, _, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(index)
            if name and (not GuildHelper:AnySecret(name, level) or GuildHelper:CanAccessValues(name, level)) then
                local short = strsplit("-", name)
                if not byShort[short] then byShort[short] = {name, classFile} end
            end
        end
        cache = {total = total, guild = guild, byShort = byShort}
        self.fullNameCache = cache
    end
    local entry = cache.byShort[shortName]
    if entry then return entry[1], entry[2] end

    return shortName
end

function Log:CheckProfessions(shortName, professions, own)
    local store = self:GetStore()
    local cap = self:GetProfessionCap()
    if not store or not cap or type(professions) ~= "table" then return end
    local name, classFile = self:FullName(shortName)
    local key = Groups:Name(name)
    if not key then return end
    local known = store.profs[key]
    store.profs[key] = store.profs[key] or {}
    for _, entry in ipairs(professions) do
        local id, rank = Sync:GetProfessionID(entry[1], entry[4]), tonumber(entry[2]) or 0
        if Sync:IsCraftingProfession(id) then
            local previous = store.profs[key][id]
            if known and (previous or 0) < cap and rank >= cap then
                self:Add("profession", name, id, self:Now(), self.live or own, {class = classFile})
            end
            store.profs[key][id] = rank
        end
    end
end

function Log:GetProfessionCap()
    if GuildHelper:IsForever() then return 300 end

    return self.PROFESSIONCAPS[GuildHelper:GetWoWBuild()]
end

function Log:OnAchievement(id)
    local points = self:GetLegacyPoints(id)
    local own = self:OwnName()
    if not points or not own then return end
    local stamp = self:Now()
    local _, classFile = UnitClass("player")
    self:Add("legacy", own, id, stamp, true, {class = classFile})
    self:Send("legacy", id, stamp)
end

Log.CONGRATSOPTIONS = {
    {key = "level", label = "LID_LOGFILTERLEVEL", trans = "LID_LOGLEVELCONGRATS", tokens = {"{level}", "{name}"}},
    {key = "profession", label = "LID_LOGFILTERPROF", trans = "LID_LOGPROFCONGRATS", tokens = {"{skill}", "{profession}", "{name}"}, available = function() return Log:GetProfessionCap() ~= nil end},
    {key = "promote", label = "LID_LOGCONGRATSPROMOTE", trans = "LID_LOGPROMOTECONGRATS", tokens = {"{rank}", "{name}"}},
    {key = "legacy", label = "LID_LOGFILTERLEGACY", trans = "LID_LOGLEGACYCONGRATS", tokens = {"{achievement}", "{name}"}, available = function() return GuildHelper:IsForever() end},
    {key = "dungeon", label = "LID_LOGFILTERDUNGEON", trans = "LID_LOGCLEARCONGRATS", tokens = {"{instance}", "{name}"}},
    {key = "raid", label = "LID_LOGFILTERRAID", trans = "LID_LOGCLEARCONGRATS", tokens = {"{instance}", "{name}"}},
    {key = "cleargroup", label = "LID_LOGCONGRATSGROUP", trans = "LID_LOGCLEARCONGRATSGROUP", tokens = {"{instance}"}},
}

function Log:GetCongratsOption(key)
    for _, option in ipairs(self.CONGRATSOPTIONS) do
        if option.key == key then return option end
    end

    return nil
end

function Log:GetCongratsOptions()
    local list = {}
    for _, option in ipairs(self.CONGRATSOPTIONS) do
        if not option.available or option.available() then tinsert(list, option) end
    end

    return list
end

function Log:GetDefaultCongratsTemplate(key)
    local option = type(key) == "table" and key or self:GetCongratsOption(key)
    if not option then return "" end
    local text = GuildHelper:Trans(option.trans)
    local idx = 0

    return (text:gsub("%%[ds]", function()
        idx = idx + 1

        return option.tokens[idx] or ""
    end))
end

function Log:GetCustomCongratsTemplate(key)
    local raw = GuildHelper:GetConfig("CONGRATS_" .. strupper(key), "")
    if type(raw) ~= "string" then return "" end

    return strtrim(raw)
end

function Log:SetCustomCongratsTemplate(key, text)
    local clean = Groups:CleanText(text or "", 200)
    GuildHelper:SetConfig("CONGRATS_" .. strupper(key), clean)
end

function Log:GetActiveCongratsTemplate(key)
    local custom = self:GetCustomCongratsTemplate(key)
    if custom ~= "" then return custom end

    return self:GetDefaultCongratsTemplate(key)
end

function Log:SplitCongratsName(name)
    local full = Groups:CleanText(name or "", 64)
    local first = full:match("^(%S+)") or full

    return first, full
end

function Log:GetCongratsTokenHint(option)
    local list = {}
    local hasName = false
    for _, token in ipairs(option and option.tokens or {}) do
        tinsert(list, token)
        if token == "{name}" then hasName = true end
    end
    if hasName and GuildHelper:IsForever() then tinsert(list, "{fullname}") end

    return table.concat(list, " ")
end

function Log:GetCongratsSampleVars(key)
    local raw = strsplit("-", self:OwnName() or UnitName("player") or "Player")
    local first, full = self:SplitCongratsName(raw)
    if key == "level" then return {level = self:GetMaxLevel(), name = first, fullname = full} end
    if key == "profession" then
        return {skill = self:GetProfessionCap() or 300, profession = Sync:GetProfessionName(164, "Blacksmithing"), name = first, fullname = full}
    end
    if key == "promote" then
        local rank = GetGuildInfo and select(2, GetGuildInfo("player"))

        return {rank = (type(rank) == "string" and rank ~= "") and rank or "Officer", name = first, fullname = full}
    end
    if key == "legacy" then
        local title = "Legacy"
        local id = self:FindLegacyAchievement() or self.TESTACHIEVEMENT
        if GetAchievementInfo and id then
            local ok, _, name = pcall(GetAchievementInfo, id)
            if ok and type(name) == "string" and name ~= "" then title = name end
        end

        return {achievement = "[" .. title .. "]", name = first, fullname = full}
    end
    if key == "dungeon" then return {instance = "Scholomance", name = first, fullname = full} end
    if key == "raid" then return {instance = GuildHelper:IsForever() and "Hyjal Summit" or "Molten Core", name = first, fullname = full} end
    if key == "cleargroup" then return {instance = GuildHelper:IsForever() and "Hyjal Summit" or "Scholomance"} end

    return {name = first, fullname = full}
end

function Log:PreviewCongrats(option, rawText)
    local key = type(option) == "table" and option.key or option
    local clean = strtrim(rawText or "")
    local template = clean ~= "" and clean or self:GetDefaultCongratsTemplate(key)
    local rendered = self:RenderCongratsTemplate(template, self:GetCongratsSampleVars(key)) or ""

    return (rendered:gsub("{(%a+)}", "|cffff5555{%1}|r"))
end

function Log:RenderCongratsTemplate(template, vars, trimField)
    if type(template) ~= "string" or template == "" then return nil end
    local function fill(values)
        return (template:gsub("{(%a+)}", function(name)
            local value = values[strlower(name)]
            if value ~= nil then return tostring(value) end

            return "{" .. name .. "}"
        end))
    end
    local text = fill(vars)
    if #text <= 255 then return text end
    if trimField and vars[trimField] then
        local copy = {}
        for k, v in pairs(vars) do copy[k] = v end
        copy[trimField] = ""
        local base = fill(copy)
        local room = max(0, 255 - #base)
        if room > 0 then
            copy[trimField] = Groups:CleanText(tostring(vars[trimField]), room)
            text = fill(copy)
            if #text <= 255 then return text end
        end
    end

    return Groups:CleanText(text, 255)
end

function Log:ClearCongratsText(entry)
    local instance = Groups:CleanText(self:ClearName(entry) or "", 120)
    if instance == "" then return nil end
    if entry.members and #entry.members > 1 then
        return self:RenderCongratsTemplate(self:GetActiveCongratsTemplate("cleargroup"), {instance = instance}, "instance")
    end
    local member = entry.members and entry.members[1] or entry
    local first, full = self:SplitCongratsName(member.display or strsplit("-", member.full or member.name or ""))
    if full == "" then
        return self:RenderCongratsTemplate(self:GetActiveCongratsTemplate("cleargroup"), {instance = instance}, "instance")
    end
    local key = entry.kind == "raid" and "raid" or "dungeon"

    return self:RenderCongratsTemplate(self:GetActiveCongratsTemplate(key), {instance = instance, name = first, fullname = full}, "instance")
end

function Log:CongratsText(entry)
    if not entry then return nil end
    if entry.kind == "dungeon" or entry.kind == "raid" then return self:ClearCongratsText(entry) end
    local first, full = self:SplitCongratsName(entry.display or strsplit("-", entry.full or entry.name or ""))
    if full == "" then return nil end
    if entry.kind == "level" then
        local level = tonumber(entry.value)
        if not level or level <= 0 then return nil end

        return self:RenderCongratsTemplate(self:GetActiveCongratsTemplate("level"), {level = level, name = first, fullname = full})
    end
    if entry.kind == "profession" then
        local prof = Groups:CleanText(Sync:GetProfessionName(entry.value, "") or "", 80)
        local cap = self:GetProfessionCap()
        if prof == "" or not cap then return nil end

        return self:RenderCongratsTemplate(self:GetActiveCongratsTemplate("profession"), {skill = cap, profession = prof, name = first, fullname = full}, "profession")
    end
    if entry.kind == "promote" then
        local rank = Groups:CleanText(entry.rank or "", 80)
        if rank == "" then return nil end

        return self:RenderCongratsTemplate(self:GetActiveCongratsTemplate("promote"), {rank = rank, name = first, fullname = full}, "rank")
    end
    if entry.kind ~= "legacy" then return nil end
    local title, link
    if GetAchievementInfo then
        local ok, _, name = pcall(GetAchievementInfo, entry.value)
        if ok and type(name) == "string" and name ~= "" then title = name end
    end
    if title and GetAchievementLink then
        local okLink, value = pcall(GetAchievementLink, entry.value)
        if okLink and type(value) == "string" and value ~= "" then link = value end
    end
    local template = self:GetActiveCongratsTemplate("legacy")
    if link then
        local text = self:RenderCongratsTemplate(template, {achievement = link, name = first, fullname = full})
        if text and #text <= 255 and text:find(link, 1, true) then return text end
    end
    if title then
        return self:RenderCongratsTemplate(template, {achievement = title, name = first, fullname = full}, "achievement")
    end
    if self:GetCustomCongratsTemplate("legacy") ~= "" then
        return self:RenderCongratsTemplate(template, {achievement = "", name = first, fullname = full})
    end
    local fallback = format(GuildHelper:Trans("LID_LOGLEGACYCONGRATSGENERIC"), first)
    if #fallback <= 255 then return fallback end

    return nil
end

function Log:GetLegacyPoints(id)
    if not GuildHelper:IsForever() or not GetAchievementInfo or type(id) ~= "number" then return nil end
    local ok, achievementID, _, points, _, _, _, _, _, flags, _, rewardText, isGuild, _, _, isStatistic = pcall(GetAchievementInfo, id)
    if not ok or achievementID ~= id or isGuild or isStatistic then return nil end
    if type(flags) ~= "number" or floor(flags / self.LEGACYFLAG) % 2 ~= 1 then return nil end
    local rewardPoints = type(rewardText) == "string" and tonumber(rewardText:match("(%d+)"))
    if rewardPoints and rewardPoints >= 1 then return rewardPoints end
    if type(points) == "number" and points >= 1 then return points end

    return 1
end

function Log:OnGuildAchievement(message, sender)
    if type(message) ~= "string" or not GuildHelper:CanAccessValues(message, sender) then return end
    local id = tonumber(message:match("|Hachievement:(%d+)"))
    if not id or not self:GetLegacyPoints(id) then return end
    local _, classFile, member = self:RosterMember(sender)
    self:Add("legacy", member or sender, id, self:Now(), true, {class = classFile})
end

function Log:OnLevelUp(level)
    if type(level) ~= "number" or not self:GetLevelMilestones()[level] then return end
    local own = self:OwnName()
    if not own then return end
    local stamp = self:Now()
    local _, classFile = UnitClass("player")
    self:Add("level", own, level, stamp, true, {class = classFile})
    self:Send("level", level, stamp)
end

Log:RegisterType("death", {
    text = function(entry)
        local zone = entry.zone and entry.zone ~= "" and entry.zone or "?"
        if entry.killer and entry.killer ~= "" then
            return format(GuildHelper:Trans("LID_LOGDEATHKILLER"), entry.short, entry.value or 1, zone, entry.killer)
        end

        return format(GuildHelper:Trans("LID_LOGDEATH"), entry.short, entry.value or 1, zone)
    end
})

function Log:RecordDeath(death)
    if type(death) ~= "table" or not death.name then return end
    self:Add("death", death.name, death.level or 1, death.time or self:Now(), true, {
        class = death.class,
        zone = death.zone,
        killer = death.killer
    })
end

Log:RegisterType("level", {
    text = function(entry) return format(GuildHelper:Trans("LID_LOGLEVEL"), entry.short, entry.value) end,
    receive = function(self, sender, value, stamp)
        if not self:GetLevelMilestones()[value] then return end
        local level, classFile, member = self:RosterMember(sender)
        if not level or level < value - 1 then return end
        self:Add("level", member, value, stamp, true, {class = classFile})
    end
})

Log:RegisterType("legacy", {
    text = function(entry)
        local points = Log:GetLegacyPoints(entry.value) or 1
        local ok, _, name = false, nil, nil
        if GetAchievementInfo then ok, _, name = pcall(GetAchievementInfo, entry.value) end
        if not ok or type(name) ~= "string" or name == "" then
            name = "#" .. tostring(entry.value)
        elseif GetAchievementLink then
            local okLink, link = pcall(GetAchievementLink, entry.value)
            if okLink and type(link) == "string" and link ~= "" then name = link end
        end
        return format(GuildHelper:Trans(points == 1 and "LID_LOGLEGACY" or "LID_LOGLEGACYS"), entry.short, name, points)
    end,
    receive = function(self, sender, value, stamp)
        if not self:GetLegacyPoints(value) then return end
        local level, classFile, member = self:RosterMember(sender)
        if not level then return end
        self:Add("legacy", member, value, stamp, true, {class = classFile})
    end
})

Log:RegisterType("profession", {
    text = function(entry)
        return format(GuildHelper:Trans("LID_LOGPROF"), entry.short, Sync:GetProfessionName(entry.value, "?"), Log:GetProfessionCap() or 0)
    end
})

Log:RegisterType("join", {text = function(entry) return format(GuildHelper:Trans("LID_LOGJOIN"), entry.short) end})
Log:RegisterType("leave", {text = function(entry) return format(GuildHelper:Trans("LID_LOGLEAVE"), entry.short) end})
Log:RegisterType("promote", {filter = "rank", text = function(entry) return format(GuildHelper:Trans("LID_LOGPROMOTE"), entry.short, entry.rank or "?") end})
Log:RegisterType("demote", {filter = "rank", text = function(entry) return format(GuildHelper:Trans("LID_LOGDEMOTE"), entry.short, entry.rank or "?") end})

for _, clearKind in ipairs({"dungeon", "raid"}) do
    local kind = clearKind
    Log:RegisterType(kind, {
        group = true,
        text = function(entry)
            return format(GuildHelper:Trans((entry.count or 1) > 1 and "LID_LOGCLEARS" or "LID_LOGCLEAR"), entry.short, Log:ClearName(entry))
        end,
        receive = function(self, sender, value, stamp)
            local level, classFile, member = self:RosterMember(sender)
            if level then self:Add(kind, member, value, stamp, true, {class = classFile, run = stamp}) end
        end
    })
end

Log.FILTERS = {
    {key = "level", label = "LID_LOGFILTERLEVEL"},
    {key = "join", label = "LID_LOGFILTERJOIN"},
    {key = "leave", label = "LID_LOGFILTERLEAVE"},
    {key = "rank", label = "LID_LOGFILTERRANK"},
    {key = "profession", label = "LID_LOGFILTERPROF", available = function() return Log:GetProfessionCap() ~= nil end},
    {key = "legacy", label = "LID_LOGFILTERLEGACY", available = function() return GuildHelper:IsForever() end},
    {key = "dungeon", label = "LID_LOGFILTERDUNGEON"},
    {key = "raid", label = "LID_LOGFILTERRAID"},
    {key = "death", label = "LID_LOGFILTERDEATH", available = function() return GuildHelper.Hardcore ~= nil and GuildHelper.Hardcore:IsActive() end}
}

function Log:ParseDate(text, endOfDay)
    text = strtrim(text or "")
    if text == "" then return nil end
    local day, month, year = text:match("^(%d%d?)%.(%d%d?)%.(%d%d%d%d)$")
    if not day then year, month, day = text:match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$") end
    day, month, year = tonumber(day), tonumber(month), tonumber(year)
    if not day or month < 1 or month > 12 or day < 1 or day > 31 or year < 2000 or year > 2100 then return false end
    local stamp = time({year = year, month = month, day = day, hour = 0})

    return endOfDay and stamp + 86400 - 1 or stamp
end

function Log:UpdateRange()
    if not self.from or not self.to then return end
    local from, to = self:ParseDate(self.from:GetText()), self:ParseDate(self.to:GetText(), true)
    for box, value in pairs({[self.from] = from, [self.to] = to}) do
        if value == false then box:SetTextColor(1, 0.3, 0.3) else box:SetTextColor(Theme:GetColor("text")) end
    end
    local nextFrom, nextTo = from or nil, to or nil
    if self.rangeFrom == nextFrom and self.rangeTo == nextTo then return end
    self.rangeFrom, self.rangeTo = nextFrom, nextTo
    self:Refresh()
end

function Log:CreateDateBox(content, label)
    local text = Theme:Text(content, 12, "muted")
    Theme:SetTrans(text, label)
    local box = Groups:CreateBox(content, 10)
    box:SetSize(92, 24)
    box:SetScript("OnTextChanged", function() self:UpdateRange() end)
    box:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(sel) sel:SetText("") sel:ClearFocus() end)
    text:SetPoint("RIGHT", box, "LEFT", -8, 0)

    return box, text
end

function Log:OwnName()
    local name = Sync:GetOwnName()
    if type(name) == "string" and name ~= "" then return name end

    return Groups:Self()
end

function Log:IsHidden(filter)
    local hidden = GuildHelper:GetConfig("LOGHIDDEN", {})

    return hidden[filter] == true
end

function Log:ToggleFilter(filter)
    local hidden = GuildHelper:GetConfig("LOGHIDDEN", {})
    hidden[filter] = not hidden[filter] or nil
    self:Refresh()
end

function Log:FindLegacyAchievement()
    if not GuildHelper:IsForever() or type(GetCategoryList) ~= "function" or type(GetCategoryNumAchievements) ~= "function" then return nil end
    local okList, categories = pcall(GetCategoryList)
    if not okList or type(categories) ~= "table" then return nil end
    local found = {}
    for _, category in ipairs(categories) do
        local okCount, count = pcall(GetCategoryNumAchievements, category, true)
        for index = 1, okCount and tonumber(count) or 0 do
            local ok, id = pcall(GetAchievementInfo, category, index)
            if ok and type(id) == "number" and self:GetLegacyPoints(id) then tinsert(found, id) end
        end
    end
    if #found == 0 then return nil end

    return found[random(1, #found)]
end

function Log:RandomGuildMember()
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    for _ = 1, 10 do
        local name, _, _, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(random(1, max(1, total)))
        if name and GuildHelper:CanAccessValues(name, level) and not Groups:IsSelfName(name) then return name, classFile end
    end
end

function Log:AddTestEntries()
    local name = self:OwnName()
    if not name then return end
    local _, classFile = UnitClass("player")
    local rank = GetGuildInfo and select(2, GetGuildInfo("player")) or "?"
    local now = self:Now()
    local samples = {
        {kind = "level", value = self:GetLevelList()[1]},
        {kind = "level", value = self:GetLevelList()[#self:GetLevelList()]},
        {kind = "join"},
        {kind = "promote", rank = rank},
        {kind = "demote", rank = rank},
        {kind = "profession", value = 164},
        {kind = "legacy", value = self:FindLegacyAchievement() or self.TESTACHIEVEMENT},
        {kind = "leave"}
    }
    local zone = GetRealZoneText and GetRealZoneText() or "?"
    self.testPress = (self.testPress or 0) + 1
    local press = self.testPress
    for _, kind in ipairs({"dungeon", "raid"}) do
        tinsert(samples, {kind = kind, value = press, instanceName = zone})
        for _ = 1, kind == "raid" and 4 or 2 do
            local member, memberClass = self:RandomGuildMember()
            if member then tinsert(samples, {kind = kind, value = press, instanceName = zone, member = member, memberClass = memberClass}) end
        end
    end
    for index, sample in ipairs(samples) do
        self.testSerial = (self.testSerial or 0) + 1
        local sampleName = sample.member or name
        sample.name, sample.class, sample.time, sample.exact = Groups:Name(sampleName) or sampleName, sample.memberClass or classFile, now, index % 2 == 1 or nil
        sample.display, sample.full = strsplit("-", sampleName), sampleName
        sample.order = self.testSerial
        sample.value = sample.value or now
        tinsert(self.testEntries, sample)
    end
    self:Refresh()
end

function Log:FormatName(entry, plain)
    local short = entry.display or strsplit("-", entry.name)
    local color = Theme:GetClassColor(entry.class)
    if not plain then short = format("|Hplayer:%s|h[%s]|h", entry.full or entry.display or entry.name, short) end
    if color then short = format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, short) end
    local devTag = GuildHelper.Members and GuildHelper.Members:DevTag(nil, entry.full or entry.display or entry.name) or ""

    return devTag .. short
end

function Log:FormatEntry(entry)
    local definition = self.types[entry.kind]
    local view = {}
    for field, data in pairs(entry) do view[field] = data end
    if entry.members and #entry.members > 1 then
        view.count = #entry.members
        view.short = "|cffffd100|Hghlog:players|h[" .. format(GuildHelper:Trans("LID_LOGPLAYERS"), view.count) .. "]|h|r"
    else
        view.short = self:FormatName(entry.members and entry.members[1] or entry)
    end

    return definition.text(view)
end

function Log:ShowPlayers(owner, entry)
    if not entry or not entry.members then return end
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    GameTooltip:AddLine(format(GuildHelper:Trans("LID_LOGPLAYERS"), #entry.members))
    local names = {}
    for _, member in ipairs(entry.members) do tinsert(names, {sort = strlower(member.display or member.name), text = self:FormatName(member, true)}) end
    table.sort(names, function(a, b) return a.sort < b.sort end)
    for _, name in ipairs(names) do GameTooltip:AddLine(name.text) end
    GameTooltip:Show()
end

function Log:FindMember(name)
    local Members = GuildHelper.Members
    local key = Groups:Name(name)
    if not key then return nil end
    if #Members.list == 0 then Members:Scan() end
    for _, member in ipairs(Members.list) do
        if Groups:Name(member.name) == key then return member end
    end
end

function Log:EnableLinks(line)
    if not line or line.logLinks or not line.SetHyperlinksEnabled then return end
    line.logLinks = true
    line:SetHyperlinksEnabled(true)
    line:SetScript("OnHyperlinkClick", function(sel, link, text, button)
        if strsub(link, 1, 6) == "ghlog:" then return end
        local player = link:match("^player:(.+)$")
        if not player then
            if SetItemRef then SetItemRef(link, text, button) end
            return
        end
        local member = self:FindMember(player)
        if button == "RightButton" then
            if member then GuildHelper.Members:OpenPlayerMenu(member, sel) end
        elseif member then
            GuildHelper.Members:Whisper(member)
        end
    end)
    line:SetScript("OnHyperlinkEnter", function(sel, link)
        if strsub(link, 1, 6) == "ghlog:" then
            self:ShowPlayers(sel, sel.logEntry)
            return
        end
        if strsub(link, 1, 12) ~= "achievement:" then return end
        GameTooltip:SetOwner(sel, "ANCHOR_CURSOR")
        pcall(GameTooltip.SetHyperlink, GameTooltip, link)
        GameTooltip:Show()
    end)
    line:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
end

function Log:RenderVisible()
    local card = self.card
    if not card or not card:IsVisible() then return end
    local entries = self.visibleEntries or {}
    local lineH = Dashboard.LINE
    local scrollTop = card.scroll:GetVerticalScroll() or 0
    local viewHeight = card.scroll:GetHeight() or 0
    if viewHeight <= 0 then viewHeight = 500 end
    local first = max(1, floor(scrollTop / lineH) + 1)
    local last = min(#entries, ceil((scrollTop + viewHeight) / lineH) + 1)
    local slot = 0
    for index = first, last do
        slot = slot + 1
        local entry = entries[index]
        local stamp = date("%d.%m.%Y %H:%M", entry.time)
        Dashboard:SetLine(card, slot, self:FormatEntry(entry), entry.exact and stamp or ("~" .. stamp))
        local line = card.lines[slot]
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, -(index - 1) * lineH)
        line:SetPoint("TOPRIGHT", card.body, "TOPRIGHT", 0, -(index - 1) * lineH)
        self:EnableLinks(line)
        line.logEntry = entry
    end
    for index = slot + 1, #card.lines do
        local line = card.lines[index]
        line.member = nil
        line.logEntry = nil
        line:Hide()
    end
end

function Log:Refresh()
    local card = self.card
    if not card or not card:IsVisible() then return end
    for key, pill in pairs(self.filterPills) do
        GuildHelper.Members:SetPillActive(pill, not self:IsHidden(key))
    end
    local entries = self:GetEntries()
    self.visibleEntries = entries
    card.body:SetHeight(max(1, #entries * Dashboard.LINE))
    card.scroll:SetVerticalScroll(min(card.scroll:GetVerticalScroll(), card.scroll:GetVerticalScrollRange()))
    self:RenderVisible()
    self.empty:SetShown(#entries == 0)
end

function Log:Build(content)
    local Window = GuildHelper.Window
    local title = Window:CreatePageTitle(content, "LID_GUILDLOG")
    self.filterPills = {}
    local previous
    for _, filter in ipairs(self.FILTERS) do
        if not filter.available or filter.available() then
            local key = filter.key
            local pill = GuildHelper.Members:CreatePill(content, GuildHelper:Trans(filter.label))
            if previous then
                pill:SetPoint("LEFT", previous, "RIGHT", 8, 0)
            else
                pill:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -66)
            end
            pill:SetScript("OnClick", function() self:ToggleFilter(key) end)
            pill.label = filter.label
            self.filterPills[key] = pill
            previous = pill
        end
    end
    local toLabel
    self.to, toLabel = self:CreateDateBox(content, "LID_LOGTO")
    self.to:SetPoint("TOPRIGHT", content, "TOPRIGHT", -Window.MARGIN, -68)
    self.from = self:CreateDateBox(content, "LID_LOGFROM")
    self.from:SetPoint("RIGHT", toLabel, "LEFT", -14, 0)
    self.dateHint = Theme:Text(content, 11, "muted")
    self.dateHint:SetPoint("TOPRIGHT", self.to, "BOTTOMRIGHT", 0, -2)
    Theme:SetTrans(self.dateHint, "LID_LOGDATEHINT")
    local card = Dashboard:CreateCard(content, "LID_LOGENTRIES")
    card:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -110)
    card:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.MARGIN, 16)
    Dashboard:CreateList(card)
    card.scrollPage = function() end
    card.scroll:HookScript("OnVerticalScroll", function() self:RenderVisible() end)
    card.scroll:HookScript("OnSizeChanged", function() self:RenderVisible() end)
    self.card = card
    self.empty = Theme:Text(card, 13, "muted")
    self.empty:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -40)
    Theme:SetTrans(self.empty, "LID_LOGEMPTY")
    self.hint = Theme:Text(content, 11, "muted")
    self.hint:SetPoint("LEFT", title, "RIGHT", 16, -1)
    Theme:SetTrans(self.hint, "LID_LOGHINT")
    self.test = GuildHelper.Members:CreateButton(content, "LID_LOGTEST")
    if not Theme:IsNative() and Window.closeButton then
        self.test:SetPoint("RIGHT", Window.closeButton, "LEFT", -10, 0)
    else
        self.test:SetPoint("TOPRIGHT", content, "TOPRIGHT", -Window.MARGIN, -26)
    end
    self.test:SetWidth(max(120, self.test.text:GetStringWidth() + 32))
    self.test:SetScript("OnClick", function() self:AddTestEntries() end)
    content.OnPageShow = function()
        self.test:SetShown(GuildHelper.FeedbackShare ~= nil and GuildHelper.FeedbackShare:IsDeveloper())
        self:ScanRoster()
        self:Refresh()
    end
end

function Log:DebugValue(value)
    if not GuildHelper:CanAccessValue(value) then return "<geheim>" end

    return tostring(value)
end

function Log:Debug(...)
    if not self.debug then return end
    local parts = {}
    for index = 1, select("#", ...) do parts[index] = self:DebugValue(select(index, ...)) end
    print("|cff33ff99[GuildHelper Log]|r " .. table.concat(parts, " "))
end

function Log:SetDebug(enabled)
    self.debug = enabled and true or nil
    GuildHelper:SetConfig("LOGDEBUG", self.debug == true)
    self.debugEvents = self.debugEvents or CreateFrame("Frame")
    for _, event in ipairs({"ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "UNIT_DIED", "PARTY_KILL"}) do
        if self.debug then pcall(self.debugEvents.RegisterEvent, self.debugEvents, event) else pcall(self.debugEvents.UnregisterEvent, self.debugEvents, event) end
    end
    self.debugEvents:SetScript("OnEvent", function(_, event, ...)
        local kind, instanceID, instanceName = self:GetInstance()
        self:Debug(event, ...)
        self:Debug("  Instanz:", instanceName or "-", instanceID or "-", kind or "keine Dungeon-/Raid-Instanz")
    end)
    print("|cff33ff99[GuildHelper Log]|r Debug " .. (self.debug and "an" or "aus"))
end

GuildHelper:AddSlash("ghlogdebug", function()
    if not GuildHelper.FeedbackShare or not GuildHelper.FeedbackShare:IsDeveloper() then return end
    Log:SetDebug(not Log.debug)
end)

Log.events = CreateFrame("Frame")
Log.events:RegisterEvent("GUILD_ROSTER_UPDATE")
for _, event in ipairs({"PLAYER_LEVEL_UP", "ACHIEVEMENT_EARNED", "CHAT_MSG_GUILD_ACHIEVEMENT", "ENCOUNTER_END"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then Log.events:RegisterEvent(event) end
end
if not GuildHelper:IsForever() and Log.FINALNPCLAYERS[GuildHelper:GetWoWBuild()] and CombatLogGetCurrentEventInfo then
    pcall(Log.events.RegisterEvent, Log.events, "COMBAT_LOG_EVENT_UNFILTERED")
end
Log.events:RegisterEvent("PLAYER_LOGIN")
Log.events:SetScript("OnEvent", function(_, event, arg1, arg2, _, _, arg5)
    if event == "PLAYER_LOGIN" then
        if GuildHelper:GetConfig("LOGDEBUG", false) == true and GuildHelper.FeedbackShare and GuildHelper.FeedbackShare:IsDeveloper() then Log:SetDebug(true) end
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local _, subEvent, _, _, _, _, _, destGUID = CombatLogGetCurrentEventInfo()
        if GuildHelper:CanAccessValues(subEvent, destGUID) and subEvent == "UNIT_DIED" then Log:OnUnitDied(destGUID) end
    elseif event == "ENCOUNTER_END" then
        Log:OnEncounterEnd(arg1, arg2, arg5)
    elseif event == "PLAYER_LEVEL_UP" then
        Log:OnLevelUp(arg1)
    elseif event == "ACHIEVEMENT_EARNED" then
        Log:OnAchievement(arg1)
    elseif event == "CHAT_MSG_GUILD_ACHIEVEMENT" then
        Log:OnGuildAchievement(arg1, arg2)
    elseif not Log.scanQueued then
        Log.scanQueued = true
        C_Timer.After(Log.SCANDELAY, function()
            Log.scanQueued = nil
            Log:ScanRoster()
        end)
    end
end)
hooksecurefunc(Sync, "Store", function(_, shortName, _, professions, own) Log:CheckProfessions(shortName, professions, own) end)
GuildHelper.Window:SetPageBuilder("log", function(content) Log:Build(content) end)
GuildHelper.Window:OnRebuild(function() Log.card = nil end)
GuildHelper.Theme:OnRefresh(function() Log:Refresh() end)
