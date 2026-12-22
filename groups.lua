local _, GuildHelper = ...
local Groups = {}
GuildHelper.Groups = Groups
Groups.live = {}
Groups.seen = {}
Groups.sent = {}
Groups.applySent = {}
Groups.signupSnapshots = {}
Groups.extraSnapshots = {}
Groups.signupSerial = 0
Groups.reserveRole = "DAMAGER"
Groups.mode = "L"
Groups.modes = {
    {value = "L", label = "LID_GROUPLIVE"},
    {value = "P", label = "LID_GROUPPLANNED"},
    {value = "Q", label = "LID_GROUPQUEST"},
    {value = "Z", label = "LID_ZONE"}
}
Groups.raidModes = {
    {value = "R", label = "LID_RAIDLIVE"},
    {value = "S", label = "LID_RAIDPLANNED"},
    {value = "H", label = "LID_RAIDHISTORY"},
    {value = "T", label = "LID_RAIDLOOTTAB"}
}
Groups.sharedQuests = {}
Groups.watchNotified = {}
Groups.watchedBy = {}
Groups.watchBuffers = {}
Groups.watchSerial = 0
Groups.WATCHTTL = 3600
Groups.WATCHOFFLINEGRACE = 600
Groups.WATCHNOTELIMIT = 60
Groups.WATCHMAX = 15
Groups.WATCHQUERYCOOLDOWN = 300
Groups.WATCHANSWERCOOLDOWN = 300
Groups.WATCHEDITCOOLDOWN = 5
Groups.WATCHDEBOUNCE = 3.5
Groups.pageModes = {groups = "L", raids = "R"}
Groups.draft = {
    R = {note = ""},
    S = {note = "", TANK = 0, HEALER = 0, DAMAGER = 0, hour = 20, minute = 0},
    Q = {note = ""},
    Z = {note = ""},
    L = {
        note = ""
    },
    P = {
        note = "",
        TANK = 1,
        HEALER = 1,
        DAMAGER = 3,
        hour = 20,
        minute = 0
    }
}

Groups.TTL = 95
Groups.INTERVAL = 30
Groups.PLANINTERVAL = 60
Groups.KEEP = 3600
Groups.DAYS = 14
Groups.MAXPLANNED = 5
Groups.MAXACTIVITIES = 6
Groups.MAXRESERVED = 39
Groups.CATEGORY = 2
Groups.RAIDCATEGORY = 3
Groups.raidSizes = {[10] = true, [20] = true, [25] = true, [30] = true, [40] = true}
Groups.ROW = 66
Groups.roleOrder = {TANK = 1, HEALER = 2, DAMAGER = 3, NONE = 4}
Groups.statuses = {
    [0] = {name = "CALENDAR_STATUS_INVITED", color = "muted"},
    [1] = {name = "CALENDAR_STATUS_ACCEPTED", color = "online", slot = true},
    [2] = {name = "CALENDAR_STATUS_DECLINED", color = "muted"},
    [3] = {name = "CALENDAR_STATUS_CONFIRMED", color = "online", slot = true},
    [4] = {name = "CALENDAR_STATUS_OUT", color = "muted"},
    [5] = {name = "CALENDAR_STATUS_STANDBY", color = "accent"},
    [6] = {name = "CALENDAR_STATUS_SIGNEDUP", color = "text"},
    [8] = {name = "CALENDAR_STATUS_TENTATIVE", color = "accent"}
}
Groups.statusMenu = {1, 2, 3, 4, 5, 6}
Groups.moderatorMenu = {3, 4, 5, 8}
Groups.CONFIRMED = 3
Groups.SIGNEDUP = 6
Groups.INVITED = 0
Groups.MAXINVITETRIES = 3
Groups.INVITEWAIT = 15
Groups.CALENDARBUSY = 5
Groups.CALENDARWAIT = 15
Groups.statusOrder = {0, 1, 2, 3, 4, 5, 6, 8}
Groups.answered = {[1] = true, [3] = true, [4] = true, [5] = true, [6] = true, [8] = true}
Groups.WEEKDAYS = {"WEEKDAY_SUNDAY", "WEEKDAY_MONDAY", "WEEKDAY_TUESDAY", "WEEKDAY_WEDNESDAY", "WEEKDAY_THURSDAY", "WEEKDAY_FRIDAY", "WEEKDAY_SATURDAY"}
function Groups:Name(name)
    if type(name) ~= "string" or name == "" or not GuildHelper:CanAccessValue(name) then return nil end
    local realm = GetRealmName and GetRealmName() or ""
    local cache = self.nameCache
    if cache == nil then
        cache = {}
        self.nameCache = cache
        self.nameCacheSize = 0
        self.nameCacheRealm = realm
    elseif self.nameCacheRealm ~= realm then
        wipe(cache)
        self.nameCacheSize = 0
        self.nameCacheRealm = realm
    end
    local cached = cache[name]
    if cached ~= nil then return cached or nil end
    local result = false
    if #name <= 96 and not name:find("[~|%c#]") then
        local full = name
        if not full:find("-", 1, true) then
            full = full .. "-" .. realm:gsub("%s", "")
        end
        result = strlower(full:gsub("%s", ""))
    end
    if self.nameCacheSize >= 4000 then
        wipe(cache)
        self.nameCacheSize = 0
    end
    cache[name] = result
    self.nameCacheSize = self.nameCacheSize + 1

    return result or nil
end

function Groups:Self()
    local name, realm = (UnitFullName or UnitName)("player")

    return self:Name(name and (name .. "-" .. ((realm and realm ~= "") and realm or GetRealmName() or "")) or UnitName("player"))
end

function Groups:GetSelfKeys()
    local realm = GetRealmName and GetRealmName() or ""
    local member = GuildHelper.Members and GuildHelper.Members.GetSelf and GuildHelper.Members:GetSelf()
    local selfSender = self.selfSender
    local hasRoster = (GetNumGuildMembers and GetNumGuildMembers() or 0) > 0
    local cache = self.selfKeysCache
    if cache and cache.realm == realm and cache.member == member and cache.selfSender == selfSender and cache.hasRoster == hasRoster then
        return cache.keys
    end
    local keys = {}
    local own = self:Self()
    if own then keys[own] = true end
    if selfSender then keys[selfSender] = true end
    local characterKey = GuildHelper:GetPlayerCharacterKey()
    local ck = characterKey and self:Name(characterKey)
    if ck then keys[ck] = true end
    local mk = member and self:Name(member.name)
    if mk then keys[mk] = true end
    local ownName = GuildHelper.Sync and GuildHelper.Sync:GetOwnName()
    local ok = ownName and self:Name(ownName)
    if ok then keys[ok] = true end
    if own then
        self.selfKeysCache = {realm = realm, member = member, selfSender = selfSender, hasRoster = hasRoster, keys = keys}
    end

    return keys
end

function Groups:IsSelfName(name)
    local key = self:Name(name)
    if not key then return false end

    return self:GetSelfKeys()[key] == true
end

function Groups:IsOwn(entry)
    return entry ~= nil and entry.owner == self:Self()
end

