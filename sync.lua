local _, GuildHelper = ...
local Sync = {}
GuildHelper.Sync = Sync
Sync.PREFIX = "GuildHelper"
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
        if entry and entry.version and not self:SupportsBundle(entry.version) then return false end
    end

    return true
end

function Sync:FlushBundle()
    local parts = self.bundle
    self.bundle = nil
    if parts == nil or #parts == 0 then return end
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

function Sync:OnBundle(message, channel, sender)
    for part in strsub(message, 4):gmatch("[^%^]+") do
        if strsub(part, 1, 3) == "FB:" then
            if GuildHelper.Feedback then GuildHelper.Feedback:OnMessage(strsub(part, 4), channel, sender) end
        elseif part ~= "QB" then
            self:OnMessage(part, channel, sender)
        end
    end
end

function Sync:Send(message, key, prefix, guild, target)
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

Sync.CATEGORYHEADS = {QB = "bundle", BK = "bank", EV = "events", RQ = "requests", GL = "guildlog", RH = "raidhistory", RL = "raidloot", HC = "hardcore", PL = "polls", SQ = "groups", BR = "bridge", GR = "bridge", GS = "bridge", GSL = "bridge", GSC = "bridge", F = "groups"}
Sync.CATEGORYKINDS = {I = "info", S = "specs", T = "specs", M = "specs", A = "account", R = "avatar", V = "version", L = "layer", H = "history", P = "recipes", Q = "query", O = "orders"}
function Sync:GetCategory(prefix, message)
    local map = GuildHelper.GuildMap
    if map and prefix == map.prefix then return "map" end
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
        stats = {sent = 0, received = 0, empty = 0}
        self.stats[category] = stats
    end

    stats[field] = stats[field] + 1
end

function Sync:Transmit(message, prefix, target)
    local ok, result = false, nil
    local channel = type(target) == "string" and "WHISPER" or (target and "CHANNEL" or "GUILD")
    local category = self:GetCategory(prefix or self.PREFIX, message)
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
    if not IsInGuild() then return end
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
    local message = self:BuildInfo()
    local name = self:GetOwnName()
    if name then self:Parse(name, message, true) end
    self:SendChanged(message, "I", full)
    if name and GuildHelper.Recipes then GuildHelper.Recipes:ReplayRemovals(self:GetData(name)) end
    self:SendSpecs(full)
    self:SendAvatar(full)
    if GuildHelper.Layer then GuildHelper.Layer:Send(full) end
    local version = GuildHelper:GetVersion()
    if type(version) == "string" and version ~= "" then self:SendChanged("V~" .. version, "V", full) end
    if ownBundle then self:FlushBundle() end
    if GuildHelper.Bridge then GuildHelper.Bridge:SendMember() end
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
    if (channel ~= "GUILD" and channel ~= "WHISPER" and channel ~= "RAID") or type(message) ~= "string" or type(sender) ~= "string" then return end
    if not GuildHelper:CanAccessValues(message, sender) then
        self:Trace("Gildennachricht vom Client gesperrt")

        return
    end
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
    if channel ~= "GUILD" then return end
    if strsub(message, 1, 3) == "QB^" then
        self:OnBundle(message, channel, sender)

        return
    end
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
    elseif kind == "V" then
        local version = message:match("^V~([%w%.%-]+)$")
        local entry = version and #version <= 24 and self:GetEntry(shortName)
        if entry and entry.version ~= version then
            entry.version = version
            self:Notify()
        end
    elseif kind == "L" and GuildHelper.Layer then
        GuildHelper.Layer:OnMessage(shortName, message)
    elseif kind == "H" and GuildHelper.History then
        GuildHelper.History:OnMessage(message, sender)
    elseif kind == "P" and GuildHelper.Recipes then
        GuildHelper.Recipes:OnMessage(message, shortName)
    elseif message == "Q" then
        if GuildHelper.Bridge then GuildHelper.Bridge:OnQuery() end
        self.answerPending = true
        self:ScheduleInfo(max(0, self.ANSWER_THROTTLE - (GetTime() - self.lastSend)) + random(2, 12))
    end
end

Sync.EMPTYWINDOW = 1.5
function Sync:IsOwnSender(sender)
    if self.ownKey == nil then
        local name = self:GetOwnName()
        self.ownKey = name and self:GetKey(name) or nil
    end

    return self.ownKey ~= nil and self:GetKey(sender) == self.ownKey
end

function Sync:WatchChat()
    if self.chatWatched then return end
    self.chatWatched = true
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        hooksecurefunc(C_ChatInfo, "SendAddonMessage", function(prefix, message, channel, target)
            if not GuildHelper:CanAccessValues(prefix, message, channel) or type(message) ~= "string" then return end
            local category = Sync:GetCategory(prefix, message) or "addons"
            Sync:Count(category, "sent")
            Sync.lastAddonSend = {tostring(prefix), tostring(channel), GetTime(), strsub(message, 1, 16), category}
            if Sync.debug then print("SEND", prefix, channel, target, strsub(message, 1, 16)) end
        end)
    end

    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_SYSTEM")
    frame:RegisterEvent("CHAT_MSG_ADDON")
    frame:SetScript("OnEvent", function(_, event, first, message, _, sender)
        if event == "CHAT_MSG_ADDON" then
            if not GuildHelper:CanAccessValues(first, message, sender) or type(sender) ~= "string" or Sync:IsOwnSender(sender) then return end
            Sync:Count(Sync:GetCategory(first, message) or "addons", "received")

            return
        end

        if not GuildHelper:CanAccessValue(first) or first ~= "" then
            if Sync.debug and GuildHelper:CanAccessValue(first) and type(first) == "string" then print("RAW", format("%q", first)) end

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
    GuildHelper:AddSlash("ghsyncdebug", function()
        Sync.debug = not Sync.debug
        print("[GuildHelper Sync]", Sync.debug and "Debug an" or "Debug aus")
        if Sync.debug then
            Sync:SendSpecs(true)
            Sync:SendAvatar(true)
            Sync:Send("Q")
        end
    end)

    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(self.PREFIX)
    elseif RegisterAddonMessagePrefix then
        RegisterAddonMessagePrefix(self.PREFIX)
    end

    local events = CreateFrame("Frame")
    events:RegisterEvent("CHAT_MSG_ADDON")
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
            if GuildHelper.Specs:MigrateMain() then Sync:SendSpecs() end
            if Sync.lastAccount == nil then
                GuildHelper.Specs:RecordCharacter()
                Sync:SendAccount()
            end
        else
            if event == "PLAYER_GUILD_UPDATE" then
                Sync.guildKeyCache.time = nil
                Sync.ownNameCache = nil
                Sync.lastAccount = nil
                wipe(Sync.sent)
            end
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

    self.bundle = {}
    C_Timer.After(self.BUNDLEDELAY, function() Sync:FlushBundle() end)
    C_Timer.After(8, function()
        Sync:SendInfo(true)
        Sync:Send("Q")
    end)
end
