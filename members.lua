local _, GuildHelper = ...
local Theme = GuildHelper.Theme
local Window = GuildHelper.Window
local Members = {}
GuildHelper.Members = Members
Members.ROWHEIGHT = 35
Members.HEADERHEIGHT = 36
Members.DETAILWIDTH = 220
Members.COLUMNMENUROW = 28
Members.TABLETOP = 108
Members.BOTTOM = 21
Members.MENUROWS = 16
Members.CARDASPECT = 88 / 50
Members.NAMEX = 15
Members.MINNAME = 140
Members.NOTEWIDTH = 170
Members.MINNOTE = 70
Members.COLUMNS = {
    {
        key = "level",
        label = "LID_LVL",
        width = 40
    },
    {
        key = "name",
        label = "LID_NAME"
    },
    {
        key = "ilvl",
        label = "LID_ILVL",
        width = 48
    },
    {
        key = "zone",
        label = "LID_ZONE",
        width = 122
    },
    {
        key = "isMain",
        label = "LID_MAINQ",
        width = 50
    },
    {
        key = "mainSpec",
        label = "LID_MAINSPECSHORT",
        width = 72
    },
    {
        key = "secondSpec",
        label = "LID_SECONDSPECSHORT",
        width = 72
    },
    {
        key = "professions",
        label = "LID_PROFESSIONS",
        width = 84
    },
    {
        key = "rank",
        label = "LID_RANK",
        width = 92
    },
    {
        key = "note",
        label = "LID_NOTE",
        note = true
    },
    {
        key = "officerNote",
        label = "LID_OFFICERNOTE",
        note = true
    },
    {
        key = "twitch",
        label = "LID_TWITCH",
        width = 120
    },
    {
        key = "lastOnline",
        label = "LID_LASTSEEN",
        width = 90
    },
    {
        key = "version",
        label = "LID_ADDONVERSION",
        width = 62
    },
}

Members.DEFAULTHIDDEN = {
    version = true
}

if GuildHelper.Layer:IsSupported() then
    tinsert(Members.COLUMNS, 5, {
        key = "layer",
        label = "LID_LAYER",
        width = 62
    })
end

Members.COLUMNX = {}
Members.COLUMNW = {}
Members.COLUMNSHOWN = {}
Members.nameWidth = Members.MINNAME


Members.list = {}
Members.remote = {}
Members.view = {}
Members.rows = {}
Members.offset = 0
Members.numVisible = 0
Members.sortKey = "name"
Members.sortAsc = true
Members.sortKey2 = nil
Members.sortAsc2 = true
Members.filter = {
    text = "",
    class = nil,
    rank = nil,
    onlineOnly = true,
    hideAlts = false,
    ownGuild = false,
}

function Members:RequestRoster()
    if not IsInGuild() then return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

function Members:ShortName(name)
    if name == nil then return "" end

    return (strsplit("-", name))
end

function Members:GetClassColor(member)
    local color = Theme:GetClassColor(member and member.classFile)
    if color then return color.r, color.g, color.b end

    return Theme:GetColor("text")
end

function Members:GetLastOnlineHours(index, online)
    if online then return -1 end
    if GetGuildRosterLastOnline == nil then return nil end
    local years, months, days, hours = GetGuildRosterLastOnline(index)
    if years == nil then return nil end

    return (years or 0) * 8760 + (months or 0) * 730 + (days or 0) * 24 + (hours or 0)
end

function Members:FormatLastOnline(member)
    local hours = member.lastOnline
    if hours == nil then return "–" end
    if hours >= 8760 then return GuildHelper:Trans("LID_YEARSAGO", nil, floor(hours / 8760)) end
    if hours >= 730 then return GuildHelper:Trans("LID_MONTHSAGO", nil, floor(hours / 730)) end
    if hours >= 24 then return GuildHelper:Trans("LID_DAYSAGO", nil, floor(hours / 24)) end
    if hours >= 1 then return GuildHelper:Trans("LID_HOURSAGO", nil, hours) end

    return GuildHelper:Trans("LID_LESSTHANHOUR")
end

function Members:FindMainInNote(member, note, byName)
    if note == nil or note == "" then return nil end
    note = strlower(note)
    for first, last in note:gmatch("()[^%s%p%d]+()") do
        local target = byName[note:sub(first, last - 1)]
        if target and target ~= member then return target end
        if GuildHelper:IsForever() then
            local name = note:sub(first, last - 1)
            local word, nextWord = note:match("^%s+([^%s%p%d]+)()", last)
            while word do
                name = name .. " " .. word
                target = byName[name]
                if target and target ~= member then return target end
                word, nextWord = note:match("^%s+([^%s%p%d]+)()", nextWord)
            end
        end
    end

    return nil
end

function Members:GetData(member, store)
    if member == nil then return nil end
    if member.remote then return member.data end
    store = store or GuildHelper.Sync:GetStore()
    if store == nil then return nil end
    if member.key ~= nil then return store[member.key] end

    return GuildHelper.Sync:GetData(member.short)
end

function Members:GetDeclaredMain(member, byName, byFirstName, store)
    if self:IsSelf(member) and GuildHelper.Specs:IsMain() then return member end
    local data = self:GetData(member, store)
    local main = data and data.main
    if main == nil and byFirstName then
        local firstName = member.key:match("^%S+")
        if firstName and byFirstName[firstName] == member then
            local legacy = store and store[GuildHelper.Sync:GetKey(firstName)] or GuildHelper.Sync:GetData(firstName)
            main = legacy and legacy.main
        end
    end
    if main == nil or main == "" then return nil end
    local key = GuildHelper.Sync:GetKey(main)
    if byFirstName and not key:find("%s") then return byFirstName[key] or nil end

    return byName[key]
end

function Members:GetAccountGroups(byName, store)
    local parent = {}
    local function find(member)
        while parent[member] and parent[member] ~= member do member = parent[member] end

        return member
    end

    store = store or GuildHelper.Sync:GetStore()
    for _, member in ipairs(self.list) do
        local data = self:GetData(member, store)
        local account = data and data.account
        if account then
            for _, name in ipairs(account) do
                local other = byName[GuildHelper.Sync:GetKey(name)]
                if other and other ~= member then
                    parent[member] = parent[member] or member
                    parent[other] = parent[other] or other
                    local a, b = find(member), find(other)
                    if a ~= b then parent[b] = a end
                end
            end
        end
    end

    local groups = {}
    for member in pairs(parent) do
        local root = find(member)
        groups[root] = groups[root] or {}
        tinsert(groups[root], member)
    end

    return groups
end

function Members.SortByKey(a, b)
    return a.key < b.key
end

function Members:LinkAccounts(byName, store)
    for _, group in pairs(self:GetAccountGroups(byName, store)) do
        local main
        for _, member in ipairs(group) do
            if member.declaredMain then main = member end
        end

        if not main then
            for _, member in ipairs(group) do
                if member.main and member.main.main == nil then
                    for _, other in ipairs(group) do
                        if other == member.main then main = other end
                    end
                end
            end
        end

        table.sort(group, self.SortByKey)
        for _, member in ipairs(group) do
            if main then
                member.main = member ~= main and main or nil
            else
                member.accountGroup = group
            end
        end
    end
end

function Members:LinkMains()
    local byName = {}
    local byFirstName
    local store = GuildHelper.Sync:GetStore()
    if GuildHelper:IsForever() then
        byFirstName = {}
        if #self.list == GetNumGuildMembers() then
            for _, member in ipairs(self.list) do
                local firstName = member.key:match("^%S+")
                if firstName then
                    if byFirstName[firstName] == nil then
                        byFirstName[firstName] = member
                    else
                        byFirstName[firstName] = false
                    end
                end
            end
        end
    end
    for _, member in ipairs(self.list) do
        byName[member.key] = member
        member.main = nil
        member.alts = nil
        member.declaredMain = false
        member.accountGroup = nil
    end

    for _, member in ipairs(self.list) do
        local declared = self:GetDeclaredMain(member, byName, byFirstName, store)
        if declared then
            declared.declaredMain = true
            member.main = declared ~= member and declared or nil
        else
            member.main = self:FindMainInNote(member, member.note, byName) or self:FindMainInNote(member, member.officerNote, byName)
        end
    end

    self:LinkAccounts(byName, store)

    for _, member in ipairs(self.list) do
        local main = member.main
        if main and main.main == member then
            member.main = nil
            main.main = nil
        end
    end

    for _, member in ipairs(self.list) do
        local main = member.main
        if main then
            main.alts = main.alts or {}
            tinsert(main.alts, member)
        end
    end

    for _, member in ipairs(self.list) do
        if member.alts then table.sort(member.alts, self.SortByKey) end
    end
end

function Members:GetGuildClubRoster()
    local roster = {}
    if not C_Club or not C_Club.GetGuildClubId or not C_Club.GetClubMembers or not C_Club.GetMemberInfo then return roster end
    local ok, clubID = pcall(C_Club.GetGuildClubId)
    if not ok or not clubID or not GuildHelper:CanAccessValue(clubID) then return roster end
    local loaded, ids = pcall(C_Club.GetClubMembers, clubID)
    if not loaded or not ids or not GuildHelper:CanAccessValue(ids) or type(ids) ~= "table" then return roster end

    for _, id in ipairs(ids) do
        if not GuildHelper:AnySecret(id) or GuildHelper:CanAccessValue(id) then
            local found, info = pcall(C_Club.GetMemberInfo, clubID, id)
            if found and info and (not GuildHelper:AnySecret(info) or GuildHelper:CanAccessValue(info)) then
                local guid, name = info.guid, info.name
                if not GuildHelper:AnySecret(guid, name) then
                    if guid then roster[guid] = info end
                    if type(name) == "string" then roster[name] = info end
                else
                    if guid and GuildHelper:CanAccessValue(guid) then roster[guid] = info end
                    if name and GuildHelper:CanAccessValue(name) and type(name) == "string" then roster[name] = info end
                end
            end
        end
    end
    return roster
end

Members.CLUBROSTERTTL = 60
Members.rosterDirty = true

function Members:GetCachedClubRoster(total)
    local guild = GuildHelper.Sync:GetGuildKey()
    local now = GetTime()
    local cache = self.clubRosterCache
    if cache and cache.guild == guild and cache.total == total and now - cache.time < self.CLUBROSTERTTL and next(cache.roster) then return cache.roster end
    cache = cache or {}
    cache.roster, cache.guild, cache.total, cache.time = self:GetGuildClubRoster(), guild, total, now
    self.clubRosterCache = cache

    return cache.roster
end

function Members:ScanRemote()
    self.remote = GuildHelper.Bridge and GuildHelper.Bridge:GetRemoteMembers() or {}
end

function Members:UpdateSearch()
    for _, member in ipairs(self.list) do
        local mainName = member.main and member.main.short or ""
        member.search = strlower(table.concat({member.short, member.note, member.officerNote, member.zone, member.rank, member.className, mainName}, "\n"))
    end
end

function Members:Scan()
    wipe(self.list)
    self.nameIndex = nil
    self.selfMember = nil
    self.numOnline = 0
    self.rosterDirty = false
    self.mainsDirty = false
    self:ScanRemote()
    local guild = GuildHelper.Sync:GetGuildKey()
    self.scannedGuild = guild
    if not IsInGuild() then
        self.scannedTotal = 0
        return
    end
    local total = GetNumGuildMembers() or 0
    self.scannedTotal = total
    local clubRoster = self:GetCachedClubRoster(total)
    local playerGUID = UnitGUID and UnitGUID("player")
    local ownKey
    if not playerGUID then
        local ownName = GuildHelper.Sync:GetOwnName()
        ownKey = ownName and GuildHelper.Sync:GetKey(ownName)
    end
    for index = 1, total do
        local name, rankName, rankIndex, level, className, zone, note, officerNote, online, status, classFile, _, _, _, _, _, guid = GetGuildRosterInfo(index)
        if name then
            local short = self:ShortName(name)
            local member = {
                name = name,
                short = short,
                key = GuildHelper.Sync:GetKey(short),
                rank = rankName or "",
                rankIndex = rankIndex or 0,
                isGuildLeader = rankIndex == 0,
                level = level or 0,
                className = className or "",
                classFile = classFile,
                zone = zone or "",
                note = note or "",
                officerNote = officerNote or "",
                online = online and true or false,
                status = self:ParseStatus(status),
                guid = guid,
            }

            local clubInfo
            if guid and (not GuildHelper:AnySecret(guid) or GuildHelper:CanAccessValue(guid)) then
                clubInfo = clubRoster[guid] or clubRoster[name]
            else
                clubInfo = clubRoster[name]
                if clubInfo and clubInfo.guid and (not GuildHelper:AnySecret(clubInfo.guid) or GuildHelper:CanAccessValue(clubInfo.guid)) then member.guid = clubInfo.guid end
            end
            if clubInfo and clubInfo.race and (not GuildHelper:AnySecret(clubInfo.race) or GuildHelper:CanAccessValue(clubInfo.race)) then member.guildRaceID = clubInfo.race end
            if playerGUID and member.guid then
                member.isSelf = member.guid == playerGUID
            else
                if ownKey == nil then
                    local ownName = GuildHelper.Sync:GetOwnName()
                    ownKey = ownName and GuildHelper.Sync:GetKey(ownName) or false
                end
                member.isSelf = ownKey and member.key == ownKey or false
            end
            if member.isSelf then self.selfMember = member end
            member.lastOnline = self:GetLastOnlineHours(index, member.online)
            if member.online then self.numOnline = self.numOnline + 1 end
            tinsert(self.list, member)
        end
    end

    self:LinkMains()
    self:UpdateSearch()
end