function Groups:CleanText(value, limit)
    local text = (value or ""):gsub("[~|%c]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
    local size = min(#text, max(0, limit))
    while size > 0 and text:byte(size + 1) and text:byte(size + 1) >= 128 and text:byte(size + 1) < 192 do
        size = size - 1
    end

    return text:sub(1, size)
end

function Groups:CheckGuild()
    local guild = GuildHelper.Sync:GetGuildKey()
    if guild ~= self.guild then
        self.guild = guild
        self.live = {}
        self.seen = {}
        self.sent = {}
        self.applySent = {}
        self.signupSnapshots = {}
        self.extraSnapshots = {}
        self.selected = nil
        self.draft.P.editing, self.draft.S.editing = nil, nil
        self.lastQuery = nil
        self.lastQuestRequest = nil
        self.watchedBy = {}
        self.watchBuffers = {}
        self.lastWatchRequest = nil
        self.lastWatchSend = nil
        self.lastWatchEditSend = nil
        self.lastWatchSig = nil
        self.watchSentNonEmpty = nil
        self.watchNeedsClear = nil
        self.watchAnswerPending = nil
        self.viewedListings = nil
        self.announcements = {}
    end

    return guild ~= nil
end

function Groups:GetViewedListings()
    if not self.guild then return end
    if not self.viewedListings then
        GHTABPC = GHTABPC or {}
        GHTABPC.GROUPSVIEWED = GHTABPC.GROUPSVIEWED or {}
        GHTABPC.GROUPSVIEWED[self.guild] = GHTABPC.GROUPSVIEWED[self.guild] or {}
        self.viewedListings = GHTABPC.GROUPSVIEWED[self.guild]
        local cutoff = time() - (self.DAYS + 2) * 86400
        for key, stamp in pairs(self.viewedListings) do
            if stamp < cutoff then self.viewedListings[key] = nil end
        end
    end
    return self.viewedListings
end

function Groups:CountUnread()
    local counts = {groups = 0, raids = 0}
    if not self:CheckGuild() then return counts end
    local viewed = self:GetViewedListings()
    for _, listings in ipairs({self.live, self:GetPlanned()}) do
        for key, entry in pairs(listings) do
            local page = self:GetPageForMode(self:GetListingMode(entry))
            if self:IsOwn(entry) then
                for _, applicant in pairs(entry.applicants or {}) do
                    if applicant.unread then counts[page] = counts[page] + 1 end
                end
            elseif not viewed[key] then
                counts[page] = counts[page] + 1
            end
        end
    end

    return counts
end

function Groups:GetPlanned()
    if not self.guild then return nil end
    GHTAB = GHTAB or {}
    GHTAB.GROUPS = GHTAB.GROUPS or {}
    GHTAB.GROUPS[self.guild] = GHTAB.GROUPS[self.guild] or {}

    return GHTAB.GROUPS[self.guild]
end

function Groups:GetStore(kind)
    if kind == "P" then return self:GetPlanned() end

    return self.live
end

function Groups:Find(key)
    if not key then return nil end
    local planned = self:GetPlanned()

    return self.live[key] or (planned and planned[key])
end

function Groups:GetActivityMode(key)
    local prefix = key:sub(1, 1)
    if prefix == "q" then return "Q" end
    if prefix == "z" then return "Z" end
    if prefix == "r" then return "R" end

    return "L"
end

function Groups:GetListingMode(entry)
    local mode = self:GetActivityMode(entry.activity)
    if entry.kind == "P" then return mode == "R" and "S" or "P" end

    return mode
end

function Groups:IsPlanned(mode)
    return mode == "P" or mode == "S"
end

function Groups:GetPageForMode(mode)
    return (mode == "R" or mode == "S" or mode == "H" or mode == "T") and "raids" or "groups"
end

function Groups:IsHistoryMode()
    return self.mode == "H"
end

function Groups:IsLootMode()
    return self.mode == "T"
end

function Groups:GetWatchMap()
    GHTABPC = GHTABPC or {}
    GHTABPC.GROUPWATCH = GHTABPC.GROUPWATCH or {}

    return GHTABPC.GROUPWATCH
end

function Groups:GetWatchNotes()
    GHTABPC = GHTABPC or {}
    GHTABPC.GROUPWATCHNOTES = GHTABPC.GROUPWATCHNOTES or {}

    return GHTABPC.GROUPWATCHNOTES
end

function Groups:GetWatchRoles()
    GHTABPC = GHTABPC or {}
    GHTABPC.GROUPWATCHROLES = GHTABPC.GROUPWATCHROLES or {}

    return GHTABPC.GROUPWATCHROLES
end

function Groups:ToggleWatchRole(role)
    if not GuildHelper.Specs or not GuildHelper.Specs:GetRole(role) then return false end
    local roles = self:GetWatchRoles()
    roles[role] = not roles[role] and true or nil
    if next(self:GetWatchMap()) ~= nil then
        self:TouchOwnWatch()
        self:ScheduleWatchBroadcast()
    end

    return true
end

function Groups:IsValidWatchKey(key)
    if type(key) ~= "string" or key == "" or #key > 24 then return false end

    return key:match("^[ader][%w:]+$") ~= nil
end

function Groups:GetWatchNote(key)
    if not key then return "" end

    return self:GetWatchNotes()[key] or ""
end

function Groups:TouchOwnWatch(stamp)
    GHTABPC = GHTABPC or {}
    if next(self:GetWatchMap()) ~= nil then
        GHTABPC.GROUPWATCHSEEN = stamp or time()
    else
        GHTABPC.GROUPWATCHSEEN = nil
    end
end

function Groups:CheckOwnWatchExpiry()
    if self.ownWatchChecked then return false end
    self.ownWatchChecked = true
    local map = self:GetWatchMap()
    if next(map) == nil then
        GHTABPC.GROUPWATCHSEEN = nil

        return false
    end
    local now = time()
    local seen = GHTABPC and GHTABPC.GROUPWATCHSEEN
    if type(seen) == "number" and seen > 0 and now - seen > self.WATCHOFFLINEGRACE then
        local elapsed = now - seen
        wipe(map)
        wipe(self:GetWatchNotes())
        GHTABPC.GROUPWATCHSEEN = nil
        if elapsed <= self.WATCHOFFLINEGRACE + 180 then
            C_Timer.After(6, function()
                if next(Groups:GetWatchMap()) == nil and Groups:CheckGuild() then
                    GuildHelper.Sync:Send("GW~0", "GW~0")
                end
            end)
        end

        return true
    end
    GHTABPC.GROUPWATCHSEEN = now

    return false
end

function Groups:GetLiveOnlineRoster()
    if not GetNumGuildMembers or not GetGuildRosterInfo then return nil end
    local total = GetNumGuildMembers() or 0
    if total <= 0 then return nil end
    local online = {}
    for index = 1, total do
        local name, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(index)
        if name and GuildHelper:CanAccessValues(name, isOnline) and isOnline then
            local key = self:Name(name)
            if key then online[key] = true end
        end
    end

    return online
end

function Groups:TickWatches(now, stamp, rosterOnly)
    if not rosterOnly then
        if self.lastWatchTick and now - self.lastWatchTick < 30 then return end
        self.lastWatchTick = now
        if not self.lastWatchTouch or now - self.lastWatchTouch >= 60 then
            self.lastWatchTouch = now
            self:TouchOwnWatch(stamp)
        end
    end
    if next(self.watchedBy) == nil then return end
    local Members = GuildHelper.Members
    local liveOnline = Members and Members.rosterDirty and self:GetLiveOnlineRoster() or nil
    for key, data in pairs(self.watchedBy) do
        if now - (data.time or 0) > self.WATCHTTL then
            self.watchedBy[key] = nil
        else
            local isOnline
            if liveOnline then
                local lookupKey = self:Name(data.name) or key
                isOnline = liveOnline[lookupKey] == true
            elseif Members then
                local member = Members:FindByName(data.name)
                if member then isOnline = member.online == true end
            end
            if isOnline == true then
                data.offlineSince = nil
            elseif isOnline == false then
                data.offlineSince = data.offlineSince or now
                if now - data.offlineSince > self.WATCHOFFLINEGRACE then
                    self.watchedBy[key] = nil
                end
            end
        end
    end
end

function Groups:SetWatchNote(key, text)
    if not self:IsValidWatchKey(key) or not self:GetWatchMap()[key] then return end
    local notes = self:GetWatchNotes()
    local cleaned = self:CleanText(text, self.WATCHNOTELIMIT)
    local value = cleaned ~= "" and cleaned or nil
    if notes[key] == value then return end
    notes[key] = value
    self:TouchOwnWatch()
    self:ScheduleWatchBroadcast()
end

function Groups:ToggleWatch(key)
    if not self:IsValidWatchKey(key) then return false end
    local map = self:GetWatchMap()
    local notes = self:GetWatchNotes()
    if map[key] then
        map[key] = nil
        notes[key] = nil
        self.watchNeedsClear = true
        self:TouchOwnWatch()
        self:ScheduleWatchBroadcast()

        return true
    end
    local total = 0
    for _, on in pairs(map) do
        if on then total = total + 1 end
    end
    if total >= self.WATCHMAX then return false end
    map[key] = true
    self:TouchOwnWatch()
    self:ScheduleWatchBroadcast()

    return true
end

function Groups:ClearWatched(raid)
    local map = self:GetWatchMap()
    local notes = self:GetWatchNotes()
    local changed = false
    for key, on in pairs(map) do
        if on then
            local isRaid = key:sub(1, 1) == "r"
            if (raid and isRaid) or (not raid and not isRaid) then
                map[key] = nil
                notes[key] = nil
                changed = true
            end
        end
    end
    if changed then
        self.watchNeedsClear = true
        self:TouchOwnWatch()
        self:ScheduleWatchBroadcast()
    end

    return changed
end

function Groups:CountWatched(raid)
    local count = 0
    for key, on in pairs(self:GetWatchMap()) do
        if on then
            local isRaid = key:sub(1, 1) == "r"
            if (raid and isRaid) or (not raid and not isRaid) then count = count + 1 end
        end
    end

    return count
end

function Groups:GetOwnWatchedList(raid)
    local map = self:GetWatchMap()
    local notes = self:GetWatchNotes()
    local activities = self:GetModeActivities(raid and "R" or "L")
    local list = {}
    for key, on in pairs(map) do
        if on then
            local isRaid = key:sub(1, 1) == "r"
            if (raid and isRaid) or (not raid and not isRaid) then
                local act = activities and activities.map and activities.map[key] or self:GetActivity(key)
                tinsert(list, {
                    key = key,
                    activity = act,
                    label = act and (act.name or act.label) or key,
                    info = act and act.info or "",
                    level = act and act.level or math.huge,
                    note = notes[key] or ""
                })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level < b.level end

        return strlower(a.label or "") < strlower(b.label or "")
    end)

    return list
end

function Groups:BuildWatchRecords()
    local map = self:GetWatchMap()
    local notes = self:GetWatchNotes()
    local keys = {}
    for key, on in pairs(map) do
        if on and self:IsValidWatchKey(key) then tinsert(keys, key) end
    end
    table.sort(keys)
    local records, sigParts = {}, {}
    local limit = min(#keys, self.WATCHMAX)
    for index = 1, limit do
        local key = keys[index]
        local note = self:CleanText(notes[key], self.WATCHNOTELIMIT)
        tinsert(records, {key = key, note = note})
        tinsert(sigParts, note ~= "" and (key .. "=" .. note) or key)
    end

    local roleCodes = self:EncodeOptionalRoles(self:GetWatchRoles())
    if roleCodes ~= "" then tinsert(sigParts, 1, "R=" .. roleCodes) end

    return records, table.concat(sigParts, "\n"), roleCodes
end

function Groups:ScheduleWatchBroadcast()
    self.watchDebounceId = (self.watchDebounceId or 0) + 1
    local id = self.watchDebounceId
    local now = GetTime()
    local minWait = self.lastWatchEditSend and max(0, self.WATCHEDITCOOLDOWN - (now - self.lastWatchEditSend)) or 0
    local delay = max(self.WATCHDEBOUNCE, minWait)
    C_Timer.After(delay, function()
        if Groups.watchDebounceId == id then Groups:BroadcastWatches(false) end
    end)
end

function Groups:ScheduleWatchRefresh()
    if self.watchRefreshPending then return end
    if not self.content or not self.content:IsVisible() or self:IsHistoryMode() or self:IsLootMode() or self:IsOutdoor(self.mode) then return end
    self.watchRefreshPending = true
    C_Timer.After(0.4, function()
        Groups.watchRefreshPending = nil
        if Groups.content and Groups.content:IsVisible() and not Groups:IsHistoryMode() and not Groups:IsLootMode() and not Groups:IsOutdoor(Groups.mode) then
            Groups:Refresh()
        end
    end)
end

function Groups:BroadcastWatches(isQueryAnswer)
    if not self:CheckGuild() then return end
    local now = GetTime()
    local records, sig, roleCodes = self:BuildWatchRecords()
    if #records == 0 then
        if self.watchSentNonEmpty or self.watchNeedsClear then
            self.watchSentNonEmpty = nil
            self.watchNeedsClear = nil
            self.lastWatchSig = ""
            self.lastWatchSend = now
            self.lastWatchEditSend = now
            GuildHelper.Sync:Send("GW~0", "GW~0")
        end

        return
    end
    if isQueryAnswer then
        if self.lastWatchSend and now - self.lastWatchSend < self.WATCHANSWERCOOLDOWN then return end
    elseif sig == self.lastWatchSig then
        return
    end
    self.watchSerial = (self.watchSerial or 0) + 1
    local chunks, payload = {}, roleCodes ~= "" and ("~R=" .. roleCodes) or ""
    for _, rec in ipairs(records) do
        local token = "~" .. (rec.note ~= "" and (rec.key .. "=" .. rec.note) or rec.key)
        if #payload > 0 and #payload + #token > 216 then
            tinsert(chunks, payload)
            payload = token
        else
            payload = payload .. token
        end
    end
    if #payload > 0 then tinsert(chunks, payload) end
    local total = min(#chunks, 8)
    for index = 1, total do
        local msg = "GW~" .. self.watchSerial .. "~" .. index .. "~" .. total .. chunks[index]
        if #msg <= 255 then GuildHelper.Sync:Send(msg, "GW~" .. index) end
    end
    self.lastWatchSig = sig
    self.lastWatchSend = now
    if not isQueryAnswer then self.lastWatchEditSend = now end
    self.watchSentNonEmpty = true
    self.watchNeedsClear = nil
end

function Groups:RequestWatches()
    if not self:CheckGuild() then return end
    local now = GetTime()
    if self.lastWatchRequest and now - self.lastWatchRequest < self.WATCHQUERYCOOLDOWN then return end
    self.lastWatchRequest = now
    GuildHelper.Sync:Send("GW~Q", "GW~Q")
    self:BroadcastWatches(false)
end

function Groups:ApplyWatchPayload(key, sender, tokens)
    local keys, notes, roles, count = {}, {}, nil, 0
    for _, token in ipairs(tokens) do
        if type(token) == "string" and token:sub(1, 2) == "R=" then
            local decoded, ok = self:DecodeOptionalRoles(token:sub(3))
            if ok then roles = decoded end
        elseif type(token) == "string" and token ~= "" then
            local actKey, note = token:match("^([^=]+)=(.*)$")
            if not actKey then actKey, note = token, nil end
            if self:IsValidWatchKey(actKey) and (keys[actKey] or count < self.WATCHMAX) then
                if not keys[actKey] then count = count + 1 end
                keys[actKey] = true
                local cleaned = note and note ~= "" and self:CleanText(note, self.WATCHNOTELIMIT) or ""
                if cleaned ~= "" then notes[actKey] = cleaned end
            end
        end
    end
    if count == 0 then return end
    self.watchedBy[key] = {name = sender, keys = keys, notes = notes, roles = roles, time = GetTime()}
    self:ScheduleWatchRefresh()
end

function Groups:OnWatchMessage(message, sender)
    if not self:CheckGuild() or type(message) ~= "string" or #message > 255 or self:IsSelfName(sender) then return end
    if message == "GW~Q" then
        local now = GetTime()
        if not self.lastWatchRequest or now > self.lastWatchRequest then self.lastWatchRequest = now end
        if next(self:GetWatchMap()) == nil then return end
        if self.watchAnswerPending or (self.lastWatchSend and now - self.lastWatchSend < self.WATCHANSWERCOOLDOWN) then return end
        self.watchAnswerPending = true
        C_Timer.After(2 + random() * 20, function()
            Groups.watchAnswerPending = nil
            Groups:BroadcastWatches(true)
        end)

        return
    end
    local key = self:Name(sender)
    if not key then return end
    if message == "GW~0" then
        self.watchBuffers[key] = nil
        if self.watchedBy[key] then
            self.watchedBy[key] = nil
            self:ScheduleWatchRefresh()
        end

        return
    end
    local parts = {strsplit("~", message)}
    if #parts < 5 then return end
    local serial, index, total = tonumber(parts[2]), tonumber(parts[3]), tonumber(parts[4])
    if not serial or not index or not total or total < 1 or total > 8 or index < 1 or index > total then return end
    local tokens = {}
    for pos = 5, #parts do tinsert(tokens, parts[pos]) end
    if total == 1 then
        self.watchBuffers[key] = nil
        self:ApplyWatchPayload(key, sender, tokens)

        return
    end
    local now = GetTime()
    local buf = self.watchBuffers[key]
    if not buf or buf.serial ~= serial or buf.total ~= total or buf.expires < now then
        buf = {serial = serial, total = total, parts = {}, expires = now + 30}
        self.watchBuffers[key] = buf
    end
    buf.parts[index] = tokens
    local received = 0
    for pos = 1, total do
        if buf.parts[pos] then received = received + 1 end
    end
    if received < total then return end
    local merged = {}
    for pos = 1, total do
        for _, token in ipairs(buf.parts[pos]) do tinsert(merged, token) end
    end
    self.watchBuffers[key] = nil
    self:ApplyWatchPayload(key, sender, merged)
end

function Groups:FormatMemberRoleIcons(member)
    local Members, Specs = GuildHelper.Members, GuildHelper.Specs
    if not Specs then return "" end
    local data = member and Members and Members:GetData(member)
    local spec = data and data.specs and data.specs[1]
    if not spec and member and Members and Members:IsSelf(member) then
        local own = Specs:GetOwn()
        spec = own and own[1]
    end
    if spec then return Specs:FormatIcons(spec) or "" end

    return ""
end

function Groups:FormatWatchRoleIcons(member, roles)
    local Specs = GuildHelper.Specs
    if Specs and type(roles) == "table" then
        local icons = {}
        for _, role in ipairs(Specs.ROLES) do
            if roles[role.value] then
                tinsert(icons, Specs:GetIconString(Specs.ROLEICONS, role.coords))
            end
        end
        if #icons > 0 then return table.concat(icons) end
    end

    return self:FormatMemberRoleIcons(member)
end

function Groups:GetOwnWatchEntry()
    local map = self:GetWatchMap()
    if next(map) == nil then return nil end
    local Members = GuildHelper.Members
    local member = Members and Members.GetSelf and Members:GetSelf()
    if not member then
        local ownName = (GuildHelper.Sync and GuildHelper.Sync:GetOwnName()) or (UnitName and UnitName("player"))
        if not ownName or ownName == "" then return nil end
        local _, classFile = UnitClass and UnitClass("player")
        local ownZone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
        if not GuildHelper:CanAccessValue(ownZone) then ownZone = "" end
        member = {
            name = ownName,
            short = Ambiguate and Ambiguate(ownName, "guild") or ownName,
            level = UnitLevel and UnitLevel("player") or 0,
            online = true,
            class = classFile,
            zone = ownZone
        }
    end
    local ownRoles = self:GetWatchRoles()
    local roleIcons = self:FormatWatchRoleIcons(member, ownRoles)
    local ownSpecs = GuildHelper.Specs and GuildHelper.Specs:GetOwn()
    if roleIcons == "" and ownSpecs and ownSpecs[1] then
        roleIcons = GuildHelper.Specs:FormatIcons(ownSpecs[1]) or ""
    end

    return {
        member = member,
        name = member.short or member.name,
        level = member.level or (UnitLevel and UnitLevel("player")) or 0,
        roleIcons = roleIcons,
        roles = ownRoles,
        keys = map,
        notes = self:GetWatchNotes(),
        isSelf = true
    }
end

function Groups:GetInterestByActivity()
    local Members = GuildHelper.Members
    local byActivity = {}
    local own = self:GetOwnWatchEntry()
    if own then
        for actKey, on in pairs(own.keys) do
            if on then
                local note = own.notes and own.notes[actKey]
                byActivity[actKey] = byActivity[actKey] or {}
                tinsert(byActivity[actKey], {
                    member = own.member,
                    name = own.name,
                    level = own.level,
                    note = (note and note ~= "") and note or nil,
                    roleIcons = own.roleIcons,
                    isSelf = true
                })
            end
        end
    end
    local now = GetTime()
    for key, data in pairs(self.watchedBy) do
        if now - (data.time or 0) > self.WATCHTTL then
            self.watchedBy[key] = nil
        else
            local member = Members and Members:FindByName(data.name)
            if member and not member.online then
                data.offlineSince = data.offlineSince or now
                if now - data.offlineSince > self.WATCHOFFLINEGRACE then self.watchedBy[key] = nil end
            elseif member and member.online and not Members:IsSelf(member) then
                data.offlineSince = nil
                local roleIcons = self:FormatWatchRoleIcons(member, data.roles)
                local displayName = member.short or member.name
                for actKey, on in pairs(data.keys or {}) do
                    if on then
                        byActivity[actKey] = byActivity[actKey] or {}
                        tinsert(byActivity[actKey], {
                            member = member,
                            name = displayName,
                            level = member.level or 0,
                            note = data.notes and data.notes[actKey] or nil,
                            roleIcons = roleIcons
                        })
                    end
                end
            end
        end
    end
    for _, list in pairs(byActivity) do
        table.sort(list, function(a, b) return strlower(a.name or "") < strlower(b.name or "") end)
    end

    return byActivity
end

function Groups:GetInterestedMatches(raid, filterKeys)
    local Members = GuildHelper.Members
    local filterSet
    if type(filterKeys) == "table" and #filterKeys > 0 then
        filterSet = {}
        for _, key in ipairs(filterKeys) do
            if type(key) == "string" and key ~= "" then filterSet[key] = true end
        end
    end
    local activities = self:GetModeActivities(raid and "R" or "L")
    local matches = {}
    local function appendMatches(member, displayName, level, roleIcons, keys, notes, isSelf)
        local matched = {}
        for actKey, on in pairs(keys or {}) do
            if on then
                local isRaid = actKey:sub(1, 1) == "r"
                local ok = filterSet and filterSet[actKey] or (not filterSet and ((raid and isRaid) or (not raid and not isRaid)))
                if ok then
                    local act = activities and activities.map and activities.map[actKey] or self:GetActivity(actKey)
                    local note = notes and notes[actKey]
                    tinsert(matched, {
                        key = actKey,
                        label = act and (act.name or act.label) or actKey,
                        note = (note and note ~= "") and note or nil
                    })
                end
            end
        end
        if #matched > 0 then
            table.sort(matched, function(a, b) return strlower(a.label or "") < strlower(b.label or "") end)
            tinsert(matches, {
                member = member,
                name = displayName,
                level = level,
                roleIcons = roleIcons,
                activities = matched,
                isSelf = isSelf or nil
            })
        end
    end
    local own = self:GetOwnWatchEntry()
    if own then
        appendMatches(own.member, own.name, own.level, own.roleIcons, own.keys, own.notes, true)
    end
    local now = GetTime()
    for key, data in pairs(self.watchedBy) do
        if now - (data.time or 0) > self.WATCHTTL then
            self.watchedBy[key] = nil
        else
            local member = Members and Members:FindByName(data.name)
            if member and not member.online then
                data.offlineSince = data.offlineSince or now
                if now - data.offlineSince > self.WATCHOFFLINEGRACE then self.watchedBy[key] = nil end
            elseif member and member.online and not Members:IsSelf(member) then
                data.offlineSince = nil
                appendMatches(member, member.short or member.name, member.level or 0, self:FormatWatchRoleIcons(member, data.roles), data.keys, data.notes, false)
            end
        end
    end
    table.sort(matches, function(a, b)
        if #a.activities ~= #b.activities then return #a.activities > #b.activities end

        return strlower(a.name or "") < strlower(b.name or "")
    end)

    return matches
end

function Groups:FillActivityInterestTooltip(tip, list)
    local Members = GuildHelper.Members
    tip:SetText(format("%s (%d)", GuildHelper:Trans("LID_GROUPINTERESTED"), #list), 0.35, 0.95, 0.55)
    for _, item in ipairs(list) do
        local nameText = Members:ClassColorText(item.member, Members:StatusName(item.member, item.name))
        local levelText = item.level > 0 and (" |cffaaaaaa[" .. item.level .. "]|r") or ""
        local noteText = item.note and (" — |cffffd966" .. item.note .. "|r") or ""
        tip:AddLine((item.roleIcons or "") .. nameText .. levelText .. noteText, 1, 1, 1, true)
    end
end

function Groups:PopulateActivityInterest(options)
    if type(options) ~= "table" then return options end
    local byActivity = self:GetInterestByActivity()
    local any = false
    for _, option in ipairs(options) do
        if not option.header and option.value and byActivity[option.value] then
            any = true
            break
        end
    end
    if not any then return options end
    local out = {map = options.map, count = options.count, cards = options.cards}
    for _, option in ipairs(options) do
        local list = not option.header and option.value and byActivity[option.value]
        if list and #list > 0 then
            local copy = {}
            for field, value in pairs(option) do copy[field] = value end
            copy.count = #list
            copy.tooltip = function(tip) self:FillActivityInterestTooltip(tip, list) end
            tinsert(out, copy)
        else
            tinsert(out, option)
        end
    end

    return out
end

function Groups:IsListingWatched(entry)
    if not entry or self:IsOwn(entry) then return false end
    local map = self:GetWatchMap()
    if entry.activity and map[entry.activity] then return true end
    for _, extraKey in ipairs(entry.extra or {}) do
        if map[extraKey] then return true end
    end

    return false
end

function Groups:NotifyIfWatched(entry)
    if not entry or not entry.key or self.watchNotified[entry.key] then return end
    local notifications = GuildHelper.Notifications
    if not notifications or not notifications.WatchedGroup then return end
    local created = tonumber((entry.id or ""):match("^%d+"))
    if created and notifications.started and created < notifications.started - 60 then
        self.watchNotified[entry.key] = true

        return
    end
    if self:IsListingWatched(entry) then
        self.watchNotified[entry.key] = true
        notifications:WatchedGroup(entry)
    end
end

function Groups:GetOwnQuestIDs()
    local ids, titles = {}, {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local okN, num = pcall(C_QuestLog.GetNumQuestLogEntries)
        if okN and type(num) == "number" then
            for index = 1, num do
                local okI, info = pcall(C_QuestLog.GetInfo, index)
                if okI and type(info) == "table" and not info.isHeader and not info.isHidden and info.questID and info.questID > 0
                    and GuildHelper:CanAccessValues(info.questID, info.title) then
                    ids[info.questID] = true
                    titles[info.questID] = info.title or ("Quest #" .. info.questID)
                end
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        local okN, num = pcall(GetNumQuestLogEntries)
        if okN and type(num) == "number" then
            for index = 1, num do
                local okI, title, _, _, isHeader, _, _, _, questID = pcall(GetQuestLogTitle, index)
                if okI and not isHeader and questID and questID > 0 and GuildHelper:CanAccessValues(questID, title) then
                    ids[questID] = true
                    titles[questID] = title or ("Quest #" .. questID)
                end
            end
        end
    end

    return ids, titles
end

function Groups:BroadcastSharedQuests(force)
    if not IsInGuild or not IsInGuild() then return end
    local now = GetTime()
    if not force and self.lastQuestSend and now - self.lastQuestSend < 300 then return end
    local ids = self:GetOwnQuestIDs()
    local list = {}
    for qid in pairs(ids) do tinsert(list, qid) end
    if #list == 0 then return end
    table.sort(list)
    local out = {}
    for index = 1, min(#list, 35) do out[index] = tostring(list[index]) end
    local sig = table.concat(out, ",")
    if not force and sig == self.lastQuestSig then return end
    self.lastQuestSig = sig
    self.lastQuestSend = now
    GuildHelper.Sync:Send("SQ~" .. sig, "SQ")
end

function Groups:RequestSharedQuests()
    if not IsInGuild or not IsInGuild() then return end
    local now = GetTime()
    if self.lastQuestRequest and now - self.lastQuestRequest < 120 then return end
    self.lastQuestRequest = now
    GuildHelper.Sync:Send("SQ~Q", "SQ~Q")
    self:BroadcastSharedQuests(false)
end

function Groups:OnSharedQuests(message, sender)
    if type(message) ~= "string" or self:IsSelfName(sender) then return end
    if message == "SQ~Q" then
        local now = GetTime()
        if self.questAnswerPending or (self.lastQuestSend and now - self.lastQuestSend < 300) then return end
        self.questAnswerPending = true
        local delay = GuildHelper.Sync and GuildHelper.Sync.ScaleJitter and GuildHelper.Sync:ScaleJitter(2, 12, 0.4, 90) or random(2, 12)
        C_Timer.After(delay, function()
            Groups.questAnswerPending = nil
            Groups:BroadcastSharedQuests(true)
        end)

        return
    end
    local key = self:Name(sender)
    if not key then return end
    local payload = strsub(message, 4)
    local ids = {}
    for token in (payload .. ","):gmatch("(%d+),") do
        local qid = tonumber(token)
        if qid and qid > 0 then ids[qid] = true end
    end
    self.sharedQuests[key] = {name = sender, ids = ids, time = GetTime()}
    if self.content and self.content:IsVisible() and self.mode == "Q" then self:RefreshSharedQuests() end
end

function Groups:GetSharedQuestMatches()
    local ownIds, ownTitles = self:GetOwnQuestIDs()
    if next(ownIds) == nil then return {} end
    local ownZone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    if not GuildHelper:CanAccessValue(ownZone) then ownZone = "" end
    local ownZoneLow = strlower(ownZone)
    local Members = GuildHelper.Members
    local matches = {}
    local now = GetTime()
    for key, data in pairs(self.sharedQuests) do
        if now - (data.time or 0) > 1800 then
            self.sharedQuests[key] = nil
        else
            local member = Members and Members:FindByName(data.name)
            if member and member.online and not Members:IsSelf(member) then
                local shared = {}
                for qid in pairs(data.ids) do
                    if ownIds[qid] then tinsert(shared, ownTitles[qid] or ("#" .. qid)) end
                end
                if #shared > 0 then
                    table.sort(shared)
                    local sameZone = ownZoneLow ~= "" and strlower(member.zone or "") == ownZoneLow
                    tinsert(matches, {member = member, name = member.short or member.name, zone = member.zone or "", sameZone = sameZone, quests = shared})
                end
            end
        end
    end
    table.sort(matches, function(a, b)
        if a.sameZone ~= b.sameZone then return a.sameZone end
        if #a.quests ~= #b.quests then return #a.quests > #b.quests end

        return strlower(a.name or "") < strlower(b.name or "")
    end)

    return matches
end

function Groups:GetRaidSize(key)
    local size = tonumber(key:match("^r[adef]%d+:(%d+)$"))
    return self.raidSizes[size] and size or nil
end

function Groups:IsOutdoor(mode)
    return mode == "Q" or mode == "Z"
end

function Groups:GetOwnLive(mode)
    for _, entry in pairs(self.live) do
        if self:IsOwn(entry) and self:GetListingMode(entry) == mode then return entry end
    end

    return nil
end

function Groups:CountPlanned(owner)
    local count = 0
    for _, entry in pairs(self:GetPlanned() or {}) do
        if entry.owner == owner then count = count + 1 end
    end

    return count
end

function Groups:LevelRange(low, high)
    low = type(low) == "number" and low > 0 and low or nil
    high = type(high) == "number" and high > 0 and high or nil
    if low and high and high > low then return low, format("%d-%d", low, high) end
    if low or high then return low or high, tostring(low or high) end

    return nil, nil
end

Groups.loadingScreens = {
    [33] = 131869, [34] = 131870, [36] = 131833, [43] = 131882, [47] = 131865,
    [48] = 131823, [70] = 131876, [90] = 131841, [109] = 131872, [129] = 131864,
    [189] = 131852, [209] = 131885, [229] = 131825, [230] = 131824, [269] = 131830,
    [289] = 131868, [329] = 131871, [349] = 131850, [389] = 131862, [429] = 131835,
    [540] = 131844, [542] = 131844, [543] = 131844, [545] = 131832, [546] = 131832,
    [547] = 131832, [548] = 131832, [552] = 131875, [553] = 131875, [554] = 131875,
    [555] = 131821, [556] = 131821, [557] = 131821, [558] = 131821, [560] = 131830,
    [585] = 131874, [249] = 131863, [309] = 131886, [409] = 131851, [469] = 131827,
    [509] = 131818, [531] = 131819, [533] = 131854, [534] = 131847, [2784] = 6213069, [2789] = 6213071,
    [2791] = 6213070, [2804] = 6650900, [2807] = 131866, [2832] = 6730949, [2856] = 6422642,
    [2875] = 6514589, [2921] = 131854, [189001] = 131852, [189002] = 131852, [189003] = 131852, [189004] = 131852,
    [329001] = 131871, [329002] = 131871, [429001] = 131835, [429002] = 131835, [429003] = 131835
}

Groups.classicDungeonMaps = {
    [213] = 389, [219] = 209, [220] = 109, [221] = 48, [222] = 48, [223] = 48, [225] = 34,
    [226] = 90, [227] = 90, [228] = 90, [229] = 90, [230] = 70, [231] = 70,
    [235] = 429, [236] = 429, [237] = 429, [238] = 429, [239] = 429, [240] = 429,
    [242] = 230, [243] = 230, [246] = 540, [250] = 229, [251] = 229, [252] = 229,
    [253] = 229, [254] = 229, [255] = 229, [256] = 558, [257] = 558, [258] = 556,
    [259] = 556, [260] = 555, [261] = 542, [262] = 546, [263] = 545, [264] = 545,
    [265] = 547, [266] = 553, [267] = 554, [268] = 554, [269] = 552, [270] = 552,
    [271] = 552, [272] = 557, [273] = 269, [274] = 560, [279] = 43, [280] = 349,
    [281] = 349, [291] = 36, [292] = 36, [300] = 129, [301] = 47, [302] = 189,
    [303] = 189, [304] = 189, [305] = 189, [306] = 289, [307] = 289, [308] = 289,
    [309] = 289, [310] = 33, [311] = 33, [312] = 33, [313] = 33, [314] = 33,
    [315] = 33, [316] = 33, [317] = 329, [318] = 329, [347] = 543, [348] = 585, [349] = 585
}

Groups.foreverMapArt = {
    [2959] = 7963775, [2998] = 7963777, [2999] = 7963782, [3065] = 7963781,
    [2970] = 7963741, [2974] = 7963784, [2994] = 7963734, [3001] = 7963783, [3039] = 7963780,
    [2720] = 7963776, [2806] = 7963779, [2817] = 7963779, [2853] = 7963776, [3109] = 7963776,
    [2981] = 7963778, [3052] = 7963774,
    [16544] = 7963775, [16611] = 7963782, [16732] = 7963777, [16919] = 7963781,
    [900001] = 7963741, [900002] = 7963780, [900003] = 7963734, [900004] = 7963784, [900005] = 7963783
}

Groups.foreverLoadingScreens = {
    a2970 = 7963741,
    a2974 = 7963784,
    a2994 = 7963734,
    a3001 = 7963783,
    a3039 = 7963780,
    a3065 = 7963781,
    d3271 = 7963775,
    d3272 = 7963782,
    d3273 = 7963781,
    d3274 = 7963777,
    ["rf1:10"] = 7963774,
    ["rf2:20"] = 7963778
}

function Groups:GetDungeonArt(key, mapID, journalID, textureName, uiMapID)
    local forever = GuildHelper:IsForever()
    local wide = forever and (self.foreverLoadingScreens[key] or self.foreverMapArt[mapID] or self.foreverMapArt[uiMapID]) or nil
    if wide then return wide, {0.18, 0.82, 0.18, 0.82} end

    if not journalID and mapID and mapID > 0 and C_EncounterJournal and C_EncounterJournal.GetInstanceForGameMap then
        journalID = C_EncounterJournal.GetInstanceForGameMap(mapID)
    end
    local loreImage
    if journalID and journalID > 0 and EJ_GetInstanceInfo then
        local _, _, _, _, image, _, journalUiMap, _, _, journalMap = EJ_GetInstanceInfo(journalID)
        loreImage = image
        mapID = journalMap and journalMap > 0 and journalMap or mapID
        uiMapID = uiMapID or journalUiMap
    end

    local file = self.loadingScreens[mapID] or self.loadingScreens[self.classicDungeonMaps[uiMapID]]
    if not file and (forever or WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE) then
        file = self.loadingScreens[self.classicDungeonMaps[mapID]]
    end
    if file then return file, {0.13, 0.87, 0.21, 0.77} end
    if loreImage and loreImage > 0 then return loreImage end
    if type(textureName) == "string" and textureName ~= "" then
        return "Interface\\LFGFrame\\UI-LFG-BACKGROUND-" .. textureName
    end
end

function Groups:AddActivity(list, key, name, size, low, high, mapID, journalID, textureName, uiMapID)
    if type(name) ~= "string" or name == "" or list.map[key] then return end
    local level, range = self:LevelRange(low, high)
    local raidSize = self:GetRaidSize(key)
    local option = {
        value = key,
        name = name,
        mapID = mapID,
        label = raidSize and format("%s (%d)", name, raidSize) or (range and format("%s (%s)", name, range) or name),
        info = raidSize and (range and format("%s · %s", range, format(GuildHelper:Trans("LID_LOGPLAYERS"), raidSize)) or format(GuildHelper:Trans("LID_LOGPLAYERS"), raidSize)) or range,
        level = level,
        maxLevel = level and type(high) == "number" and high >= level and high or nil,
        size = (type(size) == "number" and size > 0) and size or 5
    }

    option.texture, option.texCoords = self:GetDungeonArt(key, mapID, journalID, textureName, uiMapID)
    list.map[key] = option
    list.count = list.count + 1
    tinsert(list, option)
end

function Groups:CollectFinder(list, raid)
    local category = raid and self.RAIDCATEGORY or self.CATEGORY
    if not C_LFGList or not C_LFGList.GetAvailableActivities or not C_LFGList.GetActivityInfoTable then return end
    local groups = {0}
    if C_LFGList.GetAvailableActivityGroups then
        local ok, ids = pcall(C_LFGList.GetAvailableActivityGroups, category)
        for _, id in ipairs(ok and ids or {}) do
            tinsert(groups, id)
        end
    end

    for _, groupID in ipairs(groups) do
        local ok, ids = pcall(C_LFGList.GetAvailableActivities, category, groupID)
        ids = ok and ids or {}
        local start = #list
        if #ids > 0 and groupID > 0 and C_LFGList.GetActivityGroupInfo then
            local name = C_LFGList.GetActivityGroupInfo(groupID)
            if type(name) == "string" and name ~= "" then
                tinsert(list, {
                    header = true,
                    label = name
                })
            end
        end

        for _, id in ipairs(ids) do
            local info = C_LFGList.GetActivityInfoTable(id)
            if info and (not raid or self.raidSizes[info.maxNumPlayers]) then
                local low = (info.minLevelSuggestion or 0) > 0 and info.minLevelSuggestion or info.minLevel
                local key = raid and ("ra" .. id .. ":" .. info.maxNumPlayers) or ("a" .. id)
                self:AddActivity(list, key, info.fullName, info.maxNumPlayers, low, info.maxLevelSuggestion, info.mapID, nil, nil, info.uiMapID)
            end
        end
        if #list == start + 1 and list[start + 1].header then table.remove(list) end
    end
end

function Groups:CollectDungeons(list, raid)
    if not GetLFGDungeonInfo then return end
    for id = 1, 4000 do
        local name, typeID, subtypeID, minLevel, maxLevel, _, minRecLevel, maxRecLevel, _, _, textureName, difficulty, maxPlayers, _, _, _, _, _, _, _, _, mapID = GetLFGDungeonInfo(id)
        local matches = raid and (subtypeID == 3 or subtypeID == 5) or (not raid and (subtypeID == 1 or subtypeID == 2))
        if name and typeID == 1 and matches and (not raid or self.raidSizes[maxPlayers]) then
            local label = name
            if (raid or subtypeID == 2) and difficulty and GetDifficultyInfo then
                local difficultyName = GetDifficultyInfo(difficulty)
                if difficultyName and difficultyName ~= "" then label = name .. " (" .. difficultyName .. ")" end
            end

            local hasRec = (minRecLevel or 0) > 0
            local key = raid and ("rd" .. id .. ":" .. maxPlayers) or ("d" .. id)
            self:AddActivity(list, key, label, maxPlayers, hasRec and minRecLevel or minLevel, hasRec and maxRecLevel or maxLevel, mapID, nil, textureName)
        end
    end
end

function Groups:CollectJournal(list, raid)
    if not EJ_GetNumTiers or not EJ_SelectTier or not EJ_GetInstanceByIndex or not EJ_GetTierInfo then return end
    if raid and (not EJ_SelectInstance or not EJ_IsValidInstanceDifficulty or not GetDifficultyInfo) then return end
    local previous = EJ_GetCurrentTier and EJ_GetCurrentTier()
    local previousInstance = raid and EJ_GetCurrentInstance and EJ_GetCurrentInstance()
    local tierCount = EJ_GetNumTiers()
    for tier = tierCount, 1, -1 do
        EJ_SelectTier(tier)
        local start = #list
        tinsert(list, {
            header = true,
            label = EJ_GetTierInfo(tier) or ""
        })

        local index = 1
        local id, name = EJ_GetInstanceByIndex(index, raid == true)
        while id do
            if raid then
                EJ_SelectInstance(id)
                for _, difficulty in ipairs({3, 4, 5, 6, 9, 14, 15, 16}) do
                    if EJ_IsValidInstanceDifficulty(difficulty) then
                        local difficultyName, _, _, _, _, _, _, _, _, size = GetDifficultyInfo(difficulty)
                        if self.raidSizes[size] and difficultyName then
                            local key = "re" .. (id * 1000 + difficulty) .. ":" .. size
                            self:AddActivity(list, key, name .. " (" .. difficultyName .. ")", size, nil, nil, nil, id)
                        end
                    end
                end
            else
                self:AddActivity(list, "e" .. id, name, 5, nil, nil, nil, id)
            end
            index = index + 1
            id, name = EJ_GetInstanceByIndex(index, raid == true)
        end

        if #list == start + 1 then table.remove(list) end
    end

    if previous and previous >= 1 and previous <= tierCount then EJ_SelectTier(previous) end
    if previousInstance and previousInstance > 0 then EJ_SelectInstance(previousInstance) end
end

function Groups:SortActivities(list)
    local header
    for index, option in ipairs(list) do
        if option.header then
            if header then
                header = nil
                break
            end
            header = index
        end
    end

    if header then table.remove(list, header) end
    local first = 1
    while first <= #list do
        if list[first].header then first = first + 1 end
        local last = first
        while list[last] and not list[last].header do
            last = last + 1
        end

        local segment = {}
        for index = first, last - 1 do
            tinsert(segment, list[index])
        end

        table.sort(segment, function(a, b)
            local la, lb = a.level or math.huge, b.level or math.huge
            if la ~= lb then return la < lb end

            return strlower(a.label) < strlower(b.label)
        end)
        for index, option in ipairs(segment) do
            list[first + index - 1] = option
        end

        first = last
    end
end

function Groups:GetActivities()
    if self.activities then return self.activities end
    if self.activityRetry and GetTime() < self.activityRetry then return self.noActivities end
    self.activityRetry = GetTime() + 30
    local list = {
        map = {},
        count = 0
    }

    self:CollectFinder(list)
    if list.count == 0 then
        list = {
            map = {},
            count = 0
        }

        self:CollectDungeons(list)
    end

    if list.count == 0 then
        list = {
            map = {},
            count = 0
        }

        self:CollectJournal(list)
    end

    list.cards = true
    self:SortActivities(list)
    if list.count > 0 then
        self.activities = list
    else
        self.noActivities = list
    end

    return list
end

function Groups:GetRaidActivities()
    if self.raidActivities then return self.raidActivities end
    if self.raidRetry and GetTime() < self.raidRetry then return self.noRaids end
    self.raidRetry = GetTime() + 30
    local list = {map = {}, count = 0, cards = true}
    self:CollectFinder(list, true)
    if list.count == 0 then self:CollectDungeons(list, true) end
    if list.count == 0 then self:CollectJournal(list, true) end
    if list.count == 0 and GuildHelper:IsForever() then
        self:AddActivity(list, "rf1:10", GuildHelper:Trans("LID_RAIDBARROW"), 10, 60, 60)
        self:AddActivity(list, "rf2:20", GuildHelper:Trans("LID_RAIDHYJAL"), 20, 60, 60, 534)
        self:AddActivity(list, "rf3:40", GuildHelper:Trans("LID_RAIDONYXIA"), 40, 60, 60, 249, nil, nil, 248)
    elseif list.count == 0 and GuildHelper:GetWoWBuild() == "CLASSIC" and GetRealZoneText then
        local raids = {{249, 40, 248}, {309, 20, 233}, {409, 40, 232}, {469, 40, 287}, {509, 20, 247}, {531, 40, 319}, {533, 40, 162}}
        for _, raid in ipairs(raids) do
            local instance, size, map = unpack(raid)
            self:AddActivity(list, "rf" .. instance .. ":" .. size, GetRealZoneText(instance), size, nil, nil, instance, nil, nil, map)
        end
    elseif list.count > 0 then
        self.raidActivities = list
    end

    self:SortActivities(list)
    self.noRaids = list
    return list
end

function Groups:AddOutdoorActivity(list, key, name, range, level, maxLevel)
    if list.map[key] or not name or name == "" then return end
    local option = {value = key, label = range and format("[%s] %s", range, name) or name, name = name, level = level, maxLevel = level and maxLevel and maxLevel >= level and maxLevel or nil}
    list.map[key] = option
    tinsert(list, option)
end

function Groups:GetQuestActivities()
    if self.questActivities then return self.questActivities end
    local list = {map = {}}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        for index = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
            local info = C_QuestLog.GetInfo(index)
            if info and GuildHelper:CanAccessValues(info.questID, info.title, info.level, info.difficultyLevel)
                and not info.isHeader and not info.isHidden and type(info.questID) == "number" and info.questID > 0 then
                local level, label = self:LevelRange(info.level)
                if not level then level, label = self:LevelRange(info.difficultyLevel) end
                self:AddOutdoorActivity(list, "q" .. info.questID, info.title, label or "?", level)
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        self:CollectLegacyQuests(list)
    end

    self:SortOutdoorActivities(list)
    self.questActivities = list

    return list
end

function Groups:CollectLegacyQuests(list)
    local collapsed = {}
    self.scanningQuests = true
    if ExpandQuestHeader and CollapseQuestHeader then
        for index = GetNumQuestLogEntries() or 0, 1, -1 do
            local _, _, _, isHeader, isCollapsed = GetQuestLogTitle(index)
            if isHeader and isCollapsed then
                tinsert(collapsed, index)
                ExpandQuestHeader(index)
            end
        end
    end

    for index = 1, GetNumQuestLogEntries() or 0 do
        local title, level, _, isHeader, _, _, _, questID, _, _, _, _, _, _, _, isHidden = GetQuestLogTitle(index)
        if not isHeader and not isHidden and type(questID) == "number" and questID > 0 then
            local questLevel, range = self:LevelRange(level)
            self:AddOutdoorActivity(list, "q" .. questID, title, range or "?", questLevel)
        end
    end

    for index = #collapsed, 1, -1 do
        CollapseQuestHeader(collapsed[index])
    end
    self.scanningQuests = nil
end

function Groups:GetOwnQuestID()
    local entry = self:GetOwnLive("Q")
    local questID = entry and tonumber(entry.activity:match("^q(%d+)$"))

    return questID, entry
end

function Groups:IsQuestObjectiveDone(questID)
    if C_QuestLog and C_QuestLog.IsComplete then return C_QuestLog.IsComplete(questID) == true end
    if not GetQuestLogIndexByID or not GetQuestLogTitle then return false end
    local index = GetQuestLogIndexByID(questID)
    if not index or index <= 0 then return false end
    local _, _, _, _, _, isComplete = GetQuestLogTitle(index)

    return isComplete == 1
end

function Groups:CheckQuestListing(finishedID)
    local questID, entry = self:GetOwnQuestID()
    if not questID then return end
    if questID == finishedID or self:IsQuestObjectiveDone(questID) then self:Close(entry) end
end

function Groups:SortOutdoorActivities(list)
    table.sort(list, function(a, b)
        local levelA, levelB = a.level or 0, b.level or 0
        if levelA ~= levelB then return levelA > levelB end
        local nameA, nameB = strlower(a.name), strlower(b.name)
        if nameA == nameB then return a.value < b.value end
        return nameA < nameB
    end)
    list.count = #list
end

function Groups:GetFinderZoneLevels()
    local ranges = {}
    if not C_LFGList or not C_LFGList.GetAvailableCategories or not C_LFGList.GetAvailableActivities or not C_LFGList.GetActivityInfoTable then return ranges end

    for _, category in ipairs(C_LFGList.GetAvailableCategories() or {}) do
        if category ~= self.CATEGORY then
            for _, activityID in ipairs(C_LFGList.GetAvailableActivities(category) or {}) do
                local info = C_LFGList.GetActivityInfoTable(activityID)
                local low = info and info.minLevelSuggestion
                local high = info and info.maxLevelSuggestion
                if type(low) == "number" and low > 0 and type(high) == "number" and high >= low then
                    local levels = {low, high}
                    if info.shortName and info.shortName ~= "" then ranges[strlower(info.shortName)] = levels end
                    if info.fullName and info.fullName ~= "" then ranges[strlower(info.fullName)] = levels end
                end
            end
        end
    end

    return ranges
end

function Groups:GetZoneActivities()
    if self.zoneActivities then return self.zoneActivities end
    local list = {map = {}, count = 0}
    if not C_Map or not C_Map.GetMapChildrenInfo or not Enum or not Enum.UIMapType then return list end

    local finderLevels = self:GetFinderZoneLevels()
    for _, root in ipairs({946, 947, 1414, 1415, 1945}) do
        for _, info in ipairs(C_Map.GetMapChildrenInfo(root, Enum.UIMapType.Zone, true) or {}) do
            local key = "z" .. info.mapID
            if info.name and info.name ~= "" and not list.map[key] then
                local level, range, top
                if C_Map.GetMapLevels then
                    local ok, low, high = pcall(C_Map.GetMapLevels, info.mapID)
                    if ok and type(low) == "number" and type(high) == "number" and high >= low and low > 0 then
                        level, range = self:LevelRange(low, high)
                        top = high
                    end
                end

                local suggested = finderLevels[strlower(info.name)]
                if suggested and (not range or GuildHelper:IsForever()) then
                    level, range = self:LevelRange(suggested[1], suggested[2])
                    top = suggested[2]
                end
                self:AddOutdoorActivity(list, key, info.name, range, level, top)
            end
        end
    end

    self:SortOutdoorActivities(list)
    if list.count > 0 then self.zoneActivities = list end

    return list
end

function Groups:GetModeActivities(mode)
    if mode == "Q" then return self:GetQuestActivities() end
    if mode == "Z" then return self:GetZoneActivities() end
    if self:GetPageForMode(mode) == "raids" then return self:GetRaidActivities() end

    return self:GetActivities()
end

function Groups:GetActivity(key)
    if not key then return nil end

    local mode = self:GetActivityMode(key)
    if mode == "Q" then return self.questActivities and self.questActivities.map[key] end

    return self:GetModeActivities(mode).map[key]
end

function Groups:GetActivityName(entry)
    local activity = self:GetActivity(entry.activity)
    if not activity then return entry.activityName or "?" end
    if not entry.extra or #entry.extra == 0 then return activity.label end
    local labels = {activity.label}
    for _, key in ipairs(entry.extra) do
        local extra = self:GetActivity(key)
        if not extra then return entry.activityName or activity.label end
        tinsert(labels, extra.label)
    end

    return table.concat(labels, ", ")
end

function Groups:GetActivityKeys(entry)
    local keys = {entry.activity}
    for _, key in ipairs(entry.extra or {}) do
        tinsert(keys, key)
    end

    return keys
end

function Groups:GetDraftActivities(mode)
    local draft = self.draft[mode]
    if self:IsOutdoor(mode) then return {draft.activity} end
    if type(draft.activities) ~= "table" or draft.activities[1] ~= draft.activity then
        draft.activities = {draft.activity}
    end

    return draft.activities
end

function Groups:GetDraftActivityLabel(mode)
    local map = self:GetModeActivities(mode).map
    local labels = {}
    for _, key in ipairs(self:GetDraftActivities(mode)) do
        if map[key] then tinsert(labels, map[key].label) end
    end

    return #labels > 0 and table.concat(labels, ", ") or nil
end

function Groups:FitsPlayerLevel(option)
    local level = UnitLevel and UnitLevel("player")
    local low = option.level
    if type(level) ~= "number" or level <= 0 or not low then return true end
    if level < low then return false end

    return not option.maxLevel or level <= option.maxLevel
end

function Groups:GetLevelToggle(mode)
    if mode == "Q" or self:GetPageForMode(mode) == "raids" then return nil end

    return {
        label = GuildHelper:Trans("LID_GROUPLEVELFILTER"),
        checked = GuildHelper:GetConfig("GROUPLEVELFILTER", true) == true,
        onToggle = function(checked) GuildHelper:SetConfig("GROUPLEVELFILTER", checked) end,
        test = function(option) return self:FitsPlayerLevel(option) end
    }
end

function Groups:GetActivityMenu(mode)
    local activities = self:GetModeActivities(mode)
    local selected = {}
    local keys = self:GetDraftActivities(mode)
    for _, key in ipairs(keys) do
        selected[key] = true
    end

    local primary = keys[1] and activities.map[keys[1]]
    local full = #keys >= self.MAXACTIVITIES
    local sized = primary and self:GetPageForMode(mode) == "raids"
    if not full and not sized then return self:PopulateActivityInterest(activities), selected end
    local options = {map = activities.map, count = activities.count, cards = activities.cards}
    for _, option in ipairs(activities) do
        if option.header or selected[option.value] or (not full and option.size == primary.size) then
            tinsert(options, option)
        else
            local copy = {}
            for field, value in pairs(option) do
                copy[field] = value
            end

            copy.disabled = true
            tinsert(options, copy)
        end
    end

    return self:PopulateActivityInterest(options), selected
end

function Groups:ToggleDraftActivity(mode, value)
    local activities = self:GetModeActivities(mode)
    if not activities.map[value] then return end
    local draft = self.draft[mode]
    local keys = self:GetDraftActivities(mode)
    local found
    for index, key in ipairs(keys) do
        if key == value then found = index end
    end

    if found then
        table.remove(keys, found)
    elseif #keys < self.MAXACTIVITIES then
        tinsert(keys, value)
    end

    local previous = draft.activity
    draft.activity = keys[1]
    local primary = draft.activity and activities.map[draft.activity]
    if mode == "S" and primary and previous ~= draft.activity then
        local targets = self:GetRoleTargets(primary.size)
        targets.DAMAGER = targets.DAMAGER - 1
        local reserved = self:CountReserved(self:GetDraftReserved(draft))
        for role, count in pairs(targets) do
            draft[role] = max(0, count - (reserved[role] or 0))
        end
    end
end

function Groups:GetDraftReserved(draft)
    if type(draft.reserved) ~= "table" then draft.reserved = {} end

    return draft.reserved
end

function Groups:CopyReserved(list)
    local copy = {}
    for _, item in ipairs(list or {}) do
        tinsert(copy, {name = item.name, role = item.role, took = item.took})
    end

    return #copy > 0 and copy or nil
end

function Groups:CountReserved(list)
    local counts = {}
    for _, item in ipairs(list or {}) do
        counts[item.role] = (counts[item.role] or 0) + 1
    end

    return counts
end

function Groups:ReservedSignature(list)
    local records = {}
    for _, item in ipairs(list or {}) do
        tinsert(records, item.role .. "~" .. item.name)
    end

    return table.concat(records, "~")
end

function Groups:GetGroupNameKeys()
    local keys = {}
    for _, unit in ipairs(self:GetGroupUnits()) do
        if UnitExists(unit) then
            local name, realm = (UnitFullName or UnitName)(unit)
            if GuildHelper:CanAccessValues(name, realm) and name and name ~= "" then
                local key = self:Name((realm and realm ~= "") and (name .. "-" .. realm) or name)
                if key then keys[key] = true end
            end
        end
    end

    return keys
end

function Groups:GetOpenReserved(list)
    local open = {}
    if not list or #list == 0 then return open end
    local inGroup = self:GetGroupNameKeys()
    for _, item in ipairs(list) do
        if not inGroup[self:Name(item.name) or ""] then tinsert(open, item) end
    end

    return open
end

function Groups:PruneReserved(list)
    if not list or #list == 0 then return false end
    local inGroup = self:GetGroupNameKeys()
    local changed = false
    for index = #list, 1, -1 do
        if inGroup[self:Name(list[index].name) or ""] then
            table.remove(list, index)
            changed = true
        end
    end

    return changed
end

function Groups:AddReservation()
    local mode = self.mode
    local draft = self.draft[mode]
    local name = self:CleanText(self.reserveBox:GetText(), 48)
    local key = name ~= "" and self:Name(name)
    if not key then return end
    local list = self:GetDraftReserved(draft)
    if #list >= self.MAXRESERVED then return end
    for _, item in ipairs(list) do
        if self:Name(item.name) == key then return end
    end

    local role = self:IsOutdoor(mode) and "DAMAGER" or self.reserveRole
    local item = {name = name, role = role}
    if self:IsPlanned(mode) and (draft[role] or 0) > 0 then
        draft[role] = draft[role] - 1
        item.took = true
    end

    tinsert(list, item)
    self.reserveBox:SetText("")
    self:Refresh()
end

function Groups:RemoveReservation(index)
    local mode = self.mode
    local draft = self.draft[mode]
    local item = table.remove(self:GetDraftReserved(draft), index)
    if item and item.took and self:IsPlanned(mode) then draft[item.role] = (draft[item.role] or 0) + 1 end
    self:Refresh()
end

function Groups:GetGroupUnits()
    local units = {"player"}
    if IsInRaid and IsInRaid() then
        units = {}
        for index = 1, GetNumGroupMembers() do
            tinsert(units, "raid" .. index)
        end
    elseif GetNumSubgroupMembers then
        for index = 1, GetNumSubgroupMembers() do
            tinsert(units, "party" .. index)
        end
    end

    return units
end

function Groups:IsSolo()
    local units = self:GetGroupUnits()
    return #units == 1 and units[1] == "player"
end

function Groups:GetLiveRole(unit, own, solo, soloRole)
    local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
    if not GuildHelper:CanAccessValues(role) or not self.roleOrder[role] then role = "NONE" end
    if own and soloRole and (solo or role == "NONE") then return soloRole end
    return role
end

function Groups:SortRoster(roster)
    table.sort(roster, function(a, b)
        if a.role ~= b.role then return self.roleOrder[a.role] < self.roleOrder[b.role] end
        return a.name < b.name
    end)
end

function Groups:GetLiveRoster(soloRole)
    local units = self:GetGroupUnits()
    local solo = #units == 1 and units[1] == "player"
    local roster, guildMembers = {}, {}
    for _, member in ipairs(GuildHelper.Members.list) do
        if GuildHelper:CanAccessValues(member.guid) and member.guid then guildMembers[member.guid] = member end
    end
    for _, unit in ipairs(units) do
        if UnitExists(unit) then
            local name, realm = (UnitFullName or UnitName)(unit)
            if GuildHelper:CanAccessValues(name, realm) and name and name ~= "" then
                if realm and realm ~= "" then name = name .. "-" .. realm end
                local guid = UnitGUID and UnitGUID(unit)
                local member = GuildHelper:CanAccessValues(guid) and guildMembers[guid]
                local own = unit == "player" or (member and GuildHelper.Members:IsSelf(member))
                local rosterName = member and member.name or (own and GuildHelper.Sync:GetOwnName())
                name = self:CleanText(rosterName or name, 96)
                if self:Name(name) then
                    local role = self:GetLiveRole(unit, own, solo, soloRole)
                    if own and role == "NONE" then
                        local primary = GuildHelper.Specs:GetOwn()[1]
                        if primary and self.roleOrder[primary.role] then role = primary.role end
                    end
                    local level = UnitLevel(unit)
                    local leader = UnitIsGroupLeader and UnitIsGroupLeader(unit)
                    tinsert(roster, {name = name, role = role, level = GuildHelper:CanAccessValues(level) and level or nil,
                        leader = GuildHelper:CanAccessValues(leader) and leader == true or nil})
                end
            end
        end
    end
    self:SortRoster(roster)
    return roster
end

function Groups:GetRoleTargets(size)
    local needs = {
        TANK = size <= 5 and 1 or 2,
        HEALER = size <= 5 and 1 or max(2, floor(size / 5))
    }
    needs.DAMAGER = max(0, size - needs.TANK - needs.HEALER)
    return needs
end

function Groups:GetLiveNeeds(size, soloRole, reserved)
    local needs = self:GetRoleTargets(size or 5)
    local loose = 0
    local units = self:GetGroupUnits()
    local solo = #units == 1 and units[1] == "player"
    for _, unit in ipairs(units) do
        if UnitExists(unit) then
            local own = unit == "player" or (UnitIsUnit and UnitIsUnit(unit, "player"))
            local role = self:GetLiveRole(unit, own, solo, soloRole)
            if needs[role] and needs[role] > 0 then
                needs[role] = needs[role] - 1
            else
                loose = loose + 1
            end
        end
    end

    for _, item in ipairs(self:GetOpenReserved(reserved)) do
        if needs[item.role] and needs[item.role] > 0 then
            needs[item.role] = needs[item.role] - 1
        else
            loose = loose + 1
        end
    end

    for _, role in ipairs({"DAMAGER", "HEALER", "TANK"}) do
        local used = min(loose, needs[role])
        needs[role] = needs[role] - used
        loose = loose - used
    end

    return needs
end

function Groups:GetRecruitmentNeeds(mode, activity, soloRole, key, reserved)
    if self:IsOutdoor(mode) then
        return {TANK = 0, HEALER = 0, DAMAGER = max(0, 5 - #self:GetGroupUnits() - #self:GetOpenReserved(reserved))}
    end

    return self:GetLiveNeeds((activity and activity.size) or (key and self:GetRaidSize(key)), soloRole, reserved)
end

function Groups:Total(entry)
    return (entry.TANK or 0) + (entry.HEALER or 0) + (entry.DAMAGER or 0)
end

Groups.OPTIONALCODES = {TANK = "T", HEALER = "H", DAMAGER = "D"}
Groups.OPTIONALROLES = {T = "TANK", H = "HEALER", D = "DAMAGER"}

function Groups:CopyOptionalRoles(opt)
    if type(opt) ~= "table" then return nil end
    local copy, any = {}, false
    for _, role in ipairs(GuildHelper.Specs.ROLES) do
        if opt[role.value] then
            copy[role.value] = true
            any = true
        end
    end

    return any and copy or nil
end

function Groups:EncodeOptionalRoles(opt)
    if type(opt) ~= "table" then return "" end
    local codes = {}
    for _, role in ipairs(GuildHelper.Specs.ROLES) do
        if opt[role.value] and self.OPTIONALCODES[role.value] then tinsert(codes, self.OPTIONALCODES[role.value]) end
    end

    return table.concat(codes)
end

function Groups:DecodeOptionalRoles(text)
    if type(text) ~= "string" or #text > 3 then return nil, false end
    if text == "" then return nil, true end
    local opt, any = {}, false
    for index = 1, #text do
        local role = self.OPTIONALROLES[text:sub(index, index)]
        if not role or opt[role] then return nil, false end
        opt[role] = true
        any = true
    end

    return any and opt or nil, true
end

function Groups:IsRoleOptional(entry, role)
    if not entry or type(entry.opt) ~= "table" or not entry.opt[role] then return false end
    if entry.activity and self:IsOutdoor(self:GetListingMode(entry)) then return false end

    return (entry[role] or 0) == 0 and self:Total(entry) > 0
end

function Groups:CanApplyWithRole(entry, role)
    if not entry or not GuildHelper.Specs:GetRole(role) then return false end

    return (entry[role] or 0) > 0 or self:IsRoleOptional(entry, role)
end

function Groups:CountAccepted(entry)
    local counts = {}
    for _, applicant in pairs(entry.applicants or {}) do
        if applicant.accepted then counts[applicant.role] = (counts[applicant.role] or 0) + 1 end
    end

    return counts
end

function Groups:GetSlots(entry)
    if entry.slots then return entry.slots end
    local accepted, reserved, slots = self:CountAccepted(entry), self:CountReserved(entry.reserved), {}
    for _, role in ipairs(GuildHelper.Specs.ROLES) do
        slots[role.value] = (entry[role.value] or 0) + (accepted[role.value] or 0) + (reserved[role.value] or 0)
    end

    return slots
end

function Groups:UpdatePlannedNeeds(entry)
    if entry.kind ~= "P" or not self:IsOwn(entry) then return end
    entry.slots = self:GetSlots(entry)
    local accepted, reserved = self:CountAccepted(entry), self:CountReserved(entry.reserved)
    local loose = 0
    for _, role in ipairs(GuildHelper.Specs.ROLES) do
        local avail = max(0, (entry.slots[role.value] or 0) - (reserved[role.value] or 0))
        local taken = accepted[role.value] or 0
        if taken > avail then
            loose = loose + taken - avail
            entry[role.value] = 0
        else
            entry[role.value] = avail - taken
        end
    end
    for _, role in ipairs({"DAMAGER", "HEALER", "TANK"}) do
        local used = min(loose, entry[role])
        entry[role] = entry[role] - used
        loose = loose - used
    end
end

function Groups:UsesStatus(entry)
    return entry ~= nil and entry.kind == "P" and self:GetListingMode(entry) == "S"
end

function Groups:GetStatus(applicant)
    return applicant.status or (applicant.accepted and self.CONFIRMED or self.SIGNEDUP)
end

function Groups:GetStatusLabel(status)
    local info = self.statuses[status]
    if not info then return "" end

    return _G[info.name] or GuildHelper:Trans(info.slot and "LID_GROUPACCEPTED" or "LID_GROUPSIGNED")
end

function Groups:FormatApplicantStatus(entry, applicant)
    local localStatus = not self:IsOwn(entry) and self:IsSelfName(applicant.name) and self:GetLocalCalendarStatus(entry)
    if localStatus and self.statuses[localStatus] then return self:FormatStatus(localStatus) end
    if entry.calendarTitle and not applicant.inCalendar then
        local waiting = entry.calendarPlayer and "LID_GROUPINVITESENDING" or "LID_GROUPWAITSIGNUP"
        local key = self:IsInvitePending(applicant) and waiting or "LID_GROUPNOTINCALENDAR"

        return GuildHelper.Theme:GetHex("muted") .. GuildHelper:Trans(key) .. "|r"
    end

    return self:FormatStatus(self:GetStatus(applicant))
end

function Groups:FormatOwnStatus(mine)
    if mine.status == self.INVITED then return GuildHelper.Theme:GetHex("muted") .. GuildHelper:Trans("LID_GROUPWAITSIGNUP") .. "|r" end

    return self:FormatStatus(self:GetStatus(mine))
end

function Groups:FormatStatus(status)
    local info = self.statuses[status]
    if not info then return "" end

    return GuildHelper.Theme:GetHex(info.color) .. self:GetStatusLabel(status) .. "|r"
end

function Groups:GetMenuStatuses(entry, applicant)
    if not entry.calendarTitle then return self.statusMenu end
    if not applicant.statusOptions then return self.moderatorMenu end
    local allowed = {[self:GetStatus(applicant)] = true}
    for _, status in ipairs(applicant.statusOptions) do allowed[status] = true end
    local list = {}
    for _, status in ipairs(self.statusOrder) do
        if allowed[status] and self.statuses[status] then tinsert(list, status) end
    end

    return list
end

function Groups:GetStatusOptions(entry, applicant)
    local options = {}
    local full = not applicant.accepted and not self:CanApplyWithRole(entry, applicant.role)
    local waiting = not self:CanConfirm(entry, applicant)
    for _, status in ipairs(self:GetMenuStatuses(entry, applicant)) do
        local blocked = (full and self.statuses[status].slot) or (waiting and status == self.CONFIRMED)
        tinsert(options, {value = status, label = self:FormatStatus(status), disabled = blocked or nil})
    end

    return options
end

function Groups:SetStatus(entry, applicant, status)
    if not entry or not applicant or not self:UsesStatus(entry) or not self:IsOwn(entry) or not self.statuses[status] then return end
    local slot = self.statuses[status].slot == true
    if slot and not applicant.accepted and not self:CanApplyWithRole(entry, applicant.role) then return end
    if not self:CanChangeStatus(entry, applicant) or (status == self.CONFIRMED and not self:CanConfirm(entry, applicant)) then return end
    entry.slots = self:GetSlots(entry)
    applicant.accepted = slot or nil
    applicant.status = status
    applicant.unread = nil
    applicant.calendarPush = status
    applicant.pushAt = GetTime()
    self:UpdatePlannedNeeds(entry)
    self:Broadcast(entry, true)
    self:SyncCalendar(entry)
    self:Refresh()
end

function Groups:Accept(entry, applicant)
    if self:UsesStatus(entry) and entry.calendarTitle and applicant and not applicant.inCalendar then return self:InviteToCalendar(entry, applicant) end
    if self:UsesStatus(entry) then return self:SetStatus(entry, applicant, self.CONFIRMED) end
    if not entry or not applicant or entry.kind ~= "P" or not self:IsOwn(entry) or applicant.accepted then return end
    if not self:CanApplyWithRole(entry, applicant.role) then return end
    entry.slots = self:GetSlots(entry)
    applicant.accepted = true
    applicant.unread = nil
    self:UpdatePlannedNeeds(entry)
    self:Broadcast(entry, true)
    self:Refresh()
end

Groups.REMOVEDROLE = "OUT"
function Groups:CanRemoveApplicant(entry, applicant)
    return applicant ~= nil and not applicant.leader and self:IsOwn(entry)
end

function Groups:FindRemoved(entry, name)
    local key = self:Name(name)
    if not entry.removed or not key then return nil end
    if entry.removed[key] then return key end
    local base = self:BaseName(name)
    for removed in pairs(entry.removed) do
        if self:BaseName(removed) == base then return removed end
    end

    return nil
end

function Groups:RemoveApplicant(entry, applicant)
    if not self:CanRemoveApplicant(entry, applicant) then return false end
    local key
    for applicantKey, item in pairs(entry.applicants or {}) do
        if item == applicant then key = applicantKey end
    end
    if not key then return false end
    entry.applicants[key] = nil
    entry.removed = entry.removed or {}
    entry.removed[key] = applicant.name
    self:UpdatePlannedNeeds(entry)
    self:Broadcast(entry, true)
    if self:UsesStatus(entry) and entry.calendarTitle and applicant.inCalendar then self:SyncCalendar(entry) end
    self:Refresh()

    return true
end

function Groups:Unaccept(entry, applicant)
    if self:UsesStatus(entry) then return self:SetStatus(entry, applicant, self.SIGNEDUP) end
    if not entry or not applicant or entry.kind ~= "P" or not self:IsOwn(entry) or not applicant.accepted then return end
    entry.slots = self:GetSlots(entry)
    applicant.accepted = nil
    self:UpdatePlannedNeeds(entry)
    self:Broadcast(entry, true)
    self:Refresh()
end

function Groups:GetDraftTime()
    local draft = self.draft[self.mode]
    local stamp = date("*t", time() + (draft.day or 0) * 86400)
    stamp.hour = draft.hour
    stamp.min = draft.minute
    stamp.sec = 0

    return time(stamp)
end

function Groups:GetDayOffset(when)
    local today = date("*t")
    today.hour = 12
    today.min = 0
    today.sec = 0
    local target = date("*t", when)
    target.hour = 12
    target.min = 0
    target.sec = 0

    return floor((time(target) - time(today)) / 86400 + 0.5)
end

function Groups:DayLabel(when, offset)
    if offset == 0 then return GuildHelper:Trans("LID_TODAY") end
    if offset == 1 then return GuildHelper:Trans("LID_TOMORROW") end
    local weekday = _G[self.WEEKDAYS[tonumber(date("%w", when)) + 1]] or date("%a", when)

    return weekday .. " " .. date(GuildHelper:Trans("LID_GROUPDATEFORMAT"), when)
end

function Groups:FormatWhen(when)
    return self:DayLabel(when, self:GetDayOffset(when)) .. " " .. date("%H:%M", when)
end

function Groups:Send(message, key)
    if self.guild and #message <= 253 then
        self.lastSent = "F~" .. message
        self.lastSentTime = GetTime()
        GuildHelper.Sync:Send(self.lastSent, key and ("F~" .. key))
    end
end

function Groups:LearnSelf(message, sender)
    local own = UnitName("player")
    if not own or strlower(sender):sub(1, #own) ~= strlower(own) then return false end
    local parts = {strsplit("~", message)}
    local echo = message == self.lastSent and GetTime() - (self.lastSentTime or 0) < 10
    if not echo and parts[2] == "L" and parts[3] then
        for _, entry in ipairs(self:GetList()) do
            if self:IsOwn(entry) and entry.id == parts[3] then echo = true end
        end
    end

    if echo then
        self.selfSender = self:Name(sender)
        local planned = self:GetPlanned() or {}
        for _, store in ipairs({self.live, planned}) do
            for key, entry in pairs(store) do
                if entry.owner == self.selfSender and entry.owner ~= self:Self() then store[key] = nil end
            end
        end
    end

    return echo
end

function Groups:Broadcast(entry, syncSignups)
    if entry.kind == "L" then entry.expires = GetTime() + self.TTL end
    local text = table.concat({"L", entry.id, entry.kind, tostring(entry.when or 0), entry.activity, entry.TANK, entry.HEALER, entry.DAMAGER, entry.activityName}, "~")
    local firstBroadcast = not self.sent[entry.key]
    self.sent[entry.key] = GetTime()
    self:Send(text .. "~" .. self:CleanText(entry.note, 252 - #text), "G" .. entry.id)
    self:BroadcastExtra(entry, firstBroadcast or syncSignups)
    self:BroadcastOptional(entry, firstBroadcast or syncSignups)
    if firstBroadcast or syncSignups then self:BroadcastSignups(entry) end
    if entry.kind == "L" then self:BroadcastRoster(entry, firstBroadcast or syncSignups) end
end

function Groups:BroadcastExtra(entry, force)
    local records = {}
    for _, item in ipairs(entry.reserved or {}) do
        tinsert(records, "~" .. item.role .. "~" .. item.name)
    end

    local extras = table.concat(entry.extra or {}, ",")
    local signature = extras .. table.concat(records)
    local previous = entry.extraSignature or ""
    if (signature == "" and previous == "") or (not force and signature == previous) then return end
    entry.extraSignature = signature
    self.signupSerial = self.signupSerial + 1
    local header = "X~" .. entry.id .. "~" .. self.signupSerial .. "~"
    local chunks, payload = {}, "~" .. extras
    for _, record in ipairs(records) do
        if #header + 6 + #payload + #record > 240 then
            tinsert(chunks, payload)
            payload = "~"
        end
        payload = payload .. record
    end

    tinsert(chunks, payload)
    for index, chunk in ipairs(chunks) do
        self:Send(header .. index .. "~" .. #chunks .. chunk, "X" .. entry.id .. ":" .. index)
    end
end

function Groups:BroadcastOptional(entry, force)
    local codes = self:EncodeOptionalRoles(entry.opt)
    local previous = entry.optSignature or ""
    if (codes == "" and previous == "") or (not force and codes == previous) then return end
    entry.optSignature = codes
    self:Send("O~" .. entry.id .. "~" .. codes, "O" .. entry.id)
end

function Groups:BroadcastRoster(entry, force)
    local roster = self:GetLiveRoster(entry.soloRole)
    local records, leader = {}, ""
    for _, member in ipairs(roster) do
        tinsert(records, "~" .. member.name .. "~" .. member.role)
        if member.leader then leader = member.name end
    end
    local signature = table.concat(records) .. "~" .. leader
    if not force and entry.rosterSignature == signature then return end
    entry.roster, entry.rosterSignature, entry.leader = roster, signature, leader ~= "" and leader or nil

    self.signupSerial = self.signupSerial + 1
    local header = "M~" .. entry.id .. "~" .. self.signupSerial .. "~"
    local chunks, payload = {}, ""
    for _, record in ipairs(records) do
        if #header + #payload + #record > 240 then
            tinsert(chunks, payload)
            payload = ""
        end
        payload = payload .. record
    end
    tinsert(chunks, payload)
    for index, chunk in ipairs(chunks) do
        self:Send(header .. index .. "~" .. #chunks .. chunk)
    end
    self:Send("K~" .. entry.id .. "~" .. leader)
end

function Groups:BroadcastSignups(entry)
    self.signupSerial = self.signupSerial + 1
    local header = "R~" .. entry.id .. "~" .. self.signupSerial .. "~"
    local chunks, payload = {}, ""
    for _, applicant in pairs(entry.applicants or {}) do
        local status = self:UsesStatus(entry) and applicant.status
        if (entry.kind == "P" or (applicant.expires or 0) > GetTime()) and (applicant.accepted or status or self:CanApplyWithRole(entry, applicant.role)) then
            local suffix = status and status ~= self:GetStatus({accepted = applicant.accepted}) and tostring(status) or ""
            local record = "~" .. applicant.name .. "~" .. applicant.role .. (applicant.accepted and "!" or "") .. suffix
            if #header + #payload + #record > 235 then
                chunks[#chunks + 1] = payload
                payload = ""
            end

            payload = payload .. record
        end
    end

    for _, name in pairs(entry.removed or {}) do
        local record = "~" .. name .. "~" .. self.REMOVEDROLE
        if #header + #payload + #record > 235 then
            chunks[#chunks + 1] = payload
            payload = ""
        end
        payload = payload .. record
    end

    chunks[#chunks + 1] = payload
    for index, chunk in ipairs(chunks) do
        self:Send(header .. index .. "~" .. #chunks .. chunk)
    end
end

function Groups:BroadcastOwn()
    local delay = 0
    for _, entry in ipairs(self:GetList()) do
        if self:IsOwn(entry) then
            C_Timer.After(delay, function()
                if self:CheckGuild() and self:Find(entry.key) == entry then
                    self:Broadcast(entry, true)
                end
            end)
            delay = delay + 0.4
        end
    end
end

function Groups:CanCreateRaids()
    local Bridge = GuildHelper.Bridge

    return not (Bridge and Bridge:IsRaidLocked()) or GuildHelper:IsGuildOfficer()
end

function Groups:Validate()
    if not self.guild then return false, "LID_NOGUILD" end
    local editing = self:IsPlanned(self.mode) and self:GetCurrent() or self:GetOwnLive(self.mode)
    if self:GetPageForMode(self.mode) == "raids" and not editing and not self:CanCreateRaids() then return false, "LID_GROUPRAIDLOCKED" end
    local draft = self.draft[self.mode]
    local activity = draft.activity and self:GetModeActivities(self.mode).map[draft.activity]
    if not activity then return false, self:IsOutdoor(self.mode) and "LID_GROUPCHOOSEACTIVITY" or "LID_GROUPCHOOSE" end
    if not self:IsPlanned(self.mode) then
        self:SyncSoloRole(draft)
        if not self:IsOutdoor(self.mode) and self:IsSolo() and not GuildHelper.Specs:GetRole(draft.soloRole) then return false, "LID_GROUPCHOOSEROLE" end
        if self:Total(self:GetRecruitmentNeeds(self.mode, activity, draft.soloRole, nil, draft.reserved)) == 0 then return false, "LID_GROUPFULL" end

        return true, self:GetOwnLive(self.mode) and "LID_GROUPACTIVE" or "LID_GROUPDRAFT"
    end

    local total = self:Total(draft) + #self:GetDraftReserved(draft)
    local limit = self.mode == "S" and activity.size - 1 or 39
    if total < 1 or total > limit then
        if self.mode == "S" then return false, "LID_RAIDLIMIT", limit end
        return false, "LID_GROUPLIMIT"
    end
    if self:GetDraftTime() <= time() then return false, "LID_GROUPPAST" end
    if not self:GetCurrent() and self:CountPlanned(self:Self()) >= self.MAXPLANNED then return false, "LID_GROUPMAXPLANNED" end

    return true, self:GetCurrent() and "LID_GROUPEDITING" or "LID_GROUPDRAFT"
end

function Groups:IsReady()
    return not self.lastAction or GetTime() - self.lastAction >= 2
end

function Groups:Publish()
    local planned = self:IsPlanned(self.mode)
    if not planned and self:GetChatCooldown() > 0 then return end
    if not self:CheckGuild() or not self:IsReady() or not self:Validate() then return end
    local owner = self:Self()
    if not owner then return end
    self.lastAction = GetTime()
    local draft = self.draft[self.mode]
    local activity = self:GetModeActivities(self.mode).map[draft.activity]
    local entry = self:GetCurrent()
    local repost = self:IsManualRepost(entry)
    local isNew = entry == nil
    if not entry then
        local stamp = time()
        local id
        repeat
            id = stamp .. ":" .. random(100000000, 999999999)
        until not self:Find(owner .. "#" .. id)
        entry = {
            id = id,
            key = owner .. "#" .. id,
            routeByID = true,
            owner = owner,
            name = GuildHelper.Sync:GetOwnName() or UnitName("player"),
            kind = planned and "P" or "L",
            applicants = {}
        }

        self:GetStore(entry.kind)[entry.key] = entry
        if planned then draft.editing = entry.key end
    end

    if entry.kind == "L" then
        entry.soloRole = draft.soloRole
        entry.soloChoice = draft.soloChoice
        entry.chatRepeatMinutes = draft.chatRepeatMinutes
    end
    entry.reserved = self:CopyReserved(draft.reserved)
    entry.opt = not self:IsOutdoor(self.mode) and self:CopyOptionalRoles(draft.optional) or nil
    local counts = entry.kind == "L" and self:GetRecruitmentNeeds(self.mode, activity, entry.soloRole, nil, entry.reserved) or draft
    for _, role in ipairs(GuildHelper.Specs.ROLES) do
        entry[role.value] = counts[role.value]
    end
    if entry.kind == "P" then
        local reserved = self:CountReserved(entry.reserved)
        entry.slots = {}
        for _, role in ipairs(GuildHelper.Specs.ROLES) do
            entry.slots[role.value] = (counts[role.value] or 0) + (reserved[role.value] or 0)
        end
        self:UpdatePlannedNeeds(entry)
    end

    local activities = self:GetModeActivities(self.mode)
    local extra, labels = {}, {activity.label}
    for _, key in ipairs(self:GetDraftActivities(self.mode)) do
        local option = activities.map[key]
        if key ~= activity.value and option and option.size == activity.size and #extra < self.MAXACTIVITIES - 1 then
            tinsert(extra, key)
            tinsert(labels, option.label)
        end
    end

    entry.activity = activity.value
    entry.extra = #extra > 0 and extra or nil
    entry.activityName = self:CleanText(table.concat(labels, ", "), 110)
    entry.note = self:CleanText(draft.note, 110)
    entry.when = planned and self:GetDraftTime() or 0
    self.selected = entry.key
    entry.chatLanguage = draft.chatLanguage or GuildHelper:GetLanguage()
    if repost then
        entry.lastChatState = nil
        entry.lastChatText = nil
    end
    self:Broadcast(entry)
    if isNew and self.mode == "S" and GuildHelper.Calendar then entry.calendarPending = true end
    if not isNew and entry.calendarTitle and (entry.note ~= entry.calendarNote or entry.when ~= self:GetCalendarWhen(entry)) then entry.calendarUpdate = true end
    self:QueueAnnouncement(entry)
    self:TickAnnouncements()
    local free = self.chatSendingAt ~= GetTime()
    if entry.calendarPending and free then self:AddToCalendar(entry) end
    if entry.calendarUpdate and free then self:UpdateCalendar(entry) end
    self:Refresh()
end

function Groups:AddToCalendar(entry)
    if not entry or not entry.calendarPending or not self:IsOwn(entry) or not GuildHelper.Calendar then return end
    local activity = self:GetActivity(entry.activity)
    local title = self:GetCalendarTitle(entry)
    local ok, guild = GuildHelper.Calendar:CreateRaidEvent(title, activity and activity.mapID, entry.when, entry.note)
    if ok then
        entry.calendarPending = nil
        entry.calendarTitle = guild and title or nil
        entry.calendarPlayer = guild or nil
        entry.calendarWhen, entry.calendarNote = entry.when, entry.note
        if self.calendarSynced then self.calendarSynced[entry.key] = nil end
    end
    self:Refresh()
end

function Groups:GetCalendarWhen(entry)
    return entry.calendarWhen or entry.when
end

function Groups:UpdateCalendar(entry, clicked)
    if not entry or not entry.calendarUpdate or not entry.calendarTitle or not self:IsOwn(entry) or not GuildHelper.Calendar then return end
    if GuildHelper.Calendar:UpdateRaidEvent(entry.calendarTitle, self:GetCalendarWhen(entry), entry.when, entry.note) then
        entry.calendarUpdate = nil
        entry.calendarWhen, entry.calendarNote = entry.when, entry.note
    elseif clicked then
        UIErrorsFrame:AddMessage(GuildHelper:Trans("LID_GROUPCALENDARBUSY"), 1, 0.3, 0.3)
    end
    self:Refresh()
end

function Groups:DeleteCalendar(entry)
    if not entry or not entry.calendarTitle or not self:IsOwn(entry) or not GuildHelper.Calendar then return end
    GuildHelper.Calendar:DeleteRaidEvent(entry.calendarTitle, self:GetCalendarWhen(entry), entry.owner)
end

function Groups:HoldCalendar()
    local Calendar = GuildHelper.Calendar
    if not Calendar then return end
    local draft = self.draft.S
    local entry = self.content and self.content:IsVisible() and self.mode == "S" and (self:Find(draft and draft.editing) or self:Find(self.selected))
    if entry and entry.calendarTitle and self:IsOwn(entry) and (entry.calendarUpdate or entry.key == draft.editing) then
        Calendar:Hold(entry.key, entry.calendarTitle, self:GetCalendarWhen(entry), entry.owner)
    else
        Calendar:Release()
    end
end

function Groups:GetCalendarTitle(entry)
    local activity = self:GetActivity(entry.activity)

    return entry.calendarTitle or self:CleanText(activity and activity.name or entry.activityName, 31)
end

function Groups:BaseName(name)
    local base = (name or ""):match("^([^%-]+)") or ""

    return strlower(base:gsub("%s", ""))
end

function Groups:FindCalendarApplicant(entry, name)
    local key = self:Name(name)
    if not key or entry.applicants[key] then return key, key and entry.applicants[key] end
    local base, found = self:BaseName(name), nil
    for other, applicant in pairs(entry.applicants) do
        if self:BaseName(applicant.name) == base then
            if found then return key, nil end
            found = other
        end
    end
    if found then return found, entry.applicants[found] end

    return key, nil
end

function Groups:HasCalendarWork(entry)
    for _, applicant in pairs(entry.applicants or {}) do
        if (applicant.calendarPush and GetTime() - (applicant.pushAt or 0) < self.INVITEWAIT * 2) or (entry.calendarPlayer and self:IsInvitePending(applicant)) then return true end
    end

    return false
end

function Groups:HasOpenInvites(entry)
    if not entry.calendarPlayer then return false end
    for _, applicant in pairs(entry.applicants or {}) do
        if applicant.inCalendar and applicant.status == self.INVITED then return true end
    end

    return false
end

function Groups:GetCalendarInterval(entry)
    if self:HasCalendarWork(entry) then return self.CALENDARBUSY end

    return self:HasOpenInvites(entry) and self.CALENDARWAIT or self.PLANINTERVAL
end

function Groups:GetCalendarName(name)
    local short, realm = (name or ""):match("^(.-)%-([^%-]+)$")
    local own = (GetRealmName and GetRealmName() or ""):gsub("%s", "")
    if short and short ~= "" and realm:gsub("%s", "") == own then return short end

    return name
end

function Groups:GetMemberRole(name)
    local Members = GuildHelper.Members
    local member = Members:FindByName(name)
    local data = member and Members:GetData(member)
    local spec = data and data.specs and data.specs[1]

    return spec and GuildHelper.Specs:GetRole(spec.role) and spec.role or "DAMAGER"
end

function Groups:CanConfirm(entry, applicant)
    return not entry.calendarTitle or (applicant.inCalendar == true and self.answered[self:GetStatus(applicant)] == true)
end

function Groups:CanChangeStatus(entry, applicant)
    if applicant.status == self.INVITED then return false end

    return not entry.calendarTitle or applicant.inCalendar == true
end

function Groups:IsCalendarInvited(entry)
    if not self:UsesStatus(entry) then return false end
    local me = self:Self()
    local mine = me and entry.applicants and entry.applicants[me]

    return mine ~= nil and mine.status ~= nil
end

Groups.ANSWERHOLD = 60
function Groups:GetLocalCalendarStatus(entry)
    if not entry or self:IsOwn(entry) or not self:UsesStatus(entry) or not GuildHelper.Calendar then return nil end

    return GuildHelper.Calendar:GetOwnStatus(self:GetCalendarTitle(entry), entry.when, entry.owner)
end

function Groups:GetOwnInvite(entry)
    if not entry or self:IsOwn(entry) or not self:UsesStatus(entry) or entry.removedSelf then return nil end
    if entry.inviteAnswered and GetTime() - entry.inviteAnswered < self.ANSWERHOLD then return nil end
    local me = self:Self()
    local mine = me and entry.applicants and entry.applicants[me]
    local localStatus = self:GetLocalCalendarStatus(entry)
    if localStatus ~= nil then
        if localStatus ~= self.INVITED then return nil end

        return entry.applied or (mine and mine.role) or entry.invitedRole or self:GetApplicationRole(entry)
    end
    if mine and mine.status == self.INVITED then return entry.applied or mine.role end

    return entry.invitedRole
end

function Groups:AnswerInvite(accept)
    local entry = self:Find(self.selected)
    local role = self:GetOwnInvite(entry)
    if not role or not GuildHelper.Calendar then return false end
    local ok, answered = GuildHelper.Calendar:RespondInvite(self:GetCalendarTitle(entry), entry.when, entry.owner, accept, true)
    if not ok and not answered then
        UIErrorsFrame:AddMessage(GuildHelper:Trans("LID_GROUPANSWERFAILED"), 1, 0.3, 0.3)
        return false
    end
    self.lastAction = GetTime()
    entry.inviteAnswered = GetTime()
    if accept and not entry.applied then
        entry.applied = role
        self:SendApplication(entry)
    elseif not accept then
        self:Withdraw(entry)
    end
    self:Refresh()

    return true
end

function Groups:AnnounceInvite(entry)
    local text = format(GuildHelper:Trans("LID_GROUPINVITEDCHAT"), entry.name or "", self:GetActivityName(entry), self:FormatWhen(entry.when))
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ff96[GuildHelper]|r " .. text)
end

function Groups:InviteMember(entry, member)
    if not entry or not member or not self:UsesStatus(entry) or not self:IsOwn(entry) then return false end
    local key = member and self:Name(member.name)
    if not key or self:IsSelfName(member.name) then return false end
    entry.applicants = entry.applicants or {}
    local removed = self:FindRemoved(entry, member.name)
    if removed then entry.removed[removed] = nil end
    local applicant = entry.applicants[key]
    if applicant then
        if applicant.inCalendar or self:IsInvitePending(applicant) then return false end
        self:InviteToCalendar(entry, applicant)

        return true
    end
    entry.applicants[key] = {name = member.name, role = self:GetMemberRole(member.name)}
    self:InviteToCalendar(entry, entry.applicants[key])

    return true
end

function Groups:IsInvitePending(applicant)
    return applicant.invite == true and (applicant.inviteTries or 0) < self.MAXINVITETRIES
end

function Groups:InviteToCalendar(entry, applicant)
    if not entry or not applicant or self:IsInvitePending(applicant) or applicant.inCalendar or not self:IsOwn(entry) then return end
    if applicant.accepted then
        entry.slots = self:GetSlots(entry)
        applicant.accepted = nil
        self:UpdatePlannedNeeds(entry)
    end
    applicant.invite = true
    applicant.inviteTries, applicant.inviteAt = nil, nil
    applicant.status = self.INVITED
    applicant.calendarPush = nil
    applicant.unread = nil
    self:Broadcast(entry, true)
    self:SyncCalendar(entry)
    self:Refresh()
end

function Groups:SyncCalendar(entry)
    if not entry or not entry.calendarTitle or not self:IsOwn(entry) or not GuildHelper.Calendar then return false end
    local ok = GuildHelper.Calendar:ReadRaidEvent(entry.calendarTitle, self:GetCalendarWhen(entry), entry.owner, function(invites) self:MergeCalendar(entry, invites) end, entry.key)
    self.calendarSynced = self.calendarSynced or {}
    if ok then self.calendarSynced[entry.key] = GetTime() end

    return ok
end

function Groups:SyncOpenEvent()
    local Calendar = GuildHelper.Calendar
    if not Calendar then return end
    for _, entry in pairs(self:GetPlanned() or {}) do
        if entry.calendarTitle and self:IsOwn(entry) and Calendar:IsOpenRaidEvent(entry.calendarTitle, self:GetCalendarWhen(entry)) then
            self:SyncCalendar(entry)

            return
        end
    end
end

function Groups:TickCalendar(now)
    self.calendarSynced = self.calendarSynced or {}
    local oldest, oldestAt
    for key, entry in pairs(self:GetPlanned() or {}) do
        local at = self.calendarSynced[key] or 0
        local interval = self:GetCalendarInterval(entry)
        if entry.calendarTitle and self:IsOwn(entry) and now - at >= interval and (not oldestAt or at < oldestAt) then oldest, oldestAt = entry, at end
    end
    if oldest then self:SyncCalendar(oldest) end
end

function Groups:MergeCalendar(entry, invites)
    if not self:IsOwn(entry) or not self:Find(entry.key) then return end
    entry.applicants = entry.applicants or {}
    entry.slots = self:GetSlots(entry)
    local seen, changed, drop = {}, false, {}
    for _, invite in ipairs(invites) do
        local key, applicant
        if self:FindRemoved(entry, invite.name) then
            tinsert(drop, invite.index)
        else
            key, applicant = self:FindCalendarApplicant(entry, invite.name)
        end
        if key then seen[key] = true end
        if applicant and applicant.calendarPush then
            if applicant.calendarPush == invite.status then
                applicant.calendarPush = nil
            elseif invite.status ~= self.INVITED and C_Calendar.EventSetInviteStatus then
                pcall(C_Calendar.EventSetInviteStatus, invite.index, applicant.calendarPush)
            end
        elseif key and self.statuses[invite.status] then
            if not applicant then
                applicant = {name = invite.name, role = self:GetMemberRole(invite.name), calendar = true, unread = true}
                entry.applicants[key] = applicant
                changed = true
                if GuildHelper.Notifications then GuildHelper.Notifications:Application(entry.key, key, invite.name) end
            end
            local slot = self.statuses[invite.status].slot == true
            if applicant.status ~= invite.status or (applicant.accepted == true) ~= slot then
                applicant.status = invite.status
                applicant.accepted = slot or nil
                changed = true
            end
        end
        if applicant and invite.options then applicant.statusOptions = invite.options end
    end
    if entry.calendarPlayer and C_Calendar.EventRemoveInvite then
        table.sort(drop, function(a, b) return a > b end)
        for _, index in ipairs(drop) do
            pcall(C_Calendar.EventRemoveInvite, index)
        end
    end

    for key, applicant in pairs(entry.applicants) do
        if seen[key] then
            if not applicant.inCalendar or applicant.invite then changed = true end
            applicant.inCalendar, applicant.invite, applicant.inviteTries = true, nil, nil
        elseif applicant.calendar then
            entry.applicants[key] = nil
            changed = true
        elseif applicant.inCalendar then
            applicant.inCalendar, applicant.status, applicant.accepted, applicant.calendarPush = nil, nil, nil, nil
            changed = true
        elseif entry.calendarPlayer and self:IsInvitePending(applicant) and C_Calendar.EventInvite and GetTime() - (applicant.inviteAt or -self.INVITEWAIT) >= self.INVITEWAIT then
            applicant.inviteTries = (applicant.inviteTries or 0) + 1
            applicant.inviteAt = GetTime()
            pcall(C_Calendar.EventInvite, self:GetCalendarName(applicant.name))
            changed = changed or not self:IsInvitePending(applicant)
        end
    end

    if not changed then return end
    self:UpdatePlannedNeeds(entry)
    self:Broadcast(entry, true)
    self:Refresh()
end

function Groups:SaveLiveForReload()
    local entries = {}
    for _, entry in pairs(self.live) do
        if self:IsOwn(entry) then tinsert(entries, entry) end
    end

    local saved = #entries > 0 and {guild = self.guild, entries = entries, signupSerial = self.signupSerial} or nil
    GuildHelper:SetConfig("GROUPLIVERELOAD", saved)
end

function Groups:RestoreLiveAfterReload()
    if not self.reloadReadyAt or GetTime() < self.reloadReadyAt then return end
    self.reloadReadyAt = nil
    local saved = GuildHelper:GetConfig("GROUPLIVERELOAD")
    GuildHelper:SetConfig("GROUPLIVERELOAD", nil)
    if not saved or saved.guild ~= self.guild then return end
    for _, entry in ipairs(saved.entries or {saved.entry}) do
        self:RestoreLiveEntry(entry, saved.signupSerial)
    end
end

function Groups:RestoreLiveEntry(entry, signupSerial)
    local mode = self:GetListingMode(entry)
    if not self:IsOwn(entry) or self:GetOwnLive(mode) then return end
    if entry.lastChatText and not entry.lastChatState then
        entry.lastChatState = self:GetLiveChatState(entry, entry.lastChatText)
    end

    local activity = self:GetActivity(entry.activity)
    self:PruneReserved(entry.reserved)
    local needs = self:GetRecruitmentNeeds(mode, activity, entry.soloRole, entry.activity, entry.reserved)
    if self:Total(needs) == 0 then return end
    for _, role in ipairs(GuildHelper.Specs.ROLES) do
        entry[role.value] = needs[role.value]
    end

    self.signupSerial = max(self.signupSerial, signupSerial or 0)
    self.live[entry.key] = entry
    local draft = self.draft[mode]
    draft.activity, draft.note, draft.soloRole = entry.activity, entry.note, entry.soloRole
    draft.soloChoice = entry.soloChoice or entry.soloRole
    draft.activities = self:GetActivityKeys(entry)
    draft.reserved = self:CopyReserved(entry.reserved) or {}
    draft.optional = self:CopyOptionalRoles(entry.opt)
    entry.extraSignature = nil
    entry.optSignature = nil
    draft.chatLanguage = entry.chatLanguage
    draft.chatRepeatMinutes = entry.chatRepeatMinutes
    if self.mode == mode then
        self.selected = entry.key
        self:SyncNote()
    end
    self:Broadcast(entry, true)
end

function Groups:Close(entry)
    if not entry then return end
    self:Send("D~" .. entry.id, "G" .. entry.id)
    local store = self:GetStore(entry.kind)
    if store then store[entry.key] = nil end
    if self.announcements then self.announcements[entry.key] = nil end
    local draft = self.draft[self:GetListingMode(entry)]
    if draft.editing == entry.key then draft.editing = nil end
    self:Refresh()
end

function Groups:GetCurrent()
    if not self:IsPlanned(self.mode) then return self:GetOwnLive(self.mode) end
    local draft = self.draft[self.mode]
    local entry = self:Find(draft.editing)
    if not entry then draft.editing = nil end

    return entry
end

function Groups:CloseCurrent()
    local entry = self:GetCurrent()
    self:DeleteCalendar(entry)
    self:Close(entry)
end

function Groups:Request()
    if not self:CheckGuild() then return end
    if self.lastQuery and GetTime() - self.lastQuery < 30 then return end
    self.lastQuery = GetTime()
    self:Send("Q")
end

function Groups:SendApplication(entry)
    self.applySent[entry.key] = GetTime()
    entry.applicants = entry.applicants or {}
    local previous = entry.applicants[self:Self()]
    entry.applicants[self:Self()] = {
        name = GuildHelper.Sync:GetOwnName() or UnitName("player"),
        role = entry.applied,
        accepted = previous and previous.accepted and previous.role == entry.applied or nil,
        status = previous and previous.role == entry.applied and previous.status or nil,
        expires = entry.kind == "L" and GetTime() + self.TTL or nil
    }
    self:Send(table.concat({"A", entry.owner, entry.id, entry.applied}, "~"), "A" .. entry.key)
end

function Groups:Withdraw(entry)
    if not entry or not entry.applied then return end
    self:Send("W~" .. entry.owner .. "~" .. entry.id, "A" .. entry.key)
    entry.applied = nil
    if entry.applicants then entry.applicants[self:Self()] = nil end
end

function Groups:GetChoiceSpec(choice)
    local Specs = GuildHelper.Specs
    if type(choice) == "number" then
        local spec = Specs:GetOwn()[choice]

        return spec and Specs:GetRole(spec.role) and spec or nil
    end

    return Specs:GetRole(choice) and {role = choice} or nil
end

function Groups:ResolveChoice(choice, fallback)
    local spec = self:GetChoiceSpec(choice)
    if spec then return choice, spec end
    for slot = 1, #GuildHelper.Specs.SLOTS do
        spec = self:GetChoiceSpec(slot)
        if spec then return slot, spec end
    end

    return fallback, self:GetChoiceSpec(fallback)
end

function Groups:GetChoiceOptions()
    local Specs = GuildHelper.Specs
    local options = {}
    for slot = 1, #Specs.SLOTS do
        local spec = self:GetChoiceSpec(slot)
        if spec then tinsert(options, {value = slot, label = GuildHelper:Trans(slot == 1 and "LID_MAINSPECSHORT" or "LID_SECONDSPECSHORT") .. ":  " .. Specs:Format(spec)}) end
    end

    tinsert(options, {header = true, label = GuildHelper:Trans("LID_GROUPCUSTOMROLE")})
    for _, role in ipairs(Specs.ROLES) do
        tinsert(options, {value = role.value, label = Specs:Format({role = role.value})})
    end

    return options
end

function Groups:SyncSoloRole(draft)
    local choice, spec = self:ResolveChoice(draft.soloChoice)
    draft.soloChoice = choice
    draft.soloRole = spec and spec.role

    return spec
end

function Groups:GetApplicationRole(entry)
    if self:IsOutdoor(self:GetListingMode(entry)) then return "DAMAGER" end
    local _, spec = self:ResolveChoice(self.roleChoice, "DAMAGER")

    return spec.role
end

function Groups:Apply()
    if not self:CheckGuild() or not self:IsReady() then return end
    local entry = self:Find(self.selected)
    if not entry or self:IsOwn(entry) then return end
    self.lastAction = GetTime()
    local role = self:GetApplicationRole(entry)
    local calendar = self:UsesStatus(entry) and GuildHelper.Calendar
    if entry.applied then
        self:Withdraw(entry)
        if calendar then calendar:RespondInvite(self:GetCalendarTitle(entry), entry.when, entry.owner, false) end
    elseif self:CanApplyWithRole(entry, role) then
        if entry.kind == "L" then
            for _, other in pairs(self.live) do
                self:Withdraw(other)
            end
        end

        entry.applied = role
        self:SendApplication(entry)
    end

    self:Refresh()
end

function Groups:ReadListing(owner, sender, parts)
    local id, kind, when, activity = parts[3], parts[4], tonumber(parts[5]), parts[6]
    if #id > 24 or not id:match("^%d+:%d+$") or (kind ~= "L" and kind ~= "P") or not when then return false end
    local raidSize = self:GetRaidSize(activity)
    if not raidSize and not activity:match("^[adeqz]%d+$") then return false end
    local outdoor = self:IsOutdoor(self:GetActivityMode(activity))
    if outdoor and kind == "P" then return false end
    local name = self:CleanText(parts[10], 110)
    if name == "" then return false end
    local now = time()
    if kind == "P" and (when < now - self.KEEP or when > now + (self.DAYS + 1) * 86400) then return false end
    local key = owner .. "#" .. id
    local store = self:GetStore(kind)
    local entry = store[key]
    if not entry and kind == "P" and self:CountPlanned(owner) >= self.MAXPLANNED then return false end
    entry = entry or {
        id = id,
        key = key,
        owner = owner,
        kind = kind
    }

    local counts = {}
    for index, role in ipairs(GuildHelper.Specs.ROLES) do
        local count = tonumber(parts[index + 6])
        if not count or count < 0 or count > 39 or count ~= floor(count) then return false end
        counts[role.value] = count
    end

    local total = self:Total(counts)
    if total > (raidSize and raidSize - 1 or 39) or (kind == "L" and total < 1) then return false end
    if outdoor and (total > 4 or counts.TANK ~= 0 or counts.HEALER ~= 0) then return false end
    for role, count in pairs(counts) do
        entry[role] = count
    end
    entry.name = sender
    entry.when = kind == "P" and when or 0
    entry.activity = activity
    entry.activityName = name
    entry.note = self:CleanText(parts[11], 110)
    if kind == "L" then entry.expires = GetTime() + self.TTL end
    store[key] = entry
    self.seen[key] = GetTime()
    if GuildHelper.Notifications then
        local category = raidSize and (kind == "L" and "NEWLIVERAID" or "NEWPLANNEDRAID") or (kind == "L" and "NEWLIVE" or "NEWPLANNED")
        GuildHelper.Notifications:NewEntry(key, owner, tonumber(id:match("^%d+")), category, true)
    end
    self:NotifyIfWatched(entry)

    return true
end

function Groups:ReadRoster(owner, parts)
    local entry = parts[3] and self.live[owner .. "#" .. parts[3]]
    local serial, index, total = tonumber(parts[4]), tonumber(parts[5]), tonumber(parts[6])
    if not entry or not serial or serial <= (entry.rosterSerial or 0) or serial ~= floor(serial) or not index or not total
        or index < 1 or index > total or total > 40 or index ~= floor(index) or total ~= floor(total)
        or #parts % 2 ~= 0 then return false end
    if index == 1 then entry.rosterSnapshot = {serial = serial, next = 1, total = total, members = {}} end
    local snapshot = entry.rosterSnapshot
    if not snapshot or snapshot.serial ~= serial or snapshot.next ~= index or snapshot.total ~= total then return false end
    for i = 7, #parts, 2 do
        local name, role = parts[i], parts[i + 1]
        if #snapshot.members >= 40 or not self:Name(name) or not self.roleOrder[role] then
            entry.rosterSnapshot = nil
            return false
        end
        tinsert(snapshot.members, {name = name, role = role})
    end
    snapshot.next = index + 1
    if index ~= total then return false end
    self:SortRoster(snapshot.members)
    entry.roster, entry.rosterSerial, entry.rosterSnapshot = snapshot.members, serial, nil
    return true
end

function Groups:ReadSignupSnapshot(owner, parts)
    local entry = parts[3] and self:Find(owner .. "#" .. parts[3])
    local serial, index, total = tonumber(parts[4]), tonumber(parts[5]), tonumber(parts[6])
    if not entry or self:IsOwn(entry) or not serial or not index or not total or index < 1 or index > total or total ~= floor(total) or #parts % 2 ~= 0 then return false end
    local snapshot = self.signupSnapshots[entry.key]
    if index == 1 then
        snapshot = {serial = serial, next = 1, total = total, applicants = {}, changes = {}, expires = GetTime() + self.TTL}
        self.signupSnapshots[entry.key] = snapshot
    end

    if not snapshot or snapshot.serial ~= serial or snapshot.next ~= index or snapshot.total ~= total then return false end
    for i = 7, #parts, 2 do
        local name = parts[i]
        local role, mark, digit = parts[i + 1]:match("^(%u+)(!?)(%d?)$")
        local accepted = mark == "!"
        local status = self.statuses[tonumber(digit)] and tonumber(digit) or nil
        local key = self:Name(name)
        if parts[i + 1] == self.REMOVEDROLE then
            if self:IsSelfName(name) then snapshot.selfRemoved = true end
        elseif key and GuildHelper.Specs:GetRole(role) and (accepted or status or self:CanApplyWithRole(entry, role)) then
            if self:IsSelfName(name) then
                snapshot.selfAccepted = accepted and role or nil
                snapshot.selfStatus = status
                snapshot.selfRole = role
            else
                snapshot.applicants[key] = {
                    name = name,
                    role = role,
                    accepted = accepted or nil,
                    status = status,
                    expires = entry.kind == "L" and GetTime() + self.TTL or nil
                }
            end
        end
    end

    snapshot.next = index + 1
    if index ~= total then return false end
    for key in pairs(snapshot.changes) do
        snapshot.applicants[key] = entry.applicants[key]
    end

    local me = self:Self()
    entry.removedSelf = snapshot.selfRemoved or nil
    if snapshot.selfRemoved and entry.applied then
        entry.applied = nil
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff96[GuildHelper]|r " .. format(GuildHelper:Trans("LID_GROUPREMOVEDYOU"), entry.name or "", self:GetActivityName(entry)))
    end
    local invited = not entry.applied and not snapshot.selfRemoved and snapshot.selfStatus == self.INVITED and snapshot.selfRole or nil
    if invited and not entry.invitedRole then self:AnnounceInvite(entry) end
    entry.invitedRole = invited
    if entry.applied and me and entry.applicants then
        local mine = entry.applicants[me]
        if mine then
            mine.accepted = snapshot.selfAccepted ~= nil and snapshot.selfAccepted == mine.role or nil
            mine.status = snapshot.selfStatus
        end
        snapshot.applicants[me] = mine
    end

    entry.applicants = snapshot.applicants
    self.signupSnapshots[entry.key] = nil

    return true
end

function Groups:ReadExtraKeys(entry, text)
    local keys, seen = {}, {[entry.activity] = true}
    if text == "" then return keys end
    if self:IsOutdoor(self:GetActivityMode(entry.activity)) then return nil end
    local raidSize = self:GetRaidSize(entry.activity)
    for key in (text .. ","):gmatch("([^,]*),") do
        local valid = raidSize and self:GetRaidSize(key) == raidSize or (not raidSize and key:match("^[ade]%d+$"))
        if not valid or seen[key] or #keys >= self.MAXACTIVITIES - 1 then return nil end
        seen[key] = true
        tinsert(keys, key)
    end

    return keys
end

function Groups:ReadExtra(owner, parts)
    local entry = parts[3] and self:Find(owner .. "#" .. parts[3])
    local serial, index, total = tonumber(parts[4]), tonumber(parts[5]), tonumber(parts[6])
    if not entry or self:IsOwn(entry) or not serial or not index or not total or index < 1 or index > total or total > 20
        or index ~= floor(index) or total ~= floor(total) or #parts < 7 or #parts % 2 ~= 1 then return false end
    local snapshot = self.extraSnapshots[entry.key]
    if index == 1 then
        local extra = self:ReadExtraKeys(entry, parts[7])
        if not extra then return false end
        snapshot = {serial = serial, next = 1, total = total, extra = extra, reserved = {}, expires = GetTime() + self.TTL}
        self.extraSnapshots[entry.key] = snapshot
    end

    if not snapshot or snapshot.serial ~= serial or snapshot.next ~= index or snapshot.total ~= total then return false end
    for i = 8, #parts, 2 do
        local role, name = parts[i], self:CleanText(parts[i + 1], 48)
        if #snapshot.reserved >= self.MAXRESERVED or not GuildHelper.Specs:GetRole(role) or name == "" then
            self.extraSnapshots[entry.key] = nil
            return false
        end
        tinsert(snapshot.reserved, {role = role, name = name})
    end

    snapshot.next = index + 1
    if index ~= total then return false end
    entry.extra = #snapshot.extra > 0 and snapshot.extra or nil
    entry.reserved = #snapshot.reserved > 0 and snapshot.reserved or nil
    self.extraSnapshots[entry.key] = nil
    self:NotifyIfWatched(entry)

    return true
end

function Groups:ReadOptional(owner, parts)
    if #parts ~= 4 or not parts[3] then return false end
    local entry = self:Find(owner .. "#" .. parts[3])
    if not entry or self:IsOwn(entry) or self:IsOutdoor(self:GetListingMode(entry)) then return false end
    local opt, ok = self:DecodeOptionalRoles(parts[4])
    if not ok then return false end
    if self:EncodeOptionalRoles(entry.opt) == self:EncodeOptionalRoles(opt) then return false end
    entry.opt = opt

    return true
end

function Groups:ReadApplication(owner, sender, parts)
    local target, id = self:Name(parts[3]), parts[4]
    if not target or not id or not id:match("^%d+:%d+$") then return false end
    local ownName = self:Self()
    local entry = self:Find((self:IsSelfName(target) and ownName or target) .. "#" .. id)
    if not entry and ownName and GuildHelper:IsForever() then
        local listing = self:Find(ownName .. "#" .. id)
        if listing and (listing.routeByID or self:Name(listing.name) == target) then entry = listing end
    end
    if not entry then
        GuildHelper.Sync:Trace("Gruppenanmeldung empfangen, Gruppen-ID nicht zugeordnet:", id)
        return false
    end
    entry.applicants = entry.applicants or {}
    if parts[2] == "A" and entry.removed and entry.removed[owner] and self:IsOwn(entry) then return true end
    local previous = entry.applicants[owner]
    local keepsAccepted = previous and previous.accepted and previous.role == parts[5]
    if parts[2] == "W" and #parts == 4 then
        entry.applicants[owner] = nil
    elseif parts[2] == "A" and #parts == 5 and GuildHelper.Specs:GetRole(parts[5]) and (keepsAccepted or (previous and previous.status and (previous.role == parts[5] or previous.invite)) or self:CanApplyWithRole(entry, parts[5])) then
        local isNew = previous == nil
        local own = self:IsOwn(entry)
        local keep = previous and (previous.role == parts[5] or previous.invite)
        entry.applicants[owner] = {
            name = sender,
            role = parts[5],
            accepted = keepsAccepted or nil,
            status = keep and previous.status or nil,
            calendarPush = keep and previous.calendarPush or nil,
            invite = keep and previous.invite or nil,
            inviteTries = keep and previous.inviteTries or nil,
            inviteAt = keep and previous.inviteAt or nil,
            pushAt = keep and previous.pushAt or nil,
            statusOptions = keep and previous.statusOptions or nil,
            inCalendar = keep and previous.inCalendar or nil,
            unread = own and (isNew or previous.unread) or nil,
            expires = entry.kind == "L" and GetTime() + self.TTL or nil
        }
        if isNew and own and GuildHelper.Notifications then
            GuildHelper.Notifications:Application(entry.key, owner, sender)
        end
    else
        return false
    end
    if previous and previous.accepted and not keepsAccepted and self:IsOwn(entry) then
        self:UpdatePlannedNeeds(entry)
        self:Broadcast(entry, true)
    end

    local snapshot = self.signupSnapshots[entry.key]
    if snapshot then snapshot.changes[owner] = true end

    return true
end

function Groups:OnMessage(message, sender)
    if not self:CheckGuild() or #message > 255 then return end
    local owner = self:Name(sender)
    if not owner or self:IsSelfName(sender) or self:LearnSelf(message, sender) then return end
    local parts = {strsplit("~", message)}
    local command = parts[2]
    local changed = false
    if command == "Q" and #parts == 2 then
        if not self.pendingReply and GetTime() - (self.lastReply or 0) >= 30 then
            self.pendingReply = true
            C_Timer.After(random(2, 6), function()
                self.pendingReply = nil
                self.lastReply = GetTime()
                if self:CheckGuild() then self:BroadcastOwn() end
            end)
        end

        return
    elseif command == "L" and #parts == 11 then
        changed = self:ReadListing(owner, sender, parts)
    elseif command == "D" and #parts == 3 then
        local key = owner .. "#" .. parts[3]
        local planned = self:GetPlanned()
        changed = self.live[key] ~= nil or planned[key] ~= nil
        self.live[key] = nil
        planned[key] = nil
    elseif command == "R" then
        changed = self:ReadSignupSnapshot(owner, parts)
    elseif command == "M" then
        changed = self:ReadRoster(owner, parts)
    elseif command == "X" then
        changed = self:ReadExtra(owner, parts)
    elseif command == "O" then
        changed = self:ReadOptional(owner, parts)
    elseif command == "K" and #parts == 4 then
        local entry = self.live[owner .. "#" .. parts[3]]
        local leader = parts[4] ~= "" and self:Name(parts[4]) or nil
        if entry and entry.leader ~= leader then
            entry.leader = leader
            changed = true
        end
    elseif command == "A" or command == "W" then
        changed = self:ReadApplication(owner, sender, parts)
    end

    if command == "A" or command == "W" then
        GuildHelper.Sync:Trace(changed and "Gruppenanmeldung verarbeitet:" or "Gruppenanmeldung verworfen:", command, parts[4])
    end
    if changed then self:Refresh() end
end

function Groups:TickOwnLive(own, now)
    if self.dirty and (not self.rosterReadyAt or now >= self.rosterReadyAt) then
        local mode = self:GetListingMode(own)
        if self:PruneReserved(own.reserved) then
            self:PruneReserved(self.draft[mode].reserved)
            if own.reserved and #own.reserved == 0 then own.reserved = nil end
        end
        local needs = self:GetRecruitmentNeeds(mode, self:GetActivity(own.activity), own.soloRole, own.activity, own.reserved)
        if self:Total(needs) == 0 then
            self:Close(own)

            return
        end

        local changed = false
        for _, role in ipairs(GuildHelper.Specs.ROLES) do
            if own[role.value] ~= needs[role.value] then
                own[role.value] = needs[role.value]
                changed = true
            end
        end

        if changed then
            self:Broadcast(own)
        else
            self:BroadcastExtra(own)
            self:BroadcastOptional(own)
            self:BroadcastRoster(own)
        end
    end

    if now - (self.sent[own.key] or 0) >= self.INTERVAL then self:Broadcast(own) end
end

function Groups:Tick()
    if not self:CheckGuild() then return end
    self:RestoreLiveAfterReload()
    local now, stamp = GetTime(), time()
    self:TickWatches(now, stamp)
    for _, snapshots in ipairs({self.signupSnapshots, self.extraSnapshots}) do
        for key, snapshot in pairs(snapshots) do
            if snapshot.expires <= now or not self:Find(key) then snapshots[key] = nil end
        end
    end

    for _, entry in pairs(self.live) do
        if self:IsOwn(entry) then self:TickOwnLive(entry, now) end
    end
    self:TickAnnouncements(true)
    self:TickMassInvite(now)
    if not self.rosterReadyAt or now >= self.rosterReadyAt then self.dirty = nil end
    for key, entry in pairs(self.live) do
        if not self:IsOwn(entry) and (entry.expires or 0) <= now then
            self.live[key] = nil
        else
            for name, applicant in pairs(entry.applicants or {}) do
                if (applicant.expires or 0) <= now or not self:CanApplyWithRole(entry, applicant.role) then entry.applicants[name] = nil end
            end
        end
    end

    local planned = self:GetPlanned()
    for key, entry in pairs(planned) do
        if (entry.when or 0) + self.KEEP < stamp then
            if self:IsOwn(entry) then
                self:Close(entry)
            else
                planned[key] = nil
            end
        elseif self:IsOwn(entry) and now - (self.sent[key] or -self.PLANINTERVAL) >= self.PLANINTERVAL then
            self:Broadcast(entry)
        end
    end

    self:TickCalendar(now)
    for _, entry in ipairs(self:GetList()) do
        if entry.applied and not self:IsOwn(entry) and self:IsCalendarInvited(entry) and GuildHelper.Calendar then
            GuildHelper.Calendar:RespondInvite(self:GetCalendarTitle(entry), entry.when, entry.owner, true)
        end
        if entry.applied then
            local interval = entry.kind == "L" and self.INTERVAL or self.PLANINTERVAL
            if entry.kind == "L" and not self:CanApplyWithRole(entry, entry.applied) then
                self:Withdraw(entry)
            elseif self.seen[entry.key] and now - self.seen[entry.key] < self.TTL and now - (self.applySent[entry.key] or -interval) >= interval then
                self:SendApplication(entry)
            end
        end
    end

    self:Refresh(true)
end

function Groups:CanInvite()
    if InCombatLockdown() then return false end

    return GuildHelper.Members:GetGroupInviteMode() ~= nil
end

function Groups:Invite(applicant)
    if not applicant or not self:CanInvite() then return end
    GuildHelper.Members:InviteName(applicant.name)
end

Groups.PARTYINVITES = 4
Groups.MASSINVITEWAIT = 120
Groups.CONVERTWAIT = 2
function Groups:IsInOwnGroup(name)
    local base = self:BaseName(name)
    if base == "" then return false end
    for _, unit in ipairs(self:GetGroupUnits()) do
        local unitName = UnitName(unit)
        if type(unitName) == "string" and GuildHelper:CanAccessValue(unitName) and self:BaseName(unitName) == base then return true end
    end

    return false
end

function Groups:GetMassInviteNames(entry)
    local names = {}
    if not entry or not self:UsesStatus(entry) then return names end
    local planning = self:SplitApplicants(entry)
    for _, applicant in ipairs(planning) do
        if not applicant.leader and not self:IsSelfName(applicant.name) and not self:IsInOwnGroup(applicant.name) then tinsert(names, applicant.name) end
    end

    return names
end

function Groups:GetMissingPlanned(entry, planning)
    local missing = {}
    if not entry or not self:UsesStatus(entry) then return missing end
    planning = planning or self:SplitApplicants(entry)
    for _, applicant in ipairs(planning) do
        if not self:IsSelfName(applicant.name) and not self:IsInOwnGroup(applicant.name) then tinsert(missing, applicant) end
    end

    return missing
end

function Groups:ShowMissingTooltip(owner, entry)
    if not entry or not self:UsesStatus(entry) then return end
    local missing = self:GetMissingPlanned(entry)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(format(GuildHelper:Trans("LID_GROUPMISSING"), #missing), 1, 1, 1)
    if #missing == 0 then
        GameTooltip:AddLine(GuildHelper:Trans("LID_GROUPMISSINGNONE"), 0.2, 0.9, 0.4, true)
    else
        for _, applicant in ipairs(missing) do
            local member = GuildHelper.Members:FindByName(applicant.name)
            local nameText = applicant.name
            if member then
                local r, g, b = GuildHelper.Members:GetClassColor(member)
                nameText = format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, applicant.name)
            end

            local right = (member and member.online) and (member.zone ~= "" and member.zone or GuildHelper:Trans("LID_ONLINE")) or GuildHelper:Trans("LID_GROUPOFFLINE")
            local rr, rg, rb = (member and member.online) and 0.8 or 0.6, (member and member.online) and 0.8 or 0.6, (member and member.online) and 0.8 or 0.6
            GameTooltip:AddDoubleLine(nameText, right, 1, 1, 1, rr, rg, rb)
        end

        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(GuildHelper:Trans("LID_GROUPMISSINGTIP"), 0.75, 0.75, 0.75, true)
    end

    GameTooltip:Show()
end

function Groups:IsMassInviting(entry)
    return entry ~= nil and self.massInvite ~= nil and self.massInvite.key == entry.key
end

function Groups:CanMassInvite(entry)
    return self:IsOwn(entry) and not self:IsMassInviting(entry) and self:CanInvite() and #self:GetMassInviteNames(entry) > 0
end

function Groups:ConvertGroupToRaid()
    if C_PartyInfo and C_PartyInfo.ConvertToRaid then
        C_PartyInfo.ConvertToRaid()
    elseif ConvertToRaid then
        ConvertToRaid()
    end
end

function Groups:IsGroupLeader()
    return IsInGroup() and UnitIsGroupLeader("player") == true
end

function Groups:MassInvite(entry)
    if not self:IsOwn(entry) or not self:CanInvite() then return 0 end
    local names = self:GetMassInviteNames(entry)
    if #names == 0 then return 0 end
    local queue, now = {}, 0
    if IsInRaid() or (IsInGroup() and not self:IsGroupLeader()) then
        for _, name in ipairs(names) do
            GuildHelper.Members:InviteName(name)
        end
    else
        local free = IsInGroup() and 0 or self.PARTYINVITES
        for index, name in ipairs(names) do
            if index <= free then
                GuildHelper.Members:InviteName(name)
            else
                tinsert(queue, name)
            end
        end
        now = GetTime()
        if IsInGroup() then self:ConvertGroupToRaid() end
        self.massInvite = {
            key = entry.key,
            queue = queue,
            expires = now + self.MASSINVITEWAIT,
            convertAt = now + self.CONVERTWAIT
        }
    end

    DEFAULT_CHAT_FRAME:AddMessage("|cff00ff96[GuildHelper]|r " .. format(GuildHelper:Trans(#queue > 0 and "LID_GROUPMASSINVITEWAIT" or "LID_GROUPMASSINVITED"), #names - #queue, #queue))
    self:Refresh()

    return #names - #queue
end

function Groups:TickMassInvite(now)
    local job = self.massInvite
    if not job then return end
    if now >= job.expires or not self:Find(job.key) then
        self.massInvite = nil
        self:Refresh()
        return
    end
    if InCombatLockdown() then return end
    if IsInRaid() then
        self.massInvite = nil
        for _, name in ipairs(job.queue) do
            if not self:IsInOwnGroup(name) then GuildHelper.Members:InviteName(name) end
        end
        self:Refresh()
    elseif self:IsGroupLeader() and now >= job.convertAt then
        job.convertAt = now + self.CONVERTWAIT
        self:ConvertGroupToRaid()
    end
end

function Groups:Needs(entry)
    if entry.activity and self:IsOutdoor(self:GetListingMode(entry)) then
        return GuildHelper:Trans("LID_GROUPNEEDS") .. " " .. self:Total(entry)
    end

    local parts = {}
    local optHex = GuildHelper.Theme:GetHex("accent")
    local optTag = GuildHelper:Trans("LID_GROUPOPTTAG")
    for _, role in ipairs(GuildHelper.Specs.ROLES) do
        local count = entry[role.value] or 0
        local label = tostring(count)
        if count == 0 and self:IsRoleOptional(entry, role.value) then
            label = optHex .. optTag .. "|r"
        end
        tinsert(parts, GuildHelper.Specs:GetIconString(GuildHelper.Specs.ROLEICONS, role.coords) .. label)
    end

    return table.concat(parts, "   ")
end

function Groups:GetList(kind)
    local list = {}
    for _, entry in pairs(self.live) do
        if not kind or kind == self:GetListingMode(entry) then tinsert(list, entry) end
    end

    for _, entry in pairs(self:GetPlanned() or {}) do
        if not kind or kind == self:GetListingMode(entry) then tinsert(list, entry) end
    end

    table.sort(list, function(a, b)
        if a.kind ~= b.kind then return a.kind == "L" end
        if a.kind == "P" and a.when ~= b.when then return a.when < b.when end
        local ownA, ownB = self:IsOwn(a), self:IsOwn(b)
        if ownA ~= ownB then return ownA end

        return a.key < b.key
    end)

    return list
end

function Groups:SetMode(mode)
    self.mode = mode
    self.pageModes[self:GetPageForMode(mode)] = mode
    self.selected = nil
    self.detailOpen = nil
    if mode ~= "T" and GuildHelper.RaidLoot then GuildHelper.RaidLoot.returnToRaid = nil end
    if GuildHelper.Members.menu then GuildHelper.Members.menu:Hide() end
    self:HideWatchPanel()
    if mode == "H" and GuildHelper.RaidHistory then GuildHelper.RaidHistory:Request() end
    if not self:IsHistoryMode() and not self:IsLootMode() and not self:IsOutdoor(mode) then self:RequestWatches() end
    self:SyncNote()
    self:Refresh()
end

function Groups:LoadDraft(entry)
    local draft = self.draft[self:GetListingMode(entry)]
    draft.activity = entry.activity
    draft.activities = self:GetActivityKeys(entry)
    draft.reserved = self:CopyReserved(entry.reserved) or {}
    draft.optional = self:CopyOptionalRoles(entry.opt)
    draft.note = entry.note or ""
    draft.chatLanguage = entry.chatLanguage or GuildHelper:GetLanguage()
    local stamp = date("*t", entry.when)
    draft.day = max(0, min(self.DAYS - 1, self:GetDayOffset(entry.when)))
    draft.hour = stamp.hour
    draft.minute = stamp.min - stamp.min % 5
    local slots, reserved = self:GetSlots(entry), self:CountReserved(entry.reserved)
    for _, role in ipairs(GuildHelper.Specs.ROLES) do
        draft[role.value] = max(0, (slots[role.value] or 0) - (reserved[role.value] or 0))
    end

    draft.editing = entry.key
    self:SyncNote()
end

function Groups:NewDraft()
    local draft = self.draft[self.mode]
    draft.editing = nil
    draft.note = ""
    draft.optional = nil
    self:ClearDraftReserved(draft)
    self:SyncNote()
    self:Refresh()
end

function Groups:SyncNote()
    local draft = self.draft[self.mode]
    if self.noteBox and draft then self.noteBox:SetText(draft.note or "") end
end

function Groups:Select(entry, open)
    self.selected = entry.key
    if open and self:UsesDetailView() then self.detailOpen = true end
    if self:IsOwn(entry) and entry.kind == "P" then self:LoadDraft(entry) end
    self:Refresh()
end

function Groups:UsesDetailView()
    return self:GetPageForMode(self.mode) == "raids"
end

function Groups:CloseDetail()
    self.detailOpen = nil
    self:Refresh()
end

function Groups:IsDetailFull()
    return self.detailOpen == true and self:UsesDetailView() and self:Find(self.selected) ~= nil
end

function Groups:LayoutPage()
    if self:IsHistoryMode() or self:IsLootMode() then
        self.detailOpen = nil
        if self.pageScroll then self.pageScroll:Hide() end
        if self:IsHistoryMode() then
            if GuildHelper.RaidLoot then GuildHelper.RaidLoot:Hide() end
            if GuildHelper.RaidHistory and self.content then GuildHelper.RaidHistory:Show(self.content) end
        else
            if GuildHelper.RaidHistory then GuildHelper.RaidHistory:Hide() end
            if GuildHelper.RaidLoot and self.content then GuildHelper.RaidLoot:Show(self.content) end
        end

        return
    end

    if GuildHelper.RaidHistory then GuildHelper.RaidHistory:Hide() end
    if GuildHelper.RaidLoot then GuildHelper.RaidLoot:Hide() end
    if self.pageScroll then self.pageScroll:Show() end
    local body, bottom = self.detail:GetParent(), GuildHelper.Members.BOTTOM
    local split = self:UsesDetailView()
    local full = self:IsDetailFull()
    if not full then self.detailOpen = nil end
    local showShared = self.mode == "Q" and not full and self.sharedCard ~= nil
    if self.sharedCard then self.sharedCard:SetShown(showShared) end
    local showInterest = not full and not self:IsOutdoor(self.mode) and self.interestCard ~= nil and self.interestCard:IsShown()
    if self.interestCard and not showInterest then self.interestCard:Hide() end
    self.form:SetShown(not full)
    self.list:SetShown(not full)
    self.detail:SetShown(not split or full)
    self.detailBack:SetShown(full)
    self.detailTitle:SetPoint("RIGHT", self.detail, "RIGHT", full and -130 or -14, 0)
    self.detail:ClearAllPoints()
    self.form:ClearAllPoints()
    self.list:ClearAllPoints()
    if full then
        self.detail:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
        self.detail:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, bottom)
    elseif split then
        self.form:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
        self.form:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
        if showInterest then
            self.interestCard:ClearAllPoints()
            self.interestCard:SetPoint("TOPLEFT", self.form, "BOTTOMLEFT", 0, -10)
            self.interestCard:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
            self.list:SetPoint("TOPLEFT", self.interestCard, "BOTTOMLEFT", 0, -10)
        else
            self.list:SetPoint("TOPLEFT", self.form, "BOTTOMLEFT", 0, -12)
        end
        self.list:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, bottom)
    else
        self.detail:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
        self.detail:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, bottom)
        self.detail:SetWidth(self.DETAILWIDTH)
        self.form:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
        self.form:SetPoint("TOPRIGHT", self.detail, "TOPLEFT", -12, 0)
        if showShared then
            self.sharedCard:ClearAllPoints()
            self.sharedCard:SetPoint("TOPLEFT", self.form, "BOTTOMLEFT", 0, -10)
            self.sharedCard:SetPoint("TOPRIGHT", self.detail, "TOPLEFT", -12, 0)
            self.list:SetPoint("TOPLEFT", self.sharedCard, "BOTTOMLEFT", 0, -10)
        elseif showInterest then
            self.interestCard:ClearAllPoints()
            self.interestCard:SetPoint("TOPLEFT", self.form, "BOTTOMLEFT", 0, -10)
            self.interestCard:SetPoint("TOPRIGHT", self.detail, "TOPLEFT", -12, 0)
            self.list:SetPoint("TOPLEFT", self.interestCard, "BOTTOMLEFT", 0, -10)
        else
            self.list:SetPoint("TOPLEFT", self.form, "BOTTOMLEFT", 0, -12)
        end
        self.list:SetPoint("BOTTOMRIGHT", self.detail, "BOTTOMLEFT", -12, 0)
    end
end

function Groups:OpenListing(entry)
    local mode = self:GetListingMode(entry)
    local Window = GuildHelper.Window
    Window:SelectPage(self:GetPageForMode(mode))
    Window.frame:Show()
    self:SetMode(mode)
    self:Select(entry, true)
end

function Groups:Text(parent, key, x, y, size, color)
    local text = GuildHelper.Theme:Text(parent, size or 12, color or "muted")
    text:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    text:SetJustifyH("LEFT")
    if key then GuildHelper.Theme:SetTrans(text, key) end

    return text
end

function Groups:CreateBox(parent, letters, numeric)
    local Theme = GuildHelper.Theme
    local box = CreateFrame("EditBox", nil, parent, Theme:IsNative() and "InputBoxTemplate" or nil)
    box:SetHeight(28)
    box:SetAutoFocus(false)
    box:SetMaxLetters(letters)
    if numeric then box:SetNumeric(true) end
    if Theme:IsNative() then
        Theme:FlatNative(box)
    else
        box:SetTextInsets(8, 8, 0, 0)
        box.fill, box.border = Theme:Panel(box, "control", "border", 6)
        box:SetScript("OnEditFocusGained", function(sel) if sel.border then Theme:SetKey(sel.border, "accent") end end)
        box:SetScript("OnEditFocusLost", function(sel) if sel.border then Theme:SetKey(sel.border, "border") end end)
    end

    Theme:Track(box, "text", "text", 13)
    box:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(sel) sel:ClearFocus() end)

    return box
end

function Groups:GetDayOptions()
    local options = {}
    local now = time()
    for day = 0, self.DAYS - 1 do
        tinsert(options, {
            value = day,
            label = self:DayLabel(now + day * 86400, day)
        })
    end

    return options
end

function Groups:GetNumberOptions(last, step)
    local options = {}
    for value = 0, last, step do
        tinsert(options, {
            value = value,
            label = format("%02d", value)
        })
    end

    return options
end

function Groups:BuildReservations(form)
    local Members, Theme = GuildHelper.Members, GuildHelper.Theme
    self.reserveLabel = self:Text(form, "LID_GROUPRESERVED", 14, -85)
    self.reserveRolePill = Members:CreateSelect(form, "")
    self.reserveRolePill:SetScript("OnClick", function(button)
        local options = GuildHelper.Specs:GetRoleOptions()
        table.remove(options, 1)
        Members:OpenMenu(button, options, self.reserveRole, function(value)
            self.reserveRole = value
            self:Refresh()
        end)
    end)

    self.reserveBox = self:CreateBox(form, 48)
    self.reserveBox:SetWidth(190)
    self.reservePlaceholder = Theme:Text(self.reserveBox, 13, "muted")
    self.reservePlaceholder:SetPoint("LEFT", self.reserveBox, "LEFT", Theme:IsNative() and 2 or 8, 0)
    Theme:SetTrans(self.reservePlaceholder, GuildHelper:IsForever() and "LID_GROUPRESERVENAMEFOREVER" or "LID_GROUPRESERVENAME")
    self.reserveBox:SetScript("OnTextChanged", function(box)
        self.reservePlaceholder:SetShown(box:GetText() == "")
        self:UpdateReserveAdd()
    end)
    self.reserveBox:SetScript("OnEnterPressed", function() self:AddReservation() end)
    self.reserveSuggest = self:CreateSuggest(self.reserveBox, function() return self:GetReservedKeys() end, function(member)
        self.reserveBox:SetText(member.short)
        self:AddReservation()
    end)
    self.reserveAdd = Members:CreateButton(form, "LID_GROUPRESERVE")
    self.reserveAdd:SetPoint("TOPLEFT", self.reserveBox, "TOPRIGHT", 8, 0)
    self.reserveAdd:SetPoint("BOTTOMLEFT", self.reserveBox, "BOTTOMRIGHT", 8, 0)
    self.reserveAdd:SetWidth(110)
    self.reserveAdd:SetScript("OnClick", function() self:AddReservation() end)
    self.reserveChips = {}
end

Groups.RESERVESUGGEST = 6
function Groups:CreateSuggest(box, getTaken, onPick)
    local list = CreateFrame("Frame", nil, box)
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
    list:SetWidth(240)
    list:SetFrameStrata("DIALOG")
    list:EnableMouse(true)
    GuildHelper.Theme:Panel(list, "card", "border", 6)
    list.rows, list.box, list.getTaken, list.onPick = {}, box, getTaken, onPick
    list:Hide()
    box:HookScript("OnTextChanged", function() self:UpdateSuggest(list) end)
    box:HookScript("OnEditFocusGained", function() self:UpdateSuggest(list) end)
    box:HookScript("OnEditFocusLost", function()
        if not list:IsMouseOver() then list:Hide() end
    end)

    return list
end

function Groups:GetReservedKeys()
    local taken = {}
    for _, item in ipairs(self:GetDraftReserved(self.draft[self.mode])) do
        local key = self:Name(item.name)
        if key then taken[key] = true end
    end

    return taken
end

function Groups:SuggestMatches(query, taken)
    local list = {}
    for _, member in ipairs(GuildHelper.Members.list or {}) do
        local short = member.short
        local lower = type(short) == "string" and GuildHelper:CanAccessValue(short) and strlower(short)
        local at = lower and lower:find(query, 1, true)
        if at and not member.isSelf and not taken[self:Name(member.name) or ""] then
            tinsert(list, {member = member, lower = lower, word = at == 1 or lower:sub(at - 1, at - 1) == " "})
        end
    end

    table.sort(list, function(a, b)
        if a.word ~= b.word then return a.word end
        if a.member.online ~= b.member.online then return a.member.online end

        return a.lower < b.lower
    end)
    for index = #list, self.RESERVESUGGEST + 1, -1 do list[index] = nil end

    return list
end

function Groups:ReserveMatches(query)
    return self:SuggestMatches(query, self:GetReservedKeys())
end

function Groups:SuggestRow(list, index)
    local Theme = GuildHelper.Theme
    local row = list.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, list)
    row:SetHeight(24)
    row:SetPoint("TOPLEFT", list, "TOPLEFT", 4, -4 - (index - 1) * 24)
    row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -4, -4 - (index - 1) * 24)
    row.hover = Theme:Round(row, "hover", 5)
    row.hover:SetShown(false)
    row.text = Theme:Text(row, 13, "text")
    row.text:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row:SetScript("OnEnter", function(button) button.hover:SetShown(true) end)
    row:SetScript("OnLeave", function(button) button.hover:SetShown(false) end)
    row:SetScript("OnClick", function(button)
        list:Hide()
        list.onPick(button.member)
    end)
    list.rows[index] = row

    return row
end

function Groups:UpdateSuggest(list)
    local box = list.box
    local query = strlower(strtrim(box:GetText() or ""))
    if query == "" or not box:HasFocus() or not box:IsVisible() then return list:Hide() end
    local matches = self:SuggestMatches(query, list.getTaken())
    for index, match in ipairs(matches) do
        local row = self:SuggestRow(list, index)
        row.member = match.member
        row.text:SetText(GuildHelper.Members:ColoredName(match.member))
        row.text:SetAlpha(match.member.online and 1 or 0.6)
        row:Show()
    end

    for index = #matches + 1, #list.rows do list.rows[index]:Hide() end
    list:SetHeight(#matches * 24 + 8)
    list:SetShown(#matches > 0)
end

function Groups:UpdateReserveAdd()
    if not self.reserveAdd then return end
    local list = self:GetDraftReserved(self.draft[self.mode])
    self.reserveAdd:SetEnabled(self.reserveCanAdd == true and #list < self.MAXRESERVED and self:CleanText(self.reserveBox:GetText(), 48) ~= "")
end

function Groups:ClearDraftReserved(draft)
    for _, item in ipairs(self:GetDraftReserved(draft)) do
        if item.took then draft[item.role] = (draft[item.role] or 0) + 1 end
    end
    draft.reserved = {}
end

function Groups:SetReservationsShown(shown)
    self.reserveLabel:SetShown(shown)
    self.reserveBox:SetShown(shown)
    self.reserveAdd:SetShown(shown)
    if not shown then
        self.reserveRolePill:Hide()
        self.reserveSuggest:Hide()
        for _, chip in ipairs(self.reserveChips) do chip:Hide() end
    end
end

function Groups:LayoutReservations(y, outdoor, canAdd)
    local Members, Specs = GuildHelper.Members, GuildHelper.Specs
    local form = self.form
    local raid = self:GetPageForMode(self.mode) == "raids"
    self:SetReservationsShown(not raid)
    if raid then
        if #self:GetDraftReserved(self.draft[self.mode]) > 0 then self:ClearDraftReserved(self.draft[self.mode]) end

        return 0
    end
    self.reserveCanAdd = canAdd
    self.reserveLabel:SetPoint("TOPLEFT", form, "TOPLEFT", 14, y)
    self.reserveRolePill:ClearAllPoints()
    self.reserveRolePill:SetPoint("TOPLEFT", form, "TOPLEFT", 150, y + 7)
    self.reserveRolePill:SetShown(not outdoor)
    self.reserveBox:ClearAllPoints()
    if outdoor then
        self.reserveBox:SetPoint("TOPLEFT", form, "TOPLEFT", 150, y + 7)
    else
        Members:SetPillText(self.reserveRolePill, Specs:Format({role = self.reserveRole}))
        self.reserveBox:SetPoint("LEFT", self.reserveRolePill, "RIGHT", 8, 0)
    end
    self:UpdateReserveAdd()

    local list = self:GetDraftReserved(self.draft[self.mode])
    local width = max(200, form:GetWidth() - 166)
    local x, row = 0, 0
    for index, item in ipairs(list) do
        local chip = self.reserveChips[index]
        if not chip then
            chip = Members:CreatePill(form, "")
            chip:SetScript("OnClick", function(sel) self:RemoveReservation(sel.index) end)
            chip:HookScript("OnEnter", function(sel)
                GameTooltip:SetOwner(sel, "ANCHOR_TOP")
                GameTooltip:SetText(GuildHelper:Trans("LID_GROUPRESERVEREMOVE"))
                GameTooltip:Show()
            end)
            chip:HookScript("OnLeave", function() GameTooltip:Hide() end)
            self.reserveChips[index] = chip
        end

        chip.index = index
        local role = Specs:GetRole(item.role)
        local icon = (outdoor or not role) and "" or Specs:GetIconString(Specs.ROLEICONS, role.coords)
        Members:SetPillText(chip, icon .. Members:ClassColorText(Members:FindByName(item.name), item.name) .. "  |TInterface\\Buttons\\UI-StopButton:12:12|t")
        local chipWidth = chip:GetWidth()
        if x > 0 and x + chipWidth > width then x, row = 0, row + 1 end
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", form, "TOPLEFT", 150 + x, y + 7 - 32 * (row + 1))
        chip:Show()
        x = x + chipWidth + 6
    end

    for index = #list + 1, #self.reserveChips do
        self.reserveChips[index]:Hide()
    end

    return 40 + (#list > 0 and (row + 1) * 32 or 0)
end

function Groups:BuildOptionalRoles(form)
    local Members = GuildHelper.Members
    self.optionalLabel = self:Text(form, "LID_GROUPOPTIONALROLES", 14, -85)
    self.optionalPills = {}
    for index, role in ipairs(GuildHelper.Specs.ROLES) do
        local roleValue = role.value
        local pill = Members:CreatePill(form, "")
        pill.roleValue = roleValue
        if pill.SetMotionScriptsWhileDisabled then pill:SetMotionScriptsWhileDisabled(true) end
        pill:SetScript("OnClick", function()
            local draft = self.draft[self.mode]
            draft.optional = draft.optional or {}
            if draft.optional[roleValue] then
                draft.optional[roleValue] = nil
            else
                draft.optional[roleValue] = true
            end
            if self:EncodeOptionalRoles(draft.optional) == "" then draft.optional = nil end
            self:Refresh()
        end)
        pill:HookScript("OnEnter", function(sel)
            GameTooltip:SetOwner(sel, "ANCHOR_TOP")
            GameTooltip:SetText(GuildHelper:Trans(sel.isRequired and "LID_GROUPOPTIONALNEEDEDTIP" or "LID_GROUPOPTIONALTIP"), 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        pill:HookScript("OnLeave", function() GameTooltip:Hide() end)
        self.optionalPills[index] = pill
    end
end

function Groups:LayoutOptionalRoles(y, outdoor, counts)
    local Members, Specs = GuildHelper.Members, GuildHelper.Specs
    local shown = not outdoor
    self.optionalLabel:SetShown(shown)
    if not shown then
        for _, pill in ipairs(self.optionalPills) do pill:Hide() end

        return 0
    end
    self.optionalLabel:SetPoint("TOPLEFT", self.form, "TOPLEFT", 14, y)
    local draft = self.draft[self.mode]
    local x = 150
    for index, role in ipairs(Specs.ROLES) do
        local pill = self.optionalPills[index]
        local required = counts ~= nil and (counts[role.value] or 0) > 0
        local active = not required and draft.optional ~= nil and draft.optional[role.value] == true
        pill.isRequired = required
        Members:SetPillText(pill, Specs:Format({role = role.value}))
        Members:SetPillActive(pill, active)
        pill:SetEnabled(not required)
        pill:SetAlpha(required and 0.45 or 1)
        pill:ClearAllPoints()
        pill:SetPoint("TOPLEFT", self.form, "TOPLEFT", x, y + 7)
        pill:Show()
        x = x + pill:GetWidth() + 8
    end

    return 34
end

function Groups:BuildForm(content)
    local Members = GuildHelper.Members
    self.form = CreateFrame("Frame", nil, content)
    self.form:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    self.form:SetPoint("TOPRIGHT", self.detail, "TOPLEFT", -12, 0)
    GuildHelper.Theme:Panel(self.form, "panel", "border", 9)
    self.activityLabel = self:Text(self.form, nil, 14, -17)
    self.activityPill = Members:CreateSelect(self.form, "", true)
    self.activityPill:SetPoint("TOPLEFT", self.form, "TOPLEFT", 150, -10)
    self.activityPill:SetPoint("TOPRIGHT", self.form, "TOPRIGHT", -16, -10)
    local activityText = Members:PillLabel(self.activityPill)
    activityText:ClearAllPoints()
    activityText:SetPoint("LEFT", self.activityPill, "LEFT", 8, 0)
    if self.activityPill.Arrow then
        activityText:SetHeight(0)
        activityText:SetPoint("RIGHT", self.activityPill.Arrow, "LEFT", -4, 0)
    else
        activityText:SetPoint("RIGHT", self.activityPill, "RIGHT", -8, 0)
    end
    activityText:SetJustifyH("LEFT")
    activityText:SetWordWrap(true)
    activityText:SetMaxLines(2)
    self.activityPill.compactHeight = self.activityPill:GetHeight()
    self.activityPill.art = self.activityPill:CreateTexture(nil, "ARTWORK")
    self.activityPill.art:SetPoint("LEFT", self.activityPill, "LEFT", 4, 0)
    self.activityPill.art:SetSize(88, 50)
    self.activityPill.art:Hide()
    self.activityPill:SetScript("OnClick", function(button)
        local mode = self.mode
        local draft = self.draft[mode]
        if not self:IsOutdoor(mode) then
            local options, selected = self:GetActivityMenu(mode)
            Members:OpenMenu(button, options, selected, function(value)
                self:ToggleDraftActivity(mode, value)
                self:Refresh()

                return self:GetActivityMenu(mode)
            end, nil, true, self:GetLevelToggle(mode))

            return
        end

        Members:OpenMenu(button, self:GetModeActivities(mode), draft.activity, function(value)
            if not self:GetModeActivities(mode).map[value] then return end
            draft.activity = value
            self:Refresh()
        end, nil, true, self:GetLevelToggle(mode))
    end)

    self.needsLabel = self:Text(self.form, "LID_GROUPNEEDS", 14, -51)
    self.liveNeeds = self:Text(self.form, nil, 150, -51, 12, "text")
    self.soloRolePill = Members:CreateSelect(self.form, "")
    self.soloRolePill:SetPoint("LEFT", self.liveNeeds, "RIGHT", 16, 0)
    self.soloRolePill:SetScript("OnClick", function(button)
        local draft = self.draft[self.mode]
        self:SyncSoloRole(draft)
        Members:OpenMenu(button, self:GetChoiceOptions(), draft.soloChoice, function(value)
            draft.soloChoice = value
            self:SyncSoloRole(draft)
            self:Refresh()
        end)
    end)
    self.countLabels = {}
    self.countBoxes = {}
    for index, role in ipairs(GuildHelper.Specs.ROLES) do
        local roleValue = role.value
        local label = self:Text(self.form, nil, 150 + (index - 1) * 96, -48)
        local box = self:CreateBox(self.form, 2, true)
        box:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
        box:SetWidth(42)
        box:SetScript("OnTextChanged", function(sel, userInput)
            if not userInput or not self:IsPlanned(self.mode) then return end
            self.draft[self.mode][roleValue] = max(0, floor(tonumber(sel:GetText()) or 0))
            self:Refresh()
        end)

        box:SetScript("OnEditFocusLost", function(sel) sel:SetText(tostring(self.draft[self.mode][roleValue] or 0)) end)
        self.countLabels[index] = label
        self.countBoxes[index] = box
    end

    self:BuildOptionalRoles(self.form)
    self:BuildReservations(self.form)
    self.noteLabel = self:Text(self.form, "LID_GROUPNOTE", 14, -85)
    self.noteBox = self:CreateBox(self.form, 100)
    self.noteBox:SetPoint("TOPLEFT", self.noteLabel, "TOPLEFT", 136, 7)
    self.noteBox:SetPoint("RIGHT", self.form, "RIGHT", -16, 0)
    self.notePlaceholder = GuildHelper.Theme:Text(self.noteBox, 13, "muted")
    self.notePlaceholder:SetPoint("LEFT", self.noteBox, "LEFT", GuildHelper.Theme:IsNative() and 2 or 8, 0)
    GuildHelper.Theme:SetTrans(self.notePlaceholder, "LID_OPTIONAL")
    self.noteBox:SetScript("OnTextChanged", function(box, userInput)
        self.draft[self.mode].note = box:GetText()
        self.notePlaceholder:SetShown(box:GetText() == "")
        if userInput then self:UpdatePublishLabel(self:GetCurrent(), self:IsPlanned(self.mode) and 0 or self:GetChatCooldown()) end
    end)
    self.dateLabel = self:Text(self.form, "LID_GROUPDATE", 14, -143)
    self.dayPill = Members:CreateSelect(self.form, "")
    self.dayPill:SetPoint("TOPLEFT", self.form, "TOPLEFT", 150, -136)
    self.dayPill:SetScript("OnClick", function(button)
        Members:OpenMenu(button, self:GetDayOptions(), self.draft[self.mode].day, function(value)
            self.draft[self.mode].day = value
            self:Refresh()
        end)
    end)

    self.hourPill = Members:CreateSelect(self.form, "")
    self.hourPill:SetPoint("LEFT", self.dayPill, "RIGHT", 12, 0)
    self.hourPill:SetScript("OnClick", function(button)
        Members:OpenMenu(button, self:GetNumberOptions(23, 1), self.draft[self.mode].hour, function(value)
            self.draft[self.mode].hour = value
            self:Refresh()
        end)
    end)

    self.minutePill = Members:CreateSelect(self.form, "")
    self.minutePill:SetPoint("LEFT", self.hourPill, "RIGHT", 6, 0)
    self.minutePill:SetScript("OnClick", function(button)
        Members:OpenMenu(button, self:GetNumberOptions(55, 5), self.draft[self.mode].minute, function(value)
            self.draft[self.mode].minute = value
            self:Refresh()
        end)
    end)
    self.bestTimePills = {}
    for index = 1, 2 do
        local bestPill = Members:CreatePill(self.form, "")
        bestPill:SetScript("OnClick", function(sel)
            local draft = self.draft[self.mode]
            if not draft or sel.bestDay == nil then return end
            draft.day = min(self.DAYS - 1, max(0, sel.bestDay))
            draft.hour = sel.bestHour
            draft.minute = 0
            self:Refresh()
        end)
        bestPill:Hide()
        self.bestTimePills[index] = bestPill
    end

    self:BuildAnnouncementOptions(self.form)
    self.publish = Members:CreateButton(self.form, "LID_GROUPPUBLISH", true)
    self.publish:SetPoint("BOTTOMLEFT", self.form, "BOTTOMLEFT", 14, 12)
    self.publish:SetWidth(170)
    self.publish:SetScript("OnClick", function()
        self.noteBox:ClearFocus()
        self:Publish()
    end)

    self.new = Members:CreateButton(self.form, "LID_GROUPNEW")
    self.new:SetPoint("LEFT", self.publish, "RIGHT", 12, 0)
    self.new:SetWidth(104)
    self.new:SetScript("OnClick", function() self:NewDraft() end)
    self.close = Members:CreateButton(self.form, "LID_GROUPCLOSE")
    self.close:SetWidth(144)
    self.close:SetPoint("BOTTOMRIGHT", self.form, "BOTTOMRIGHT", -14, 12)
    self.close:SetScript("OnClick", function() self:CloseCurrent() end)
    self.status = self:Text(self.form, nil, 14, 0)
    self.status:ClearAllPoints()
    self.status:SetPoint("BOTTOMLEFT", self.publish, "TOPLEFT", 0, 6)
    self.status:SetPoint("RIGHT", self.form, "RIGHT", -14, 0)
    self.status:SetWordWrap(true)
    self.status:SetHeight(34)
    self.status:SetJustifyV("TOP")
end

function Groups:BuildInviteBox()
    local Theme = GuildHelper.Theme
    self.inviteBox = self:CreateBox(self.detail, 48)
    self.inviteBox:SetWidth(170)
    self.invitePlaceholder = Theme:Text(self.inviteBox, 13, "muted")
    self.invitePlaceholder:SetPoint("LEFT", self.inviteBox, "LEFT", Theme:IsNative() and 2 or 8, 0)
    Theme:SetTrans(self.invitePlaceholder, "LID_GROUPINVITENAME")
    self.inviteBox:SetScript("OnTextChanged", function(box)
        self.invitePlaceholder:SetShown(box:GetText() == "")
        self.inviteMemberButton:SetEnabled(strtrim(box:GetText() or "") ~= "")
    end)
    self.inviteBox:SetScript("OnEnterPressed", function() self:InviteFromBox() end)
    self.inviteSuggest = self:CreateSuggest(self.inviteBox, function() return self:GetApplicantKeys() end, function(member) self:InviteFromBox(member) end)
    self.inviteMemberButton = GuildHelper.Members:CreateButton(self.detail, "LID_GROUPINVITEMEMBER")
    self.inviteMemberButton:SetSize(100, 24)
    self.inviteMemberButton:SetEnabled(false)
    self.inviteMemberButton:SetScript("OnClick", function() self:InviteFromBox() end)
end

function Groups:GetApplicantKeys()
    local taken = {}
    local entry = self:Find(self.selected)
    for key in pairs(entry and entry.applicants or {}) do taken[key] = true end

    return taken
end

function Groups:InviteFromBox(member)
    local entry = self:Find(self.selected)
    local text = strtrim(self.inviteBox:GetText() or "")
    if not member and text ~= "" then
        member = GuildHelper.Members:FindByName(text)
        local matches = not member and self:SuggestMatches(strlower(text), self:GetApplicantKeys())
        if matches and #matches == 1 then member = matches[1].member end
    end
    if self:InviteMember(entry, member) then
        self.inviteBox:SetText("")
        self.inviteBox:ClearFocus()
    elseif text ~= "" or member then
        UIErrorsFrame:AddMessage(GuildHelper:Trans("LID_GROUPINVITEFAILED"), 1, 0.3, 0.3)
    end
end

function Groups:BuildDetail(content)
    local Members, Dashboard = GuildHelper.Members, GuildHelper.Dashboard
    self.detail = Dashboard:CreateCard(content, "LID_GROUPDETAIL")
    self.detail:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)
    self.detail:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, Members.BOTTOM)
    self.detail:SetWidth(self.DETAILWIDTH)
    self.detailBack = Members:CreateButton(self.detail, "LID_GROUPBACK")
    self.detailBack:SetPoint("TOPRIGHT", self.detail, "TOPRIGHT", -10, -8)
    self.detailBack:SetWidth(110)
    self.detailBack:SetScript("OnClick", function() self:CloseDetail() end)
    self.detailBack:Hide()
    self.raidSRButton = Members:CreatePill(self.detail, "")
    self.raidSRButton:SetPoint("RIGHT", self.detailBack, "LEFT", -8, 0)
    self.raidSRButton:SetScript("OnClick", function()
        local entry = self:Find(self.selected)
        if entry and entry.id and GuildHelper.RaidLoot then
            GuildHelper.RaidLoot:OpenForRaid(entry.id, entry.key)
        end
    end)
    self.raidSRButton:HookScript("OnEnter", function(sel)
        GameTooltip:SetOwner(sel, "ANCHOR_TOP")
        GameTooltip:SetText(GuildHelper:Trans("LID_RAIDLOOTSR"), 1, 1, 1)
        GameTooltip:AddLine(GuildHelper:Trans("LID_GROUPRAIDSRTIP"), 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    self.raidSRButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.raidSRButton:Hide()
    self.detailSR = self:Text(self.detail, nil, 14, -158, 12, "text")
    self.detailSR:SetJustifyH("LEFT")
    self.detailSR:SetWordWrap(false)
    self.detailSR:Hide()
    self.detailTitle = self:Text(self.detail, nil, 14, -34, 14, "text")
    self.detailTitle:SetPoint("RIGHT", self.detail, "RIGHT", -14, 0)
    self.detailTitle:SetWordWrap(true)
    self.detailTitle:SetHeight(34)
    self.detailTitle:SetJustifyV("TOP")
    self.detailInfo = self:Text(self.detail, nil, 14, -70)
    self.detailInfo:SetPoint("RIGHT", self.detail, "RIGHT", -14, 0)
    self.detailNeeds = self:Text(self.detail, nil, 14, -90, 12, "text")
    self.detailNote = self:Text(self.detail, nil, 14, -110)
    self.detailNote:SetPoint("RIGHT", self.detail, "RIGHT", -14, 0)
    self.detailNote:SetWordWrap(true)
    self.detailNote:SetHeight(42)
    self.detailNote:SetJustifyV("TOP")
    self.rolePill = Members:CreateSelect(self.detail, "")
    self.rolePill:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 14, -158)
    self.rolePill:SetScript("OnClick", function(button)
        Members:OpenMenu(button, self:GetChoiceOptions(), self:ResolveChoice(self.roleChoice, "DAMAGER"), function(value)
            self.roleChoice = value
            local entry = self:Find(self.selected)
            local role = entry and self:GetApplicationRole(entry)
            if entry and entry.applied and entry.applied ~= role and (entry[role] or 0) > 0 then
                entry.applied = role
                self:SendApplication(entry)
            end
            self:Refresh()
        end)
    end)

    self.calendarButton = Members:CreateButton(self.detail, "LID_GROUPADDCALENDAR", true)
    self.calendarButton:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 14, -158)
    self.calendarButton:SetWidth(200)
    self.calendarButton:SetScript("OnClick", function()
        local entry = self:Find(self.selected)
        if entry and entry.calendarPending then
            self:AddToCalendar(entry)
        else
            self:UpdateCalendar(entry, true)
        end
    end)
    self:BuildInviteBox()
    self.apply = Members:CreateButton(self.detail, "LID_GROUPAPPLY", true)
    self.apply:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 14, -194)
    self.apply:SetWidth(140)
    self.apply:SetScript("OnClick", function() self:Apply() end)
    self.answerAccept = Members:CreateButton(self.detail, "LID_GROUPANSWERACCEPT", true)
    self.answerAccept:SetPoint("TOPLEFT", self.apply, "TOPLEFT")
    self.answerAccept:SetPoint("BOTTOMRIGHT", self.apply, "BOTTOMRIGHT")
    self.answerAccept:SetScript("OnClick", function() self:AnswerInvite(true) end)
    self.answerAccept:Hide()
    self.answerDecline = Members:CreateButton(self.detail, "LID_GROUPANSWERDECLINE")
    self.answerDecline:SetPoint("LEFT", self.answerAccept, "RIGHT", 10, 0)
    self.answerDecline:SetWidth(140)
    self.answerDecline:Hide()
    self.answerDecline:SetScript("OnClick", function() self:AnswerInvite(false) end)
    self.whisper = Members:CreateButton(self.detail, "LID_WHISPER")
    self.whisper:SetPoint("LEFT", self.apply, "RIGHT", 10, 0)
    self.whisper:SetWidth(130)
    self.whisper:SetScript("OnClick", function()
        local entry = self:Find(self.selected)
        if not entry then return end
        if ChatFrame_SendTell then
            ChatFrame_SendTell(entry.name)
        elseif ChatFrameUtil and ChatFrameUtil.SendTell then
            ChatFrameUtil.SendTell(entry.name)
        end
    end)

    self.roster = Dashboard:CreateList(Dashboard:CreateCard(self.detail, "LID_MEMBERS"))
    self.roster:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 6, -156)
    self.roster:SetPoint("TOPRIGHT", self.detail, "TOPRIGHT", -6, -156)
    self.roster:SetHeight(110)
    self.planning = Dashboard:CreateList(Dashboard:CreateCard(self.detail, "LID_GROUPRAIDPLAN"))
    self.planning:Hide()
    self.planningRows = {}
    self.massInviteButton = GuildHelper.Members:CreateButton(self.planning, "LID_GROUPMASSINVITE", true)
    self.massInviteButton:SetPoint("TOPRIGHT", self.planning, "TOPRIGHT", -10, -6)
    self.massInviteButton:SetSize(130, 24)
    self.massInviteButton:SetScript("OnClick", function() self:MassInvite(self:Find(self.selected)) end)
    self.massInviteButton:Hide()
    self.missingPill = GuildHelper.Members:CreatePill(self.planning, "")
    self.missingPill:SetPoint("RIGHT", self.massInviteButton, "LEFT", -6, 0)
    self.missingPill:SetScript("OnClick", function()
        self.missingOnly = not self.missingOnly
        self:UpdateDetail(self:Find(self.selected))
    end)
    self.missingPill:HookScript("OnEnter", function(sel)
        self:ShowMissingTooltip(sel, self:Find(self.selected))
    end)
    self.missingPill:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.missingPill:Hide()
    self.requests = Dashboard:CreateList(Dashboard:CreateCard(self.detail, "LID_GROUPAPPLICANTS"))
    for _, widget in ipairs({self.inviteMemberButton, self.inviteBox}) do
        widget:SetParent(self.requests)
        widget:SetFrameLevel(self.requests:GetFrameLevel() + 5)
    end
    self.inviteMemberButton:SetPoint("TOPRIGHT", self.requests, "TOPRIGHT", -10, -6)
    self.inviteBox:SetPoint("TOPRIGHT", self.inviteMemberButton, "TOPLEFT", -8, 0)
    self.inviteBox:SetHeight(24)
    self.requests:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 6, -156)
    self.requests:SetPoint("BOTTOMRIGHT", self.detail, "BOTTOMRIGHT", -6, 6)
    self.requestRows = {}
end

function Groups:Build(content)
    local Members, Window, Dashboard = GuildHelper.Members, GuildHelper.Window, GuildHelper.Dashboard
    self.content = content
    self.pageTitle = Window:CreatePageTitle(content, "LID_GROUPFINDER")
    self.modePills = {}
    for _, modes in ipairs({self.modes, self.raidModes}) do
        local previous = self.pageTitle
        for index, mode in ipairs(modes) do
            local value = mode.value
            local pill = Members:CreatePill(content, "")
            pill:SetPoint("LEFT", previous, "RIGHT", index == 1 and 24 or 8, 0)
            pill:SetScript("OnClick", function() self:SetMode(value) end)
            self.modePills[value] = pill
            previous = pill
        end
    end
    self.watchPill = Members:CreatePill(content, "")
    self.watchPill:SetPoint("TOPRIGHT", content, "TOPRIGHT", -Window.MARGIN - 42, -26)
    self.watchPill:SetScript("OnClick", function()
        self:ToggleWatchPanel()
    end)
    self.watchPill:HookScript("OnEnter", function(sel)
        GameTooltip:SetOwner(sel, "ANCHOR_TOP")
        GameTooltip:SetText(GuildHelper:Trans("LID_GROUPWATCHTIP"), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    self.watchPill:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.hint = self:Text(content, nil, Window.PADDING, -62, 11)
    self.hint:SetPoint("RIGHT", content, "RIGHT", -Window.MARGIN, 0)
    local scroll = CreateFrame("ScrollFrame", nil, content)
    scroll:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -84)
    scroll:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.MARGIN, 8)
    local body = CreateFrame("Frame", nil, scroll)
    self.pageMinHeight = 700
    body:SetSize(max(1, scroll:GetWidth()), max(self.pageMinHeight, scroll:GetHeight()))
    scroll:SetScrollChild(body)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) self:ScrollPage(delta) end)
    scroll:SetScript("OnSizeChanged", function(_, width, height)
        body:SetWidth(max(1, width))
        body:SetHeight(max(self.pageMinHeight, height))
    end)
    scroll:SetScript("OnScrollRangeChanged", function(sel)
        sel:SetVerticalScroll(min(sel:GetVerticalScroll(), sel:GetVerticalScrollRange()))
    end)
    self.pageScroll = scroll
    GuildHelper.Feedback:AddThumb(scroll, 2)
    self:BuildDetail(body)
    self:BuildForm(body)
    self.sharedCard = Dashboard:CreateCard(body, "LID_GROUPSHAREDQUESTS")
    self.sharedCard:SetHeight(112)
    self.sharedCard:Hide()
    self.sharedEmpty = self:Text(self.sharedCard, "LID_GROUPSHAREDNONE", 14, -38)
    self.sharedRows = {}
    self.interestCard = Dashboard:CreateList(Dashboard:CreateCard(body, "LID_GROUPINTERESTED"))
    self.interestCard.title:SetPoint("RIGHT", self.interestCard, "RIGHT", -14, 0)
    self.interestCard.title:SetJustifyH("LEFT")
    self.interestCard.title:SetWordWrap(false)
    self.interestCard.scrollPage = function(delta) self:ScrollPage(delta) end
    GuildHelper.Feedback:AddThumb(self.interestCard.scroll, -4)
    self.interestCard:Hide()
    self.interestRows = {}
    self.list = Dashboard:CreateList(Dashboard:CreateCard(body, "LID_GROUPLIST"))
    self.list.scrollPage = function(delta) self:ScrollPage(delta) end
    self.requests.scrollPage = self.list.scrollPage
    self.planning.scrollPage = self.list.scrollPage
    self.roster.scrollPage = self.list.scrollPage
    GuildHelper.Feedback:AddThumb(self.list.scroll, -4)
    GuildHelper.Feedback:AddThumb(self.roster.scroll, -4)
    GuildHelper.Feedback:AddThumb(self.requests.scroll, -4)
    self.list:SetPoint("TOPLEFT", self.form, "BOTTOMLEFT", 0, -12)
    self.list:SetPoint("BOTTOMRIGHT", self.detail, "BOTTOMLEFT", -12, 0)
    self.empty = self:Text(self.list, "LID_GROUPNONE", 14, -42)
    self.empty:SetPoint("RIGHT", self.list, "RIGHT", -14, 0)
    self.empty:SetWordWrap(true)
    self.rows = {}
    content.OnPageShow = function()
        Members:ScanIfNeeded()
        Members:RequestRoster()
        self:Request()
        if not self:IsHistoryMode() and not self:IsLootMode() and not self:IsOutdoor(self.mode) then self:RequestWatches() end
        if self:GetPageForMode(self.mode) == "raids" and GuildHelper.RaidHistory then GuildHelper.RaidHistory:Request() end
        self:SyncNote()
        self:Refresh()
    end

    content.OnPageHide = function()
        if GuildHelper.Calendar then GuildHelper.Calendar:Release() end
        if GuildHelper.RaidHistory then GuildHelper.RaidHistory:ClearFocus() end
        self.noteBox:ClearFocus()
        self.reserveBox:ClearFocus()
        for _, box in ipairs(self.countBoxes) do
            box:ClearFocus()
        end

        if Members.menu then Members.menu:Hide() end
        self:HideWatchPanel()
    end

    self:SyncNote()
end

function Groups:ScrollPage(delta)
    local scroll = self.pageScroll
    if scroll then scroll:SetVerticalScroll(min(max(scroll:GetVerticalScroll() - delta * 40, 0), scroll:GetVerticalScrollRange())) end
end

function Groups:LevelTag(level, member)
    if type(level) ~= "number" or level <= 0 then return "" end
    local classHex = "|cffffffff"
    if member then
        local r, g, b = GuildHelper.Members:GetClassColor(member)
        classHex = format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
    end
    local difficulty = (GetCreatureDifficultyColor or GetQuestDifficultyColor)(level)
    local levelHex = format("|cff%02x%02x%02x", difficulty.r * 255, difficulty.g * 255, difficulty.b * 255)

    return classHex .. "[" .. levelHex .. level .. "|r" .. classHex .. "]|r "
end

function Groups:RefreshRoster(entry)
    local Dashboard, Members = GuildHelper.Dashboard, GuildHelper.Members
    local roster = entry.kind == "L" and entry.roster or {}
    local reserved = entry.reserved or {}
    local count = #roster + #reserved
    self.roster:SetHeight(42 + max(1, count) * Dashboard.LINE)
    if count == 0 then
        Dashboard:SetLine(self.roster, 1, GuildHelper:Trans("LID_NODATA"), nil, nil, true)
    else
        local localLeader
        if IsInGroup and IsInGroup() then
            for _, member in ipairs(self:GetLiveRoster()) do
                if member.leader then localLeader = self:Name(member.name) end
            end
        end
        for index, member in ipairs(roster) do
            local role = GuildHelper.Specs:Format(member, true)
            local guildMember = Members:FindByName(member.name)
            local name = Members:NameWithTwitch(guildMember, member.name, true)
            local level = guildMember and (guildMember.level or 0) > 0 and guildMember.level or member.level
            local key = self:Name(member.name)
            local leaderKey = entry.leader or localLeader
            local leader = (member.leader or (leaderKey and key == leaderKey)) and "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:14:14|t " or ""
            Dashboard:SetLine(self.roster, index, (role and role .. "  " or "") .. Members:RaceIconMarkup(guildMember, 14) .. leader .. self:LevelTag(level, guildMember) .. name)
        end
        local outdoor = self:IsOutdoor(self:GetListingMode(entry))
        local tag = GuildHelper.Theme:GetHex("muted") .. "(" .. GuildHelper:Trans("LID_GROUPRESERVEDTAG") .. ")|r"
        for index, item in ipairs(reserved) do
            local role = not outdoor and GuildHelper.Specs:Format(item, true)
            Dashboard:SetLine(self.roster, #roster + index, (role and role .. "  " or "") .. Members:ClassColorText(Members:FindByName(item.name), item.name) .. "  " .. tag)
        end
    end
    Dashboard:FinishList(self.roster, max(1, count))
end

Groups.REQUESTROW = 46
Groups.DETAILWIDTH = 320
function Groups:IsRaidPlanned(entry, applicant)
    return self:UsesStatus(entry) and applicant.status == self.CONFIRMED
end

function Groups:GetLeaderApplicant(entry)
    local member = GuildHelper.Members:FindByName(entry.name or entry.owner)
    local data = member and GuildHelper.Members:GetData(member)
    local spec = data and data.specs and data.specs[1]
    local role = spec and GuildHelper.Specs:GetRole(spec.role) and spec.role or nil

    return {name = entry.name or entry.owner, role = role, status = self.CONFIRMED, leader = true}
end

function Groups:SplitApplicants(entry)
    local planning, rest = {}, {}
    if entry and self:UsesStatus(entry) then tinsert(planning, self:GetLeaderApplicant(entry)) end
    for _, applicant in pairs(entry and entry.applicants or {}) do
        tinsert(self:IsRaidPlanned(entry, applicant) and planning or rest, applicant)
    end

    table.sort(planning, function(a, b)
        if (a.leader == true) ~= (b.leader == true) then return a.leader == true end
        local roleA, roleB = self.roleOrder[a.role or "NONE"] or 9, self.roleOrder[b.role or "NONE"] or 9
        if roleA ~= roleB then return roleA < roleB end

        return strlower(a.name or "") < strlower(b.name or "")
    end)
    table.sort(rest, function(a, b)
        local acceptedA, acceptedB = a.accepted and true or false, b.accepted and true or false
        if acceptedA ~= acceptedB then return acceptedA end

        return strlower(a.name or "") < strlower(b.name or "")
    end)

    return planning, rest
end

function Groups:RefreshRequests(entry, planning, rest, planningEmpty)
    if not planning then planning, rest = self:SplitApplicants(entry) end
    self:FillRequests(self.planning, self.planningRows, entry, planning, planningEmpty or "LID_GROUPRAIDPLANEMPTY", true)
    self:FillRequests(self.requests, self.requestRows, entry, rest, "LID_GROUPNOAPPLICANTS")
end

function Groups:GetApplicantSpec(applicant, member)
    local data = member and GuildHelper.Members:GetData(member)
    for slot = 1, 2 do
        local spec = data and data.specs and data.specs[slot]
        if spec and spec.role == applicant.role and type(spec.spec) == "string" and spec.spec ~= "" then return spec end
    end

    return nil
end

function Groups:FormatApplicantSpec(applicant, member)
    local spec = self:GetApplicantSpec(applicant, member)
    if spec then return GuildHelper.Specs:FormatIcons(spec) end
    if not applicant.role then return nil end

    return GuildHelper.Specs:FormatIcons({role = applicant.role})
end

function Groups:FillRequests(list, rows, entry, applicants, emptyKey, planningList)
    local own = self:IsOwn(entry)
    local canInvite = own and self:CanInvite()
    local rowHeight = self.REQUESTROW
    for index, applicant in ipairs(applicants) do
        local row = rows[index]
        if not row then
            row = CreateFrame("Frame", nil, list.body)
            row:SetPoint("TOPLEFT", list.body, "TOPLEFT", 0, -(index - 1) * rowHeight)
            row:SetPoint("TOPRIGHT", list.body, "TOPRIGHT", 0, -(index - 1) * rowHeight)
            row:SetHeight(rowHeight)
            row:EnableMouse(true)
            row:SetScript("OnEnter", function(sel)
                if not sel.entry or not sel.applicant or self:GetListingMode(sel.entry) ~= "S" or not sel.entry.id then return end
                local raidLoot = GuildHelper.RaidLoot
                if not raidLoot or not raidLoot:IsSoftReserveEnabled() then return end
                local reserves = raidLoot:GetPlayerReserves(sel.entry.id, sel.applicant.name)
                local m = GuildHelper.Members:FindByName(sel.applicant.name)
                local title = m and GuildHelper.Members:ClassColorText(m, sel.applicant.name) or sel.applicant.name
                GameTooltip:SetOwner(sel, "ANCHOR_TOP")
                GameTooltip:SetText(title, 1, 1, 1)
                if #reserves > 0 then
                    GameTooltip:AddLine("|cff00ff96" .. GuildHelper:Trans("LID_RAIDLOOTSRSHORT") .. ":|r " .. table.concat(reserves, ", "), 1, 0.85, 0.25, true)
                else
                    GameTooltip:AddLine(GuildHelper:Trans("LID_GROUPRAIDSRNONE"), 0.65, 0.65, 0.65, true)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.stripe = row:CreateTexture(nil, "BACKGROUND")
            row.stripe:SetAllPoints(row)
            row.stripe:SetColorTexture(0.5, 0.5, 0.5, 0.08)
            row.stripe:SetShown(index % 2 == 0)
            row.button = GuildHelper.Members:CreateButton(row, "LID_INVITE")
            row.button:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            row.remove = GuildHelper.Members:CreatePill(row, "×")
            row.remove:SetSize(26, 26)
            row.remove:SetScript("OnClick", function() self:RemoveApplicant(row.entry, row.applicant) end)
            row.remove:HookScript("OnEnter", function(sel)
                GameTooltip:SetOwner(sel, "ANCHOR_TOP")
                GameTooltip:SetText(GuildHelper:Trans("LID_GROUPREMOVEAPPLICANT"))
                GameTooltip:Show()
            end)
            row.remove:HookScript("OnLeave", function() GameTooltip:Hide() end)
            row.undo = GuildHelper.Members:CreateButton(row, "LID_GROUPUNACCEPT")
            row.undo:SetPoint("RIGHT", row.button, "LEFT", -6, 0)
            row.undo:SetScript("OnClick", function() self:Unaccept(row.entry, row.applicant) end)
            row.statusPill = GuildHelper.Members:CreateSelect(row, "")
            row.statusPill:SetPoint("RIGHT", row.button, "LEFT", -6, 0)
            row.statusPill:SetScript("OnClick", function(button)
                GuildHelper.Members:OpenMenu(button, self:GetStatusOptions(row.entry, row.applicant), self:GetStatus(row.applicant), function(value)
                    self:SetStatus(row.entry, row.applicant, value)
                end)
            end)
            row.text = self:Text(row, nil, 8, 0, 12, "text")
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row, "LEFT", 8, 0)
            row.text:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            row.text:SetWordWrap(true)
            row.text:SetJustifyV("MIDDLE")
            row.text:SetHeight(rowHeight - 6)
            row.button:SetScript("OnClick", function()
                if row.entry and row.needsAccept then
                    self:Accept(row.entry, row.applicant)
                else
                    self:Invite(row.applicant)
                end
            end)
            rows[index] = row
        end

        row.applicant, row.entry = applicant, entry
        local member = GuildHelper.Members:FindByName(applicant.name)
        local role = self:IsOutdoor(self:GetListingMode(entry)) and "" or self:FormatApplicantSpec(applicant, member) or ""
        local usesStatus = self:UsesStatus(entry)
        if applicant.leader then
            local status = GuildHelper.Theme:GetHex("online") .. GuildHelper:Trans("LID_GROUPRAIDLEADER") .. "|r"
            role = role ~= "" and role .. "  -  " .. status or status
        elseif applicant.accepted or usesStatus then
            local status = usesStatus and self:FormatApplicantStatus(entry, applicant) or GuildHelper.Theme:GetHex("online") .. GuildHelper:Trans("LID_GROUPACCEPTED") .. "|r"
            role = role ~= "" and role .. "  -  " .. status or status
        end
        if planningList and (IsInGroup() or self.missingOnly) then
            local inGroup = self:IsSelfName(applicant.name) or self:IsInOwnGroup(applicant.name)
            local presence
            if inGroup then
                presence = GuildHelper.Theme:GetHex("online") .. GuildHelper:Trans("LID_GROUPINGROUP") .. "|r"
            elseif member and not member.online then
                presence = GuildHelper.Theme:GetHex("muted") .. GuildHelper:Trans("LID_GROUPOFFLINE") .. "|r"
            else
                presence = GuildHelper.Theme:GetHex("accent") .. GuildHelper:Trans("LID_GROUPMISSINGTAG") .. "|r"
            end
            role = role ~= "" and role .. "  ·  " .. presence or presence
        end
        local details = role ~= "" and "\n" .. role or ""
        local zone = member and (member.zone or "") ~= "" and "  " .. GuildHelper.Theme:GetHex("muted") .. member.zone .. "|r" or ""
        local label = applicant.name
        if member then
            local r, g, b = GuildHelper.Members:GetClassColor(member)
            label = self:LevelTag(member.level, member) .. GuildHelper.Members:StatusIcon(member) .. format("|cff%02x%02x%02x", r * 255, g * 255, b * 255) .. label .. "|r"
        end
        row.text:SetText(label .. zone .. details)

        local outside = usesStatus and entry.calendarTitle ~= nil and not applicant.inCalendar
        local needsAccept = entry.kind == "P" and (not applicant.accepted or outside)
        row.needsAccept = needsAccept
        GuildHelper.Theme:SetTrans(row.button.text, needsAccept and "LID_GROUPACCEPT" or GuildHelper.Members:GetInviteLabel())
        if outside then
            row.button:SetEnabled(own and not self:IsInvitePending(applicant) and (applicant.accepted or self:CanApplyWithRole(entry, applicant.role)))
        elseif needsAccept then
            row.button:SetEnabled(own and self:CanApplyWithRole(entry, applicant.role) and (not usesStatus or self:CanConfirm(entry, applicant)))
        else
            row.button:SetEnabled(canInvite)
        end
        local showStatus = own and usesStatus and not outside and not applicant.leader
        local canUndo = not showStatus and own and entry.kind == "P" and applicant.accepted and not applicant.leader and true or false
        local showButton = not applicant.leader and (planningList or needsAccept or not usesStatus)
        row.button:SetShown(showButton)
        row.undo:SetShown(canUndo)
        row.statusPill:SetShown(showStatus)
        if showStatus then
            GuildHelper.Members:SetPillText(row.statusPill, self:GetStatusLabel(self:GetStatus(applicant)))
            row.statusPill:SetEnabled(self:CanChangeStatus(entry, applicant))
        end
        local side = (showStatus and row.statusPill) or (canUndo and row.undo) or nil
        local showRemove = self:CanRemoveApplicant(entry, applicant)
        row.remove:SetShown(showRemove)
        local anchor, controls = nil, 0
        for _, control in ipairs({showRemove and row.remove or false, showButton and row.button or false, side or false}) do
            if control then
                control:ClearAllPoints()
                if anchor then
                    control:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
                else
                    control:SetPoint("RIGHT", row, "RIGHT", -4, 0)
                end
                controls = controls + control:GetWidth() + (anchor and 6 or 0)
                anchor = control
            end
        end
        row.text:SetPoint("RIGHT", row, "RIGHT", -(controls + (controls > 0 and 12 or 8)), 0)
        row:Show()
    end

    for index = #applicants + 1, #rows do
        rows[index]:Hide()
    end

    if not list.empty then
        list.empty = self:Text(list.body, emptyKey, 8, -5)
        list.empty:SetPoint("RIGHT", list.body, "RIGHT", -8, 0)
    else
        GuildHelper.Theme:SetTrans(list.empty, emptyKey)
    end
    list.empty:SetShown(#applicants == 0)
    list.body:SetHeight(max(30, #applicants * rowHeight))
end

function Groups:RefreshForm()
    local Members = GuildHelper.Members
    local planned = self:IsPlanned(self.mode)
    local raid = self:GetPageForMode(self.mode) == "raids"
    GuildHelper.Theme:SetTrans(self.pageTitle, raid and "LID_RAIDS" or "LID_GROUPFINDER")
    for mode, pill in pairs(self.modePills) do
        pill:SetShown(self:GetPageForMode(mode) == self:GetPageForMode(self.mode))
    end
    for _, mode in ipairs(raid and self.raidModes or self.modes) do
        local pill = self.modePills[mode.value]
        Members:SetPillActive(pill, self.mode == mode.value)
        local count = mode.value == "H" and (GuildHelper.RaidHistory and GuildHelper.RaidHistory:CountRuns() or 0)
            or (mode.value == "T" and (GuildHelper.RaidLoot and GuildHelper.RaidLoot:CountActiveSR() or 0))
            or #self:GetList(mode.value)
        Members:SetPillCount(pill, GuildHelper:Trans(mode.label), count)
    end
    if self.watchPill then
        local showWatch = not self:IsHistoryMode() and not self:IsLootMode() and not self:IsOutdoor(self.mode)
        self.watchPill:SetShown(showWatch)
        if showWatch then
            local watchCount = self:CountWatched(raid)
            Members:SetPillCount(self.watchPill, GuildHelper:Trans("LID_GROUPWATCH"), watchCount)
            Members:SetPillActive(self.watchPill, watchCount > 0)
        end
    end
    if self:IsHistoryMode() then
        self.hint:SetText(GuildHelper:Trans("LID_RAIDHISTHINT"))

        return
    end
    if self:IsLootMode() then
        local srOn = GuildHelper.RaidLoot and GuildHelper.RaidLoot:IsSoftReserveEnabled()
        self.hint:SetText(GuildHelper:Trans(srOn and "LID_RAIDLOOTHINT" or "LID_RAIDLOOTHINTNOSR"))

        return
    end
    local draft = self.draft[self.mode]
    if planned and not draft.day then draft.day = tonumber(date("%H")) < draft.hour and 0 or 1 end
    if not planned then self:SyncSoloRole(draft) end
    local outdoor = self:IsOutdoor(self.mode)
    local activityLabel = self.mode == "Q" and "LID_GROUPQUEST" or (self.mode == "Z" and "LID_ZONE" or "LID_GROUPACTIVITY")
    self.activityLabel:SetText(GuildHelper:Trans(activityLabel))
    self.hint:SetText(GuildHelper:Trans(planned and "LID_GROUPHINTPLANNED" or "LID_GROUPHINTLIVE"))
    local activities = self:GetModeActivities(self.mode)
    local activity = draft.activity and activities.map[draft.activity]
    local pill = self.activityPill
    local texture = activity and activity.texture
    local height = outdoor and 36 or 55
    local extra = height - pill.compactHeight
    pill:SetHeight(height)
    pill.art:SetTexture(texture)
    pill.art:SetTexCoord(unpack(activity and activity.texCoords or {0, 1, 0, 1}))
    pill.art:SetShown(texture ~= nil)
    Members:PillLabel(pill):SetPoint("LEFT", pill, "LEFT", texture and 100 or 8, 0)
    local counts = not planned and self:GetRecruitmentNeeds(self.mode, activity, draft.soloRole, nil, draft.reserved)
    local baseY = (planned and -109 or -85) - extra
    local optHeight = self:LayoutOptionalRoles(baseY, outdoor, planned and draft or counts)
    local reserveHeight = self:LayoutReservations(baseY - optHeight, outdoor, planned or self:Total(counts) > 0)
    local shift = extra + optHeight + reserveHeight
    self.form:SetHeight((planned and 288 or 264) + shift)
    self.needsLabel:SetPoint("TOPLEFT", self.form, "TOPLEFT", 14, -51 - extra)
    self.liveNeeds:SetPoint("TOPLEFT", self.form, "TOPLEFT", 150, -51 - extra)
    self.noteLabel:SetPoint("TOPLEFT", self.form, "TOPLEFT", 14, (planned and -109 or -85) - shift)
    self.dateLabel:SetPoint("TOPLEFT", self.form, "TOPLEFT", 14, -143 - shift)
    self.dayPill:SetPoint("TOPLEFT", self.form, "TOPLEFT", 150, -136 - shift)
    self:RefreshAnnouncementOptions(planned, shift)
    local choose = (outdoor or raid) and "LID_GROUPCHOOSEACTIVITY" or "LID_GROUPCHOOSE"
    local empty = (outdoor or raid) and "LID_NODATA" or "LID_GROUPNOACTIVITIES"
    local label = activity and (self:GetDraftActivityLabel(self.mode) or activity.label)
    Members:SetPillText(self.activityPill, label or GuildHelper:Trans(activities.count > 0 and choose or empty))
    self.activityPill:SetEnabled(activities.count > 0)
    self.liveNeeds:SetShown(not planned)
    local showSoloRole = not planned and not outdoor and self:IsSolo()
    self.soloRolePill:SetShown(showSoloRole)
    if showSoloRole then
        Members:SetPillText(self.soloRolePill, GuildHelper.Specs:Format(self:SyncSoloRole(draft)) or GuildHelper:Trans("LID_GROUPCHOOSEROLE"))
    end
    if not planned then
        if not outdoor then counts.opt = draft.optional end
        local needs = outdoor and tostring(self:Total(counts)) or self:Needs(counts)
        if not showSoloRole then needs = needs .. "   " .. GuildHelper:Trans("LID_GROUPFROMGROUP") end
        self.liveNeeds:SetText(needs)
    end
    for index, role in ipairs(GuildHelper.Specs.ROLES) do
        self.countLabels[index]:SetPoint("TOPLEFT", self.form, "TOPLEFT", 150 + (index - 1) * 96, -48 - extra)
        self.countLabels[index]:SetText(GuildHelper.Specs:Format({
            role = role.value
        }))

        self.countLabels[index]:SetShown(planned)
        local box = self.countBoxes[index]
        box:SetShown(planned)
        if planned and not box:HasFocus() then
            local count = tostring(draft[role.value])
            if box:GetText() ~= count then box:SetText(count) end
        end
    end

    self.dateLabel:SetShown(planned)
    self.dayPill:SetShown(planned)
    self.hourPill:SetShown(planned)
    self.minutePill:SetShown(planned)
    if planned then
        Members:SetPillText(self.dayPill, self:DayLabel(time() + draft.day * 86400, draft.day))
        Members:SetPillText(self.hourPill, format("%02d", draft.hour))
        Members:SetPillText(self.minutePill, format("%02d", draft.minute))
    end
    local bestTimes = (planned and GuildHelper.History and GuildHelper.History.GetBestTimes) and GuildHelper.History:GetBestTimes(2) or {}
    local prevBest = self.minutePill
    for index, bestPill in ipairs(self.bestTimePills or {}) do
        local item = planned and bestTimes[index]
        if item then
            local delta, _, clockStr, weekday = GuildHelper.History:NextOccurrence(item.wday, item.hour)
            bestPill.bestDay = delta
            bestPill.bestHour = item.hour
            Members:SetPillText(bestPill, format("%s %s", strsub(weekday or "", 1, 2), clockStr))
            bestPill:ClearAllPoints()
            bestPill:SetPoint("LEFT", prevBest, "RIGHT", index == 1 and 10 or 6, 0)
            bestPill:Show()
            prevBest = bestPill
        else
            bestPill:Hide()
        end
    end

    local current = self:GetCurrent()
    local ok, status, limit = self:Validate()
    local cooldown = planned and 0 or self:GetChatCooldown()
    self.publish:SetEnabled(ok and self:IsReady() and cooldown == 0)
    self:UpdatePublishLabel(current, cooldown)
    self.new:SetShown(planned)
    self.new:SetEnabled(current ~= nil)
    self.close:SetEnabled(current ~= nil)
    local text = GuildHelper:Trans(status)
    if limit then text = format(text, limit) end
    if planned and current then text = text .. ": " .. self:GetActivityName(current) .. " · " .. self:FormatWhen(current.when) end
    self.status:SetText(text)
end

function Groups:GetRow(index)
    local row = self.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.list.body)
    row:SetPoint("TOPLEFT", self.list.body, "TOPLEFT", 0, -(index - 1) * self.ROW)
    row:SetPoint("TOPRIGHT", self.list.body, "TOPRIGHT", 0, -(index - 1) * self.ROW)
    row:SetHeight(self.ROW - 4)
    row.bg = GuildHelper.Theme:Round(row, "navActive", 6)
    row.art = row:CreateTexture(nil, "ARTWORK")
    row.art:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.art:SetSize(88, 50)
    row.tag = self:Text(row, nil, 0, 0, 12, "accent")
    row.tag:ClearAllPoints()
    row.tag:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -9)
    row.tag:SetJustifyH("RIGHT")
    row.title = self:Text(row, nil, 10, -7, 14, "text")
    row.title:SetPoint("RIGHT", row.tag, "LEFT", -10, 0)
    row.title:SetWordWrap(false)
    row.info = self:Text(row, nil, 10, -27, 12, "text")
    row.info:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.note = self:Text(row, nil, 10, -44, 11)
    row.note:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.note:SetWordWrap(false)
    row:SetScript("OnClick", function(sel)
        local entry = self:Find(sel.key)
        if entry then self:Select(entry, true) end
    end)

    self.rows[index] = row

    return row
end

function Groups:RefreshList()
    local list = self:GetList(self.mode)
    local viewed = self:GetViewedListings()
    local selected = self:Find(self.selected)
    if not selected or self:GetListingMode(selected) ~= self.mode then self.selected = list[1] and list[1].key end
    for index, entry in ipairs(list) do
        if viewed and not self:IsOwn(entry) and not viewed[entry.key] then viewed[entry.key] = time() end
        local row = self:GetRow(index)
        row.key = entry.key
        local activity = self:GetActivity(entry.activity)
        local texture, texCoords
        if activity then
            texture, texCoords = activity.texture, activity.texCoords
        else
            local source, id = entry.activity:match("^([ade])(%d+)$")
            id = tonumber(id)
            if source == "a" and C_LFGList and C_LFGList.GetActivityInfoTable then
                local info = C_LFGList.GetActivityInfoTable(id)
                texture, texCoords = self:GetDungeonArt(entry.activity, info and info.mapID, nil, nil, info and info.uiMapID)
            elseif source == "d" and GetLFGDungeonInfo then
                local _, _, _, _, _, _, _, _, _, _, textureName, _, _, _, _, _, _, _, _, _, _, mapID = GetLFGDungeonInfo(id)
                texture, texCoords = self:GetDungeonArt(entry.activity, mapID, nil, textureName)
            elseif source == "e" then
                texture, texCoords = self:GetDungeonArt(entry.activity, nil, id)
            end
        end
        row.art:SetTexture(texture)
        row.art:SetTexCoord(unpack(texCoords or {0, 1, 0, 1}))
        row.art:SetShown(texture ~= nil)
        local textLeft = texture and 102 or 10
        row.title:SetPoint("TOPLEFT", row, "TOPLEFT", textLeft, -7)
        row.info:SetPoint("TOPLEFT", row, "TOPLEFT", textLeft, -27)
        row.note:SetPoint("TOPLEFT", row, "TOPLEFT", textLeft, -44)
        row.title:SetText(self:GetActivityName(entry))
        row.tag:SetText(entry.kind == "P" and self:FormatWhen(entry.when) or GuildHelper:Trans("LID_GROUPLIVETAG"))
        local name = Ambiguate and Ambiguate(entry.name or "", "guild") or entry.name or ""
        local info = name .. "   " .. self:Needs(entry)
        if entry.reserved and #entry.reserved > 0 then info = info .. "   " .. format(GuildHelper:Trans("LID_GROUPRESERVEDCOUNT"), #entry.reserved) end
        if entry.applied then
            local role = self:IsOutdoor(self:GetListingMode(entry)) and "" or " " .. GuildHelper.Specs:Format({role = entry.applied})
            info = info .. "   " .. GuildHelper:Trans("LID_GROUPSIGNED") .. role
            local mine = self:UsesStatus(entry) and entry.applicants and entry.applicants[self:Self() or ""]
            if mine then info = info .. "  " .. self:FormatOwnStatus(mine) end
        elseif entry.invitedRole then
            info = info .. "   " .. GuildHelper.Theme:GetHex("online") .. GuildHelper:Trans("LID_GROUPINVITEDYOU") .. "|r"
        end
        local hc = GuildHelper.Hardcore
        if hc and hc:IsActive() and not self:IsRaid(entry) and not self:IsOutdoor(self:GetListingMode(entry)) then
            local locked = hc:IsMemberLockedFor(hc:OwnDisplayName(), activity and activity.mapID, self:GetActivityName(entry))
            if locked then info = info .. "   |cffff6666[" .. GuildHelper:Trans("LID_HCLOCKOUTLOCKED") .. "]|r" end
        end

        row.info:SetText(info)
        row.note:SetText(entry.note or "")
        row.bg:SetShown(entry.key == self.selected)
        row:Show()
    end

    for index = #list + 1, #self.rows do
        self.rows[index]:Hide()
    end

    self.list.body:SetHeight(max(1, #list * self.ROW))
    self.empty:SetShown(#list == 0)
end

function Groups:RefreshDetail()
    local entry = self:Find(self.selected)
    local own = self:IsOwn(entry)
    local foreign = entry ~= nil and not own
    self.detailTitle:SetText(entry and self:GetActivityName(entry) or GuildHelper:Trans("LID_GROUPSELECT"))
    self.detailInfo:SetText(entry and ((entry.name or "") .. " · " .. (entry.kind == "P" and self:FormatWhen(entry.when) or GuildHelper:Trans("LID_GROUPLIVETAG"))) or "")
    local needsText = entry and self:Needs(entry) or ""
    local hc = GuildHelper.Hardcore
    if entry and hc and hc:IsActive() and not self:IsRaid(entry) and not self:IsOutdoor(self:GetListingMode(entry)) then
        local act = self:GetActivity(entry.activity)
        local actName = self:GetActivityName(entry)
        local isLocked, lockInfo = hc:IsMemberLockedFor(hc:OwnDisplayName(), act and act.mapID, actName)
        if isLocked and lockInfo then
            needsText = needsText .. "  ·  |cffff6666" .. GuildHelper:Trans("LID_HCLOCKOUTLOCKED") .. " (" .. hc:FormatRemaining(lockInfo.resetAt - hc:Now()) .. ")|r"
        end

        local free, lockedList = hc:GetDungeonLockoutSummary(act and act.mapID, actName, act and act.level, act and act.maxLevel)
        if #free > 0 or #lockedList > 0 then
            needsText = needsText .. "  ·  " .. format(GuildHelper:Trans("LID_HCLOCKOUTSUMMARY"), #free, #lockedList)
        end
    end
    self.detailNeeds:SetText(needsText)
    self.detailNote:SetText(entry and entry.note or "")
    local showRoster = entry ~= nil and (entry.kind == "L" or (entry.reserved ~= nil and #entry.reserved > 0))
    self.roster:SetShown(showRoster)
    local rosterOffset = 0
    if showRoster then
        self:RefreshRoster(entry)
        rosterOffset = self.roster:GetHeight() + 8
    end
    self.rolePill:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 14, -158 - rosterOffset)
    self.apply:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 14, -194 - rosterOffset)
    local showCalendar = own and (entry.calendarPending or entry.calendarUpdate) == true
    local showInvite = own and self:UsesStatus(entry)
    local raidLoot = GuildHelper.RaidLoot
    local showRaidSR = entry ~= nil and self:GetListingMode(entry) == "S" and entry.id ~= nil and raidLoot ~= nil and raidLoot:IsSoftReserveEnabled()
    local ownReserves = showRaidSR and raidLoot:GetPlayerReserves(entry.id, raidLoot:OwnDisplayName()) or {}
    if self.raidSRButton then
        self.raidSRButton:SetShown(showRaidSR)
        if showRaidSR then
            self.raidSRButton:ClearAllPoints()
            if self:IsDetailFull() then
                self.raidSRButton:SetPoint("RIGHT", self.detailBack, "LEFT", -8, 0)
            else
                self.raidSRButton:SetPoint("TOPRIGHT", self.detail, "TOPRIGHT", -10, -8)
            end
            GuildHelper.Members:SetPillCount(self.raidSRButton, GuildHelper:Trans("LID_RAIDLOOTSR"), raidLoot:CountActiveSR(entry.id))
            GuildHelper.Members:SetPillActive(self.raidSRButton, #ownReserves > 0)
        end
    end
    local ownTop = 158
    self.calendarButton:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 14, -ownTop - rosterOffset)
    self.calendarButton:SetShown(showCalendar)
    if showCalendar then
        GuildHelper.Theme:SetTrans(self.calendarButton.text, entry.calendarPending and "LID_GROUPADDCALENDAR" or "LID_GROUPUPDATECALENDAR")
        ownTop = ownTop + 38
    end
    if self.detailSR then
        self.detailSR:SetShown(showRaidSR)
        if showRaidSR then
            if #ownReserves > 0 then
                self.detailSR:SetText("|cff00ff96" .. GuildHelper:Trans("LID_RAIDLOOTSRSHORT") .. ":|r " .. table.concat(ownReserves, ", "))
            else
                self.detailSR:SetText(GuildHelper.Theme:GetHex("muted") .. GuildHelper:Trans("LID_GROUPRAIDSRNONE") .. "|r")
            end
            self.detailSR:ClearAllPoints()
            if own then
                if showCalendar then
                    self.detailSR:SetPoint("LEFT", self.calendarButton, "RIGHT", 12, 0)
                    self.detailSR:SetPoint("RIGHT", self.detail, "RIGHT", -14, 0)
                else
                    self.detailSR:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 14, -ownTop - rosterOffset)
                    self.detailSR:SetPoint("RIGHT", self.detail, "RIGHT", -14, 0)
                    ownTop = ownTop + 24
                end
            else
                self.detailSR:SetPoint("LEFT", self.rolePill, "RIGHT", 12, 0)
                self.detailSR:SetPoint("RIGHT", self.detail, "RIGHT", -14, 0)
            end
        end
    end
    self.inviteBox:SetShown(showInvite)
    self.inviteMemberButton:SetShown(showInvite)
    if not showInvite then self.inviteSuggest:Hide() end
    if not entry or entry.key ~= self.missingEntryKey then
        self.missingEntryKey = entry and entry.key or nil
        self.missingOnly = nil
    end
    local planning, rest = self:SplitApplicants(entry)
    local showPlanning = entry ~= nil and self:UsesStatus(entry)
    local missing = showPlanning and self:GetMissingPlanned(entry, planning) or {}
    local shownPlanning = (showPlanning and self.missingOnly) and missing or planning
    self.planning:SetShown(showPlanning)
    self.massInviteButton:SetShown(showPlanning and own)
    if showPlanning and own then
        GuildHelper.Theme:SetTrans(self.massInviteButton.text, self:IsMassInviting(entry) and "LID_GROUPMASSINVITING" or "LID_GROUPMASSINVITE")
        self.massInviteButton:SetEnabled(self:CanMassInvite(entry))
    end
    if self.missingPill then
        local showMissing = showPlanning and #planning > 1
        self.missingPill:SetShown(showMissing)
        if showMissing then
            self.missingPill:ClearAllPoints()
            if own then
                self.missingPill:SetPoint("RIGHT", self.massInviteButton, "LEFT", -6, 0)
            else
                self.missingPill:SetPoint("TOPRIGHT", self.planning, "TOPRIGHT", -10, -6)
            end
            GuildHelper.Members:SetPillText(self.missingPill, format(GuildHelper:Trans("LID_GROUPMISSING"), #missing))
            GuildHelper.Members:SetPillActive(self.missingPill, self.missingOnly == true)
        end
    end
    self.requests:SetShown(entry ~= nil)
    self.requests:ClearAllPoints()
    local requestsTop = (own and ownTop - 2 or 236) + rosterOffset
    local columns = showPlanning and self:IsDetailFull()
    self.planning:ClearAllPoints()
    if columns then
        self.planning:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 6, -requestsTop)
        self.planning:SetPoint("BOTTOMRIGHT", self.detail, "BOTTOM", -4, 6)
        self.requests:SetPoint("TOPLEFT", self.detail, "TOP", 4, -requestsTop)
    elseif showPlanning then
        local height = 42 + max(30, #shownPlanning * self.REQUESTROW)
        self.planning:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 6, -requestsTop)
        self.planning:SetPoint("TOPRIGHT", self.detail, "TOPRIGHT", -6, -requestsTop)
        self.planning:SetHeight(height)
        requestsTop = requestsTop + height + 8
    end
    if not columns then self.requests:SetPoint("TOPLEFT", self.detail, "TOPLEFT", 6, -requestsTop) end
    self.requests:SetPoint("BOTTOMRIGHT", self.detail, "BOTTOMRIGHT", -6, 6)
    local interestMin = (not self:IsDetailFull() and self.interestCard and self.interestCard:IsShown())
        and ((self.form and self.form:GetHeight() or 280) + self.interestCard:GetHeight() + 180 + GuildHelper.Members.BOTTOM) or 0
    self.pageMinHeight = max(columns and 560 or 700, requestsTop + (columns and 240 or 106) + GuildHelper.Members.BOTTOM, interestMin)
    self.pageScroll:GetScrollChild():SetHeight(max(self.pageMinHeight, self.pageScroll:GetHeight()))
    self.rolePill:SetShown(foreign and not self:IsOutdoor(self:GetListingMode(entry)))
    local answering = foreign and self:GetOwnInvite(entry) ~= nil
    self.apply:SetShown(foreign and not answering)
    self.answerAccept:SetShown(answering)
    self.answerDecline:SetShown(answering)
    self.whisper:ClearAllPoints()
    self.whisper:SetPoint("LEFT", answering and self.answerDecline or self.apply, "RIGHT", 10, 0)
    self.whisper:SetShown(foreign)
    if entry then
        self:RefreshRequests(entry, shownPlanning, rest, self.missingOnly and "LID_GROUPMISSINGNONE" or nil)
        if own then
            for _, applicant in pairs(entry.applicants or {}) do applicant.unread = nil end
        end
    end
    if not foreign then return end
    local applied = entry.applied
    local _, spec = self:ResolveChoice(self.roleChoice, "DAMAGER")
    GuildHelper.Members:SetPillText(self.rolePill, GuildHelper.Specs:Format((applied == nil or applied == spec.role) and spec or {
        role = applied
    }))

    self.rolePill:SetEnabled(true)
    GuildHelper.Theme:SetTrans(self.apply.text, applied and "LID_GROUPWITHDRAW" or "LID_GROUPAPPLY")
    self.apply:SetEnabled(self:IsReady() and (applied ~= nil or (not entry.removedSelf and self:CanApplyWithRole(entry, self:GetApplicationRole(entry)))))
end

function Groups:RefreshSharedQuests()
    if not self.sharedCard or not self.sharedCard:IsShown() then return end
    local Members = GuildHelper.Members
    local matches = self:GetSharedQuestMatches()
    local limit = min(#matches, 3)
    for index = 1, limit do
        local m = matches[index]
        local row = self.sharedRows[index]
        if not row then
            row = CreateFrame("Frame", nil, self.sharedCard)
            row:SetHeight(24)
            row.text = self:Text(row, nil, 0, 0, 12, "text")
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row, "LEFT", 0, 0)
            row.text:SetWordWrap(false)
            row.invite = Members:CreatePill(row, GuildHelper:Trans("LID_INVITE"))
            row.invite:SetHeight(22)
            row.invite:SetPoint("RIGHT", row, "RIGHT", 0, 0)
            row.whisper = Members:CreatePill(row, GuildHelper:Trans("LID_WHISPER"))
            row.whisper:SetHeight(22)
            row.whisper:SetPoint("RIGHT", row.invite, "LEFT", -6, 0)
            row.text:SetPoint("RIGHT", row.whisper, "LEFT", -8, 0)
            self.sharedRows[index] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.sharedCard, "TOPLEFT", 14, -34 - (index - 1) * 24)
        row:SetPoint("TOPRIGHT", self.sharedCard, "TOPRIGHT", -14, -34 - (index - 1) * 24)
        local zoneTag = m.sameZone and (" |cff00ff96(" .. m.zone .. ")|r") or (m.zone ~= "" and (" |cff999999(" .. m.zone .. ")|r") or "")
        row.text:SetText(Members:ClassColorText(m.member, m.name) .. zoneTag .. " · " .. table.concat(m.quests, ", "))
        row.invite:SetScript("OnClick", function() Members:InviteName(m.member.name) end)
        row.whisper:SetScript("OnClick", function() Members:Whisper(m.member) end)
        row:Show()
    end
    for index = limit + 1, #self.sharedRows do self.sharedRows[index]:Hide() end
    self.sharedEmpty:SetShown(limit == 0)
    self.sharedCard:SetHeight(limit == 0 and 66 or (40 + limit * 24))
end

function Groups:HideWatchPanel()
    if self.watchPanel then self.watchPanel:Hide() end
end

function Groups:CreateCloseIcon(parent, size, iconSize)
    local Theme, Members = GuildHelper.Theme, GuildHelper.Members
    if Theme:IsNative() then
        local native = Members:CreateNativeButton(parent, size)
        native:SetSize(size, size)
        native.text:SetText("×")

        return native
    end
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button.bg = Theme:Panel(button, "control", "border", size <= 22 and 5 or 6)
    button.icon = Theme:Icon(button, "close", iconSize or 9, "muted")
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    button:SetScript("OnEnter", function(sel)
        Theme:SetKey(sel.bg, "hover")
        Theme:SetKey(sel.icon, "text")
    end)
    button:SetScript("OnLeave", function(sel)
        Theme:SetKey(sel.bg, "control")
        Theme:SetKey(sel.icon, "muted")
    end)

    return button
end

function Groups:BuildWatchPanel()
    local Theme, Members, Window = GuildHelper.Theme, GuildHelper.Members, GuildHelper.Window
    local panel = CreateFrame("Frame", nil, Window.frame)
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(Window.frame:GetFrameLevel() + 20)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetWidth(440)
    panel.ghNoInside = true
    Theme:Panel(panel, "card", "border", 8)
    panel.title = Theme:Text(panel, 13.5, "text")
    panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -12)
    Theme:SetTrans(panel.title, "LID_GROUPWATCHPANELTITLE")
    panel.close = self:CreateCloseIcon(panel, 26, 9)
    panel.close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -8)
    panel.close:SetScript("OnClick", function() panel:Hide() end)
    panel.hint = Theme:Text(panel, 11, "muted")
    panel.hint:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -36)
    panel.hint:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -42, -36)
    panel.hint:SetJustifyH("LEFT")
    panel.hint:SetWordWrap(true)
    Theme:SetTrans(panel.hint, "LID_GROUPWATCHPANELHINT")
    panel.choose = Members:CreateButton(panel, "LID_GROUPWATCHCHOOSE", true)
    panel.choose:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -74)
    panel.choose:SetSize(190, 28)
    panel.choose:SetScript("OnClick", function(button)
        local raid = self:GetPageForMode(self.mode) == "raids"
        local options = self:GetModeActivities(raid and "R" or "L")
        Members:OpenMenu(button, self:PopulateActivityInterest(options), self:GetWatchMap(), function(value)
            self:ToggleWatch(value)
            self:RefreshWatchPanel()
            self:RefreshForm()
            self:RefreshInterested()
            self:LayoutPage()

            return self:PopulateActivityInterest(options), self:GetWatchMap()
        end, nil, true, not raid and self:GetLevelToggle("L") or nil)
    end)
    panel.clear = Members:CreateButton(panel, "LID_GROUPWATCHCLEAR")
    panel.clear:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, -74)
    panel.clear:SetSize(124, 28)
    panel.clear:SetScript("OnClick", function()
        if Members.menu and Members.menu.anchor == panel.choose then Members.menu:Hide() end
        local raid = self:GetPageForMode(self.mode) == "raids"
        if self:ClearWatched(raid) then
            self:RefreshWatchPanel()
            self:RefreshForm()
            self:RefreshInterested()
            self:LayoutPage()
        end
    end)
    panel.rolesLabel = Theme:Text(panel, 11.5, "muted")
    panel.rolesLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -120)
    Theme:SetTrans(panel.rolesLabel, "LID_GROUPWATCHROLES")
    panel.rolePills = {}
    local prevRole = panel.rolesLabel
    for index, role in ipairs(GuildHelper.Specs.ROLES) do
        local roleValue = role.value
        local pill = Members:CreatePill(panel, GuildHelper.Specs:Format({role = roleValue}))
        pill:SetPoint("LEFT", prevRole, "RIGHT", index == 1 and 12 or 6, 0)
        pill.roleValue = roleValue
        pill:SetScript("OnClick", function()
            self:ToggleWatchRole(roleValue)
            self:RefreshWatchPanel()
            self:RefreshInterested()
        end)
        pill:HookScript("OnEnter", function(sel)
            GameTooltip:SetOwner(sel, "ANCHOR_TOP")
            GameTooltip:SetText(GuildHelper:Trans("LID_GROUPWATCHROLESTIP"), 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        pill:HookScript("OnLeave", function() GameTooltip:Hide() end)
        panel.rolePills[index] = pill
        prevRole = pill
    end
    local scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -152)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 10)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(412, 1)
    scroll:SetScrollChild(body)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(sel, delta)
        local nextScroll = min(max(sel:GetVerticalScroll() - delta * 36, 0), sel:GetVerticalScrollRange())
        sel:SetVerticalScroll(nextScroll)
    end)
    scroll:SetScript("OnSizeChanged", function(sel, width) body:SetWidth(max(1, width or sel:GetWidth())) end)
    scroll:SetScript("OnScrollRangeChanged", function(sel) sel:SetVerticalScroll(min(sel:GetVerticalScroll(), sel:GetVerticalScrollRange())) end)
    GuildHelper.Feedback:AddThumb(scroll, -2)
    panel.scroll = scroll
    panel.body = body
    panel.rows = {}
    panel.empty = Theme:Text(panel, 12, "muted")
    panel.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -158)
    panel.empty:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -158)
    panel.empty:SetJustifyH("LEFT")
    panel.empty:SetWordWrap(true)
    Theme:SetTrans(panel.empty, "LID_GROUPWATCHEMPTY")
    panel:SetScript("OnHide", function()
        if Members.menu and Members.menu.anchor == panel.choose then Members.menu:Hide() end
    end)
    panel:Hide()
    self.watchPanel = panel

    return panel
end

function Groups:ToggleWatchPanel()
    local panel = self.watchPanel or self:BuildWatchPanel()
    if panel:IsShown() then
        panel:Hide()

        return
    end
    if GuildHelper.Members and GuildHelper.Members.menu then GuildHelper.Members.menu:Hide() end
    panel:ClearAllPoints()
    panel:SetPoint("TOPRIGHT", self.watchPill, "BOTTOMRIGHT", 0, -6)
    self:RefreshWatchPanel()
    panel:Show()
end

function Groups:RefreshWatchPanel()
    local panel = self.watchPanel
    if not panel then return end
    local Theme, Members = GuildHelper.Theme, GuildHelper.Members
    local raid = self:GetPageForMode(self.mode) == "raids"
    Theme:SetTrans(panel.choose.text, raid and "LID_GROUPWATCHCHOOSERAID" or "LID_GROUPWATCHCHOOSE")
    local ownRoles = self:GetWatchRoles()
    for _, pill in ipairs(panel.rolePills or {}) do
        Members:SetPillText(pill, GuildHelper.Specs:Format({role = pill.roleValue}))
        Members:SetPillActive(pill, ownRoles[pill.roleValue] == true)
    end
    local list = self:GetOwnWatchedList(raid)
    panel.clear:SetShown(#list > 0)
    panel.empty:SetShown(#list == 0)
    local rowHeight = 58
    for index, item in ipairs(list) do
        local row = panel.rows[index]
        if not row then
            row = CreateFrame("Frame", nil, panel.body)
            row:SetHeight(rowHeight - 4)
            row.bg = Theme:Round(row, "panel", 6)
            row.label = Theme:Text(row, 12.5, "text")
            row.label:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -7)
            row.label:SetJustifyH("LEFT")
            row.label:SetWordWrap(false)
            row.remove = self:CreateCloseIcon(row, 20, 8)
            row.remove:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -5)
            row.label:SetPoint("RIGHT", row.remove, "LEFT", -6, 0)
            row.noteBox = self:CreateBox(row, self.WATCHNOTELIMIT)
            row.noteBox:SetHeight(22)
            row.noteBox:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 5)
            row.noteBox:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 5)
            row.notePlaceholder = Theme:Text(row.noteBox, 11.5, "muted")
            row.notePlaceholder:SetPoint("LEFT", row.noteBox, "LEFT", Theme:IsNative() and 2 or 8, 0)
            row.notePlaceholder:SetPoint("RIGHT", row.noteBox, "RIGHT", -6, 0)
            row.notePlaceholder:SetJustifyH("LEFT")
            row.notePlaceholder:SetWordWrap(false)
            Theme:SetTrans(row.notePlaceholder, "LID_GROUPWATCHNOTE")
            row.noteBox:SetScript("OnTextChanged", function(box, userInput)
                local text = box:GetText() or ""
                row.notePlaceholder:SetShown(text == "")
                if userInput and row.key then
                    self:SetWatchNote(row.key, text)
                    self:RefreshInterested()
                end
            end)
            row.noteBox:HookScript("OnEditFocusLost", function(box)
                if row.key then
                    self:SetWatchNote(row.key, box:GetText() or "")
                    self:RefreshInterested()
                end
            end)
            panel.rows[index] = row
        end
        local changedKey = row.key ~= item.key
        row.key = item.key
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel.body, "TOPLEFT", 2, -(index - 1) * rowHeight)
        row:SetPoint("TOPRIGHT", panel.body, "TOPRIGHT", -4, -(index - 1) * rowHeight)
        local text = item.info ~= "" and (item.label .. "  |cff999999(" .. item.info .. ")|r") or item.label
        row.label:SetText(text)
        row.remove:SetScript("OnClick", function()
            if Members.menu and Members.menu.anchor == panel.choose then Members.menu:Hide() end
            self:ToggleWatch(item.key)
            self:RefreshWatchPanel()
            self:RefreshForm()
            self:RefreshInterested()
            self:LayoutPage()
        end)
        if changedKey or not row.noteBox:HasFocus() then
            row.noteBox:SetText(item.note or "")
            row.notePlaceholder:SetShown((item.note or "") == "")
        end
        row:Show()
    end
    for index = #list + 1, #panel.rows do panel.rows[index]:Hide() end
    panel.body:SetHeight(max(1, #list * rowHeight))
    local visibleRows = min(#list, 5)
    panel:SetHeight(162 + (visibleRows == 0 and 42 or (visibleRows * rowHeight + 6)))
end

function Groups:UpperTitle(text)
    return strupper(text or ""):gsub("ä", "Ä"):gsub("ö", "Ö"):gsub("ü", "Ü")
end

function Groups:RefreshInterested()
    if not self.interestCard then return false end
    if self:IsHistoryMode() or self:IsLootMode() or self:IsOutdoor(self.mode) or self:IsDetailFull() then
        self.interestCard:Hide()

        return false
    end
    local Members, Theme = GuildHelper.Members, GuildHelper.Theme
    local raid = self:GetPageForMode(self.mode) == "raids"
    local draft = self.draft[self.mode]
    local filterKeys = draft and draft.activity and self:GetDraftActivities(self.mode) or nil
    local matches = self:GetInterestedMatches(raid, filterKeys)
    if #matches == 0 then
        self.interestCard:Hide()

        return false
    end
    local baseTitle = GuildHelper:Trans("LID_GROUPINTERESTED")
    if filterKeys then
        local actLabel = self:GetDraftActivityLabel(self.mode) or ""
        self.interestCard.title:SetText(self:UpperTitle(format("%s: %s (%d)", baseTitle, actLabel, #matches)))
    else
        self.interestCard.title:SetText(self:UpperTitle(format("%s (%d)", baseTitle, #matches)))
    end
    local rowHeight = 28
    for index, m in ipairs(matches) do
        local row = self.interestRows[index]
        if not row then
            row = CreateFrame("Button", nil, self.interestCard.body)
            row:SetHeight(rowHeight - 2)
            row.bg = Theme:Round(row, "rowHover", 5)
            row.bg:SetShown(false)
            row.text = self:Text(row, nil, 0, 0, 12, "text")
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row, "LEFT", 6, 0)
            row.text:SetWordWrap(false)
            row.invite = Members:CreateButton(row, "LID_INVITE")
            row.invite:SetSize(max(72, ceil(row.invite.text:GetStringWidth()) + 20), 22)
            row.invite:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            row.whisper = Members:CreateButton(row, "LID_WHISPER")
            row.whisper:SetSize(max(72, ceil(row.whisper.text:GetStringWidth()) + 20), 22)
            row.whisper:SetPoint("RIGHT", row.invite, "LEFT", -6, 0)
            row.text:SetPoint("RIGHT", row.whisper, "LEFT", -8, 0)
            row:SetScript("OnEnter", function(sel)
                sel.bg:SetShown(true)
                local match = sel.match
                if not match then return end
                GameTooltip:SetOwner(sel, "ANCHOR_RIGHT")
                local nameLine = (match.roleIcons or "") .. Members:ClassColorText(match.member, Members:StatusName(match.member, match.name))
                if match.level > 0 then nameLine = nameLine .. " |cffaaaaaa[" .. match.level .. "]|r" end
                GameTooltip:SetText(nameLine, 1, 1, 1)
                if match.member.zone and match.member.zone ~= "" then
                    GameTooltip:AddLine(match.member.zone, 0.7, 0.7, 0.7)
                end
                for _, act in ipairs(match.activities) do
                    local line = act.note and (act.label .. " — |cffffd966" .. act.note .. "|r") or act.label
                    GameTooltip:AddLine(line, 0.9, 0.9, 0.9, true)
                end
                if not sel.filtered then
                    GameTooltip:AddLine(GuildHelper:Trans("LID_GROUPINTERESTEDCLICK"), 0.55, 0.85, 1, true)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function(sel)
                sel.bg:SetShown(false)
                GameTooltip:Hide()
            end)
            row:SetScript("OnClick", function(sel)
                if sel.filtered or not sel.match or not sel.match.activities[1] then return end
                local pickKey = sel.match.activities[1].key
                local activeDraft = self.draft[self.mode]
                if not activeDraft then return end
                activeDraft.activity = nil
                activeDraft.activities = {}
                self:ToggleDraftActivity(self.mode, pickKey)
                self:Refresh()
            end)
            self.interestRows[index] = row
        end
        row.match = m
        row.filtered = filterKeys ~= nil
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.interestCard.body, "TOPLEFT", 0, -(index - 1) * rowHeight)
        row:SetPoint("TOPRIGHT", self.interestCard.body, "TOPRIGHT", 0, -(index - 1) * rowHeight)
        local levelTag = m.level > 0 and self:LevelTag(m.level, m.member) or ""
        local nameText = (m.roleIcons or "") .. levelTag .. Members:ClassColorText(m.member, Members:StatusName(m.member, m.name))
        local parts = {}
        local noteParts = {}
        for _, act in ipairs(m.activities) do
            tinsert(parts, act.label)
            if act.note then tinsert(noteParts, #m.activities > 1 and (act.label .. ": " .. act.note) or act.note) end
        end
        local detail = ""
        if not filterKeys or #m.activities > 1 then
            detail = " · " .. table.concat(parts, ", ")
        end
        if #noteParts > 0 then
            detail = detail .. " — |cffffd966" .. table.concat(noteParts, " | ") .. "|r"
        end
        row.text:SetText(nameText .. detail)
        local showActions = not m.isSelf
        row.invite:SetShown(showActions)
        row.whisper:SetShown(showActions)
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT", 6, 0)
        if showActions then
            row.text:SetPoint("RIGHT", row.whisper, "LEFT", -8, 0)
            row.invite:SetScript("OnClick", function() Members:InviteName(m.member.name) end)
            row.whisper:SetScript("OnClick", function() Members:Whisper(m.member) end)
        else
            row.text:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        end
        row:Show()
    end
    for index = #matches + 1, #self.interestRows do self.interestRows[index]:Hide() end
    self.interestCard.body:SetHeight(max(1, #matches * rowHeight))
    self.interestCard:SetHeight(42 + min(#matches, 4) * rowHeight)
    self.interestCard:Show()

    return true
end

function Groups:Refresh(fromTick)
    if self.content and self.content:IsVisible() and self.list then
        if not self:IsHistoryMode() and not self:IsLootMode() and not self:IsOutdoor(self.mode) then
            self:RefreshInterested()
        elseif self.interestCard then
            self.interestCard:Hide()
        end
        self:LayoutPage()
        self:RefreshForm()
        if self.watchPanel and self.watchPanel:IsShown() then
            if self:IsHistoryMode() or self:IsLootMode() or self:IsOutdoor(self.mode) then
                self.watchPanel:Hide()
            elseif not fromTick then
                self:RefreshWatchPanel()
            end
        end
        if self:IsHistoryMode() then
            if not fromTick and GuildHelper.RaidHistory then GuildHelper.RaidHistory:Refresh() end
        elseif self:IsLootMode() then
            if not fromTick and GuildHelper.RaidLoot then GuildHelper.RaidLoot:Refresh() end
        else
            if self.mode == "Q" then
                self:RequestSharedQuests()
                self:RefreshSharedQuests()
            end
            self:RefreshList()
            self:RefreshDetail()
        end
    end
    self:HoldCalendar()
    for page, count in pairs(self:CountUnread()) do
        GuildHelper.Window:UpdateNavCount(page, count)
    end
    if GuildHelper.Calendar then GuildHelper.Calendar:QueueRefresh() end
    if GuildHelper.GroupEye then GuildHelper.GroupEye:Update() end
end

function Groups:AttachPage(host, page)
    host.OnPageShow = function()
        local mode = self.pageModes[page]
        if not self.content then
            self.mode = mode
            local content = CreateFrame("Frame", nil, host)
            content:SetAllPoints(host)
            self:Build(content)
        elseif self.content:GetParent() ~= host then
            self.content:SetParent(host)
            self.content:ClearAllPoints()
            self.content:SetAllPoints(host)
        end
        if self.mode ~= mode then self:SetMode(mode) end
        self.content.OnPageShow()
    end
    host.OnPageHide = function()
        if self.content and self.content:GetParent() == host then self.content.OnPageHide() end
    end
end

GuildHelper.Window:SetPageBuilder("groups", function(content) Groups:AttachPage(content, "groups") end)
GuildHelper.Window:SetPageBuilder("raids", function(content) Groups:AttachPage(content, "raids") end)
GuildHelper.Window:OnRebuild(function()
    Groups.content = nil
    Groups.watchPanel = nil
end)
GuildHelper.Theme:OnRefresh(function() Groups:Refresh() end)
Groups.events = CreateFrame("Frame")
Groups.events:RegisterEvent("PLAYER_LOGIN")
Groups.events:RegisterEvent("PLAYER_ENTERING_WORLD")
Groups.events:RegisterEvent("PLAYER_GUILD_UPDATE")
Groups.events:RegisterEvent("PLAYER_LOGOUT")
Groups.events:RegisterEvent("GROUP_ROSTER_UPDATE")
Groups.events:RegisterEvent("GUILD_ROSTER_UPDATE")
Groups.events:RegisterEvent("QUEST_LOG_UPDATE")
if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid("ROLE_CHANGED_INFORM") then Groups.events:RegisterEvent("ROLE_CHANGED_INFORM") end
if C_EventUtils == nil or C_EventUtils.IsEventValid == nil or C_EventUtils.IsEventValid("PLAYER_ROLES_ASSIGNED") then Groups.events:RegisterEvent("PLAYER_ROLES_ASSIGNED") end
for _, event in ipairs({"QUEST_TURNED_IN", "QUEST_REMOVED"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then Groups.events:RegisterEvent(event) end
end
Groups.events:SetScript("OnEvent", function(_, event, arg1, reloadingUI)
    if event == "PLAYER_LOGOUT" then
        Groups:TouchOwnWatch()
        Groups:SaveLiveForReload()
        for _, entry in pairs(Groups.live) do
            if Groups:IsOwn(entry) then
                Groups:Close(entry)
            else
                Groups:Withdraw(entry)
            end
        end
    elseif event == "QUEST_LOG_UPDATE" then
        if Groups.scanningQuests then return end
        Groups.questActivities = nil
        Groups:CheckQuestListing()
        if Groups.content and Groups.content:IsVisible() and Groups.mode == "Q" then
            Groups:BroadcastSharedQuests(false)
            Groups:Refresh()
        end
    elseif event == "QUEST_TURNED_IN" or event == "QUEST_REMOVED" then
        Groups.questActivities = nil
        Groups:CheckQuestListing(arg1)
    elseif event == "GUILD_ROSTER_UPDATE" then
        if Groups.content and Groups.content:IsVisible() then
            GuildHelper.Members:ScanIfNeeded()
            Groups:TickWatches(GetTime(), time(), true)
            Groups:Refresh()
        end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" or event == "ROLE_CHANGED_INFORM" then
        Groups.dirty = true
        Groups.rosterReadyAt = GetTime() + 2
    else
        if event == "PLAYER_GUILD_UPDATE" and arg1 and arg1 ~= "player" then return end
        Groups:CheckGuild()
        if event == "PLAYER_ENTERING_WORLD" and not Groups.enteredWorld then
            Groups.enteredWorld = true
            Groups:CheckOwnWatchExpiry()
            if reloadingUI then
                Groups.reloadReadyAt = GetTime() + 2
            else
                GuildHelper:SetConfig("GROUPLIVERELOAD", nil)
            end
        end
        if event == "PLAYER_LOGIN" then
            Groups:RegisterChatRoleIcons()
            C_Timer.After(10, function() Groups:Request() end)
        end
        Groups:Refresh()
    end
end)

Groups.elapsed = 0
Groups.events:SetScript("OnUpdate", function(_, elapsed)
    Groups.elapsed = Groups.elapsed + elapsed
    if Groups.elapsed < 1 then return end
    Groups.elapsed = 0
    Groups:Tick()
end)
