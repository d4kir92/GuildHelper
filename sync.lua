local _, GuildHelper = ...
local Sync = {}
GuildHelper.Sync = Sync
Sync.PREFIX = "GuildHelper"
Sync.MIN_SYNC_MAJOR = 1
Sync.DEPRECATE = nil
Sync.DEPRECATE_TTL = 86400
Sync.DEPRECATE_COOLDOWN = 300
Sync.DEPRECATE_CANCEL_COUNT = 4
Sync.DEPRECATE_MAX_KEYS = 20
Sync.DEPRECATE_REASONS = {
    NET = "LID_SYNCDEPRECATE_NET",
    BUG = "LID_SYNCDEPRECATE_BUG",
    SYNC = "LID_SYNCDEPRECATE_SYNC",
    SEC = "LID_SYNCDEPRECATE_SEC",
}
Sync.deprecateVotes = {}
Sync.deprecateHeard = {}
Sync.onlineCache = {time = 0, count = 0}
Sync.SEND_THROTTLE = 15
Sync.ANSWER_THROTTLE = 600
Sync.lastSend = 0
Sync.listeners = {}
Sync.BURST = 1
Sync.MAXTRIES = 20
Sync.tokens = Sync.BURST
Sync.queue = {}
Sync.sent = {}
Sync.muted = {}
Sync.stats = {}
Sync.statsStarted = GetTime()
Sync.statsClock = date and date("%H:%M:%S") or ""
Sync.traffic = {
    ghSec = 0,
    ghSecCount = 0,
    ghSecCats = {},
    ghSecSenders = {},
    ghPeak = 0,
    ghPeakClock = "",
    ghPeakCat = "",
    recentCur = {},
    recentPrev = {},
    recentCount = 0,
    recentSwapAt = GetTime(),
    queries = {},
    bursts = {},
    activeBurst = nil,
    legacyDropped = 0,
    unknownQueryDropped = 0,
}
Sync.pump = CreateFrame("Frame")
Sync.pumpTimer = false
Sync.EMPTYPROFS = {}
Sync.GUILDTABLES = {"MEMBERDATA", "FEEDBACK", "ORDERS", "REQUESTS", "REQUESTSEEN", "EVENTS", "GROUPS", "BRIDGE", "BRIDGEDATA", "MAINS", "ONLINEHISTORY", "ACCOUNTCHARS", "RAIDHISTORY", "RAIDLOOT", "POLLS"}
Sync.CHARTABLES = {"FEEDBACKUNREAD", "GROUPSVIEWED", "BANK"}
Sync.migrated = {}
Sync.guildKeyCache = {}
function Sync:GetGuildKey()
    local cache = self.guildKeyCache
    local now = GetTime()
    if cache.time == now or (cache.key ~= nil and cache.time ~= nil and now - cache.time < 2) then return cache.key end
    local key = self:ReadGuildKey()
    cache.time, cache.key = now, key

    return key
end

function Sync:ReadGuildKey()
    if not IsInGuild() then return nil end
    local guild = GetGuildInfo("player")
    if guild == nil then return nil end
    local realm = GetRealmName and GetRealmName()
    if not GuildHelper:CanAccessValue(realm) or type(realm) ~= "string" then realm = "" end
    if IsLoggedIn and not IsLoggedIn() then return guild .. "-" .. realm end
    realm = self:GetGuildRealm(guild, realm)
    if realm ~= "" and not self.migrated[guild] then
        self.migrated[guild] = true
        self:MigrateGuildKey(guild .. "-", guild .. "-" .. realm)
    end

    return guild .. "-" .. realm
end

function Sync:GetGuildRealm(guild, realm)
    GHTABPC = GHTABPC or {}
    if realm ~= "" then
        GHTABPC.REALM = realm

        return realm
    end

    local known = GHTABPC.REALM or self:FindGuildRealm(guild)
    if known then GHTABPC.REALM = known end

    return known or ""
end