function Members:ScanIfNeeded()
    local inGuild = IsInGuild()
    local guild = GuildHelper.Sync:GetGuildKey()
    local total = inGuild and (GetNumGuildMembers() or 0) or 0
    local needsScan = self.scannedGuild ~= guild or self.scannedTotal ~= total or (inGuild and total > 0 and #self.list == 0)
    if not needsScan and self.rosterDirty then
        needsScan = self:RosterChanged()
        self.rosterDirty = false
    end
    if needsScan then
        self:Scan()
        return true
    end
    self:ScanRemote()
    if self.mainsDirty then
        self.mainsDirty = false
        self:LinkMains()
        self:UpdateSearch()
    end
    return false
end

function Members:RosterChanged()
    local list = self.list
    if not IsInGuild() then return #list > 0 end
    local count = 0
    for index = 1, GetNumGuildMembers() or 0 do
        local name, _, rankIndex, level, _, zone, note, officerNote, online, status = GetGuildRosterInfo(index)
        if name then
            count = count + 1
            local member = list[count]
            if not member or member.name ~= name or member.rankIndex ~= (rankIndex or 0) or member.level ~= (level or 0) or member.zone ~= (zone or "") or member.note ~= (note or "") or member.officerNote ~= (officerNote or "") or member.online ~= (online and true or false) or member.status ~= self:ParseStatus(status) then return true end
        end
    end

    return count ~= #list
end

function Members:GetItemLevel(member, data)
    if data == nil then data = self:GetData(member) elseif data == false then data = nil end

    return data and data.ilvl
end

function Members:Matches(member)
    local filter = self.filter
    if filter.onlineOnly and not member.online then return false end
    if filter.hideAlts and not member.declaredMain and member.alts == nil then return false end
    if filter.selfFoundOnly and GuildHelper.Hardcore and GuildHelper.Hardcore:IsActive() and not GuildHelper.Hardcore:IsMemberSelfFound(member) then return false end
    if filter.class and member.classFile ~= filter.class then return false end
    if filter.rank and member.rankIndex ~= filter.rank then return false end
    if filter.text ~= "" and not strfind(member.search, filter.text, 1, true) then return false end

    return true
end

function Members:GetTwitchName(member, data)
    if self:IsSelf(member) then return GuildHelper.Specs:GetTwitch() end
    if data == nil then data = self:GetData(member) elseif data == false then data = nil end

    return data and type(data.twitch) == "string" and data.twitch or ""
end

function Members:ForeverSurnameAlias(name)
    if not GuildHelper:IsForever() or type(name) ~= "string" then return end
    local character, suffix = name:match("^([^%-]+)%-(.+)$")
    local surname = character and character:match("%s+(%S+)$")
    if surname and strlower(surname) == strlower(suffix) then
        return strlower(character:gsub("%s", ""))
    end
end

function Members:GetNameIndex()
    local realm = GetRealmName() or ""
    local cached = self.nameIndex
    if cached and cached.realm == realm then return cached end
    local Groups = GuildHelper.Groups
    local keys, aliases, shorts = {}, {}, {}
    for _, member in ipairs(self.list) do
        local memberKey = Groups:Name(member.name)
        if memberKey then
            if keys[memberKey] == nil then keys[memberKey] = member end
            local short = self:ShortName(memberKey)
            local previous = aliases[short]
            if previous == nil then
                aliases[short] = member
            elseif previous ~= member then
                aliases[short] = false
            end
        end
        local baseName = type(member.name) == "string" and strlower(strsplit("-", member.name))
        if baseName and baseName ~= "" then shorts[baseName] = true end
    end
    local index = {keys = keys, aliases = aliases, shorts = shorts, realm = realm}
    self.nameIndex = index
    return index
end

function Members:FindByName(name)
    local key = GuildHelper.Groups:Name(name)
    if not key then return end
    local index = self:GetNameIndex()
    local member = index.keys[key]
    if member then return member end
    local alias = self:ForeverSurnameAlias(name)
    if not alias then return end
    local match = index.aliases[alias]
    if match == false then return nil, true end
    return match
end

function Members:HasCompleteRoster()
    if not IsInGuild() then return false end
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    if total <= 0 then return false end
    self:ScanIfNeeded()
    if self.scannedGuild ~= GuildHelper.Sync:GetGuildKey() then return false end
    if #self.list ~= total then return false end

    return self:GetSelf() ~= nil
end

function Members:IsInGuildByName(name)
    if type(name) ~= "string" or name == "" then return false end
    if GuildHelper.Groups and GuildHelper.Groups:IsSelfName(name) then return true end
    local member, ambiguous = self:FindByName(name)
    if member or ambiguous then return true end
    local index = self:GetNameIndex()
    local baseName = strlower(strsplit("-", name))
    if (GuildHelper:IsForever() or not name:find("-", 1, true) or name:sub(-1) == "-") and index.shorts[baseName] then
        return true
    end

    return false
end

function Members:GetAddonVersion(member, data)
    if self:IsSelf(member) then return GuildHelper:GetVersion() end
    if data == nil then data = self:GetData(member) elseif data == false then data = nil end

    return data and type(data.version) == "string" and data.version or nil
end

function Members:GetVersionNumber(version)
    if type(version) ~= "string" then return -1 end
    local major, minor, patch = version:match("^(%d+)%.?(%d*)%.?(%d*)")
    if not major then return -1 end

    return tonumber(major) * 1e6 + (tonumber(minor) or 0) * 1e3 + (tonumber(patch) or 0)
end

function Members:GetVersionColor(member, version)
    if self:IsSelf(member) then return "text" end
    local own = self:GetVersionNumber(GuildHelper:GetVersion())
    local other = self:GetVersionNumber(version)
    if other > own then return "accent" end
    if other < own then return "muted" end

    return "text"
end

function Members:NameWithTwitch(member, fallback, colored)
    if not member then
        if not fallback then return nil end

        return self:DevTag(nil, fallback) .. fallback
    end
    local twitch = self:GetTwitchName(member)
    local name = colored and self:ClassColorText(member, member.short) or member.short
    return self:StatusName(member, twitch and twitch ~= "" and (name .. " (" .. twitch .. ")") or name)
end

function Members:ClassColorText(member, text)
    if not member or not member.classFile then return text end
    local r, g, b = self:GetClassColor(member)

    return format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, text)
end

function Members:GetSortValue(member, key)
    if key == "twitch" then
        local name = self:GetTwitchName(member)
        return name ~= "" and strlower(name) or "\255"
    end
    if key == "level" then return member.level end
    if key == "rank" then return member.rankIndex end
    if key == "professions" then
        local professions = GuildHelper.Sync:GetPrimaryProfessions(self:GetData(member))
        return professions[1] and professions[1].sortName or "\255"
    end
    if key == "zone" then return member.zone == "" and "\255" or strlower(member.zone) end
    if key == "layer" then return GuildHelper.Layer:GetSortValue(member) end
    if key == "version" then return self:GetVersionNumber(self:GetAddonVersion(member)) end
    if key == "isMain" then return member.declaredMain and 0 or (member.main and 1 or 2) end
    if key == "mainSpec" then return self:GetSpecSortValue(member, 1) end
    if key == "secondSpec" then return self:GetSpecSortValue(member, 2) end
    if key == "ilvl" then return self:GetItemLevel(member) or -1 end
    if key == "lastOnline" then return member.lastOnline or 999999 end
    if key == "note" then return member.note == "" and "\255" or strlower(member.note) end
    if key == "officerNote" then return member.officerNote == "" and "\255" or strlower(member.officerNote) end

    return member.key
end

function Members:IsValidSortKey(key)
    if type(key) ~= "string" then return false end
    for _, column in ipairs(self.COLUMNS) do
        if column.key == key then return true end
    end

    return false
end

function Members:LoadFilter()
    local saved = GuildHelper:GetConfig("MEMBERFILTER", {})
    self.filter.class = saved.class
    self.filter.rank = saved.rank
    self.filter.onlineOnly = saved.onlineOnly ~= false
    self.filter.hideAlts = saved.hideAlts == true
    self.filter.ownGuild = saved.ownGuild == true
    self.filter.selfFoundOnly = saved.selfFoundOnly == true
    self.sortKey = self:IsValidSortKey(saved.sortKey) and saved.sortKey or "name"
    self.sortAsc = saved.sortAsc ~= false
    self.sortKey2 = self:IsValidSortKey(saved.sortKey2) and saved.sortKey2 ~= self.sortKey and saved.sortKey2 or nil
    self.sortAsc2 = saved.sortAsc2 ~= false
end

function Members:SaveFilter()
    GuildHelper:SetConfig("MEMBERFILTER", {
        class = self.filter.class,
        rank = self.filter.rank,
        onlineOnly = self.filter.onlineOnly,
        hideAlts = self.filter.hideAlts,
        ownGuild = self.filter.ownGuild,
        selfFoundOnly = self.filter.selfFoundOnly,
        sortKey = self.sortKey,
        sortAsc = self.sortAsc,
        sortKey2 = self.sortKey2,
        sortAsc2 = self.sortAsc2,
    })
end

function Members:GetAll(ownOnly)
    if ownOnly or #self.remote == 0 then return self.list end
    local all = {}
    for _, member in ipairs(self.list) do tinsert(all, member) end
    for _, member in ipairs(self.remote) do tinsert(all, member) end

    return all
end

function Members:ApplyFilter()
    self:SaveFilter()
    wipe(self.view)
    for _, member in ipairs(self:GetAll(self.filter.ownGuild)) do
        if self:Matches(member) then tinsert(self.view, member) end
    end

    local key = self.sortKey
    local asc = self.sortAsc
    local key2 = self.sortKey2 ~= key and self.sortKey2 or nil
    local asc2 = self.sortAsc2
    local values = self.sortValues or {}
    self.sortValues = values
    wipe(values)
    local values2 = key2 and (self.sortValues2 or {}) or nil
    if values2 then
        self.sortValues2 = values2
        wipe(values2)
    end

    for _, member in ipairs(self.view) do
        values[member] = self:GetSortValue(member, key)
        if values2 then values2[member] = self:GetSortValue(member, key2) end
    end

    table.sort(self.view, function(a, b)
        local va = values[a]
        local vb = values[b]
        if va ~= vb then
            if asc then return va < vb end

            return va > vb
        end

        if values2 then
            local va2 = values2[a]
            local vb2 = values2[b]
            if va2 ~= vb2 then
                if asc2 then return va2 < vb2 end

                return va2 > vb2
            end
        end

        return a.key < b.key
    end)

    self:Update()
end

function Members:Refresh()
    self:ScanIfNeeded()
    self:ApplyFilter()
end

function Members:GetSelected()
    if self.selectedKey == nil then return nil end
    for _, member in ipairs(self:GetAll()) do
        if member.key == self.selectedKey then return member end
    end

    return nil
end

function Members:Select(member)
    self.selectedKey = member and member.key or nil
    self:Update()
end

function Members:CreateNativeButton(parent, height)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetHeight(height)
    button:SetText(" ")
    Theme:FlatNative(button)
    button.text = button:GetFontString()
    button.native = true

    return button
end

function Members:CreatePill(parent, label)
    if Theme:IsNative() then
        local native = self:CreateNativeButton(parent, 24)
        self:SetPillText(native, label)

        return native
    end

    local pill = CreateFrame("Button", nil, parent)
    pill:SetHeight(28)
    pill.fill, pill.border = Theme:Panel(pill, "control", "border", 14)
    pill.text = Theme:Text(pill, 12.5, "text")
    pill.text:SetPoint("CENTER", pill, "CENTER", 0, 0)
    pill:SetScript("OnEnter", function(sel) Members:StylePill(sel) end)
    pill:SetScript("OnLeave", function(sel) Members:StylePill(sel) end)
    self:SetPillText(pill, label)

    return pill
end

function Members:PillLabel(pill)
    return pill.isSelect and pill.Text or pill.text
end

function Members:CreateSelect(parent, label, ownMenu)
    if not Theme:IsNative() or not (DoesTemplateExist and DoesTemplateExist("WowStyle1DropdownTemplate")) then return self:CreatePill(parent, label) end
    local select = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    select.isSelect = true
    if ownMenu then
        select:RegisterForClicks("LeftButtonUp")
        self:SetPillText(select, label)

        return select
    end

    local setScript = select.SetScript
    select.SetScript = function(frame, script, handler)
        if script == "OnClick" then
            frame.menuHandler = handler

            return
        end

        return setScript(frame, script, handler)
    end

    local openMenu = select.OpenMenu
    select.OpenMenu = function(frame)
        frame.menuOpening = true
        openMenu(frame)
        frame.menuOpening = nil
    end

    select:SetupMenu(function(owner, root)
        if not owner.menuOpening or not owner.menuHandler then return end
        Members.selectRoot = root
        local ok, err = pcall(owner.menuHandler, owner)
        Members.selectRoot = nil
        if not ok then geterrorhandler()(err) end
    end)

    self:SetPillText(select, label)

    return select
end

function Members:FillSelectMenu(root, options, current, onSelect)
    local rows = 0
    for _, option in ipairs(options) do
        local label = option.label or ""
        if option.texture then
            local coords = option.texCoords or {0, 1, 0, 1}
            label = format("|T%s:16:16:0:0:64:64:%d:%d:%d:%d|t %s", option.texture, coords[1] * 64, coords[2] * 64, coords[3] * 64, coords[4] * 64, label)
        end

        if option.color then label = format("|cff%02x%02x%02x%s|r", option.color.r * 255, option.color.g * 255, option.color.b * 255, label) end
        if option.header then
            root:CreateTitle(label)
        else
            local value = option.value
            local radio = root:CreateRadio(label, function() return value == current end, function() onSelect(value) end)
            if option.disabled then radio:SetEnabled(false) end
        end

        rows = rows + 1
    end

    if rows > self.MENUROWS and root.SetScrollMode then root:SetScrollMode(self.MENUROWS * 20) end
end

function Members:SetPillText(pill, label)
    if pill.isSelect then
        pill:OverrideText(label or "")
        pill:SetWidth(floor(pill.Text:GetUnboundedStringWidth() + 44))

        return
    end

    pill.text:SetText(label or "")
    pill:SetWidth(floor(pill.text:GetStringWidth() + 32))
end

function Members:SetPillCount(pill, label, count)
    self:SetPillText(pill, label)
    if not pill.countBadge then
        pill.countBadge = Theme:Icon(pill, "circle", 16, "online")
        pill.countBadge:SetDrawLayer("ARTWORK", 1)
        pill.countBadge:SetPoint("RIGHT", pill, "RIGHT", -8, 0)
        pill.countText = Theme:Text(pill, 11, "window")
        pill.countText:SetPoint("CENTER", pill.countBadge, "CENTER")
        self:StylePill(pill)
    end
    local visible = (count or 0) > 0
    pill.countBadge:SetShown(visible)
    pill.countText:SetShown(visible)
    pill.text:ClearAllPoints()
    if not visible then
        pill.text:SetPoint("CENTER", pill, "CENTER", 0, 0)
        return
    end
    pill.countText:SetText(tostring(count))
    local size = max(16, ceil(pill.countText:GetStringWidth()) + 6)
    pill.countBadge:SetSize(size, size)
    pill:SetWidth(pill:GetWidth() + size + 6)
    pill.text:SetPoint("CENTER", pill, "CENTER", -(size + 6) / 2, 0)
end

function Members:StylePill(pill)
    if pill.isSelect then return end
    local active = pill.active
    if pill.countBadge then
        local accent = pill.native or active
        Theme:SetKey(pill.countBadge, accent and "accent" or "border")
        Theme:SetKey(pill.countText, accent and "accentText" or "text")
    end
    if pill.native then
        if active then
            pill:LockHighlight()
        else
            pill:UnlockHighlight()
        end

        return
    end

    Theme:SetKey(pill.fill, active and "pillActive" or (pill:IsMouseOver() and "hover" or "control"))
    Theme:SetKey(pill.border, active and "accent" or "border")
    Theme:SetKey(pill.text, active and "accent" or "text")
end

function Members:SetPillActive(pill, active)
    pill.active = active
    self:StylePill(pill)
end

function Members:GetMenu()
    if self.menu then return self.menu end
    local menu = CreateFrame("Frame", nil, Window.frame)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:Hide()
    menu.ghNoInside = true
    Theme:Panel(menu, "card", "border", 7)
    menu.buttons = {}
    menu.top = 0
    menu:SetScript("OnHide", function(sel)
        if sel.search then
            sel.search:ClearFocus()
            sel.search:SetText("")
        end
    end)
    self.menu = menu

    return menu
end

function Members:GetMenuSearch()
    local menu = self:GetMenu()
    if menu.search then return menu.search end
    local box, search
    local inset = 32
    if Theme:IsNative() then
        search = Theme:FlatNative(CreateFrame("EditBox", nil, menu, "InputBoxTemplate"))
        search:SetPoint("TOPLEFT", menu, "TOPLEFT", 12, -5)
        search:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -9, -5)
        search:SetHeight(24)
        box = search
        inset = 2
    else
        box = CreateFrame("Frame", nil, menu)
        box:SetPoint("TOPLEFT", menu, "TOPLEFT", 5, -5)
        box:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -9, -5)
        box:SetHeight(26)
        box.fill, box.border = Theme:Panel(box, "control", "accent", 7)
        local icon = Theme:Icon(box, "search", 12, "muted")
        icon:SetPoint("LEFT", box, "LEFT", 12, 0)
        search = CreateFrame("EditBox", nil, box)
        search:SetPoint("TOPLEFT", box, "TOPLEFT", 32, 0)
        search:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 0)
        Theme:Track(search, "text", "text", 12.5)
    end

    search.box = box
    search:SetAutoFocus(false)
    search:SetMaxLetters(60)
    search.placeholder = Theme:Text(box, 12.5, "muted")
    search.placeholder:SetPoint("LEFT", box, "LEFT", inset, 0)
    search.placeholder:SetPoint("RIGHT", box, "RIGHT", -8, 0)
    Theme:SetTrans(search.placeholder, "LID_SEARCHPLACEHOLDER")
    search:SetScript("OnEscapePressed", function() menu:Hide() end)
    search:SetScript("OnEnterPressed", function(sel)
        for _, option in ipairs(menu.options) do
            if not option.header and not option.disabled then
                if menu.multi then sel:SetText("") end
                Members:PickMenuValue(option.value)

                return
            end
        end
    end)
    search:SetScript("OnTextChanged", function(sel, user)
        local text = sel:GetText() or ""
        sel.placeholder:SetShown(text == "")
        if user then Members:FilterMenu(text) end
    end)
    menu.search = search

    return search
end

function Members:IsLargeCards()
    return GuildHelper:GetConfig("MENULARGECARDS", false) == true
end

function Members:StyleMenuSizeButton()
    local button = self.menu and self.menu.sizeButton
    if not button then return end
    local active = self:IsLargeCards()
    Theme:SetKey(button.fill, active and "pillActive" or (button:IsMouseOver() and "hover" or "control"))
    Theme:SetKey(button.border, active and "accent" or "border")
    Theme:SetKey(button.icon, active and "accent" or (button:IsMouseOver() and "text" or "muted"))
end