function Sync:FindGuildRealm(guild)
    local prefix = guild .. "-"
    local counts = {}
    for _, name in ipairs(self.GUILDTABLES) do
        for key, value in pairs(GHTAB and GHTAB[name] or {}) do
            if type(key) == "string" and #key > #prefix and strsub(key, 1, #prefix) == prefix then
                local realm = strsub(key, #prefix + 1)
                local size = 1
                if type(value) == "table" then
                    for _ in pairs(value) do
                        size = size + 1
                    end
                end

                counts[realm] = (counts[realm] or 0) + size
            end
        end
    end

    local best, bestCount = nil, 0
    for realm, count in pairs(counts) do
        if count > bestCount then best, bestCount = realm, count end
    end

    return best
end

function Sync:MergeSaved(target, source)
    if type(target) ~= "table" or type(source) ~= "table" or source[1] ~= nil or target[1] ~= nil then return source end
    for key, value in pairs(source) do
        target[key] = self:MergeSaved(target[key], value)
    end

    return target
end

function Sync:MigrateGuildKey(old, new)
    for _, list in ipairs({{GHTAB, self.GUILDTABLES}, {GHTABPC, self.CHARTABLES}}) do
        for _, name in ipairs(list[2]) do
            local tab = list[1] and list[1][name]
            if type(tab) == "table" and tab[old] ~= nil then
                tab[new] = self:MergeSaved(tab[new], tab[old])
                tab[old] = nil
            end
        end
    end
end

function Sync:GetStore()
    local cache = self.guildKeyCache
    local now = GetTime()
    local key
    if cache.time == now or (cache.key ~= nil and cache.time ~= nil and now - cache.time < 2) then
        key = cache.key
    else
        key = self:GetGuildKey()
    end
    if key == nil then return nil end
    GHTAB = GHTAB or {}
    GHTAB.MEMBERDATA = GHTAB.MEMBERDATA or {}
    GHTAB.MEMBERDATA[key] = GHTAB.MEMBERDATA[key] or {}

    return GHTAB.MEMBERDATA[key]
end

function Sync:GetData(shortName)
    local store = self:GetStore()
    if store == nil or shortName == nil then return nil end

    return store[self:GetKey(shortName)]
end

function Sync:GetKey(name)
    local shortName = strsplit("-", name)

    return strlower(shortName)
end

function Sync:GetOwnName()
    local _, ownName = GuildHelper:GetPlayerCharacterKey()
    if not GuildHelper:IsForever() then return ownName or UnitName("player") end

    local name = UnitName("player")
    if GuildHelper:CanAccessValue(name) and name and self:GetKey(name):find("%s") then return ownName or name end

    local guid = UnitGUID("player")
    if not GuildHelper:CanAccessValue(guid) or not guid then return ownName end
    if self.ownNameCache and self.ownNameCache.guid == guid then return self.ownNameCache.name end
    for index = 1, GetNumGuildMembers() or 0 do
        local memberName, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, memberGUID = GetGuildRosterInfo(index)
        if GuildHelper:CanAccessValues(memberGUID, memberName) and memberGUID == guid and memberName then
            self.ownNameCache = {guid = guid, name = memberName}
            self.ownKey = nil

            return memberName
        end
    end

    return ownName
end

function Sync:OnUpdate(callback)
    tinsert(self.listeners, callback)
end

function Sync:Notify(mainsChanged)
    for _, callback in ipairs(self.listeners) do
        callback(mainsChanged)
    end
end

function Sync.SameList(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    for index = 1, #a do
        if a[index] ~= b[index] then return false end
    end

    return true
end

function Sync:GetOwnItemLevel()
    if GetAverageItemLevel then
        local _, equipped = GetAverageItemLevel()
        if equipped and equipped > 0 then return floor(equipped) end
    end

    local value = GuildHelper:GetInspectILvl("player")
    if value and value > 0 then return floor(value) end

    return nil
end

Sync.professionNames = {
    [129] = {enUS = "First Aid", deDE = "Erste Hilfe"},
    [164] = {enUS = "Blacksmithing", deDE = "Schmiedekunst"},
    [165] = {enUS = "Leatherworking", deDE = "Lederverarbeitung"},
    [171] = {enUS = "Alchemy", deDE = "Alchimie"},
    [182] = {enUS = "Herbalism", deDE = "Kräuterkunde"},
    [185] = {enUS = "Cooking", deDE = "Kochkunst"},
    [186] = {enUS = "Mining", deDE = "Bergbau"},
    [197] = {enUS = "Tailoring", deDE = "Schneiderei"},
    [202] = {enUS = "Engineering", deDE = "Ingenieurskunst"},
    [333] = {enUS = "Enchanting", deDE = "Verzauberkunst"},
    [356] = {enUS = "Fishing", deDE = "Angeln"},
    [393] = {enUS = "Skinning", deDE = "Kürschnerei"},
    [755] = {enUS = "Jewelcrafting", deDE = "Juwelierskunst"},
    [773] = {enUS = "Inscription", deDE = "Inschriftenkunde"},
    [794] = {enUS = "Archaeology", deDE = "Archäologie"},
    [633] = {enUS = "Lockpicking", deDE = "Schlossknacken"},
    [3012] = {enUS = "Comprehension", deDE = "Verständnis"},
}

Sync.classProfessions = {[633] = 136058, [3012] = 135933}

Sync.primaryProfessionIcons = {
    [164] = 136241,
    [165] = 133611,
    [171] = 136240,
    [182] = 136246,
    [186] = 136248,
    [197] = 136249,
    [202] = 136243,
    [333] = 136244,
    [393] = 134366,
    [755] = 134071,
    [773] = 237171
}

function Sync:GetProfessionName(id, fallback)
    if id then
        self.professionNameCache = self.professionNameCache or {}
        local cached = self.professionNameCache[id]
        if cached ~= nil then return cached or fallback end
        local name
        if C_TradeSkillUI then
            if C_TradeSkillUI.GetTradeSkillDisplayName then
                name = C_TradeSkillUI.GetTradeSkillDisplayName(id)
            end

            if (not name or name == "") and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
                local info = C_TradeSkillUI.GetProfessionInfoBySkillLineID(id)
                name = info and info.professionName
            end
        end

        if not name or name == "" then
            local names = self.professionNames[id]
            name = names and names[GetLocale()]
        end
        if name and name ~= "" then
            self.professionNameCache[id] = name
            return name
        end
        self.professionNameCache[id] = false
    end

    return fallback
end

function Sync:GetProfessionID(name, id)
    if id and id > 0 then return id end
    if not name or name == "" then return nil end
    local byName = self.professionIDByName
    if not byName then
        byName = {}
        for skillLineID, names in pairs(self.professionNames) do
            if names.enUS and not byName[names.enUS] then byName[names.enUS] = skillLineID end
            if names.deDE and not byName[names.deDE] then byName[names.deDE] = skillLineID end
            local localized = self:GetProfessionName(skillLineID)
            if localized and not byName[localized] then byName[localized] = skillLineID end
        end
        self.professionIDByName = byName
    end
    return byName[name]
end

function Sync.SortPrimaryProfessions(a, b)
    return a.sortName < b.sortName
end

function Sync:GetPrimaryProfessions(data)
    local source = data and data.professions
    if not source then return self.EMPTYPROFS end
    local cache = self.primaryProfCache
    if not cache then
        cache = setmetatable({}, {__mode = "k"})
        self.primaryProfCache = cache
    end
    local cached = cache[source]
    if cached then return cached end

    local professions, seen = {}, {}
    for _, entry in ipairs(source) do
        local id = self:GetProfessionID(entry[1], entry[4])
        local icon = self.primaryProfessionIcons[id]
        if icon and not seen[id] then
            seen[id] = true
            tinsert(professions, {icon = icon, sortName = strlower(self:GetProfessionName(id, entry[1]))})
        end
    end

    table.sort(professions, self.SortPrimaryProfessions)
    cache[source] = professions

    return professions
end

Sync.gatheringProfessions = {[182] = true, [186] = true, [393] = true}

function Sync:IsCraftingProfession(id)
    return id ~= nil and self.primaryProfessionIcons[id] ~= nil and not self.gatheringProfessions[id]
end

function Sync:GroupProfessions(entries, getID)
    local crafting, gathering, secondary, class = {}, {}, {}, {}
    for _, entry in ipairs(entries) do
        local id = getID(entry)
        if self.gatheringProfessions[id] then
            tinsert(gathering, entry)
        elseif id == 129 or id == 185 or id == 356 or id == 794 then
            tinsert(secondary, entry)
        elseif self.classProfessions[id] then
            tinsert(class, entry)
        else
            tinsert(crafting, entry)
        end
    end

    local splits = {}
    for _, group in ipairs({gathering, secondary, class}) do
        if #group > 0 then
            if #crafting > 0 then tinsert(splits, #crafting + 1) end
            for _, entry in ipairs(group) do tinsert(crafting, entry) end
        end
    end
    return crafting, splits
end

function Sync:GetOwnProfessions(force)
    local now = GetTime()
    if not force and self.ownProfCache and self.ownProfTime and now - self.ownProfTime < 10 then
        return self.ownProfCache
    end
    local list, seen = {}, {}
    local professionAPI = GetProfessions and GetProfessionInfo
    if professionAPI then
        local indices = {GetProfessions()}
        for i = 1, 6 do
            local index = indices[i]
            if index then
                local name, _, rank, maxRank, _, _, skillLineID = GetProfessionInfo(index)
                if name then
                    local id = self:GetProfessionID(name, skillLineID)
                    if id then seen[id] = true end
                    tinsert(list, {name, rank or 0, maxRank or 0, id})
                end
            end
        end
    end

    if GetNumSkillLines and GetSkillLineInfo then
        local header = nil
        for i = 1, GetNumSkillLines() do
            local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
            if isHeader then
                header = name
            elseif name then
                local id = self:GetProfessionID(name)
                local wanted = (id and self.classProfessions[id]) or
                    (not professionAPI and (header == TRADE_SKILLS or (SECONDARY_SKILLS and header == SECONDARY_SKILLS)))
                if wanted and not (id and seen[id]) then
                    if id then seen[id] = true end
                    tinsert(list, {name, rank or 0, maxRank or 0, id})
                end
            end
        end
    end

    local skillInfo = C_SkillInfo
    if skillInfo and skillInfo.GetNumSkillLines and skillInfo.GetSkillLineInfo then
        for index = 1, skillInfo.GetNumSkillLines() or 0 do
            local info = skillInfo.GetSkillLineInfo(index)
            if info and not info.isHeader and info.name then
                local id = self.classProfessions[info.skillID] and info.skillID or self:GetProfessionID(info.name)
                if id and self.classProfessions[id] and not seen[id] then
                    seen[id] = true
                    tinsert(list, {info.name, info.rank or 0, info.maxRank or 0, id})
                end
            end
        end
    end

    if skillInfo and skillInfo.GetSkillLineInfoByID then
        for id in pairs(self.classProfessions) do
            if not seen[id] then
                local info = skillInfo.GetSkillLineInfoByID(id)
                if info and info.name and (info.rank or 0) > 0 then
                    seen[id] = true
                    tinsert(list, {info.name, info.rank, info.maxRank or 0, id})
                end
            end
        end
    end

    if C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
        for id in pairs(self.classProfessions) do
            if not seen[id] then
                local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, id)
                if ok and type(info) == "table" and (info.skillLevel or 0) > 0 then
                    seen[id] = true
                    tinsert(list, {self:GetProfessionName(id, info.professionName), info.skillLevel, info.maxSkillLevel or 0, id})
                end
            end
        end
    end

    self.ownProfCache, self.ownProfTime = list, now
    return list
end

function Sync:BuildInfo()
    local parts = {"I", tostring(self:GetOwnItemLevel() or 0)}
    for _, prof in ipairs(self:GetOwnProfessions(true)) do
        tinsert(parts, format("%s;%d;%d;%s", prof[1], prof[2], prof[3], tostring(prof[4] or "")))
    end

    return table.concat(parts, "~")
end

function Sync:GetEntry(shortName)
    local store = self:GetStore()
    if store == nil then return nil end
    local key = self:GetKey(shortName)
    store[key] = store[key] or {}
    store[key].time = time()

    return store[key]
end

function Sync:Store(shortName, ilvl, professions, own)
    local entry = self:GetEntry(shortName)
    if entry == nil then return end
    entry.ilvl = ilvl and ilvl > 0 and ilvl or nil
    entry.professions = professions
    if GuildHelper.Recipes then GuildHelper.Recipes:Prune(entry, professions, own) end
    self:Notify()
end

function Sync:Trace(...)
    if self.debug then print("[GuildHelper Sync]", ...) end
end

function Sync:BuildSpecs()
    local parts = {"S", GuildHelper.Specs:GetMainName() or ""}
    for _, entry in ipairs(GuildHelper.Specs:GetOwn()) do
        tinsert(parts, format("%s;%s;%s", entry.role or "", entry.spec or "", tostring(entry.icon or "")))
    end

    return table.concat(parts, "~")
end

function Sync:ParseSpecs(shortName, message)
    local entry = self:GetEntry(shortName)
    if entry == nil then return end
    local parts = {strsplit("~", message)}
    local specs = {}
    for slot = 1, #GuildHelper.Specs.SLOTS do
        local role, spec, icon = strsplit(";", parts[slot + 2] or "")
        specs[slot] = {
            role = role or "",
            spec = spec or "",
            icon = tonumber(icon) or (icon ~= "" and icon or nil)
        }
    end

    local oldMain = entry.main
    entry.main = parts[2] or ""
    self:Trace("S", shortName, "Main:", entry.main ~= "" and entry.main or "(leer)")
    entry.specs = specs
    if parts[#GuildHelper.Specs.SLOTS + 3] ~= nil then entry.twitch = parts[#GuildHelper.Specs.SLOTS + 3] end
    local shared = self:ShareAccountMain(shortName)
    self:Notify(entry.main ~= oldMain or shared)
end

function Sync:ShareAccountMain(shortName)
    local entry = self:GetData(shortName)
    if entry == nil or entry.main == nil or type(entry.account) ~= "table" then return false end
    local changed = false
    for _, name in ipairs(entry.account) do
        local other = self:GetData(name)
        if other and other ~= entry and other.main ~= entry.main then
            other.main = entry.main
            changed = true
        end
    end

    return changed
end

function Sync:SendChanged(message, key, full)
    if not full and self.sent[key] == message then return end
    self.sent[key] = message
    self:Send(message, key)
end

function Sync:SendSpecs(full)
    GuildHelper.Specs:MigrateMain()
    local message = self:BuildSpecs()
    local name = self:GetOwnName()
    if name then self:ParseSpecs(name, message) end
    local twitch = GuildHelper.Specs:GetTwitch()
    local entry = name and self:GetEntry(name)
    if entry then entry.twitch = twitch end
    self:Notify()
    local combined = message .. "~" .. twitch
    if #combined <= 255 then
        self:SendChanged(combined, "S", full)
    else
        self:SendChanged(message, "S", full)
        self:SendChanged("T~" .. twitch, "T", full)
    end
    self:Trace("Gespeicherter Main:", GuildHelper.Specs:GetMainName() or "(leer)", "Gilde:", self:GetGuildKey() or "(keine)")
    GuildHelper.Specs:RecordCharacter()
    self:SendAccount(full)
end

function Sync:GetRosterKeys()
    local total = GetNumGuildMembers() or 0
    if total == 0 then return nil end
    local keys = {}
    for index = 1, total do
        local name = GetGuildRosterInfo(index)
        if not GuildHelper:CanAccessValue(name) or type(name) ~= "string" then return nil end
        keys[self:GetKey(name)] = true
    end

    return keys
end

function Sync:SendAccount(force)
    local roster = IsInGuild() and self:GetRosterKeys()
    if not roster then return end
    local names = GuildHelper.Specs:GetAccountNames(function(char) return roster[self:GetKey(char)] == true end)
    local name = self:GetOwnName()
    local entry = name and self:GetData(name)
    if entry then
        entry.account = names
        if self:ShareAccountMain(name) then self:Notify(true) end
    end
    local text = table.concat(names, ",")
    local changed = text ~= self.lastAccount
    self.lastAccount = text
    if #names < 2 or (not force and not changed) then return end
    self:Send("A~" .. text, "A")
end

function Sync:Parse(shortName, message, own)
    local parts = {strsplit("~", message)}
    local professions = {}
    for i = 3, #parts do
        local name, rank, maxRank, skillLineID = strsplit(";", parts[i])
        if name and name ~= "" then
            tinsert(professions, {name, tonumber(rank) or 0, tonumber(maxRank) or 0, tonumber(skillLineID)})
        end
    end

    self:Store(shortName, tonumber(parts[2]), professions, own)
end

Sync.BUNDLEDELAY = 21
Sync.BUNDLEVERSION = {0, 9, 14}
function Sync:GetBundleCode(prefix)
    if prefix == self.PREFIX then return "" end
    if GuildHelper.Feedback and prefix == GuildHelper.Feedback.PREFIX then return "FB:" end

    return nil
end

function Sync:AddBundlePart(message, key, prefix, guild)
    local code = self:GetBundleCode(prefix)
    if code == nil or message:find("^", 1, true) or #code + #message > 250 then return false end
    for _, part in ipairs(self.bundle) do
        if part.prefix == prefix and part.guild == guild and ((key and part.key == key) or part.message == message) then
            part.message = message

            return true
        end
    end

    tinsert(self.bundle, {message = message, key = key, prefix = prefix, guild = guild})

    return true
end

function Sync:SupportsBundle(version)
    local a, b, c = tostring(version):match("^(%d+)%.(%d+)%.(%d+)")
    if a == nil then return false end
    local parts = {tonumber(a), tonumber(b), tonumber(c)}
    for index, required in ipairs(self.BUNDLEVERSION) do
        if parts[index] ~= required then return parts[index] > required end
    end

    return true
end

function Sync:CanBundle()
    if GuildHelper:GetConfig("SYNCFORCEBUNDLE", false) == true then return true end
    local store = self:GetStore()
    local total = GetNumGuildMembers() or 0
    if store == nil or total == 0 then return false end
    for index = 1, total do
        local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(index)
        if not GuildHelper:CanAccessValues(name, online) then return false end
        local entry = online and type(name) == "string" and store[self:GetKey(name)]
        if entry and entry.version and self:IsSupportedVersion(entry.version) and not self:SupportsBundle(entry.version) then return false end
    end

    return true
end

function Sync:FlushBundle()
    local parts = self.bundle
    self.bundle = nil
    if parts == nil or #parts == 0 then return end
    local ordered = {}
    for _, part in ipairs(parts) do
        if part.prefix == self.PREFIX and strsub(part.message, 1, 2) == "V~" then tinsert(ordered, part) end
    end
    for _, part in ipairs(parts) do
        if not (part.prefix == self.PREFIX and strsub(part.message, 1, 2) == "V~") then tinsert(ordered, part) end
    end
    parts = ordered
    if #parts < 2 or not self:CanBundle() then
        for _, part in ipairs(parts) do
            self:Send(part.message, part.key, part.prefix, part.guild)
        end

        return
    end

    local guildKey = self:GetGuildKey()
    local current = "QB"
    for _, part in ipairs(parts) do
        local category = self:GetCategory(part.prefix, part.message)
        if (part.guild == nil or part.guild == guildKey) and not (category and self.muted[category]) then
            local text = self:GetBundleCode(part.prefix) .. part.message
            if #current + 1 + #text > 255 then
                self:Send(current)
                current = "QB"
            end

            current = current .. "^" .. text
        end
    end

    if current ~= "QB" then self:Send(current) end
end

function Sync:SendBatch(items, guild)
    if self.disabled or type(items) ~= "table" or #items == 0 then return end
    if #items < 2 or self.bundle ~= nil or not self:CanBundle() then
        for _, item in ipairs(items) do
            local msg = type(item) == "table" and item.message or item
            local key = type(item) == "table" and item.key or nil
            if type(msg) == "string" and msg ~= "" then self:Send(msg, key, nil, guild) end
        end

        return
    end

    local current = "QB"
    for _, item in ipairs(items) do
        local msg = type(item) == "table" and item.message or item
        if type(msg) == "string" and msg ~= "" then
            local category = self:GetCategory(self.PREFIX, msg)
            if not (category and self.muted[category]) then
                if #current + 1 + #msg > 255 then
                    if current ~= "QB" then self:Send(current, nil, nil, guild) end
                    current = "QB"
                end
                if #current + 1 + #msg <= 255 then current = current .. "^" .. msg end
            end
        end
    end

    if current ~= "QB" then self:Send(current, nil, nil, guild) end
end

function Sync:OnBundle(message, channel, sender)
    local payload = strsub(message, 4)
    for part in payload:gmatch("[^%^]+") do
        if strsub(part, 1, 2) == "V~" then
            self:ApplyVersionMessage(sender, part)
            self:MaybeNotifyDeprecatedPeer(sender)
        end
    end
    if not self:IsOwnSender(sender) and self:IsLegacySender(sender) then
        self.traffic.legacyDropped = (self.traffic.legacyDropped or 0) + 1

        return
    end
    if channel == "GUILD" and GuildHelper.History then GuildHelper.History:Heard(sender) end
    for part in payload:gmatch("[^%^]+") do
        if strsub(part, 1, 3) == "FB:" then
            if GuildHelper.Feedback then GuildHelper.Feedback:OnMessage(strsub(part, 4), channel, sender) end
        elseif part ~= "QB" and strsub(part, 1, 2) ~= "V~" and strsub(part, 1, 3) ~= "QB^" then
            self:OnMessage(part, channel, sender)
        end
    end
end

function Sync:Send(message, key, prefix, guild, target)
    if self.disabled then return end
    if (target == nil and not IsInGuild()) or type(message) ~= "string" or #message > 255 then return end
    if self.bundle and target == nil and self:AddBundlePart(message, key, prefix or self.PREFIX, guild) then return end
    for _, item in ipairs(self.queue) do
        if item.guild == guild and item.target == target and item.prefix == (prefix or self.PREFIX) and ((key and item.key == key) or item.message == message) then
            item.message = message
            item.tries = 0

            return
        end
    end

    tinsert(self.queue, {
        message = message,
        prefix = prefix or self.PREFIX,
        key = key,
        guild = guild,
        target = target,
        tries = 0,
        bankRank = strsub(message, 1, 3) == "BK~" and GuildHelper.Bank and GuildHelper.Bank.rank or nil
    })

    self:Pump(0)
end

function Sync:DropTarget(prefix, target)
    if type(target) ~= "string" or target == "" then return 0 end
    local targetKey = GuildHelper.Groups and GuildHelper.Groups:Name(target)
    local targetLower = strlower(target)
    local dropped = 0
    for index = #self.queue, 1, -1 do
        local item = self.queue[index]
        if item.prefix == (prefix or self.PREFIX) and type(item.target) == "string" then
            local itemKey = targetKey and GuildHelper.Groups and GuildHelper.Groups:Name(item.target)
            if strlower(item.target) == targetLower or (targetKey and itemKey == targetKey) then
                tremove(self.queue, index)
                dropped = dropped + 1
            end
        end
    end

    return dropped
end

Sync.CATEGORYHEADS = {QB = "bundle", BK = "bank", EV = "events", RQ = "requests", GL = "guildlog", RH = "raidhistory", RL = "raidloot", HC = "hardcore", PL = "polls", SQ = "groups", GW = "groups", BR = "bridge", GR = "bridge", GS = "bridge", GSL = "bridge", GSC = "bridge", F = "groups", VD = "version"}
Sync.CATEGORYKINDS = {I = "info", S = "specs", T = "specs", M = "specs", A = "account", R = "avatar", V = "version", L = "layer", H = "history", P = "recipes", Q = "query", O = "orders"}
function Sync:GetCategory(prefix, message, channel)
    local map = GuildHelper.GuildMap
    if map and prefix == map.prefix then
        if type(message) ~= "string" then return nil end
        local tag = map.tag or "G"
        if strsub(message, 1, #tag) ~= tag then return nil end
        if channel ~= nil and channel ~= "GUILD" then return nil end
        local mapID, x, y, _, _, source = strsplit(":", strsub(message, #tag + 1))
        if not tonumber(mapID) or not tonumber(x) or not tonumber(y) then return nil end
        if source == "GuildHelper" then return "map" end

        return "mapmu"
    end
    if (GuildHelper.Feedback and prefix == GuildHelper.Feedback.PREFIX) or (GuildHelper.FeedbackShare and prefix == GuildHelper.FeedbackShare.PREFIX) then return "feedback" end
    if GuildHelper.Bridge and prefix == GuildHelper.Bridge.PREFIX then return "bridge" end
    if prefix ~= self.PREFIX then return nil end
    if type(message) ~= "string" then return "unknown" end

    return self.CATEGORYHEADS[message:match("^(%u+)") or ""] or self.CATEGORYKINDS[strsub(message, 1, 1)] or "unknown"
end

function Sync:SetMuted(category, muted)
    self.muted[category] = muted and true or nil
end

function Sync:Count(category, field)
    local stats = self.stats[category]
    if stats == nil then
        stats = {
            sent = 0,
            received = 0,
            empty = 0,
            txBytes = 0,
            rxBytes = 0,
            dupes = 0,
            peak = 0,
            secTime = 0,
            secCount = 0,
            subs = {},
            subCount = 0,
            senders = {},
            senderCount = 0,
            channels = {},
        }
        self.stats[category] = stats
    end

    stats[field] = (stats[field] or 0) + 1

    return stats
end

function Sync:ResetStats()
    wipe(self.stats)
    local now = GetTime()
    self.statsStarted = now
    self.statsClock = date and date("%H:%M:%S") or ""
    local t = self.traffic
    t.ghSec = 0
    t.ghSecCount = 0
    wipe(t.ghSecCats)
    wipe(t.ghSecSenders)
    t.ghPeak = 0
    t.ghPeakClock = ""
    t.ghPeakCat = ""
    t.recentCur = {}
    t.recentPrev = {}
    t.recentCount = 0
    t.recentSwapAt = now
    wipe(t.queries)
    wipe(t.bursts)
    t.activeBurst = nil
    t.legacyDropped = 0
    t.unknownQueryDropped = 0
end

function Sync:GetSubType(category, prefix, message)
    if category == "addons" then return tostring(prefix or "?"), false end
    if category == "map" then return "MAP:GH", false end
    if category == "mapmu" then return "MAP:MU", false end
    if category == "feedback" then
        local head = type(message) == "string" and (message:match("^([^~]+)") or "?") or "?"
        local tag = prefix == (GuildHelper.FeedbackShare and GuildHelper.FeedbackShare.PREFIX) and "FBShare" or "FB"

        return tag .. ":" .. strsub(head, 1, 12), head == "R" or head == "G"
    end
    if type(message) ~= "string" then return "?", false end
    if category == "requests" then
        if message == "RQ~M" or strsub(message, 1, 5) == "RQ~M~" then return "RQ~M", true end
        if message == "RQ~Q2" or strsub(message, 1, 6) == "RQ~Q2~" then return "RQ~Q2", true end
        if message == "RQ~Q" or strsub(message, 1, 5) == "RQ~Q~" then return "RQ~Q", true end
        local idx, kind = message:match("^RQ~%x+~(%d%d?)~%d%d?~([QHC])~")
        if idx == "1" then
            if kind == "Q" then return "RQ~req", false end
            if kind == "H" then return "RQ~help", false end
            if kind == "C" then return "RQ~cmt", false end
        end
        if message:match("^RQ~%x+~") then return "RQ~part", false end

        return "RQ~other", false
    end
    if category == "events" then
        if message == "EV~Q" or strsub(message, 1, 5) == "EV~Q~" then return "EV~Q", true end
        local idx, kind = message:match("^EV~%x+~(%d%d?)~%d%d?~([A-Z])~")
        if idx == "1" and kind then return "EV~" .. kind, false end
        if message:match("^EV~%x+~") then return "EV~part", false end

        return "EV~other", false
    end
    if category == "raidhistory" then
        local sub = message:match("^RH~([A-Z0-9]+)")
        if sub == "Q" or sub == "Q2" or sub == "M" then return "RH~" .. sub, true end

        return sub and ("RH~" .. sub) or "RH~other", false
    end
    if category == "raidloot" then
        if message == "RL~Q" then return "RL~Q", true end
        if message == "RL~CHK~Q" then return "RL~CHK~Q", true end
        local sub = message:match("^RL~([A-Z0-9]+)")

        return sub and ("RL~" .. sub) or "RL~other", false
    end
    if category == "hardcore" then
        local sub = message:match("^HC~([A-Z]+)")
        if sub == "Q" then return "HC~Q", true end

        return sub and ("HC~" .. sub) or "HC~other", false
    end
    if category == "polls" then
        local sub = message:match("^PL~([A-Z]+)")
        if sub == "Q" then return "PL~Q", true end

        return sub and ("PL~" .. sub) or "PL~other", false
    end
    if category == "groups" then
        if message == "F~Q" then return "F~Q", true end
        if message == "SQ~Q" then return "SQ~Q", true end
        if strsub(message, 1, 3) == "SQ~" then return "SQ~data", false end
        if message == "GW~Q" then return "GW~Q", true end
        if strsub(message, 1, 3) == "GW~" then return "GW~data", false end
        local sub = message:match("^F~([A-Z]+)")

        return sub and ("F~" .. sub) or "F~other", false
    end
    if category == "bank" then
        local sub = message:match("^BK~([A-Z]+)")
        if sub == "Q" then return "BK~Q", true end

        return sub and ("BK~" .. sub) or "BK~other", false
    end
    if category == "orders" then
        if strsub(message, 1, 2) == "O?" then return "O?", true end
        local sub = message:match("^(O[A-Z!%?])")

        return sub or "O~data", false
    end
    if category == "history" then
        if strsub(message, 1, 2) == "H?" then return "H?", true end

        return "H~data", false
    end
    if category == "recipes" then
        if strsub(message, 1, 2) == "P?" then return "P?", true end
        local sub = message:match("^(P[A-Z!%?])")

        return sub or "P~data", false
    end
    if category == "bridge" then
        if prefix ~= self.PREFIX then
            local head = message:match("^([^~]+)") or "?"

            return "BRCH:" .. strsub(head, 1, 10), false
        end
        local head, sub = message:match("^([A-Z]+)~([A-Z]+)")
        if head and sub == "Q" then return head .. "~Q", true end
        if head then return head, false end

        return "BR~other", false
    end
    if category == "guildlog" then
        local sub = message:match("^GL~([^~]+)")

        return sub and ("GL~" .. strsub(sub, 1, 12)) or "GL", false
    end
    if category == "query" then
        return message == "Q" and "Q" or "Q~other", message == "Q"
    end
    if category == "bundle" then return "QB", false end
    local head = message:match("^([^~^]+)") or "?"

    return strsub(head, 1, 16), false
end

function Sync:GetDedupeKey(category, prefix, message)
    if category == "requests" then
        local rest = message:match("^RQ~%x+~(.+)$")
        if rest then return "RQ~" .. rest end
    elseif category == "events" then
        local rest = message:match("^EV~%x+~(.+)$")
        if rest then return "EV~" .. rest end
    end

    return tostring(prefix or "") .. "\0" .. message
end

function Sync:GetSenderVersion(senderKey)
    if type(senderKey) ~= "string" or senderKey == "" then return "?" end
    local store = self:GetStore()
    if not store then return "?" end
    local entry = store[senderKey] or store[self:GetKey(senderKey)]
    if entry and type(entry.version) == "string" and entry.version ~= "" then return entry.version end

    return "?"
end

function Sync:GetVersionMajor(version)
    if type(version) ~= "string" or version == "" then return nil end

    return tonumber(version:match("^(%d+)%."))
end

function Sync:ParseVersion(version)
    if type(version) ~= "string" or version == "" then return nil end
    local major, minor, patch = version:match("^(%d+)%.(%d+)%.(%d+)")
    if not major then
        major, minor = version:match("^(%d+)%.(%d+)$")
        if not major then return nil end
        patch = "0"
    end

    return tonumber(major), tonumber(minor), tonumber(patch)
end

function Sync:CompareVersion(first, second)
    local a1, a2, a3 = self:ParseVersion(first)
    local b1, b2, b3 = self:ParseVersion(second)
    if not a1 or not b1 then return nil end
    if a1 ~= b1 then return a1 > b1 and 1 or -1 end
    if a2 ~= b2 then return a2 > b2 and 1 or -1 end
    if a3 ~= b3 then return a3 > b3 and 1 or -1 end

    return 0
end

function Sync:IsVersionAtLeast(version, minVersion)
    local cmp = self:CompareVersion(version, minVersion)

    return cmp ~= nil and cmp >= 0
end

function Sync:GetOnlineGuildCount()
    local now = GetTime()
    local cache = self.onlineCache
    if cache.time and now - cache.time < 15 then return cache.count end
    local count = 0
    if GetNumGuildMembers then
        local total, online = GetNumGuildMembers()
        if type(online) == "number" and online > 0 then
            count = online
        elseif type(total) == "number" and total > 0 and GetGuildRosterInfo then
            for index = 1, total do
                local _, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(index)
                if GuildHelper:CanAccessValue(isOnline) and isOnline then count = count + 1 end
            end
        end
    end
    cache.time, cache.count = now, count

    return count
end

function Sync:ScaleJitter(minDelay, baseMax, factor, cap)
    local online = self:GetOnlineGuildCount()
    local spanMax = min(cap or 120, max(baseMax or minDelay, floor(online * (factor or 0.5))))
    if spanMax <= minDelay then return minDelay end

    return minDelay + random() * (spanMax - minDelay)
end

function Sync:IsDisabled()
    return self.disabled == true
end

function Sync:GetActiveBlock()
    if not self.disabled or type(self.activeBlock) ~= "table" then return nil end

    return self.activeBlock
end

function Sync:SanitizeDeprecateReason(reason)
    if type(reason) ~= "string" then return "" end
    local text = reason
    text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
    text = text:gsub("|r", "")
    text = text:gsub("|H[^|]*|h([^|]*)|h", "%1")
    text = text:gsub("|T[^|]*|t", "")
    text = text:gsub("|A[^|]*|a", "")
    text = text:gsub("|K[^|]*|k", "")
    text = text:gsub("[|~%c]", " ")
    text = text:gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
    if #text > 80 then text = strsub(text, 1, 80) end

    return text
end

function Sync:FormatDeprecateReason(reason)
    if type(reason) == "string" and self.DEPRECATE_REASONS[reason] then
        return GuildHelper:Trans(self.DEPRECATE_REASONS[reason])
    end
    local clean = self:SanitizeDeprecateReason(reason)
    if clean ~= "" then return clean end

    return GuildHelper:Trans("LID_SYNCDEPRECATE_GENERIC")
end

function Sync:GetDeprecateSourceText(block)
    if block and block.byDev then return GuildHelper:Trans("LID_SYNCDEPRECATE_BY_DEV") end

    return format(GuildHelper:Trans("LID_SYNCDEPRECATE_BY_PEERS"), block and block.count or 1)
end

function Sync:PrintDeprecateNotice(block)
    if not block or self.deprecatePrinted then return end
    self.deprecatePrinted = true
    local ownVer = tostring(GuildHelper:GetVersion() or "?")
    local reasonText = self:FormatDeprecateReason(block.reason)
    local sourceText = self:GetDeprecateSourceText(block)
    print("|cffff4444[GuildHelper]|r " .. format(GuildHelper:Trans("LID_SYNCDEPRECATE_CHAT"), ownVer, tostring(block.min or "?"), reasonText, sourceText))
end

function Sync:GetOnlineKnownPeerCount()
    local store = self:GetStore()
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    if not store or total == 0 or not GetGuildRosterInfo then return 0 end
    local count = 0
    for index = 1, total do
        local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(index)
        if online and GuildHelper:CanAccessValues(name, online) and type(name) == "string" and not self:IsOwnSender(name) then
            local entry = store[self:GetKey(name)]
            if entry and type(entry.version) == "string" and entry.version ~= "" then count = count + 1 end
        end
    end

    return count
end

function Sync:GetDeprecateQuorum()
    return self:GetOnlineKnownPeerCount() < 6 and 2 or 3
end

function Sync:IsSenderInGuild(sender)
    if type(sender) ~= "string" or sender == "" then return false end
    local Members = GuildHelper.Members
    if Members and Members.IsInGuildByName and Members.list and #Members.list > 0 then
        return Members:IsInGuildByName(sender)
    end
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    if total == 0 or not GetGuildRosterInfo then return false end
    local targetKey = self:GetKey(sender)
    for index = 1, total do
        local name = GetGuildRosterInfo(index)
        if GuildHelper:CanAccessValue(name) and type(name) == "string" and self:GetKey(name) == targetKey then
            return true
        end
    end

    return false
end

function Sync:IsDeveloperSender(sender)
    return GuildHelper.FeedbackShare ~= nil and GuildHelper.FeedbackShare.IsDeveloperName ~= nil and GuildHelper.FeedbackShare:IsDeveloperName(sender) == true
end

function Sync:CountRecentDeprecatePeers(key, now)
    local bucket = self.deprecateHeard[key]
    if not bucket then return 0 end
    local count = 0
    for senderKey, stamp in pairs(bucket) do
        if now - stamp > self.DEPRECATE_COOLDOWN then
            bucket[senderKey] = nil
        else
            count = count + 1
        end
    end

    return count
end

function Sync:RecordDeprecateHeard(key, senderKey, now)
    local bucket = self.deprecateHeard[key]
    if not bucket then
        local keys = 0
        for existingKey in pairs(self.deprecateHeard) do
            if self:CountRecentDeprecatePeers(existingKey, now) == 0 then
                self.deprecateHeard[existingKey] = nil
            else
                keys = keys + 1
            end
        end
        if keys >= self.DEPRECATE_MAX_KEYS then return end
        bucket = {}
        self.deprecateHeard[key] = bucket
    end
    bucket[senderKey] = now
end

function Sync:ScheduleDeprecateNotice()
    local dep = self.DEPRECATE
    if type(dep) ~= "table" or type(dep.min) ~= "string" or self.disabled or not IsInGuild() then return end
    if not self:IsVersionAtLeast(GuildHelper:GetVersion(), dep.min) then return end
    local reason = self:SanitizeDeprecateReason(dep.reason or "")
    local key = dep.min .. "\0" .. reason
    local now = GetTime()
    if self.deprecatePending or (self.lastDeprecateSent and now - self.lastDeprecateSent < self.DEPRECATE_COOLDOWN) then return end
    if self:CountRecentDeprecatePeers(key, now) >= self.DEPRECATE_CANCEL_COUNT then return end
    local guild = self:GetGuildKey()
    if not guild then return end
    self.deprecatePending = true
    C_Timer.After(2 + random() * 14, function()
        Sync.deprecatePending = nil
        if Sync.disabled or Sync:GetGuildKey() ~= guild then return end
        local cur = Sync.DEPRECATE
        if type(cur) ~= "table" or cur.min ~= dep.min then return end
        local ts = GetTime()
        if Sync:CountRecentDeprecatePeers(key, ts) >= Sync.DEPRECATE_CANCEL_COUNT then return end
        Sync.lastDeprecateSent = ts
        Sync:Send(format("VD~%s~%s", dep.min, reason), "VD", nil, guild)
    end)
end

function Sync:MaybeNotifyDeprecatedPeer(sender)
    local dep = self.DEPRECATE
    if type(dep) ~= "table" or type(dep.min) ~= "string" or self.disabled then return end
    local ver = self:GetSenderVersion(sender)
    local cmp = self:CompareVersion(ver, dep.min)
    if cmp ~= nil and cmp < 0 then self:ScheduleDeprecateNotice() end
end

function Sync:OnDeprecateMessage(message, sender)
    if self.disabled or self:IsOwnSender(sender) then return end
    local minVer, rawReason = message:match("^VD~(%d+%.%d+%.%d+)~(.*)$")
    if not minVer or #minVer > 24 or not self:ParseVersion(minVer) then return end
    if not self:IsSenderInGuild(sender) then return end
    local byDev = self:IsDeveloperSender(sender)
    local senderVer = self:GetSenderVersion(sender)
    if not byDev and not self:IsVersionAtLeast(senderVer, minVer) then return end
    local reason = self:SanitizeDeprecateReason(rawReason)
    local key = minVer .. "\0" .. reason
    local senderKey = self:GetKey(sender)
    self:RecordDeprecateHeard(key, senderKey, GetTime())
    local ownVer = GuildHelper:GetVersion()
    local cmp = self:CompareVersion(ownVer, minVer)
    if cmp == nil or cmp >= 0 then return end
    if self.sessionUnlockedMin and self:CompareVersion(minVer, self.sessionUnlockedMin) <= 0 then return end
    local votes = self.deprecateVotes[key]
    if not votes then
        local keyCount = 0
        for _ in pairs(self.deprecateVotes) do keyCount = keyCount + 1 end
        if keyCount >= self.DEPRECATE_MAX_KEYS then return end
        votes = {}
        self.deprecateVotes[key] = votes
    end
    votes[senderKey] = true
    local count = 0
    for _ in pairs(votes) do count = count + 1 end
    if byDev or count >= self:GetDeprecateQuorum() then
        self:ActivateDeprecateBlock(minVer, reason, count, byDev)
    end
end

function Sync:ActivateDeprecateBlock(minVer, reason, count, byDev, skipPersist)
    local block = {
        min = minVer,
        reason = self:SanitizeDeprecateReason(reason or ""),
        at = time(),
        count = count or 1,
        byDev = byDev and true or nil,
    }
    if not skipPersist then
        GHTAB = GHTAB or {}
        GHTAB.SYNCBLOCK = block
    end
    self:ShutdownSync(block)
end

function Sync:ShutdownSync(block, silent)
    self.disabled = true
    self.activeBlock = block
    self.bundle = nil
    wipe(self.queue)
    if self.eventsFrame then self.eventsFrame:UnregisterEvent("CHAT_MSG_ADDON") end
    if GuildHelper.Feedback and GuildHelper.Feedback.DisableSync then GuildHelper.Feedback:DisableSync() end
    if GuildHelper.Window and GuildHelper.Window.UpdateDeprecateBanner then GuildHelper.Window:UpdateDeprecateBanner() end
    if not silent then self:PrintDeprecateNotice(block) end
end

function Sync:CheckPersistedBlock()
    local block = GHTAB and GHTAB.SYNCBLOCK
    if type(block) ~= "table" or type(block.min) ~= "string" or not self:ParseVersion(block.min) then
        if GHTAB and GHTAB.SYNCBLOCK ~= nil then GHTAB.SYNCBLOCK = nil end

        return false
    end
    local ownVer = GuildHelper:GetVersion()
    local cmp = self:CompareVersion(ownVer, block.min)
    if cmp ~= nil and cmp >= 0 then
        GHTAB.SYNCBLOCK = nil

        return false
    end
    if type(block.at) ~= "number" or time() - block.at >= self.DEPRECATE_TTL then
        GHTAB.SYNCBLOCK = nil

        return false
    end
    self.disabled = true
    self.activeBlock = block

    return true
end

function Sync:RegisterSyncPrefix()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(self.PREFIX)
    elseif RegisterAddonMessagePrefix then
        RegisterAddonMessagePrefix(self.PREFIX)
    end
end

function Sync:UnlockSync()
    if not self.disabled then
        print("|cffff8000[GuildHelper]|r " .. GuildHelper:Trans("LID_SYNCDEPRECATE_NOTBLOCKED"))

        return
    end
    self.sessionUnlockedMin = self.activeBlock and self.activeBlock.min or nil
    if GHTAB then GHTAB.SYNCBLOCK = nil end
    self.disabled = false
    self.activeBlock = nil
    self.deprecatePrinted = nil
    self:RegisterSyncPrefix()
    if self.eventsFrame then self.eventsFrame:RegisterEvent("CHAT_MSG_ADDON") end
    if GuildHelper.Feedback and GuildHelper.Feedback.EnableSync then GuildHelper.Feedback:EnableSync() end
    if GuildHelper.Window and GuildHelper.Window.UpdateDeprecateBanner then GuildHelper.Window:UpdateDeprecateBanner() end
    print("|cff33cc66[GuildHelper]|r " .. GuildHelper:Trans("LID_SYNCDEPRECATE_UNLOCKED"))
    self:ScheduleInfo(2)
    C_Timer.After(4, function()
        if not Sync.disabled and IsInGuild() then
            Sync:Send("Q")
            if GuildHelper.Feedback and GuildHelper.Feedback.Request then GuildHelper.Feedback:Request() end
        end
    end)
end

function Sync:IsSupportedVersion(version)
    local major = self:GetVersionMajor(version)

    return major ~= nil and major >= self.MIN_SYNC_MAJOR
end

function Sync:GetSenderSupport(sender)
    if type(sender) ~= "string" or sender == "" then return nil end
    if self:IsOwnSender(sender) then return true end
    local major = self:GetVersionMajor(self:GetSenderVersion(sender))
    if major == nil then return nil end

    return major >= self.MIN_SYNC_MAJOR
end

function Sync:IsLegacySender(sender)
    return self:GetSenderSupport(sender) == false
end

function Sync:IsModernSender(sender)
    return self:GetSenderSupport(sender) == true
end

function Sync:IsLegacyQuery(message, prefix)
    if type(message) ~= "string" or message == "" then return false end
    if GuildHelper.Feedback and prefix == GuildHelper.Feedback.PREFIX then
        local head = strsub(message, 1, 2)

        return head == "Q~" or head == "X~" or head == "G~"
    end
    if prefix ~= nil and prefix ~= self.PREFIX then return false end
    if message == "Q" or message == "BK~Q" or message == "F~Q" or message == "P?" or message == "BR~Q" or message == "GR~Q" or message == "GS~Q" or message == "GSL~Q" or message == "GSC~Q" then
        return true
    end
    local head2 = strsub(message, 1, 2)
    if head2 == "O?" or head2 == "H?" then return true end
    if strsub(message, 1, 3) == "P?~" then return true end
    if message == "EV~Q" or strsub(message, 1, 5) == "EV~Q~" then return true end
    if message == "RQ~Q" or strsub(message, 1, 5) == "RQ~Q~" then return true end
    if message == "RH~Q" or strsub(message, 1, 5) == "RH~Q~" then return true end

    return false
end

function Sync:ShouldIgnoreSenderMessage(sender, message, prefix)
    if type(sender) ~= "string" or sender == "" or self:IsOwnSender(sender) then return false end
    local support = self:GetSenderSupport(sender)
    if support == false then
        self.traffic.legacyDropped = (self.traffic.legacyDropped or 0) + 1
        if not self.disabled and GuildHelper.NotifyOutdatedPeer then GuildHelper:NotifyOutdatedPeer("GUILD") end

        return true
    end
    if support == nil and self:IsLegacyQuery(message, prefix) then
        self.traffic.unknownQueryDropped = (self.traffic.unknownQueryDropped or 0) + 1

        return true
    end

    return false
end

function Sync:ApplyVersionMessage(sender, message)
    if type(sender) ~= "string" or type(message) ~= "string" or self:IsOwnSender(sender) then return false end
    local version = message:match("^V~([%w%.%-]+)$")
    if not version or #version > 24 then return false end
    local shortName = strsplit("-", sender)
    local entry = self:GetEntry(shortName)
    if entry and entry.version ~= version then
        entry.version = version
        self:Notify()
    end

    return true
end

function Sync:FormatBytes(bytes)
    bytes = bytes or 0
    if bytes < 1024 then return format("%d B", bytes) end
    if bytes < 1048576 then return format("%.1f KB", bytes / 1024) end

    return format("%.2f MB", bytes / 1048576)
end

function Sync:TrackBurst(now, sec, category, senderKey)
    local t = self.traffic
    local clock = date and date("%H:%M:%S") or ""
    if sec ~= t.ghSec then
        if t.activeBurst and sec - t.activeBurst.lastActiveSec > 3 then
            t.activeBurst = nil
        end
        t.ghSec = sec
        t.ghSecCount = 0
        wipe(t.ghSecCats)
        wipe(t.ghSecSenders)
    end

    t.ghSecCount = t.ghSecCount + 1
    t.ghSecCats[category] = (t.ghSecCats[category] or 0) + 1
    if senderKey then t.ghSecSenders[senderKey] = (t.ghSecSenders[senderKey] or 0) + 1 end
    if t.ghSecCount > t.ghPeak then
        t.ghPeak = t.ghSecCount
        t.ghPeakClock = clock
        t.ghPeakCat = category
    end

    local burst = t.activeBurst
    if not burst and t.ghSecCount >= 10 then
        local trigger, fallback
        for index = #t.queries, 1, -1 do
            local q = t.queries[index]
            if now - q.t <= 20 then
                if not fallback then fallback = q end
                if q.cat == category then
                    trigger = q
                    break
                end
            end
        end
        trigger = trigger or fallback

        burst = {
            startT = now,
            startClock = clock,
            endT = now,
            endClock = clock,
            lastActiveSec = sec,
            peakRate = t.ghSecCount,
            totalMsgs = t.ghSecCount,
            cats = {},
            senders = {},
            senderCount = 0,
            trigger = trigger,
        }
        for k, v in pairs(t.ghSecCats) do burst.cats[k] = v end
        for k, v in pairs(t.ghSecSenders) do
            burst.senders[k] = v
            burst.senderCount = burst.senderCount + 1
        end
        t.activeBurst = burst
        tinsert(t.bursts, burst)
        if #t.bursts > 15 then tremove(t.bursts, 1) end
    elseif burst then
        burst.totalMsgs = burst.totalMsgs + 1
        burst.cats[category] = (burst.cats[category] or 0) + 1
        if senderKey then
            if not burst.senders[senderKey] and burst.senderCount < 250 then
                burst.senders[senderKey] = 1
                burst.senderCount = burst.senderCount + 1
            elseif burst.senders[senderKey] then
                burst.senders[senderKey] = burst.senders[senderKey] + 1
            end
        end
        if t.ghSecCount >= 5 then
            burst.lastActiveSec = sec
            burst.endT = now
            burst.endClock = clock
        end
        if t.ghSecCount > burst.peakRate then burst.peakRate = t.ghSecCount end
    end
end

function Sync:RecordMessage(category, field, prefix, message, channel, sender)
    local stats = self:Count(category, field)
    local bytes = type(message) == "string" and #message or 0
    if field == "sent" then
        stats.txBytes = stats.txBytes + bytes
    else
        stats.rxBytes = stats.rxBytes + bytes
    end

    local ch = type(channel) == "string" and channel ~= "" and channel or "?"
    stats.channels[ch] = (stats.channels[ch] or 0) + 1

    local now = GetTime()
    local sec = floor(now)
    if stats.secTime == sec then
        stats.secCount = stats.secCount + 1
    else
        stats.secTime = sec
        stats.secCount = 1
    end
    if stats.secCount > stats.peak then stats.peak = stats.secCount end

    local subKey, isQuery = self:GetSubType(category, prefix, message)
    local sub = stats.subs[subKey]
    if not sub then
        if stats.subCount >= 40 then
            subKey = "(other)"
            sub = stats.subs[subKey]
        end
        if not sub then
            sub = {sent = 0, received = 0, txBytes = 0, rxBytes = 0, dupes = 0}
            stats.subs[subKey] = sub
            stats.subCount = stats.subCount + 1
        end
    end
    sub[field] = sub[field] + 1
    if field == "sent" then
        sub.txBytes = sub.txBytes + bytes
    else
        sub.rxBytes = sub.rxBytes + bytes
    end

    local senderKey
    if field == "received" and type(sender) == "string" and category ~= "addons" then
        senderKey = self:GetKey(sender)
        if stats.senders[senderKey] then
            stats.senders[senderKey] = stats.senders[senderKey] + 1
        elseif stats.senderCount < 250 then
            stats.senders[senderKey] = 1
            stats.senderCount = stats.senderCount + 1
        end
    end

    if field == "received" and type(message) == "string" and category ~= "addons" and category ~= "map" and category ~= "mapmu" then
        local t = self.traffic
        if now - t.recentSwapAt >= 60 or t.recentCount >= 2000 then
            t.recentPrev = t.recentCur
            t.recentCur = {}
            t.recentCount = 0
            t.recentSwapAt = now
        end
        local fp = self:GetDedupeKey(category, prefix, message)
        if t.recentCur[fp] or t.recentPrev[fp] then
            stats.dupes = stats.dupes + 1
            sub.dupes = sub.dupes + 1
        end
        if not t.recentCur[fp] then
            t.recentCur[fp] = true
            t.recentCount = t.recentCount + 1
        end
    end

    if category ~= "addons" and category ~= "none" and category ~= "mapmu" then
        if isQuery then
            local q = {
                t = now,
                clock = date and date("%H:%M:%S") or "",
                cat = category,
                dir = field == "sent" and "TX" or "RX",
                sub = subKey,
                sender = field == "sent" and "self" or (sender and strsplit("-", sender) or "?"),
                senderKey = senderKey,
                payload = type(message) == "string" and strsub(message, 1, 48) or "",
            }
            tinsert(self.traffic.queries, q)
            if #self.traffic.queries > 50 then tremove(self.traffic.queries, 1) end
        end
        self:TrackBurst(now, sec, category, senderKey)
    end
end

function Sync:Transmit(message, prefix, target)
    if self.disabled then return true end
    local ok, result = false, nil
    local channel = type(target) == "string" and "WHISPER" or (target and "CHANNEL" or "GUILD")
    local category = self:GetCategory(prefix or self.PREFIX, message, channel)
    if channel == "GUILD" and category and self.muted[category] then
        if self.debug then print("MUTED", prefix or self.PREFIX, channel) end

        return true
    end
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        ok, result = pcall(C_ChatInfo.SendAddonMessage, prefix or self.PREFIX, message, channel, target)
    elseif SendAddonMessage then
        ok, result = pcall(SendAddonMessage, prefix or self.PREFIX, message, channel, target)
    end

    if (prefix or self.PREFIX) == self.PREFIX and strsub(message, 1, 2) == "M~" then
        self:Trace("Versand:", message, ok and "API-Ergebnis:" or "API-Fehler:", tostring(result))
    end
    if self.debug then
        local command, id = message:match("^F~([AW])~[^~]+~([^~]+)")
        if command then self:Trace("Gruppenanmeldung Versand:", command, id, ok and "API-Ergebnis:" or "API-Fehler:", ok and tostring(result) or "") end
    end
    if not ok or result == false then return false end
    local codes = Enum and Enum.SendAddonMessageResult
    if type(result) == "number" and codes then return result == codes.Success end

    return true
end

function Sync:SchedulePump()
    if #self.queue == 0 or self.pumpTimer then return end
    self.pumpTimer = true
    local delay = max(0.05, 1 - self.tokens)
    C_Timer.After(delay, function()
        Sync.pumpTimer = false
        Sync:Pump(0)
    end)
end

function Sync:Pump(elapsed)
    if self.disabled then
        wipe(self.queue)

        return
    end
    local now = GetTime()
    if (elapsed == nil or elapsed == 0) and self.lastPump then
        elapsed = max(0, now - self.lastPump)
    end
    self.lastPump = now
    self.tokens = min(self.BURST, self.tokens + (elapsed or 0))
    if #self.queue == 0 then return end
    if not IsInGuild() then
        for index = #self.queue, 1, -1 do
            if self.queue[index].target == nil then tremove(self.queue, index) end
        end

        if #self.queue == 0 then return end
    end

    while self.tokens >= 1 and #self.queue > 0 do
        local item = self.queue[1]
        if item.bankRank and GuildHelper.Bank and not GuildHelper.Bank:CanTransmit(item.message, item.target, item.bankRank) then
            tremove(self.queue, 1)
        elseif item.guild and item.guild ~= self:GetGuildKey() then
            tremove(self.queue, 1)
        elseif not self:Transmit(item.message, item.prefix, item.target) then
            item.tries = item.tries + 1
            if item.tries >= self.MAXTRIES then tremove(self.queue, 1) end
            self.tokens = 0
            self:SchedulePump()

            return
        else
            tremove(self.queue, 1)
            self.tokens = self.tokens - 1
        end
    end
    self:SchedulePump()
end

function Sync:SendAvatar(full)
    local sex = UnitSex("player")
    if not GuildHelper:CanAccessValues(sex) or (sex ~= 2 and sex ~= 3) then return end
    local _, race = UnitRace("player")
    if GuildHelper:CanAccessValues(race) and type(race) == "string" and race:match("^[A-Za-z]+$") and #race <= 32 then
        race = race:lower()
        self:Trace("Volksavatar senden:", race, sex)
        self:SendChanged(format("R~%s~%d", race, sex), "R", full)
    else
        self:SendChanged(format("R~%d", sex), "R", full)
    end
end

function Sync:SendInfo(force)
    if self.disabled or not IsInGuild() then return end
    self.lastGuildKey = self:GetGuildKey()
    local now = GetTime()
    if not force and now - self.lastSend < self.SEND_THROTTLE then
        self:ScheduleInfo(self.SEND_THROTTLE - (now - self.lastSend) + 1)

        return
    end

    self.lastSend = now
    local full = force or self.answerPending
    self.answerPending = nil
    local ownBundle = full and self.bundle == nil
    if ownBundle then self.bundle = {} end
    local version = GuildHelper:GetVersion()
    if type(version) == "string" and version ~= "" then self:SendChanged("V~" .. version, "V", full) end
    local message = self:BuildInfo()
    local name = self:GetOwnName()
    if name then self:Parse(name, message, true) end
    self:SendChanged(message, "I", full)
    if full and name and GuildHelper.Recipes then GuildHelper.Recipes:ReplayRemovals(self:GetData(name)) end
    self:SendSpecs(full)
    self:SendAvatar(full)
    if GuildHelper.Layer then GuildHelper.Layer:Send(full) end
    if ownBundle then self:FlushBundle() end
    if GuildHelper.Bridge then GuildHelper.Bridge:SendMember(false) end
end

function Sync:ScheduleInfo(delay)
    if self.pending then return end
    self.pending = true
    C_Timer.After(delay, function()
        Sync.pending = false
        Sync:SendInfo()
    end)
end

function Sync:OnMessage(message, channel, sender)
    if self.disabled then return end
    if (channel ~= "GUILD" and channel ~= "WHISPER" and channel ~= "RAID") or type(message) ~= "string" or type(sender) ~= "string" then return end
    if not GuildHelper:CanAccessValues(message, sender) then
        self:Trace("Gildennachricht vom Client gesperrt")

        return
    end
    if channel == "GUILD" then
        if strsub(message, 1, 3) == "VD~" then
            self:OnDeprecateMessage(message, sender)

            return
        end
        if strsub(message, 1, 2) == "V~" then
            self:ApplyVersionMessage(sender, message)
            self:MaybeNotifyDeprecatedPeer(sender)
            if GuildHelper.History and not self:IsLegacySender(sender) then GuildHelper.History:Heard(sender) end

            return
        end
        if strsub(message, 1, 3) == "QB^" then
            self:OnBundle(message, channel, sender)

            return
        end
    end
    self:MaybeNotifyDeprecatedPeer(sender)
    if self:ShouldIgnoreSenderMessage(sender, message, self.PREFIX) then return end
    if channel == "RAID" then
        if strsub(message, 1, 5) == "RH~R~" and GuildHelper.RaidHistory then
            GuildHelper.RaidHistory:OnMessage(message, sender, channel)
        end

        return
    end
    if channel == "GUILD" and GuildHelper.History then GuildHelper.History:Heard(sender) end
    if strsub(message, 1, 3) == "BK~" and GuildHelper.Bank then
        GuildHelper.Bank:OnMessage(message, channel, sender)
        return
    end
    if channel == "WHISPER" then
        if strsub(message, 1, 1) == "P" and GuildHelper.Recipes then
            GuildHelper.Recipes:OnMessage(message, strsplit("-", sender), nil, channel, sender)
        end

        return
    end
    if channel ~= "GUILD" then return end
    if strsub(message, 1, 3) == "EV~" and GuildHelper.Events then
        GuildHelper.Events:OnMessage(message, sender)

        return
    end
    if strsub(message, 1, 3) == "RQ~" and GuildHelper.Requests then
        GuildHelper.Requests:OnMessage(message, sender)

        return
    end
    if strsub(message, 1, 3) == "GL~" and GuildHelper.Log then
        GuildHelper.Log:OnMessage(message, sender)

        return
    end
    if strsub(message, 1, 3) == "RH~" and GuildHelper.RaidHistory then
        GuildHelper.RaidHistory:OnMessage(message, sender, channel)

        return
    end
    if strsub(message, 1, 3) == "RL~" and GuildHelper.RaidLoot then
        GuildHelper.RaidLoot:OnMessage(message, sender)

        return
    end
    if strsub(message, 1, 3) == "HC~" and GuildHelper.Hardcore then
        GuildHelper.Hardcore:OnMessage(message, sender)

        return
    end
    if strsub(message, 1, 3) == "PL~" and GuildHelper.Polls then
        GuildHelper.Polls:OnMessage(message, sender)

        return
    end
    if strsub(message, 1, 3) == "SQ~" and GuildHelper.Groups then
        GuildHelper.Groups:OnSharedQuests(message, sender)

        return
    end
    if strsub(message, 1, 3) == "GW~" and GuildHelper.Groups then
        GuildHelper.Groups:OnWatchMessage(message, sender)

        return
    end
    if strsub(message, 1, 3) == "BR~" and GuildHelper.Bridge then
        GuildHelper.Bridge:OnGuildMessage(message, sender)

        return
    end
    if strsub(message, 1, 3) == "GR~" and GuildHelper.Bridge then
        GuildHelper.Bridge:OnLiveRepeatMessage(message, sender)

        return
    end
    if strsub(message, 1, 3) == "GS~" and GuildHelper.Bridge then
        GuildHelper.Bridge:OnSettingsMessage(message, sender)

        return
    end
    if strsub(message, 1, 4) == "GSL~" and GuildHelper.Bridge then
        GuildHelper.Bridge:OnLinksMessage(message, sender)

        return
    end
    if strsub(message, 1, 4) == "GSC~" and GuildHelper.Bridge then
        GuildHelper.Bridge:OnCommunityMessage(message, sender)

        return
    end
    if strsub(message, 1, 2) == "F~" and GuildHelper.Groups then
        GuildHelper.Groups:OnMessage(message, sender)

        return
    end
    if strsub(message, 1, 1) == "O" and GuildHelper.Orders then
        GuildHelper.Orders:OnMessage(message, sender)

        return
    end
    local shortName = strsplit("-", sender)
    local senderKey = self:GetKey(shortName)
    local playerKey = self:GetKey(UnitName("player") or "")
    if senderKey:match("^%S+") == playerKey:match("^%S+") then
        local ownName = self:GetOwnName()
        if ownName and senderKey == self:GetKey(ownName) then return end
    end
    local kind = strsub(message, 1, 1)
    if kind == "I" then
        self:Parse(shortName, message)
    elseif kind == "S" then
        self:ParseSpecs(shortName, message)
    elseif kind == "T" then
        local entry = self:GetEntry(shortName)
        if entry then
            entry.twitch = strsub(message, 3)
            self:Notify()
        end
    elseif kind == "M" then
        local entry = self:GetEntry(shortName)
        if entry then
            local newMain = strsub(message, 3)
            local changed = entry.main ~= newMain
            entry.main = newMain
            self:Trace("M empfangen:", shortName, "Main:", entry.main ~= "" and entry.main or "(leer)")
            local shared = self:ShareAccountMain(shortName)
            self:Notify(changed or shared)
        end
    elseif kind == "A" then
        local names = strsub(message, 2, 2) == "~" and GuildHelper.Specs:ParseAccountNames(strsub(message, 3))
        local entry = names and self:GetEntry(shortName)
        if entry then
            local changed = not self.SameList(entry.account, names)
            entry.account = names
            local shared = self:ShareAccountMain(shortName)
            self:Notify(changed or shared)
        end
    elseif kind == "R" then
        if #message > 36 then return end
        local race, sex = message:match("^R~([a-z]+)~([23])$")
        sex = sex or message:match("^R~([23])$")
        if not sex then return end
        local entry = self:GetEntry(shortName)
        local gender = sex == "2" and "male" or "female"
        self:Trace("Volksavatar empfangen:", shortName, race, gender)
        if entry and (entry.portraitGender ~= gender or (race and entry.portraitRace ~= race)) then
            entry.portraitRace = race or entry.portraitRace
            entry.portraitGender = gender
            self:Notify()
        end
    elseif kind == "L" and GuildHelper.Layer then
        GuildHelper.Layer:OnMessage(shortName, message)
    elseif kind == "H" and GuildHelper.History then
        GuildHelper.History:OnMessage(message, sender)
    elseif kind == "P" and GuildHelper.Recipes then
        GuildHelper.Recipes:OnMessage(message, shortName, nil, channel, sender)
    elseif message == "Q" then
        if GuildHelper.Bridge then GuildHelper.Bridge:OnQuery() end
        self.answerPending = true
        self:ScheduleInfo(max(0, self.ANSWER_THROTTLE - (GetTime() - self.lastSend)) + self:ScaleJitter(2, 12, 0.5, 120))
    end
end

Sync.EMPTYWINDOW = 1.5
function Sync:IsOwnSender(sender)
    if type(sender) ~= "string" or sender == "" then return false end
    if self.ownKey == nil then
        local name = self:GetOwnName()
        self.ownKey = name and self:GetKey(name) or nil
    end
    if self.ownKey ~= nil and self:GetKey(sender) == self.ownKey then return true end
    if GuildHelper.Groups and GuildHelper.Groups.IsSelfName and GuildHelper.Groups:IsSelfName(sender) then return true end

    return false
end

function Sync:ShouldYieldReplay(sender)
    if type(sender) ~= "string" or sender == "" then return false end
    if self.ownKey == nil then
        local name = self:GetOwnName()
        self.ownKey = name and self:GetKey(name) or nil
    end
    local senderKey = self:GetKey(sender)
    if not senderKey or not self.ownKey or senderKey == self.ownKey then return false end

    return senderKey < self.ownKey
end

function Sync:WatchChat()
    if self.chatWatched then return end
    self.chatWatched = true
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        hooksecurefunc(C_ChatInfo, "SendAddonMessage", function(prefix, message, channel, target)
            if not GuildHelper:CanAccessValues(prefix, message, channel) or type(message) ~= "string" then return end
            local category = Sync:GetCategory(prefix, message, channel) or "addons"
            Sync:RecordMessage(category, "sent", prefix, message, channel)
            Sync.lastAddonSend = {tostring(prefix), tostring(channel), GetTime(), strsub(message, 1, 16), category}
            if Sync.debug then print("SEND", prefix, channel, target, strsub(message, 1, 16)) end
        end)
    end

    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_SYSTEM")
    frame:RegisterEvent("CHAT_MSG_ADDON")
    frame:SetScript("OnEvent", function(_, event, first, message, channel, sender)
        if event == "CHAT_MSG_ADDON" then
            if not GuildHelper:CanAccessValues(first, message, sender) or type(sender) ~= "string" or Sync:IsOwnSender(sender) then return end
            local ch = GuildHelper:CanAccessValue(channel) and channel or "?"
            Sync:RecordMessage(Sync:GetCategory(first, message, ch) or "addons", "received", first, message, ch, sender)

            return
        end

        if not GuildHelper:CanAccessValue(first) or first ~= "" then
            if GuildHelper:CanAccessValue(first) and type(first) == "string" then
                if ERR_CHAT_PLAYER_NOT_FOUND_S then
                    if not Sync.missingPlayerPattern then
                        Sync.missingPlayerPattern = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
                    end
                    local missing = first:match(Sync.missingPlayerPattern)
                    if missing and missing ~= "" then Sync:DropTarget(Sync.PREFIX, missing) end
                end
                if Sync.debug then print("RAW", format("%q", first)) end
            end

            return
        end

        if Sync.debug then print("RAW", "\"\"") end
        Sync:OnEmptyLine()
    end)
end

function Sync:OnEmptyLine()
    local last = self.lastAddonSend
    local recent = last and GetTime() - last[3] <= self.EMPTYWINDOW
    self:Count(recent and last[5] or "none", "empty")
    if not self.reportEmpty and not self.debug then return end
    if last then
        print(format("|cffff8000[GuildHelper Sync] Leere Systemzeile!|r Letzte Addon-Nachricht: %s %s vor %.1f s: %s", last[1], last[2], GetTime() - last[3], last[4]))
    else
        print("|cffff8000[GuildHelper Sync] Leere Systemzeile!|r Keine Addon-Nachricht seit Start der Beobachtung")
    end
end

function Sync:LoadMuted()
    local muted = GuildHelper:GetConfig("SYNCMUTED", {})
    if type(muted) ~= "table" then
        muted = {}
        GuildHelper:SetConfig("SYNCMUTED", muted)
    end

    self.muted = muted
    local count = 0
    for _ in pairs(muted) do count = count + 1 end
    if count > 0 then print(format("|cffff8000[GuildHelper Sync]|r %d Nachrichtentyp(en) an die Gilde abgeschaltet (/ghmute)", count)) end
end

function Sync:Init()
    self:LoadMuted()
    self:WatchChat()
    GuildHelper:AddSlash("ghmute", function() if GuildHelper.SyncDebug then GuildHelper.SyncDebug:Toggle() end end)
    GuildHelper:AddSlash("ghreport", function() if GuildHelper.SyncDebug then GuildHelper.SyncDebug:ShowReport() end end)
    GuildHelper:AddSlash("ghsyncunlock", function() Sync:UnlockSync() end)
    GuildHelper:AddSlash("ghdeprecatetest", function(msg)
        if not GuildHelper:IsDeveloper() then return end
        local minVer, reason = tostring(msg or ""):match("^%s*(%d+%.%d+%.%d+)%s*(.-)%s*$")
        if not minVer then
            minVer = "9.9.9"
            reason = "NET"
        elseif reason == "" then
            reason = "NET"
        end
        Sync:ActivateDeprecateBlock(minVer, reason, 3, false, true)
    end)
    GuildHelper:AddSlash("ghsyncdebug", function()
        Sync.debug = not Sync.debug
        print("[GuildHelper Sync]", Sync.debug and "Debug an" or "Debug aus")
        if Sync.debug then
            Sync:SendSpecs(true)
            Sync:SendAvatar(true)
            Sync:Send("Q")
        end
    end)

    local events = CreateFrame("Frame")
    self.eventsFrame = events
    events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    events:RegisterEvent("SKILL_LINES_CHANGED")
    events:RegisterEvent("PLAYER_GUILD_UPDATE")
    events:RegisterEvent("GUILD_ROSTER_UPDATE")
    events:SetScript("OnEvent", function(_, event, prefix, message, channel, sender)
        if event == "CHAT_MSG_ADDON" then
            if prefix == Sync.PREFIX then Sync:OnMessage(message, channel, sender) end
        elseif event == "GUILD_ROSTER_UPDATE" then
            Sync.guildKeyCache.time = nil
            Sync.onlineCache.time = 0
            if Sync.disabled then return end
            if GuildHelper.Specs:MigrateMain() then Sync:SendSpecs() end
            if Sync.lastAccount == nil then
                GuildHelper.Specs:RecordCharacter()
                Sync:SendAccount()
            end
        else
            if event == "PLAYER_GUILD_UPDATE" then
                if prefix and prefix ~= "player" then return end
                local prevGuild = Sync.lastGuildKey
                Sync.guildKeyCache.time = nil
                Sync.onlineCache.time = 0
                local newGuild = Sync:GetGuildKey()
                if newGuild == prevGuild then return end
                Sync.lastGuildKey = newGuild
                Sync.ownNameCache = nil
                Sync.ownKey = nil
                Sync.lastAccount = nil
                wipe(Sync.sent)
            end
            if Sync.disabled then return end
            if event == "SKILL_LINES_CHANGED" then
                Sync.ownProfCache, Sync.ownProfTime = nil, nil
                if GuildHelper.Recipes then
                    local name = Sync:GetOwnName()
                    local entry = name and Sync:GetData(name)
                    if entry and entry.recipes and next(entry.recipes) and GuildHelper.Recipes:Prune(entry, Sync:GetOwnProfessions(true), true) then
                        Sync:Notify()
                    end
                end
            end
            Sync:ScheduleInfo(5)
        end
    end)

    if self:CheckPersistedBlock() then
        if GuildHelper.Window and GuildHelper.Window.UpdateDeprecateBanner then GuildHelper.Window:UpdateDeprecateBanner() end
        C_Timer.After(6, function()
            if Sync.disabled and Sync.activeBlock then Sync:PrintDeprecateNotice(Sync.activeBlock) end
        end)

        return
    end

    self:RegisterSyncPrefix()
    events:RegisterEvent("CHAT_MSG_ADDON")

    self.bundle = {}
    C_Timer.After(self.BUNDLEDELAY, function() Sync:FlushBundle() end)
    C_Timer.After(8, function()
        Sync:SendInfo(true)
        Sync:Send("Q")
    end)
end