function Members:GetMenuSizeButton()
    local menu = self:GetMenu()
    if menu.sizeButton then return menu.sizeButton end
    local button = CreateFrame("Button", nil, menu)
    button:SetSize(26, 26)
    button:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -9, -5)
    button.fill, button.border = Theme:Panel(button, "control", "border", 7)
    button.icon = Theme:Icon(button, "picture", 16, "muted")
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    button:SetScript("OnEnter", function(sel)
        Members:StyleMenuSizeButton()
        GameTooltip:SetOwner(sel, "ANCHOR_RIGHT")
        GameTooltip:SetText(GuildHelper:Trans("LID_LARGECARDS"))
        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function()
        Members:StyleMenuSizeButton()
        GameTooltip:Hide()
    end)

    button:SetScript("OnClick", function()
        GuildHelper:SetConfig("MENULARGECARDS", not Members:IsLargeCards())
        Members:StyleMenuSizeButton()
        Members:ApplyMenuLayout()
        Members:FilterMenu(menu.search and menu.search:GetText() or "")
        for i, option in ipairs(menu.options) do
            if not option.header and Members:IsMenuSelected(option.value) then
                menu.offset = max(0, min(i - floor(menu.visible / 2), #menu.options - menu.visible))
                break
            end
        end

        Members:RenderMenu()
    end)

    menu.sizeButton = button

    return button
end

function Members:ApplyMenuLayout()
    local menu = self.menu
    local options = menu.allOptions
    local large = options.cards and self:IsLargeCards()
    menu.large = large
    menu.rowHeight = options.cards and 58 or 24
    menu.maxVisible = options.cards and (large and 4 or 7) or self.MENUROWS
    local width = options.cards and (large and 360 or 300) or 140
    local scale = large and 1.2 or 1
    for _, option in ipairs(options) do
        menu.measure:SetText(options.cards and not option.header and (option.name or option.label) or option.label)
        local extra = options.cards and 24 or (option.texture and 126 or 36)
        local badgeExtra = ((option.count or 0) > 0 and menu.multi) and 56 or (((option.count or 0) > 0 or menu.multi) and 30 or 0)
        width = max(width, menu.measure:GetStringWidth() * scale + extra + badgeExtra)
    end

    width = min(width, large and 400 or 420)
    if large then menu.rowHeight = floor((width - 18) * 9 / 21 + 0.5) + 7 end
    menu:SetWidth(width)
end

function Members:GetCardCoords(coords, width, height)
    local left, right, top, bottom = unpack(coords or {0, 1, 0, 1})
    local aspect = width / max(1, height)
    if aspect >= self.CARDASPECT then
        local span = (bottom - top) * self.CARDASPECT / aspect
        local center = (top + bottom) / 2

        return left, right, center - span / 2, center + span / 2
    end

    local span = (right - left) * aspect / self.CARDASPECT
    local center = (left + right) / 2

    return center - span / 2, center + span / 2, top, bottom
end

function Members:SetCardFont(text, size)
    text:SetFont(Theme:GetFont(), size, "")
    text:SetShadowOffset(1, -1)
    text:SetShadowColor(0, 0, 0, 1)
end

function Members:RenderMenuCard(button, option, right)
    local menu = self.menu
    if not button.shade then
        button.shade = button:CreateTexture(nil, "ARTWORK", nil, 1)
        button.shade:SetAllPoints(button.art)
        button.shade:SetColorTexture(0, 0, 0, 0.35)
        button.cardName = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        button.cardName:SetJustifyH("LEFT")
        button.cardName:SetWordWrap(false)
        button.cardInfo = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        button.cardInfo:SetJustifyH("LEFT")
        button.cardInfo:SetWordWrap(false)
    end

    local large = menu.large
    local pad = large and 10 or 8
    button.art:ClearAllPoints()
    button.art:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
    button.art:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    local width = menu:GetWidth() - 18
    local height = menu.rowHeight - 7
    button.art:SetTexCoord(self:GetCardCoords(option.texCoords, width, height))
    button.art:SetDesaturated(option.disabled == true)
    button.shade:SetShown(option.texture ~= nil)
    self:SetCardFont(button.cardName, large and 15 or 12.5)
    self:SetCardFont(button.cardInfo, large and 13 or 11)
    button.cardName:ClearAllPoints()
    button.cardName:SetPoint("TOPLEFT", button, "TOPLEFT", pad, -pad + 2)
    button.cardName:SetPoint("RIGHT", button, "RIGHT", right, 0)
    button.cardInfo:ClearAllPoints()
    button.cardInfo:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", pad, pad - 2)
    button.cardInfo:SetPoint("RIGHT", button, "RIGHT", right, 0)
    button.cardName:SetText(option.name or option.label)
    button.cardInfo:SetText(option.info or "")
    local alpha = option.disabled and 0.55 or 1
    if option.color then
        button.cardName:SetTextColor(option.color.r, option.color.g, option.color.b, alpha)
    else
        button.cardName:SetTextColor(1, 1, 1, alpha)
    end

    button.cardInfo:SetTextColor(0.9, 0.9, 0.9, alpha)
end

function Members:GetMenuToggle()
    local menu = self:GetMenu()
    if menu.toggleRow then return menu.toggleRow end
    local row = CreateFrame("Button", nil, menu)
    row:SetHeight(24)
    row.bg = Theme:Round(row, "hover", 5)
    row.bg:SetShown(false)
    row.check = GuildHelper.Settings:CreateCheck(row)
    row.check:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.check:EnableMouse(false)
    row.text = Theme:Text(row, 12.5, "text")
    row.text:SetPoint("LEFT", row.check, "RIGHT", 8, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row:SetScript("OnEnter", function(sel) sel.bg:SetShown(true) end)
    row:SetScript("OnLeave", function(sel) sel.bg:SetShown(false) end)
    row:SetScript("OnClick", function()
        local toggle = menu.toggle
        if not toggle then return end
        toggle.checked = not toggle.checked
        if toggle.onToggle then toggle.onToggle(toggle.checked) end
        row.check:SetChecked(toggle.checked)
        Members:FilterMenu(menu.search and menu.search:GetText() or "")
    end)
    menu.toggleRow = row

    return row
end

function Members:SwallowKeys()
    local sink = self.keySink
    if not sink then
        sink = CreateFrame("EditBox", nil, Window.frame)
        sink:SetSize(1, 1)
        sink:SetPoint("TOPLEFT")
        sink:SetAlpha(0)
        sink:SetAutoFocus(false)
        sink:EnableMouse(false)
        sink:SetScript("OnTextChanged", function(sel)
            if sel:GetText() ~= "" then sel:SetText("") end
            sel.releaseAt = GetTime() + 0.6
        end)
        sink:SetScript("OnEscapePressed", sink.ClearFocus)
        sink:SetScript("OnEnterPressed", sink.ClearFocus)
        sink:SetScript("OnEditFocusLost", function(sel) sel:SetScript("OnUpdate", nil) end)
        self.keySink = sink
    end
    sink.releaseAt = GetTime() + 0.6
    sink:Show()
    sink:SetFocus()
    sink:SetScript("OnUpdate", function(sel)
        if GetTime() >= sel.releaseAt then sel:ClearFocus() end
    end)
end

function Members:FilterMenu(text)
    local menu = self.menu
    local terms = {}
    for word in strlower(text or ""):gmatch("%S+") do
        tinsert(terms, word)
    end

    local filtered, header, matches = {cards = menu.allOptions.cards}, nil, {}
    local toggle = menu.toggle
    for _, option in ipairs(menu.allOptions) do
        if option.header then
            header = option
        else
            local label = strlower(option.label or "")
            local found = not toggle or not toggle.checked or self:IsMenuSelected(option.value) or toggle.test(option)
            for _, term in ipairs(terms) do
                if not label:find(term, 1, true) then
                    found = false
                    break
                end
            end
            if found then
                if header then
                    tinsert(filtered, header)
                    header = nil
                end
                tinsert(filtered, option)
                if not option.disabled then tinsert(matches, option) end
            end
        end
    end

    if #terms > 0 and #matches == 1 and not menu.multi then
        menu:Hide()
        self:SwallowKeys()
        menu.onSelect(matches[1].value)

        return
    end

    menu.options = filtered
    menu.offset = 0
    menu.visible = min(#filtered, menu.maxVisible)
    menu:SetHeight(menu.top + max(1, menu.visible) * menu.rowHeight + 10)
    self:RenderMenu()
end

function Members:IsMenuSelected(value)
    local menu = self.menu
    if menu.multi then return menu.current[value] == true end

    return value == menu.current
end

function Members:PickMenuValue(value)
    local menu = self.menu
    if not menu.multi then
        menu:Hide()
        menu.onSelect(value)

        return
    end

    local options, current = menu.onSelect(value)
    if type(options) == "table" then menu.allOptions = options end
    if type(current) == "table" then menu.current = current end
    local offset = menu.offset
    self:FilterMenu(menu.search and menu.search:GetText() or "")
    menu.offset = max(0, min(offset, #menu.options - menu.visible))
    self:RenderMenu()
end

function Members:OpenMenu(anchor, options, current, onSelect, atCursor, searchable, toggle)
    local root = self.selectRoot
    if root then
        self.selectRoot = nil
        self:FillSelectMenu(root, options, current, onSelect)

        return
    end

    local menu = self:GetMenu()
    if menu:IsShown() and menu.anchor == anchor then
        menu:Hide()

        return
    end

    menu.anchor = anchor
    menu.options = options
    menu.allOptions = options
    menu.multi = type(current) == "table"
    menu.current = current
    menu.onSelect = onSelect
    menu.toggle = toggle
    menu.top = (searchable and 32 or 0) + (toggle and 28 or 0)
    if not menu.measure then
        menu.measure = Theme:Text(menu, 12.5)
        menu.measure:Hide()
        menu.thumb = menu:CreateTexture(nil, "OVERLAY")
        menu.thumb:SetWidth(3)
        menu.thumbDrag = CreateFrame("Button", nil, menu)
        menu.thumbDrag:SetAllPoints(menu.thumb)
        menu.thumbDrag:SetFrameLevel(menu:GetFrameLevel() + 5)
        Theme:BindScrollDrag(menu.thumbDrag, function()
            return menu.offset, #menu.options - menu.visible, menu.visible * menu.rowHeight - menu.thumb:GetHeight()
        end, function(offset)
            offset = floor(offset + 0.5)
            if offset == menu.offset then return end
            menu.offset = offset
            self:RenderMenu()
        end)
        menu:EnableMouseWheel(true)
        menu:SetScript("OnMouseWheel", function(sel, delta)
            local offset = max(0, min(sel.offset - delta * 3, #sel.options - sel.visible))
            if offset ~= sel.offset then
                sel.offset = offset
                Members:RenderMenu()
            end
        end)
    end

    self:ApplyMenuLayout()
    menu.visible = min(#options, menu.maxVisible)
    menu.offset = 0
    for i, option in ipairs(options) do
        if not option.header and self:IsMenuSelected(option.value) and menu.offset == 0 then menu.offset = max(0, min(i - floor(menu.visible / 2), #options - menu.visible)) end
    end

    menu:SetHeight(menu.top + menu.visible * menu.rowHeight + 10)
    local sizable = searchable == true and options.cards == true
    if menu.search or searchable then
        local search = self:GetMenuSearch()
        search.box:SetShown(searchable == true)
        search.box:SetPoint("TOPRIGHT", menu, "TOPRIGHT", sizable and -39 or -9, -5)
        search:SetText("")
        search.placeholder:Show()
    end
    if menu.sizeButton or sizable then
        self:GetMenuSizeButton():SetShown(sizable)
        self:StyleMenuSizeButton()
    end
    if menu.toggleRow or toggle then
        local row = self:GetMenuToggle()
        row:SetShown(toggle ~= nil)
        if toggle then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", menu, "TOPLEFT", 5, -5 - (searchable and 32 or 0))
            row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -9, -5 - (searchable and 32 or 0))
            row.text:SetText(toggle.label)
            row.check:SetChecked(toggle.checked == true)
        end
    end
    menu:ClearAllPoints()
    if atCursor then
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
        menu:SetScript("OnUpdate", function(frame)
            if not frame:IsMouseOver() and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
                frame:Hide()
            end
        end)
    else
        menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
        menu:SetScript("OnUpdate", nil)
    end
    if toggle then
        self:FilterMenu("")
        for i, option in ipairs(menu.options) do
            if not option.header and self:IsMenuSelected(option.value) and menu.offset == 0 then menu.offset = max(0, min(i - floor(menu.visible / 2), #menu.options - menu.visible)) end
        end
    end
    self:RenderMenu()
    if anchor and anchor.GetFrameLevel and menu.SetFrameLevel then
        menu:SetFrameLevel(max(menu:GetFrameLevel(), anchor:GetFrameLevel() + 10))
    end
    menu:Show()
    if searchable then menu.search:SetFocus() end
end

function Members:RenderMenu()
    local menu = self.menu
    for i = 1, menu.visible do
        local option = menu.options[menu.offset + i]
        local button = menu.buttons[i]
        if button == nil then
            button = CreateFrame("Button", nil, menu)
            button.bg = Theme:Round(button, "hover", 5)
            button.art = button:CreateTexture(nil, "ARTWORK")
            button.art:SetPoint("LEFT", button, "LEFT", 4, 0)
            button.art:SetSize(88, 50)
            button.text = Theme:Text(button, 12.5)
            button.text:SetPoint("LEFT", button, "LEFT", 10, 0)
            button.text:SetPoint("RIGHT", button, "RIGHT", -4, 0)
            button.text:SetJustifyH("LEFT")
            button.text:SetWordWrap(false)
            button:SetScript("OnEnter", function(sel)
                if sel.header then return end
                if sel.card and not sel.selected then Theme:SetKey(sel.bg, "muted") end
                sel.bg:SetShown(true)
                if sel.tooltip then
                    GameTooltip:SetOwner(sel, "ANCHOR_RIGHT")
                    if type(sel.tooltip) == "function" then
                        sel.tooltip(GameTooltip)
                    else
                        GameTooltip:SetText(sel.tooltip, 1, 1, 1, 1, true)
                    end
                    GameTooltip:Show()
                end
            end)
            button:SetScript("OnLeave", function(sel)
                if sel.card and not sel.selected then Theme:SetKey(sel.bg, "border") end
                sel.bg:SetShown(sel.selected or sel.card)
                if sel.tooltip then GameTooltip:Hide() end
            end)
            button:SetScript("OnClick", function(sel)
                if sel.header then return end
                Members:PickMenuValue(sel.value)
            end)
            button.box = GuildHelper.Settings:CreateCheck(button)
            button.box:SetPoint("RIGHT", button, "RIGHT", -8, 0)
            button.box:EnableMouse(false)

            menu.buttons[i] = button
        end

        local y = -5 - menu.top - (i - 1) * menu.rowHeight
        button:SetHeight(menu.rowHeight - (menu.options.cards and 3 or 0))
        button:SetPoint("TOPLEFT", menu, "TOPLEFT", 5, y)
        button:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -9, y)
        button.card = menu.options.cards == true and not option.header
        button.art:SetTexture(option.texture)
        button.art:SetShown(option.texture ~= nil)
        if not button.card then
            button.art:ClearAllPoints()
            button.art:SetPoint("LEFT", button, "LEFT", 4, 0)
            button.art:SetSize(88, 50)
            button.art:SetTexCoord(unpack(option.texCoords or {0, 1, 0, 1}))
            button.art:SetDesaturated(false)
        end
        if button.shade then
            button.shade:SetShown(false)
            button.cardName:SetShown(button.card)
            button.cardInfo:SetShown(button.card)
        end
        button.text:SetShown(not button.card)
        button.text:SetWordWrap(menu.options.cards == true)
        button.text:SetMaxLines(menu.options.cards and 2 or 1)
        button.text:SetPoint("LEFT", button, "LEFT", option.texture and 100 or 10, 0)
        button.header = option.header == true
        button.tooltip = not button.header and option.tooltip or nil
        button:SetEnabled(not option.disabled)
        button.value = option.value
        button.text:SetText(option.label)
        local checkable = menu.multi and not button.header
        local counted = (option.count or 0) > 0
        if counted and not button.countBadge then
            button.countBadge = Theme:Icon(button, "circle", 18, "online")
            button.countBadge:SetDrawLayer("ARTWORK", 3)
            button.countText = Theme:Text(button, 11, "window")
            button.countText:SetPoint("CENTER", button.countBadge, "CENTER")
        end
        if button.countBadge then
            button.countBadge:SetShown(counted)
            button.countText:SetShown(counted)
            if counted then
                button.countText:SetText(tostring(option.count))
                button.countBadge:SetSize(max(18, ceil(button.countText:GetStringWidth()) + 8), 18)
                button.countBadge:ClearAllPoints()
                if checkable then
                    button.countBadge:SetPoint("RIGHT", button.box, "LEFT", -6, 0)
                else
                    button.countBadge:SetPoint("RIGHT", button, "RIGHT", -6, 0)
                end
            end
        end
        button.box:SetShown(checkable)
        button.box:SetChecked(checkable and self:IsMenuSelected(option.value))
        local rightInset = (counted and checkable) and -58 or ((counted or checkable) and -32 or -4)
        button.text:SetPoint("RIGHT", button, "RIGHT", rightInset, 0)
        if button.card then
            self:RenderMenuCard(button, option, (counted and checkable) and -58 or ((counted or checkable) and -32 or -8))
        end
        if option.color then
            button.text:SetTextColor(option.color.r, option.color.g, option.color.b)
        else
            button.text:SetTextColor(Theme:GetColor((button.header or option.disabled) and "muted" or "text"))
        end

        button.selected = not button.header and self:IsMenuSelected(option.value)
        if button.card then
            Theme:SetKey(button.bg, button.selected and "accent" or (button:IsMouseOver() and not option.disabled and "muted" or "border"))
        else
            Theme:SetKey(button.bg, button.selected and "pillActive" or "hover")
        end
        button.bg:SetShown(button.selected or button.card)
        button:Show()
        if button:IsMouseOver() then
            if button.tooltip then
                GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                if type(button.tooltip) == "function" then
                    button.tooltip(GameTooltip)
                else
                    GameTooltip:SetText(button.tooltip, 1, 1, 1, 1, true)
                end
                GameTooltip:Show()
            elseif GameTooltip.IsOwned and GameTooltip:IsOwned(button) then
                GameTooltip:Hide()
            end
        end
    end

    for i = menu.visible + 1, #menu.buttons do
        menu.buttons[i]:Hide()
    end

    local total = #menu.options
    menu.thumb:SetShown(total > menu.visible)
    menu.thumbDrag:SetShown(total > menu.visible)
    if total > menu.visible then
        local track = menu.visible * menu.rowHeight
        local size = max(16, track * menu.visible / total)
        menu.thumb:SetColorTexture(Theme:GetColor("muted"))
        menu.thumb:SetHeight(size)
        menu.thumb:ClearAllPoints()
        menu.thumb:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, -5 - menu.top - (track - size) * menu.offset / (total - menu.visible))
    end
end

function Members:GetColumnConfig()
    local config = GuildHelper:GetConfig("MEMBERCOLUMNS", {})
    if type(config.order) ~= "table" then config.order = {} end
    if type(config.hidden) ~= "table" then config.hidden = {} end

    return config
end

function Members:GetOrderedColumns()
    local byKey, list, seen = {}, {}, {}
    for _, column in ipairs(self.COLUMNS) do
        byKey[column.key] = column
    end

    for _, key in ipairs(self:GetColumnConfig().order) do
        if byKey[key] and not seen[key] then
            seen[key] = true
            tinsert(list, byKey[key])
        end
    end

    if #list > 0 and not seen.name then
        seen.name = true
        tinsert(list, 1, byKey.name)
    end

    for _, column in ipairs(self.COLUMNS) do
        if not seen[column.key] and column.key ~= "professions" then
            seen[column.key] = true
            tinsert(list, column)
        end
    end

    local ordered, specsAdded = {}, false
    for _, column in ipairs(list) do
        if column.key == "rank" and not seen.professions then tinsert(ordered, byKey.professions) end
        if column.key == "mainSpec" or column.key == "secondSpec" then
            if not specsAdded then
                tinsert(ordered, byKey.mainSpec)
                tinsert(ordered, byKey.secondSpec)
                specsAdded = true
            end
        else
            tinsert(ordered, column)
        end
    end

    return ordered
end

function Members:GetColumnGroups()
    local groups = {}
    for _, column in ipairs(self:GetOrderedColumns()) do
        if column.key ~= "secondSpec" then tinsert(groups, column) end
    end

    return groups
end

function Members:IsColumnEnabled(key)
    if key == "name" then return true end
    if key == "ilvl" then return self:ShowItemLevel() end

    local hidden = self:GetColumnConfig().hidden
    if key == "mainSpec" or key == "secondSpec" then return not (hidden.mainSpec and hidden.secondSpec) end
    local value = hidden[key]
    if value == nil then value = self.DEFAULTHIDDEN[key] == true end

    return not value
end

function Members:ToggleColumn(key)
    if key == "name" then return end
    if key == "ilvl" then
        GuildHelper:SetConfig("SHOWILVL", not self:ShowItemLevel())
    else
        local config = self:GetColumnConfig()
        if key == "mainSpec" or key == "secondSpec" then
            local hidden = self:IsColumnEnabled(key) or nil
            config.hidden.mainSpec = hidden
            config.hidden.secondSpec = hidden
        else
            local hide = self:IsColumnEnabled(key)
            if hide == (self.DEFAULTHIDDEN[key] == true) then hide = nil end
            config.hidden[key] = hide
        end
    end

    self:ColumnsChanged()
end

function Members:MoveColumn(key, direction)
    if key == "secondSpec" then key = "mainSpec" end
    local order = {}
    for _, column in ipairs(self:GetColumnGroups()) do
        tinsert(order, column.key)
    end

    for index, other in ipairs(order) do
        local target = index + direction
        if other == key and order[target] then
            order[index], order[target] = order[target], order[index]
            break
        end
    end

    local expanded = {}
    for _, columnKey in ipairs(order) do
        tinsert(expanded, columnKey)
        if columnKey == "mainSpec" then tinsert(expanded, "secondSpec") end
    end

    self:GetColumnConfig().order = expanded
    self:ColumnsChanged()
end

function Members:ColumnsChanged()
    self.columnsVersion = (self.columnsVersion or 0) + 1
    self.layoutSig = nil
    self:RenderColumnMenu()
    self:Update()
end

function Members:CreateArrowButton(parent, icon, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(22, 22)
    button.icon = Theme:Icon(button, icon, 12, "muted")
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    button:SetScript("OnEnter", function(sel) if sel:IsEnabled() then Theme:SetKey(sel.icon, "text") end end)
    button:SetScript("OnLeave", function(sel) Theme:SetKey(sel.icon, "muted") end)
    button:SetScript("OnClick", onClick)

    return button
end

function Members:CreateColumnRow(menu, index)
    local row = CreateFrame("Button", nil, menu)
    row:SetHeight(self.COLUMNMENUROW)
    row:SetPoint("TOPLEFT", menu, "TOPLEFT", 5, -5 - (index - 1) * self.COLUMNMENUROW)
    row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -5, -5 - (index - 1) * self.COLUMNMENUROW)
    row.bg = Theme:Round(row, "hover", 5)
    row.bg:SetShown(false)
    row.check = GuildHelper.Settings:CreateCheck(row)
    row.check:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.down = self:CreateArrowButton(row, "arrowdown", function() Members:MoveColumn(row.key, 1) end)
    row.down:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.up = self:CreateArrowButton(row, "arrowup", function() Members:MoveColumn(row.key, -1) end)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
    row.text = Theme:Text(row, 12.5, "text")
    row.text:SetPoint("LEFT", row, "LEFT", 36, 0)
    row.text:SetPoint("RIGHT", row.up, "LEFT", -6, 0)
    for _, frame in ipairs({row, row.check}) do
        frame:SetScript("OnClick", function() Members:ToggleColumn(row.key) end)
    end

    row:SetScript("OnEnter", function(sel) sel.bg:SetShown(sel.key ~= "name") end)
    row:SetScript("OnLeave", function(sel) sel.bg:SetShown(false) end)

    return row
end

function Members:RenderColumnMenu()
    local menu = self.columnMenu
    if not menu or not menu:IsShown() then return end
    local columns = self:GetColumnGroups()
    for index, column in ipairs(columns) do
        local row = menu.rows[index] or self:CreateColumnRow(menu, index)
        menu.rows[index] = row
        local locked = column.key == "name"
        row.key = column.key
        local label = GuildHelper:Trans(column.label)
        if column.key == "mainSpec" then label = label .. " + " .. GuildHelper:Trans("LID_SECONDSPECSHORT") end
        row.text:SetText(label)
        row.check:SetChecked(self:IsColumnEnabled(column.key))
        row.check:SetEnabled(not locked)
        row.check:SetAlpha(locked and 0.45 or 1)
        row.up:SetEnabled(index > 1)
        row.down:SetEnabled(index < #columns)
        row.up:SetAlpha(index > 1 and 1 or 0.3)
        row.down:SetAlpha(index < #columns and 1 or 0.3)
        row:Show()
    end

    for index = #columns + 1, #menu.rows do
        menu.rows[index]:Hide()
    end

    menu:SetHeight(#columns * self.COLUMNMENUROW + 10)
end

function Members:ToggleColumnMenu(anchor)
    if self.menu then self.menu:Hide() end
    local menu = self.columnMenu
    if not menu then
        menu = CreateFrame("Frame", nil, Window.frame)
        menu:SetFrameStrata("DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        menu:SetWidth(230)
        menu:Hide()
        menu.ghNoInside = true
        menu.rows = {}
        Theme:Panel(menu, "card", "border", 7)
        self.columnMenu = menu
    end

    if menu:IsShown() then
        menu:Hide()
        self:SetPillActive(anchor, false)

        return
    end

    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
    menu:SetScript("OnHide", function() if Members.columnsPill then Members:SetPillActive(Members.columnsPill, false) end end)
    menu:Show()
    self:SetPillActive(anchor, true)
    self:RenderColumnMenu()
end

function Members:GetClassOptions()
    local options = {
        {
            label = GuildHelper:Trans("LID_ALLCLASSES")
        }
    }

    local seen = {}
    local classes = {}
    for _, member in ipairs(self.list) do
        if member.classFile and not seen[member.classFile] then
            seen[member.classFile] = true
            tinsert(classes, member)
        end
    end

    table.sort(classes, function(a, b) return a.className < b.className end)
    for _, member in ipairs(classes) do
        tinsert(options, {
            label = member.className,
            value = member.classFile,
            color = Theme:GetClassColor(member.classFile)
        })
    end

    return options
end

function Members:GetRankOptions()
    local options = {
        {
            label = GuildHelper:Trans("LID_ALLRANKS")
        }
    }

    local ranks = {}
    local indices = {}
    for _, member in ipairs(self.list) do
        if ranks[member.rankIndex] == nil then
            ranks[member.rankIndex] = member.rank
            tinsert(indices, member.rankIndex)
        end
    end

    table.sort(indices)
    for _, index in ipairs(indices) do
        tinsert(options, {
            label = ranks[index],
            value = index
        })
    end

    return options
end

function Members:GetOptionLabel(options, value)
    for _, option in ipairs(options) do
        if option.value == value then return option.label end
    end

    return options[1].label
end

function Members:CreateHeaderArea(content)
    local title = Window:CreatePageTitle(content, "LID_MEMBERS")
    self.count = Theme:Text(content, 13, "muted")
    self.count:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 10, 1)
    local box, search
    local inset = 32
    if Theme:IsNative() then
        search = Theme:FlatNative(CreateFrame("EditBox", nil, content, "InputBoxTemplate"))
        search:SetSize(190, 24)
        search:SetPoint("TOPRIGHT", content, "TOPRIGHT", -Window.MARGIN - 42, -27)
        box = search
        inset = 2
    else
        box = CreateFrame("Frame", nil, content)
        box:SetSize(200, 31)
        box:SetPoint("TOPRIGHT", content, "TOPRIGHT", -Window.MARGIN - 42, -24)
        box.fill, box.border = Theme:Panel(box, "control", "border", 7)
        local icon = Theme:Icon(box, "search", 12, "muted")
        icon:SetPoint("LEFT", box, "LEFT", 12, 0)
        search = CreateFrame("EditBox", nil, box)
        search:SetPoint("TOPLEFT", box, "TOPLEFT", 32, 0)
        search:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 0)
        Theme:Track(search, "text", "text", 12.5)
    end

    search:SetAutoFocus(false)
    search:SetMaxLetters(60)
    search.placeholder = Theme:Text(box, 12.5, "muted")
    search.placeholder:SetPoint("LEFT", box, "LEFT", inset, 0)
    search.placeholder:SetPoint("RIGHT", box, "RIGHT", -8, 0)
    Theme:SetTrans(search.placeholder, "LID_SEARCH")
    search:SetScript("OnEscapePressed", search.ClearFocus)
    search:SetScript("OnEnterPressed", search.ClearFocus)
    search:SetScript("OnEditFocusGained", function() if box.border then Theme:SetKey(box.border, "accent") end end)
    search:SetScript("OnEditFocusLost", function() if box.border then Theme:SetKey(box.border, "border") end end)
    search:SetScript("OnTextChanged", function(sel)
        local text = sel:GetText() or ""
        sel.placeholder:SetShown(text == "")
        Members.filter.text = strlower(strtrim(text))
        Members.offset = 0
        Members:ApplyFilter()
    end)

    self.searchBox = box
    self.addPill = self:CreatePill(content)
    self.addPill:SetPoint("RIGHT", box, "LEFT", -10, 0)
    self.addPill:HookScript("OnEnter", function(sel) Window:ShowGuildOverlay(sel, "LID_ADDMEMBERTIP") end)
    self.addPill:SetScript("OnClick", function()
        if UIErrorsFrame then UIErrorsFrame:AddMessage(GuildHelper:Trans(InCombatLockdown() and "LID_NOTINCOMBAT" or "LID_ADDMEMBERTIP"), 1, 0.1, 0.1) end
    end)
end

function Members:CanInvite()
    return IsInGuild() and CanGuildInvite ~= nil and CanGuildInvite() and true or false
end

function Members:CreateFilters(content)
    local filters = CreateFrame("Frame", nil, content)
    filters:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -68)
    filters:SetSize(760, 28)
    self.filters = filters
    self.classPill = self:CreateSelect(filters)
    self.classPill:SetPoint("LEFT", filters, "LEFT", 0, 0)
    self.classPill:SetScript("OnClick", function(sel)
        Members:OpenMenu(sel, Members:GetClassOptions(), Members.filter.class, function(value)
            Members.filter.class = value
            Members.offset = 0
            Members:ApplyFilter()
        end)
    end)

    self.rankPill = self:CreateSelect(filters)
    self.rankPill:SetPoint("LEFT", self.classPill, "RIGHT", 8, 0)
    self.rankPill:SetScript("OnClick", function(sel)
        Members:OpenMenu(sel, Members:GetRankOptions(), Members.filter.rank, function(value)
            Members.filter.rank = value
            Members.offset = 0
            Members:ApplyFilter()
        end)
    end)

    self.onlinePill = self:CreatePill(filters)
    self.onlinePill:SetPoint("LEFT", self.rankPill, "RIGHT", 8, 0)
    self.onlinePill:SetScript("OnClick", function()
        Members.filter.onlineOnly = not Members.filter.onlineOnly
        Members.offset = 0
        Members:ApplyFilter()
    end)

    self.altsPill = self:CreatePill(filters)
    self.altsPill:SetPoint("LEFT", self.onlinePill, "RIGHT", 8, 0)
    self.altsPill:SetScript("OnClick", function()
        Members.filter.hideAlts = not Members.filter.hideAlts
        Members.offset = 0
        Members:ApplyFilter()
    end)

    self.guildPill = self:CreatePill(filters)
    self.guildPill:SetPoint("LEFT", self.altsPill, "RIGHT", 8, 0)
    self.guildPill:SetScript("OnClick", function()
        Members.filter.ownGuild = not Members.filter.ownGuild
        Members.offset = 0
        Members:ApplyFilter()
    end)

    self.sfPill = self:CreatePill(filters)
    self.sfPill:SetPoint("LEFT", self.guildPill, "RIGHT", 8, 0)
    self.sfPill:SetScript("OnClick", function()
        Members.filter.selfFoundOnly = not Members.filter.selfFoundOnly
        Members.offset = 0
        Members:ApplyFilter()
    end)

    self.columnsPill = self:CreateSelect(content, nil, true)
    self.columnsPill:SetPoint("RIGHT", content, "TOPRIGHT", -Window.MARGIN - self.DETAILWIDTH - 12, -82)
    self.columnsPill:SetScript("OnClick", function(sel) Members:ToggleColumnMenu(sel) end)
end

function Members:UpdateFilters()
    self:SetPillText(self.classPill, self:GetOptionLabel(self:GetClassOptions(), self.filter.class))
    self:SetPillText(self.rankPill, self:GetOptionLabel(self:GetRankOptions(), self.filter.rank))
    self:SetPillText(self.onlinePill, GuildHelper:Trans("LID_ONLINEONLY"))
    self:SetPillText(self.altsPill, GuildHelper:Trans("LID_HIDEALTS"))
    self:SetPillActive(self.classPill, self.filter.class ~= nil)
    self:SetPillActive(self.rankPill, self.filter.rank ~= nil)
    self:SetPillActive(self.onlinePill, self.filter.onlineOnly)
    self:SetPillActive(self.altsPill, self.filter.hideAlts)
    self:SetPillText(self.guildPill, GuildHelper:Trans("LID_OWNGUILDONLY"))
    self:SetPillActive(self.guildPill, self.filter.ownGuild)
    if self.sfPill then
        local hc = GuildHelper.Hardcore
        local showSF = hc ~= nil and hc:IsActive()
        self.sfPill:SetShown(showSF)
        if showSF then
            self:SetPillText(self.sfPill, hc:SelfFoundIconString(13) .. " " .. GuildHelper:Trans("LID_HCSELFFOUND"))
            self:SetPillActive(self.sfPill, self.filter.selfFoundOnly == true)
        end
    end
    self:SetPillText(self.columnsPill, GuildHelper:Trans("LID_COLUMNS"))
    self:SetPillText(self.addPill, "+ " .. GuildHelper:Trans("LID_ADDMEMBER"))
    self:SetPillActive(self.columnsPill, self.columnMenu ~= nil and self.columnMenu:IsShown())
    local hasSecond = self.sortKey2 ~= nil and self.sortKey2 ~= self.sortKey
    for _, header in ipairs(self.headers) do
        local key = header.column.key
        local primary = key == self.sortKey
        local secondary = hasSecond and key == self.sortKey2
        local colorKey = primary and "accent" or (secondary and "text" or "muted")
        Theme:SetKey(header.text, colorKey)
        header.text:SetText(strupper(GuildHelper:Trans(header.column.label)))
        if header.arrow then
            if primary or secondary then
                local asc
                if primary then
                    asc = self.sortAsc
                else
                    asc = self.sortAsc2
                end

                header.arrow:SetTexture(Theme.MEDIA .. (asc and "arrowup" or "arrowdown"))
                Theme:SetKey(header.arrow, colorKey)
                header.arrow:Show()
            else
                header.arrow:Hide()
            end
        end

        if header.order then
            if hasSecond and (primary or secondary) then
                Theme:SetKey(header.order, colorKey)
                header.order:SetText(primary and "1" or "2")
                header.order:Show()
            else
                header.order:Hide()
            end
        end
    end
end

function Members:UpdateRowBackground(row)
    local member = row.member
    if member and member.key == self.selectedKey then
        Theme:SetKey(row.bg, "rowSelected")
        row.bg:Show()
    elseif member and row:IsMouseOver() then
        Theme:SetKey(row.bg, "rowHover")
        row.bg:Show()
    else
        row.bg:Hide()
    end
end

function Members:ShowTooltip(row)
    local member = row.member
    if member == nil then return end
    local layer = GuildHelper.Layer:GetTooltipLine(member)
    local r, g, b = self:GetClassColor(member)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    local hc = GuildHelper.Hardcore
    local sfIcon = hc and hc:IsActive() and hc:SelfFoundTag(member, false, 14) or ""
    GameTooltip:AddLine(sfIcon .. self:StatusName(member), r, g, b)
    if hc and hc:IsActive() and hc:IsMemberSelfFound(member) then
        GameTooltip:AddLine(hc:SelfFoundIconString(14) .. " " .. GuildHelper:Trans("LID_HCSELFFOUND"), 0.4, 0.8, 1)
    end
    if member.level then GameTooltip:AddDoubleLine(LEVEL, member.level, 0.7, 0.7, 0.7, 1, 1, 1) end
    if member.className and member.className ~= "" then GameTooltip:AddDoubleLine(CLASS, member.className, 0.7, 0.7, 0.7, r, g, b) end
    if member.rank and member.rank ~= "" then GameTooltip:AddDoubleLine(GuildHelper:Trans("LID_RANK"), member.rank, 0.7, 0.7, 0.7, 1, 1, 1) end
    local twitch = self:GetTwitchName(member)
    if twitch and twitch ~= "" then GameTooltip:AddDoubleLine(GuildHelper:Trans("LID_TWITCH"), twitch, 0.7, 0.7, 0.7, 1, 1, 1) end
    local professionIcons = {}
    for _, profession in ipairs(GuildHelper.Sync:GetPrimaryProfessions(self:GetData(member))) do
        tinsert(professionIcons, GuildHelper.Specs:GetIconString(profession.icon, nil, 16))
    end
    if #professionIcons > 0 then GameTooltip:AddDoubleLine(GuildHelper:Trans("LID_PROFESSIONS"), table.concat(professionIcons, " "), 0.7, 0.7, 0.7, 1, 1, 1) end
    if layer then GameTooltip:AddDoubleLine(GuildHelper:Trans("LID_LAYER"), layer, 0.7, 0.7, 0.7, 1, 1, 1) end
    if member.note ~= "" then GameTooltip:AddDoubleLine(GuildHelper:Trans("LID_NOTE"), member.note, 0.7, 0.7, 0.7, 1, 1, 1) end
    if member.officerNote ~= "" then GameTooltip:AddDoubleLine(GuildHelper:Trans("LID_OFFICERNOTE"), member.officerNote, 0.7, 0.7, 0.7, 1, 1, 1) end
    self:AddOtherCharacters(member)
    GameTooltip:Show()
end

function Members:GetOtherCharacters(member)
    local main = member.main or member
    local list = {}
    if main ~= member then tinsert(list, main) end
    for _, alt in ipairs(main.alts or {}) do
        if alt ~= member then tinsert(list, alt) end
    end

    if #list == 0 then
        for _, other in ipairs(member.accountGroup or {}) do
            if other ~= member then tinsert(list, other) end
        end
    end

    table.sort(list, function(a, b)
        if a.online ~= b.online then return a.online == true end

        return a.key < b.key
    end)

    return list
end

function Members:GetOnlineAlt(member)
    if member == nil or member.online then return nil end
    for _, other in ipairs(self:GetOtherCharacters(member)) do
        if other.online and not self:IsSelf(other) then return other end
    end
end

function Members:AddOtherCharacters(member)
    local others = self:GetOtherCharacters(member)
    if #others == 0 then return end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(GuildHelper:Trans("LID_OTHERCHARS"), 0.7, 0.7, 0.7)
    for _, other in ipairs(others) do
        local label = self:ColoredName(other) .. (other.level and ("  |cffaaaaaa" .. other.level .. "|r") or "")
        if other.online then
            GameTooltip:AddDoubleLine(label, GuildHelper:Trans("LID_ONLINE"), 1, 1, 1, 0.3, 0.9, 0.3)
        else
            GameTooltip:AddLine(label, 1, 1, 1)
        end
    end
end

function Members:OpenPlayerMenu(member, anchor)
    local own = self:IsSelf(member)
    local r, g, b = self:GetClassColor(member)
    local options = {
        {label = self:StatusName(member), header = true, color = {r = r, g = g, b = b}},
        {label = GuildHelper:Trans(self:GetInviteLabel()), value = "invite", disabled = own or not member.online},
        {label = GuildHelper:Trans("LID_WHISPER"), value = "whisper", disabled = own},
        {label = GuildHelper:Trans("LID_PROFESSIONS"), value = "professions"}
    }
    if self.columnMenu then self.columnMenu:Hide() end
    self:OpenMenu(anchor, options, nil, function(action)
        if action == "invite" then
            self:Invite(member)
        elseif action == "whisper" then
            self:Whisper(member)
        elseif action == "professions" then
            GuildHelper.Professions:Focus(member)
        end
    end, true)
end

function Members:CreateRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(self.ROWHEIGHT)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -self.HEADERHEIGHT - 1 - (index - 1) * self.ROWHEIGHT)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -self.HEADERHEIGHT - 1 - (index - 1) * self.ROWHEIGHT)
    row.bg = Theme:Background(row, "rowHover")
    row.bg:Hide()
    row.line = Theme:Line(row, "divider")
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.avatar = self:CreateAvatar(row, 22, 11)
    row.name = Theme:Text(row, 13.5)
    row.name:SetPoint("LEFT", row, "LEFT", self.NAMEX + 28, 0)
    row.tag = Theme:Text(row, 10.5, "muted")
    row.tag:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.level = Theme:Text(row, 13, "text")
    row.isMain = Theme:Text(row, 12.5, "text")
    row.mainSpec = Theme:Text(row, 12, "navText")
    row.secondSpec = Theme:Text(row, 12, "navText")
    row.twitch = Theme:Text(row, 12.5, "text")
    row.zone = Theme:Text(row, 12.5, "navText")
    row.layer = Theme:Text(row, 12.5, "muted")
    row.version = Theme:Text(row, 12, "text")
    row.professions = Theme:Text(row, 13, "text")
    row.rank = Theme:Text(row, 13, "text")
    row.ilvl = Theme:Text(row, 13, "text")
    row.seen = Theme:Text(row, 12, "muted")
    row.note = Theme:Text(row, 12, "navText")
    row.officer = Theme:Text(row, 12, "navText")
    row.badge = CreateFrame("Frame", nil, row)
    row.badge:SetHeight(18)
    Theme:Round(row.badge, "onlineBg", 9)
    row.badge.text = Theme:Text(row.badge, 11, "online")
    row.badge.text:SetPoint("CENTER", row.badge, "CENTER", 0, 0)
    row:RegisterForClicks("AnyUp")
    row:SetScript("OnClick", function(sel, button)
        local member = sel.member
        if not member then return end
        if button == "RightButton" then
            GameTooltip:Hide()
            Members:OpenPlayerMenu(member, sel)
        else
            if Members.menu then Members.menu:Hide() end
            Members:Select(member)
        end
    end)
    row:SetScript("OnEnter", function(sel)
        Members:UpdateRowBackground(sel)
        Members:ShowTooltip(sel)
    end)

    row:SetScript("OnLeave", function(sel)
        GameTooltip:Hide()
        Members:UpdateRowBackground(sel)
    end)

    return row
end

function Members:GetMainLabel(member)
    if member.declaredMain then return GuildHelper:Trans("LID_YES") end
    if member.main then return GuildHelper:Trans("LID_NO") end

    return "–"
end

function Members:GetSpecSortValue(member, slot)
    local data = self:GetData(member)
    local entry = data and data.specs and data.specs[slot]
    if entry == nil or (entry.spec == "" and entry.role == "") then return "\255" end

    return strlower((entry.role or "") .. (entry.spec or ""))
end

function Members:CreateAvatar(parent, size, fontSize)
    local avatar = CreateFrame("Frame", nil, parent)
    avatar:SetSize(size, size)
    local fallback = CreateFrame("Frame", nil, avatar)
    fallback:SetAllPoints()
    fallback:SetFrameLevel(avatar:GetFrameLevel())
    fallback.border = fallback:CreateTexture(nil, "BACKGROUND")
    fallback.border:SetTexture(Theme.MEDIA .. "circle")
    fallback.border:SetAllPoints()
    fallback.fill = fallback:CreateTexture(nil, "BORDER")
    fallback.fill:SetTexture(Theme.MEDIA .. "circle")
    fallback.fill:SetPoint("TOPLEFT", 1, -1)
    fallback.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fallback.letter = Theme:Text(fallback, fontSize)
    fallback.letter:SetPoint("CENTER")
    avatar.fallback = fallback
    avatar.racePortrait = avatar:CreateTexture(nil, "ARTWORK")
    avatar.racePortrait:SetAllPoints()
    if avatar.CreateMaskTexture and avatar.racePortrait.AddMaskTexture then
        local mask = avatar:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(avatar.racePortrait)
        avatar.racePortrait:AddMaskTexture(mask)
    end
    local crownSize = size == 22 and 12 or 16
    local crownAtlas = "UI-HUD-UnitFrame-Player-Group-LeaderIcon"
    avatar.crown = avatar:CreateTexture(nil, "OVERLAY")
    avatar.crown:SetSize(crownSize, crownSize)
    avatar.crown:SetPoint("BOTTOM", avatar, "TOP", 0, size == 22 and -4 or -6)
    if self.hasCrownAtlas == nil then
        self.hasCrownAtlas = C_Texture ~= nil and C_Texture.GetAtlasInfo ~= nil and C_Texture.GetAtlasInfo(crownAtlas) ~= nil
    end
    if avatar.crown.SetAtlas and self.hasCrownAtlas then
        avatar.crown:SetAtlas(crownAtlas)
    else
        avatar.crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    end
    avatar.crown:Hide()

    return avatar
end

Members.raceAtlasAliases = {
    scourge = "undead",
    highmountaintauren = "highmountain",
    lightforgeddraenei = "lightforged",
    zandalaritroll = "zandalari",
    harronir = "haranir",
    earthendwarf = "earthen",
}

function Members:GetRaceAtlas(race, gender)
    if not race or not C_Texture or not C_Texture.GetAtlasInfo then return end
    gender = gender or "male"
    self.raceAtlasCache = self.raceAtlasCache or {}
    local byGender = self.raceAtlasCache[race]
    if not byGender then
        byGender = {}
        self.raceAtlasCache[race] = byGender
    end
    local cached = byGender[gender]
    if cached ~= nil then return cached or nil end
    local found = false
    for _, atlasRace in ipairs({race, self.raceAtlasAliases[race]}) do
        local suffix = atlasRace .. "-" .. gender
        local atlas = "raceicon128-" .. suffix
        if C_Texture.GetAtlasInfo(atlas) then
            found = atlas
            break
        end
        atlas = "raceicon-" .. suffix
        if C_Texture.GetAtlasInfo(atlas) then
            found = atlas
            break
        end
    end
    byGender[gender] = found
    return found or nil
end

function Members:RaceIconMarkup(member, size)
    if not member or not CreateAtlasMarkup then return "" end
    local atlas = self:GetRaceAtlas(self:GetRaceAvatar(member, self:GetData(member)))
    return atlas and (CreateAtlasMarkup(atlas, size, size) .. " ") or ""
end

function Members:SetRacePortrait(portrait, race, gender)
    local atlas = self:GetRaceAtlas(race, gender)
    if not atlas or not portrait.SetAtlas then return false end
    return pcall(portrait.SetAtlas, portrait, atlas)
end

function Members:GetRaceAvatar(member, data)
    local race, sex
    if member.guildRaceID and C_CreatureInfo and C_CreatureInfo.GetRaceInfo then
        self.raceInfoCache = self.raceInfoCache or {}
        local cachedRace = self.raceInfoCache[member.guildRaceID]
        if cachedRace == nil then
            local ok, info = pcall(C_CreatureInfo.GetRaceInfo, member.guildRaceID)
            if ok and info and GuildHelper:CanAccessValue(info) and info.clientFileString and GuildHelper:CanAccessValue(info.clientFileString) then
                cachedRace = info.clientFileString
            else
                cachedRace = false
            end
            self.raceInfoCache[member.guildRaceID] = cachedRace
        end
        if cachedRace then race = cachedRace end
    end

    local guid = member.guid and (not GuildHelper:AnySecret(member.guid) or GuildHelper:CanAccessValue(member.guid)) and member.guid
    local unit
    if self:IsSelf(member) then
        unit = "player"
    elseif guid and UnitTokenFromGUID then
        unit = UnitTokenFromGUID(guid)
    end
    if unit and (not GuildHelper:AnySecret(unit) or GuildHelper:CanAccessValue(unit)) then
        local _, unitRace = UnitRace(unit)
        if unitRace and (not GuildHelper:AnySecret(unitRace) or GuildHelper:CanAccessValue(unitRace)) and unitRace ~= "" then race = unitRace end
        sex = UnitSex(unit)
    elseif GetPlayerInfoByGUID and guid then
        local ok, _, _, _, cachedRace, cachedSex = pcall(GetPlayerInfoByGUID, guid)
        if ok then
            if not race and cachedRace and (not GuildHelper:AnySecret(cachedRace) or GuildHelper:CanAccessValue(cachedRace)) then race = cachedRace end
            sex = cachedSex
        end
    end

    if type(race) ~= "string" or race == "" then race = data and data.portraitRace end
    if type(race) ~= "string" or race == "" then return end
    local gender = data and data.portraitGender
    if sex and (not GuildHelper:AnySecret(sex) or GuildHelper:CanAccessValue(sex)) and (sex == 2 or sex == 3) then
        gender = sex == 2 and "male" or "female"
    end
    return race:lower(), gender
end

function Members:FillAvatar(avatar, member, data, r, g, b)
    local race, gender = self:GetRaceAvatar(member, data)
    local displayed = self:SetRacePortrait(avatar.racePortrait, race, gender)
    avatar.crown:SetShown(member.isGuildLeader)
    avatar.racePortrait:SetShown(displayed)
    local fallback = avatar.fallback
    fallback:SetShown(not displayed)
    if displayed then return end
    fallback.border:SetVertexColor(r, g, b, 1)
    fallback.fill:SetVertexColor(r * 0.28, g * 0.28, b * 0.28, 1)
    fallback.letter:SetText(member.short:match("^[%z\1-\127\194-\244][\128-\191]*") or "?")
    fallback.letter:SetTextColor(r, g, b)
end

function Members:FillRow(row, member, store)
    row.member = member
    local r, g, b = self:GetClassColor(member)
    local data = self:GetData(member, store)
    local dataArg = data or false
    local shown = self.COLUMNSHOWN
    self:FillAvatar(row.avatar, member, data, r, g, b)
    local hc = GuildHelper.Hardcore
    local sfTag = hc and hc:IsActive() and hc:SelfFoundTag(member, false, 14) or ""
    row.name:SetText(sfTag .. self:StatusName(member))
    row.name:SetTextColor(r, g, b)
    local tag = ""
    if not shown.isMain then
        if member.declaredMain then
            tag = GuildHelper:Trans("LID_MAIN")
        elseif member.main then
            tag = GuildHelper:Trans("LID_ALTTAG")
        end
    end

    row.tag:SetText(tag)

    self:FitName(row)
    if shown.level then row.level:SetText(member.level) end
    if shown.isMain then
        row.isMain:SetText(self:GetMainLabel(member))
        Theme:SetKey(row.isMain, member.declaredMain and "accent" or "muted")
    end
    local specs = data and data.specs
    if shown.mainSpec then row.mainSpec:SetText((specs and GuildHelper.Specs:FormatIcons(specs[1])) or "–") end
    if shown.secondSpec then row.secondSpec:SetText((specs and GuildHelper.Specs:FormatIcons(specs[2])) or "–") end
    if shown.twitch then
        local twitch = self:GetTwitchName(member, dataArg)
        row.twitch:SetText(twitch ~= "" and twitch or "–")
    end
    if shown.zone then row.zone:SetText(member.zone) end
    if shown.layer then
        local layerText, layerColor = GuildHelper.Layer:GetDisplay(member)
        row.layer:SetText(layerText)
        Theme:SetKey(row.layer, layerColor)
    end
    if shown.version then
        local version = self:GetAddonVersion(member, dataArg)
        row.version:SetText(version or "–")
        Theme:SetKey(row.version, version and self:GetVersionColor(member, version) or "muted")
    end
    if shown.professions then
        local professions = GuildHelper.Sync:GetPrimaryProfessions(data)
        local n = min(2, #professions)
        if n == 0 then
            row.professions:SetText("")
        elseif n == 1 then
            row.professions:SetText(GuildHelper.Specs:GetIconString(professions[1].icon, nil, 18))
        else
            row.professions:SetText(GuildHelper.Specs:GetIconString(professions[1].icon, nil, 18) .. GuildHelper.Specs:GetIconString(professions[2].icon, nil, 18))
        end
    end
    if shown.rank then row.rank:SetText(member.rank) end
    if shown.ilvl then row.ilvl:SetText(self:GetItemLevel(member, dataArg) or "–") end
    if shown.note then row.note:SetText(member.note) end
    if shown.officerNote then row.officer:SetText(member.officerNote) end
    row.badge:SetShown(member.online)
    row.seen:SetShown(not member.online)
    if member.online then
        row.badge.text:SetText(GuildHelper:Trans("LID_ONLINE"))
        row.badge:SetWidth(floor(row.badge.text:GetStringWidth() + 16))
    else
        row.seen:SetText(self:FormatLastOnline(member))
    end

    self:UpdateRowBackground(row)
end

function Members:CreateTable(content)
    local panel = CreateFrame("Frame", nil, content)
    panel:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -self.TABLETOP)
    panel:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.MARGIN - self.DETAILWIDTH - 12, self.BOTTOM)
    Theme:Panel(panel, "panel", "border", 9)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        local maxOffset = max(0, #Members.view - Members.numVisible)
        local nextOffset = min(max(Members.offset - delta * 3, 0), maxOffset)
        if nextOffset == Members.offset then return end
        Members.offset = nextOffset
        Members:UpdateRows()
    end)

    self.panel = panel
    self.headers = {}
    self.headerByKey = {}
    for _, column in ipairs(self.COLUMNS) do
        local header = CreateFrame("Button", nil, panel)
        header:SetHeight(self.HEADERHEIGHT)
        header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        header.column = column
        header.text = Theme:Text(header, 11, "muted")
        header.text:SetPoint("LEFT", header, "LEFT", 0, 0)
        header.arrow = Theme:Icon(header, "arrowup", 8, "accent")
        header.arrow:SetPoint("LEFT", header.text, "RIGHT", 2, 0)
        header.arrow:Hide()
        header.order = Theme:Text(header, 9, "accent")
        header.order:SetPoint("LEFT", header.arrow, "RIGHT", 1, 0)
        header.order:Hide()
        header:SetScript("OnClick", function(_, button)
            local secondary = button == "RightButton" or (IsShiftKeyDown and IsShiftKeyDown())
            if secondary then
                if Members.sortKey == column.key then
                    Members.sortKey2 = nil
                    Members.sortAsc2 = true
                elseif Members.sortKey2 == column.key then
                    if Members.sortAsc2 then
                        Members.sortAsc2 = false
                    else
                        Members.sortKey2 = nil
                        Members.sortAsc2 = true
                    end
                else
                    Members.sortKey2 = column.key
                    Members.sortAsc2 = true
                end
            elseif Members.sortKey == column.key then
                Members.sortAsc = not Members.sortAsc
            else
                Members.sortKey = column.key
                Members.sortAsc = true
                if Members.sortKey2 == column.key then
                    Members.sortKey2 = nil
                    Members.sortAsc2 = true
                end
            end

            Members:ApplyFilter()
        end)
        header:SetScript("OnEnter", function(sel)
            GameTooltip:SetOwner(sel, "ANCHOR_TOP")
            GameTooltip:SetText(GuildHelper:Trans(column.label))
            GameTooltip:AddLine(GuildHelper:Trans("LID_SORTPRIMARYHINT"), 0.85, 0.85, 0.85, true)
            GameTooltip:AddLine(GuildHelper:Trans("LID_SORTSECONDARYHINT"), 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        end)
        header:SetScript("OnLeave", function() GameTooltip:Hide() end)

        tinsert(self.headers, header)
        self.headerByKey[column.key] = header
    end

    local line = Theme:Line(panel, "border")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -self.HEADERHEIGHT)
    line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -self.HEADERHEIGHT)
    panel:SetScript("OnSizeChanged", function()
        Members:LayoutRows()
        Members:Update()
    end)

    local thumb = CreateFrame("Button", nil, panel)
    thumb:SetWidth(4)
    thumb:SetFrameLevel(panel:GetFrameLevel() + 5)
    Theme:Round(thumb, "thumb", 2)
    thumb:SetScript("OnMouseDown", function(sel)
        sel.startY = select(2, GetCursorPosition()) / sel:GetEffectiveScale()
        sel.startOffset = Members.offset
        sel:SetScript("OnUpdate", function()
            local y = select(2, GetCursorPosition()) / sel:GetEffectiveScale()
            local range = Members:GetTrackHeight() - sel:GetHeight()
            local maxOffset = max(0, #Members.view - Members.numVisible)
            if range <= 0 or maxOffset == 0 then return end
            local offset = floor(sel.startOffset + (sel.startY - y) / range * maxOffset + 0.5)
            if offset ~= Members.offset then
                Members.offset = offset
                Members:UpdateRows()
            end
        end)
    end)

    thumb:SetScript("OnMouseUp", function(sel) sel:SetScript("OnUpdate", nil) end)
    thumb:SetScript("OnHide", function(sel) sel:SetScript("OnUpdate", nil) end)
    self.thumb = thumb
    self:LayoutRows()
end

function Members:ShowItemLevel()
    return GuildHelper:GetConfig("SHOWILVL", false) == true
end

function Members:IsColumnShown(column)
    if not self:IsColumnEnabled(column.key) then return false end

    return column.key ~= "officerNote" or self:CanViewOfficerNote()
end

function Members:LayoutColumns(force)
    local panel = self.panel
    local panelWidth = floor((panel:GetWidth() or 0) + 0.5)
    local sig = format("%d:%d:%d:%d:%d", panelWidth, #self.rows, self:CanViewOfficerNote() and 1 or 0, self:ShowItemLevel() and 1 or 0, self.columnsVersion or 0)
    if not force and self.layoutSig == sig then return end
    self.layoutSig = sig
    local fixed, notes, reserved = 0, 0, 0
    local keepVisible = self:IsColumnEnabled("professions") and {professions = true, rank = true} or {}
    for _, column in ipairs(self.COLUMNS) do
        if column.note and self:IsColumnShown(column) then
            notes = notes + 1
        elseif column.width and self:IsColumnShown(column) then
            fixed = fixed + column.width
            if keepVisible[column.key] then reserved = reserved + column.width end
        end
    end

    local free = panel:GetWidth() - self.NAMEX - 14 - fixed
    local noteWidth = max(self.MINNOTE, min(self.NOTEWIDTH, (free - self.MINNAME) / max(1, notes)))
    local nameWidth = max(self.MINNAME, free - noteWidth * notes)
    local x = self.NAMEX
    local limit = panel:GetWidth() - 6
    for _, column in ipairs(self:GetOrderedColumns()) do
        local width = column.width or (column.note and noteWidth) or nameWidth
        local enabled = self:IsColumnShown(column)
        if enabled and keepVisible[column.key] then reserved = reserved - width end
        local shown = enabled and (column.key == "name" or x + width + reserved <= limit)
        if column.key == "mainSpec" then shown = shown and x + width * 2 + reserved <= limit end
        if column.key == "secondSpec" then shown = shown and self.COLUMNSHOWN.mainSpec end
        local header = self.headerByKey[column.key]
        self.COLUMNX[column.key] = x
        self.COLUMNW[column.key] = width
        self.COLUMNSHOWN[column.key] = shown
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", panel, "TOPLEFT", x, 0)
        header:SetSize(max(1, width - 6), self.HEADERHEIGHT)
        header:SetShown(shown)
        if shown then x = x + width end
    end

    self.nameWidth = nameWidth
    for _, row in ipairs(self.rows) do
        self:LayoutRow(row)
    end
end

function Members:LayoutRow(row)
    local pos, width, shown = self.COLUMNX, self.COLUMNW, self.COLUMNSHOWN
    local function Place(region, key, offset, size)
        region:ClearAllPoints()
        region:SetPoint("LEFT", row, "LEFT", pos[key] + (offset or 0), 0)
        if size then region:SetWidth(max(1, width[key] - size)) end
        region:SetAlpha(shown[key] and 1 or 0)
    end

    Place(row.avatar, "name")
    Place(row.name, "name", 28)
    Place(row.level, "level")
    Place(row.isMain, "isMain")
    Place(row.mainSpec, "mainSpec", 0, 8)
    Place(row.secondSpec, "secondSpec", 0, 8)
    Place(row.twitch, "twitch", 0, 8)
    Place(row.zone, "zone", 0, 8)
    if row.layer and self.COLUMNX.layer then Place(row.layer, "layer", 0, 8) end
    Place(row.professions, "professions", 0, 6)
    Place(row.rank, "rank", 0, 8)
    Place(row.ilvl, "ilvl")
    Place(row.seen, "lastOnline")
    Place(row.badge, "lastOnline", -2)
    Place(row.version, "version", 0, 6)
    Place(row.note, "note", 0, 10)
    Place(row.officer, "officerNote", 0, 10)
end

function Members:FitName(row)
    row.name:SetWidth(0)
    local tag = row.tag:GetText() or ""
    local limit = self.nameWidth - 36 - (tag ~= "" and row.tag:GetStringWidth() + 6 or 0)
    if row.name:GetStringWidth() > limit then row.name:SetWidth(max(20, limit)) end
end

function Members:LayoutRows()
    local height = self.panel:GetHeight() or 0
    self.numVisible = max(0, floor((height - self.HEADERHEIGHT - 2) / self.ROWHEIGHT))
    for i = #self.rows + 1, self.numVisible do
        self.rows[i] = self:CreateRow(self.panel, i)
    end

    for i = self.numVisible + 1, #self.rows do
        self.rows[i].member = nil
        self.rows[i]:Hide()
    end
end

function Members:GetTrackHeight()
    return self.panel:GetHeight() - self.HEADERHEIGHT - 12
end

function Members:UpdateScrollBar()
    local thumb = self.thumb
    local total = #self.view
    local visible = self.numVisible
    local maxOffset = max(0, total - visible)
    if maxOffset == 0 then
        thumb:Hide()

        return
    end

    local track = self:GetTrackHeight()
    local height = max(24, track * visible / total)
    thumb:SetHeight(height)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", self.panel, "TOPRIGHT", -4, -self.HEADERHEIGHT - 6 - (track - height) * self.offset / maxOffset)
    thumb:Show()
end

function Members:CreateStatCard(parent, label)
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(90, 52)
    Theme:Round(card, "card", 7)
    card.label = Theme:Text(card, 10.5, "muted")
    card.label:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -9)
    Theme:SetTrans(card.label, label)
    card.value = Theme:Text(card, 16, "text")
    card.value:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -25)
    card.value:SetPoint("RIGHT", card, "RIGHT", -8, 0)

    return card
end

function Members:CreateButton(parent, label, primary)
    if Theme:IsNative() then
        local native = self:CreateNativeButton(parent, 26)
        native:SetWidth(90)
        Theme:SetTrans(native.text, label)

        return native
    end

    if Theme:IsDaylight() then
        local api = Theme:GetDaylightAPI()
        local daylight = api.Button(parent, "", 32)
        daylight:SetWidth(90)
        Theme:SetTrans(daylight.text, label)
        if primary and api.MainButton then api.MainButton(daylight, true) end

        return daylight
    end

    local button = CreateFrame("Button", nil, parent)
    button:SetSize(90, 32)
    if primary then
        button.fill = Theme:Round(button, "accent", 7)
    else
        button.fill = Theme:Panel(button, "control", "border", 7)
    end

    button.text = Theme:Text(button, 13, primary and "accentText" or "text")
    button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
    Theme:SetTrans(button.text, label)
    if not primary then
        button:SetScript("OnEnter", function(sel) Theme:SetKey(sel.fill, "hover") end)
        button:SetScript("OnLeave", function(sel) Theme:SetKey(sel.fill, "control") end)
    end

    return button
end

function Members:GetProfessionRow(index)
    local detail = self.detail
    local row = detail.professions[index]
    if row then return row end
    row = CreateFrame("Frame", nil, detail.body)
    row:SetSize(188, 26)
    row.name = Theme:Text(row, 12.5, "text")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.value = Theme:Text(row, 12, "muted")
    row.value:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    row.value:SetJustifyH("RIGHT")
    row.bar = CreateFrame("Frame", nil, row)
    row.bar:SetSize(188, 4)
    row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -19)
    Theme:Round(row.bar, "barBg", 2)
    row.fill = CreateFrame("Frame", nil, row.bar)
    row.fill:SetHeight(4)
    row.fill:SetPoint("TOPLEFT", row.bar, "TOPLEFT", 0, 0)
    Theme:Round(row.fill, "accent", 2)
    detail.professions[index] = row

    return row
end

function Members:CreateDetail(content)
    local detail = CreateFrame("Frame", nil, content)
    detail:SetPoint("TOPRIGHT", content, "TOPRIGHT", -Window.MARGIN, -self.TABLETOP)
    detail:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.MARGIN, self.BOTTOM)
    detail:SetWidth(self.DETAILWIDTH)
    Theme:Panel(detail, "panel", "border", 9)
    detail.professions = {}
    self.detail = detail
    local scroll = CreateFrame("ScrollFrame", nil, detail)
    scroll:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, -1)
    scroll:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", 0, 58)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(self.DETAILWIDTH, 1)
    scroll:SetScrollChild(body)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(sel, delta)
        sel:SetVerticalScroll(min(max(sel:GetVerticalScroll() - delta * 30, 0), sel:GetVerticalScrollRange()))
        Members:UpdateDetailThumb()
    end)

    scroll:SetScript("OnScrollRangeChanged", function(sel)
        sel:SetVerticalScroll(min(sel:GetVerticalScroll(), sel:GetVerticalScrollRange()))
        Members:UpdateDetailThumb()
    end)

    detail.scroll = scroll
    detail.body = body
    detail.thumb = CreateFrame("Button", nil, detail)
    detail.thumb:SetWidth(4)
    detail.thumb:SetFrameLevel(scroll:GetFrameLevel() + 5)
    Theme:Round(detail.thumb, "thumb", 2)
    Theme:BindScrollDrag(detail.thumb, function()
        return scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange(), scroll:GetHeight() - 12 - detail.thumb:GetHeight()
    end, function(offset)
        scroll:SetVerticalScroll(offset)
        self:UpdateDetailThumb()
    end)
    detail.thumb:Hide()
    local avatar = self:CreateAvatar(body, 40, 17)
    avatar:SetPoint("TOPLEFT", body, "TOPLEFT", 16, -16)
    detail.avatar = avatar
    detail.name = Theme:Text(body, 18)
    detail.name:SetPoint("TOPLEFT", avatar, "TOPRIGHT", 12, -2)
    detail.name:SetPoint("RIGHT", body, "RIGHT", -12, 0)
    detail.sub = Theme:Text(body, 12, "muted")
    detail.sub:SetPoint("TOPLEFT", detail.name, "BOTTOMLEFT", 0, -4)
    detail.sub:SetPoint("RIGHT", body, "RIGHT", -12, 0)
    detail.sub:SetJustifyH("LEFT")
    detail.sub:SetJustifyV("TOP")
    detail.sub:SetWordWrap(true)
    detail.ilvl = self:CreateStatCard(body, "LID_ILVL")
    detail.ilvl:SetPoint("TOPLEFT", body, "TOPLEFT", 16, -68)
    detail.rank = self:CreateStatCard(body, "LID_RANK")
    detail.rank:SetPoint("TOPLEFT", detail.ilvl, "TOPRIGHT", 8, 0)
    detail.specHeader = Theme:Text(body, 11, "muted")
    Theme:SetTrans(detail.specHeader, "LID_SPECS", true)
    detail.specText = Theme:Text(body, 12.5, "text")
    detail.specText:SetWidth(188)
    detail.specText:SetWordWrap(true)
    detail.twitchHeader = Theme:Text(body, 11, "muted")
    Theme:SetTrans(detail.twitchHeader, "LID_TWITCH", true)
    detail.twitchText = Theme:Text(body, 12.5, "text")
    detail.twitchText:SetWidth(188)
    detail.noteHeader = Theme:Text(body, 11, "muted")
    Theme:SetTrans(detail.noteHeader, "LID_NOTE", true)
    detail.noteText = Theme:Text(body, 12.5, "text")
    detail.noteText:SetWidth(188)
    detail.noteText:SetWordWrap(true)
    detail.officerHeader = Theme:Text(body, 11, "muted")
    Theme:SetTrans(detail.officerHeader, "LID_OFFICERNOTE", true)
    detail.officerText = Theme:Text(body, 12.5, "text")
    detail.officerText:SetWidth(188)
    detail.officerText:SetWordWrap(true)
    detail.profHeader = Theme:Text(body, 11, "muted")
    Theme:SetTrans(detail.profHeader, "LID_PROFESSIONS", true)
    detail.profEmpty = Theme:Text(body, 12, "muted")
    detail.altHeader = Theme:Text(body, 11, "muted")
    detail.altText = Theme:Text(body, 12.5, "text")
    detail.altText:SetWidth(188)
    detail.altText:SetWordWrap(true)
    detail.whisper = self:CreateButton(detail, "LID_WHISPER", true)
    detail.whisper:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 16, 16)
    detail.whisper:SetScript("OnClick", function() Members:Whisper(Members:GetSelected()) end)
    detail.invite = self:CreateButton(detail, "LID_INVITE", false)
    detail.invite:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -16, 16)
    detail.invite:SetScript("OnClick", function() Members:Invite(Members:GetSelected()) end)
    detail.empty = Theme:Text(detail, 13, "muted")
    detail.empty:SetPoint("CENTER", detail, "CENTER", 0, 0)
    detail.noteHit = self:CreateEditLink(body, detail.noteHeader, detail.noteText)
    detail.officerHit = self:CreateEditLink(body, detail.officerHeader, detail.officerText)
    detail.content = {avatar, detail.name, detail.sub, detail.ilvl, detail.rank, detail.specHeader, detail.specText, detail.twitchHeader, detail.twitchText, detail.noteHeader, detail.noteText, detail.officerHeader, detail.officerText, detail.profHeader, detail.profEmpty, detail.altHeader, detail.altText, detail.whisper, detail.invite}
end

function Members:PlaceSection(header, text, y, value, empty)
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", self.detail.body, "TOPLEFT", 16, y)
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
    text:SetText(value ~= "" and value or empty)
    Theme:SetKey(text, value ~= "" and "text" or "muted")

    return y - 20 - max(14, text:GetStringHeight()) - 12
end

function Members:IsSelf(member)
    if member == nil then return false end
    if member.isSelf ~= nil then return member.isSelf end
    local guid = UnitGUID and UnitGUID("player")
    if guid and member.guid then return member.guid == guid end
    local name = GuildHelper.Sync:GetOwnName()

    return name ~= nil and member.key == GuildHelper.Sync:GetKey(name)
end

function Members:CanViewOfficerNote()
    if C_GuildInfo and C_GuildInfo.CanViewOfficerNote then return C_GuildInfo.CanViewOfficerNote() == true end
    if CanViewOfficerNote then return CanViewOfficerNote() == true end

    return false
end

function Members:CanEditOfficerNote()
    if C_GuildInfo and C_GuildInfo.CanEditOfficerNote then return C_GuildInfo.CanEditOfficerNote() == true end
    if CanEditOfficerNote then return CanEditOfficerNote() == true end

    return false
end

function Members:CanEditPublicNote(member)
    if self:IsSelf(member) then return true end
    if CanEditPublicNote then return CanEditPublicNote() == true end
    if C_GuildInfo and C_GuildInfo.CanEditPublicNote then return C_GuildInfo.CanEditPublicNote() == true end

    return false
end

function Members:GetEditMessage(hit)
    if hit.canEdit == false then return "LID_NOEDITRIGHT" end
    if InCombatLockdown() then return "LID_NOTINCOMBAT" end

    return "LID_OPENGUILDHINT"
end

function Members:CreateEditLink(parent, header, text)
    local hit = CreateFrame("Button", nil, parent)
    hit:SetPoint("TOPLEFT", header, "TOPLEFT", -6, 5)
    hit:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", 6, -5)
    hit.bg = Theme:Round(hit, "rowHover", 6)
    hit.bg:SetShown(false)
    hit:SetFrameLevel(parent:GetFrameLevel() + 3)
    hit:SetScript("OnEnter", function(sel)
        if sel.canEdit ~= false and Window:ShowGuildOverlay(sel) then return end
        sel.bg:SetShown(true)
        GameTooltip:SetOwner(sel, "ANCHOR_CURSOR")
        GameTooltip:AddLine(GuildHelper:Trans(Members:GetEditMessage(sel)), 1, sel.canEdit == false and 0.3 or 1, sel.canEdit == false and 0.3 or 1, true)
        GameTooltip:Show()
    end)

    hit:SetScript("OnLeave", function(sel)
        sel.bg:SetShown(false)
        GameTooltip:Hide()
    end)

    hit:SetScript("OnClick", function(sel)
        GameTooltip:Hide()
        if UIErrorsFrame then UIErrorsFrame:AddMessage(GuildHelper:Trans(Members:GetEditMessage(sel)), 1, 0.1, 0.1) end
    end)

    return hit
end

function Members:UpdateNoteEditor(hit, member, canEdit)
    hit:SetShown(member ~= nil)
    hit.canEdit = canEdit == true
end

function Members:FindByKey(key)
    for _, member in ipairs(self.list) do
        if member.key == key then return member end
    end

    return nil
end

function Members:GetSelf()
    if self.selfMember ~= nil then return self.selfMember end
    for _, member in ipairs(self.list) do
        if self:IsSelf(member) then
            self.selfMember = member
            return member
        end
    end

    return nil
end

function Members:Focus(member)
    self.focusKey = member and member.key
    Window:SelectPage("members")
end

function Members:ApplyFocus()
    local key = self.focusKey
    if key == nil then return end
    self.focusKey = nil
    self.selectedKey = key
    for index, member in ipairs(self.view) do
        if member.key == key then
            if index <= self.offset or index > self.offset + self.numVisible then self.offset = max(0, index - 1) end
            break
        end
    end

    self:Update()
end

function Members:Whisper(member)
    if member == nil or self:IsSelf(member) then return end
    if ChatFrame_SendTell then
        ChatFrame_SendTell(member.name)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(member.name)
    end
end

function Members:GetGroupInviteMode()
    if C_PartyInfo and C_PartyInfo.CanInvite then
        if C_PartyInfo.CanInvite() then return "invite" end
    elseif not IsInGroup() or UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player")) then
        return "invite"
    end

    return IsInGroup() and "suggest" or nil
end

function Members:GetInviteLabel()
    return self:GetGroupInviteMode() == "suggest" and "LID_SUGGESTINVITE" or "LID_INVITE"
end

function Members:InviteName(name)
    if name == nil or name == "" then return end
    local mode = self:GetGroupInviteMode()
    if mode == nil then return end
    if mode == "suggest" then
        local full
        if C_PartyInfo and C_PartyInfo.IsPartyFull then
            full = C_PartyInfo.IsPartyFull()
        else
            full = not IsInRaid() and GetNumGroupMembers() >= 5
        end

        if full then
            if UIErrorsFrame and ERR_GROUP_FULL then UIErrorsFrame:AddMessage(ERR_GROUP_FULL, 1, 0.1, 0.1) end

            return
        end
    end

    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(name)
    elseif InviteUnit then
        InviteUnit(name)
    end
end

function Members:Invite(member)
    if member == nil or self:IsSelf(member) or not member.online then return end
    self:InviteName(member.name)
end

Members.STATUSICONS = {"Interface\\FriendsFrame\\StatusIcon-Away", "Interface\\FriendsFrame\\StatusIcon-DnD"}

function Members:ParseStatus(status)
    if status == nil or not GuildHelper:CanAccessValue(status) then return 0 end
    if status == 1 or status == 2 then return status end
    if type(status) == "string" then
        if status == CHAT_FLAG_AFK or status == "<AFK>" then return 1 end
        if status == CHAT_FLAG_DND or status == "<DND>" then return 2 end
    end

    return 0
end

function Members:IsDeveloperMember(member, name)
    local Share = GuildHelper.FeedbackShare
    if not Share then return false end
    if member then
        if member.guid and Share.DEVELOPERGUIDS and Share.DEVELOPERGUIDS[member.guid] then return true end
        local check = member.name or member.short
        if type(check) == "string" and check ~= "" and Share:IsDeveloperName(check) then return true end
    end
    if type(name) == "string" and name ~= "" and not name:find("|", 1, true) and Share:IsDeveloperName(name) then return true end

    return false
end

function Members:DevTag(member, name)
    return self:IsDeveloperMember(member, name) and "|cff55d2ff[DEV]|r " or ""
end

function Members:StatusIcon(member)
    local texture = member and member.online and self.STATUSICONS[member.status]

    return texture and ("|T" .. texture .. ":0|t") or ""
end

function Members:StatusName(member, name)
    return self:StatusIcon(member) .. self:DevTag(member, name) .. (name or member and member.short or "")
end

function Members:ColoredName(member)
    local r, g, b = self:GetClassColor(member)

    return self:StatusIcon(member) .. self:DevTag(member) .. format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, member.short)
end

function Members:UpdateDetailThumb()
    local detail = self.detail
    local scroll = detail.scroll
    local range = scroll:GetVerticalScrollRange()
    if range <= 0 or not detail.body:IsShown() then
        detail.thumb:Hide()

        return
    end

    local track = scroll:GetHeight() - 12
    local height = max(24, track * scroll:GetHeight() / (scroll:GetHeight() + range))
    detail.thumb:SetHeight(height)
    detail.thumb:ClearAllPoints()
    detail.thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -4, -6 - (track - height) * scroll:GetVerticalScroll() / range)
    detail.thumb:Show()
end

function Members:UpdateDetail()
    local detail = self.detail
    local member = self:GetSelected()
    if member == nil or member.key ~= detail.shownKey then detail.scroll:SetVerticalScroll(0) end
    detail.shownKey = member and member.key
    for _, region in ipairs(detail.content) do
        region:SetShown(member ~= nil)
    end

    detail.empty:SetShown(member == nil)
    for _, row in ipairs(detail.professions) do
        row:Hide()
    end
    detail.profDividers = detail.profDividers or {}
    for _, divider in ipairs(detail.profDividers) do divider:Hide() end

    local remote = member ~= nil and member.remote == true
    local viewOfficer = not remote and self:CanViewOfficerNote()
    self:UpdateNoteEditor(detail.noteHit, not remote and member or nil, self:CanEditPublicNote(member))
    self:UpdateNoteEditor(detail.officerHit, viewOfficer and member or nil, self:CanEditOfficerNote())
    if member == nil then
        detail.body:SetHeight(1)
        self:UpdateDetailThumb()

        return
    end
    local r, g, b = self:GetClassColor(member)
    local data = self:GetData(member)
    self:FillAvatar(detail.avatar, member, data, r, g, b)
    local hc = GuildHelper.Hardcore
    local hcActive = hc and hc:IsActive()
    local sfTag = hcActive and hc:SelfFoundTag(member, false, 16) or ""
    detail.name:SetText(sfTag .. self:StatusName(member))
    detail.name:SetTextColor(r, g, b)
    local subText = GuildHelper:Trans("LID_CLASSLEVEL", nil, member.className, member.level)
    if hcActive then
        local _, life = hc:GetLineageChain(member)
        if life and life > 1 then subText = subText .. "\n" .. format(GuildHelper:Trans("LID_HCLIFENUM"), life) end
        local locks = hc:GetMemberLockouts(member)
        if #locks > 0 then
            local now = hc:Now()
            local names = {}
            for _, item in ipairs(locks) do
                tinsert(names, item.name .. " (" .. hc:FormatRemaining(item.resetAt - now) .. ")")
            end

            subText = subText .. "\n|cffff8888" .. GuildHelper:Trans("LID_HCLOCKOUTS") .. ": " .. table.concat(names, ", ") .. "|r"
        end
    end
    detail.sub:SetText(subText)
    local subHeight = detail.sub:GetStringHeight() or 14
    local cardsTop = max(68, 44 + math.ceil(subHeight) + 10)
    detail.ilvl:ClearAllPoints()
    detail.ilvl:SetPoint("TOPLEFT", detail.body, "TOPLEFT", 16, -cardsTop)
    local showIlvl = self:ShowItemLevel()
    detail.ilvl:SetShown(showIlvl)
    detail.ilvl.value:SetText(self:GetItemLevel(member) or "–")
    detail.rank:ClearAllPoints()
    if showIlvl then
        detail.rank:SetPoint("TOPLEFT", detail.ilvl, "TOPRIGHT", 8, 0)
    else
        detail.rank:SetPoint("TOPLEFT", detail.ilvl, "TOPLEFT", 0, 0)
    end

    detail.rank.value:SetText(remote and member.guild or member.rank)
    local sync = GuildHelper.Sync
    local professions, splits = sync:GroupProfessions(data and data.professions or {}, function(prof)
        return sync:GetProfessionID(prof[1], prof[4])
    end)
    local y = -(cardsTop + 68)
    local hasSpecs = data ~= nil and data.specs ~= nil
    detail.specHeader:SetShown(hasSpecs)
    detail.specText:SetShown(hasSpecs)
    if hasSpecs then y = self:PlaceSection(detail.specHeader, detail.specText, y, GuildHelper.Specs:Describe(data.specs), "–") end
    local hasTwitch = data ~= nil and type(data.twitch) == "string" and data.twitch ~= ""
    detail.twitchHeader:SetShown(hasTwitch)
    detail.twitchText:SetShown(hasTwitch)
    if hasTwitch then y = self:PlaceSection(detail.twitchHeader, detail.twitchText, y, data.twitch, "–") end
    y = self:PlaceSection(detail.noteHeader, detail.noteText, y, member.note, "–")
    local hasOfficer = viewOfficer or member.officerNote ~= ""
    detail.officerHeader:SetShown(hasOfficer)
    detail.officerText:SetShown(hasOfficer)
    if hasOfficer then y = self:PlaceSection(detail.officerHeader, detail.officerText, y, member.officerNote, "–") end
    detail.profHeader:ClearAllPoints()
    detail.profHeader:SetPoint("TOPLEFT", detail.body, "TOPLEFT", 16, y)
    y = y - 20
    local step = #professions > 3 and 26 or 31
    local divider = 1
    for i, prof in ipairs(professions) do
        if i == splits[divider] then
            local line = detail.profDividers[divider]
            if not line then
                line = Theme:Line(detail.body, "divider")
                line:SetSize(188, 1)
                detail.profDividers[divider] = line
            end
            line:SetPoint("TOPLEFT", detail.body, "TOPLEFT", 16, y - 5)
            line:Show()
            y = y - 16
            divider = divider + 1
        end
        local row = self:GetProfessionRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", detail.body, "TOPLEFT", 16, y)
        row.name:SetText(sync:GetProfessionName(sync:GetProfessionID(prof[1], prof[4]), prof[1]))
        row.value:SetText(format("%d/%d", prof[2], prof[3]))
        local progress = prof[3] > 0 and min(1, prof[2] / prof[3]) or 0
        row.fill:SetWidth(max(1, 188 * progress))
        row.fill:SetShown(progress > 0)
        row:Show()
        y = y - step
    end

    detail.profEmpty:SetShown(#professions == 0)
    if #professions == 0 then
        detail.profEmpty:ClearAllPoints()
        detail.profEmpty:SetPoint("TOPLEFT", detail.body, "TOPLEFT", 16, y)
        detail.profEmpty:SetText(GuildHelper:Trans("LID_NODATA"))
        y = y - 22
    end

    local names = {}
    if member.alts then
        detail.altHeader:SetText(strupper(GuildHelper:Trans("LID_ALTS")))
        for _, alt in ipairs(member.alts) do
            tinsert(names, self:ColoredName(alt))
        end
    elseif member.main then
        detail.altHeader:SetText(strupper(GuildHelper:Trans("LID_MAIN")))
        tinsert(names, self:ColoredName(member.main))
    end

    detail.altHeader:SetShown(#names > 0)
    detail.altText:SetShown(#names > 0)
    detail.altHeader:ClearAllPoints()
    detail.altHeader:SetPoint("TOPLEFT", detail.body, "TOPLEFT", 16, y - 10)
    detail.altText:ClearAllPoints()
    detail.altText:SetPoint("TOPLEFT", detail.altHeader, "BOTTOMLEFT", 0, -8)
    detail.altText:SetText(table.concat(names, ", "))
    if #names > 0 then y = y - 10 - 14 - 8 - detail.altText:GetStringHeight() end
    detail.body:SetHeight(max(1, -y + 12))
    self:UpdateDetailThumb()
    local isSelf = self:IsSelf(member)
    detail.whisper:SetAlpha(isSelf and 0.4 or 1)
    detail.whisper:SetEnabled(not isSelf)
    Theme:SetTrans(detail.invite.text, self:GetInviteLabel())
    detail.invite:SetAlpha((isSelf or not member.online) and 0.4 or 1)
    detail.invite:SetEnabled(not isSelf and member.online)
end

function Members:UpdateRows()
    if self.content == nil or self.panel == nil or not self.content:IsVisible() then return end
    local maxOffset = max(0, #self.view - self.numVisible)
    self.offset = min(max(self.offset, 0), maxOffset)
    local store = GuildHelper.Sync:GetStore()
    for i, row in ipairs(self.rows) do
        local member = i <= self.numVisible and self.view[self.offset + i]
        if member then
            self:FillRow(row, member, store)
            row:Show()
        else
            row.member = nil
            row:Hide()
        end
    end

    self:UpdateScrollBar()
end

function Members:Update()
    if self.content == nil or self.detail == nil or not self.content:IsVisible() then return end
    local inGuild = IsInGuild()
    self.panel:SetShown(inGuild)
    self.detail:SetShown(inGuild)
    self.filters:SetShown(inGuild)
    self.columnsPill:SetShown(inGuild)
    self.searchBox:SetShown(inGuild)
    self.addPill:SetShown(self:CanInvite())
    self.noGuild:SetShown(not inGuild)
    if not inGuild then
        self.count:SetText("")

        return
    end

    if self:GetSelected() == nil then self.selectedKey = self.view[1] and self.view[1].key or nil end
    self:LayoutColumns()
    self:UpdateRows()
    self.count:SetText(GuildHelper:Trans("LID_ONLINECOUNT", nil, Theme:GetHex("online") .. (self.numOnline or 0) .. "|r", #self.list))
    self:UpdateFilters()
    self:UpdateDetail()
end

function Members:Build(content)
    self.content = content
    self:CreateHeaderArea(content)
    self:CreateFilters(content)
    self:CreateTable(content)
    self:CreateDetail(content)
    self.noGuild = Theme:Text(content, 14, "muted")
    self.noGuild:SetPoint("CENTER", content, "CENTER", 0, 0)
    Theme:SetTrans(self.noGuild, "LID_NOGUILD")
    content.OnPageShow = function()
        Members:RequestRoster()
        Members:Refresh()
        Members:ApplyFocus()
    end

    content.OnPageHide = function()
        if Members.menu then Members.menu:Hide() end
        if Members.columnMenu then Members.columnMenu:Hide() end
    end
end

function Members:Reset()
    self.content = nil
    self.panel = nil
    self.detail = nil
    self.headers = nil
    self.headerByKey = nil
    self.thumb = nil
    self.menu = nil
    self.columnMenu = nil
    self.columnsPill = nil
    self.searchBox = nil
    self.addPill = nil
    self.filters = nil
    self.guildPill = nil
    self.sfPill = nil
    self.rows = {}
    self.numVisible = 0
    self.layoutSig = nil
    self.filter.text = ""
end

function Members:Init()
    Window:OnRebuild(function() Members:Reset() end)
    self:LoadFilter()
    Theme:OnRefresh(function() Members:Update() end)
    GuildHelper.Sync:OnUpdate(function(mainsChanged)
        if mainsChanged then Members.mainsDirty = true end
        if Members.content == nil or not Members.content:IsVisible() or Members.syncQueued then return end
        Members.syncQueued = true
        C_Timer.After(0.4, function()
            Members.syncQueued = nil
            if Members.content == nil or not Members.content:IsVisible() then return end
            Members:ScanRemote()
            if Members.mainsDirty then
                Members:LinkMains()
                Members:UpdateSearch()
                Members.mainsDirty = false
            end
            Members:ApplyFilter()
        end)
    end)
    local events = CreateFrame("Frame")
    events:RegisterEvent("GUILD_ROSTER_UPDATE")
    events:RegisterEvent("PLAYER_GUILD_UPDATE")
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:SetScript("OnEvent", function(_, event, arg1)
        if event == "PLAYER_GUILD_UPDATE" and arg1 and arg1 ~= "player" then return end
        if event == "GUILD_ROSTER_UPDATE" or event == "PLAYER_GUILD_UPDATE" then
            Members.rosterDirty = true
        end
        if Members.content == nil or not Members.content:IsVisible() then return end
        if event == "PLAYER_TARGET_CHANGED" or event == "GROUP_ROSTER_UPDATE" then return Members:Update() end
        if event == "PLAYER_GUILD_UPDATE" then Members:RequestRoster() end
        Members:Refresh()
    end)
end

Window:SetPageBuilder("members", function(content) Members:Build(content) end)
