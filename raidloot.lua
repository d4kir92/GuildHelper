local _, GuildHelper = ...
local Sync = GuildHelper.Sync
local Groups = GuildHelper.Groups
local Members = GuildHelper.Members

local RaidLoot = {
    DEFAULTRAID = "default",
    MAXLIMIT = 3,
    REQUESTCOOLDOWN = 90,
    ANSWERCOOLDOWN = 300,
    SRKEEPDAYS = 30,
    CHECKCOOLDOWN = 15,
    ROLLDEFAULTSEC = 20,
    ATTUNEQUESTS = {
        {code = "O", label = "Ony", quests = {6502, 6602}},
        {code = "M", label = "MC", quests = {7848}},
        {code = "B", label = "BWL", quests = {7761}},
        {code = "N", label = "Naxx", quests = {9121, 9122, 9123}},
    },
    activeRoll = nil,
    checks = {},
    heardCfg = {},
    selectedRaid = "default",
    subTab = "sr",
}

GuildHelper.RaidLoot = RaidLoot

function RaidLoot:Now()
    return GetServerTime and GetServerTime() or time()
end

function RaidLoot:IsSoftReserveEnabled()
    return not (GuildHelper.Bridge and GuildHelper.Bridge.IsSoftReserveEnabled and not GuildHelper.Bridge:IsSoftReserveEnabled())
end

function RaidLoot:CleanText(text, limit)
    if type(text) ~= "string" then return "" end
    text = text:gsub("[~|;%c\r\n]", " "):gsub("%s+", " ")
    text = strtrim(text)
    if limit and #text > limit then text = strsub(text, 1, limit) end

    return text
end

function RaidLoot:MemberKey(name)
    if type(name) == "table" then name = name.name or name.short or name.key end
    if type(name) ~= "string" or name == "" then return nil end

    return Groups and Groups:Name(name) or strlower(strtrim(name))
end

function RaidLoot:OwnKey()
    return self:MemberKey(Sync:GetOwnName() or UnitName("player"))
end

function RaidLoot:OwnDisplayName()
    return Sync:GetOwnName() or UnitName("player") or "?"
end

function RaidLoot:GetStore()
    local guild = Sync:GetGuildKey()
    if guild ~= self.guild then
        self.guild = guild
        self.checks = {}
        self.lastRequest = nil
        self.lastAnswer = nil
        self.selectedRaid = self.DEFAULTRAID
    end
    if not guild then return nil end
    GHTAB = GHTAB or {}
    GHTAB.RAIDLOOT = GHTAB.RAIDLOOT or {}
    local store = GHTAB.RAIDLOOT[guild]
    if type(store) ~= "table" then
        store = {}
        GHTAB.RAIDLOOT[guild] = store
    end
    store.sr = type(store.sr) == "table" and store.sr or {}
    store.plusOne = type(store.plusOne) == "table" and store.plusOne or {}
    store.plusOneRev = tonumber(store.plusOneRev) or 0

    return store
end

function RaidLoot:GetRaidList(raidKey, create)
    local store = self:GetStore()
    if not store then return nil end
    raidKey = type(raidKey) == "string" and raidKey ~= "" and raidKey or self.DEFAULTRAID
    local list = store.sr[raidKey]
    if not list and create then
        list = {
            key = raidKey,
            limit = 1,
            locked = false,
            rev = 0,
            items = {},
        }
        store.sr[raidKey] = list
    end

    return list
end

function RaidLoot:GetRaidChoices()
    local choices = {{value = self.DEFAULTRAID, label = GuildHelper:Trans("LID_RAIDLOOTDEFAULT")}}
    local seen = {[self.DEFAULTRAID] = true}
    for _, entry in ipairs(Groups and Groups:GetList("S") or {}) do
        if entry.id and not seen[entry.id] then
            seen[entry.id] = true
            local label = Groups:GetActivityName(entry) .. " · " .. Groups:FormatWhen(entry.when)
            tinsert(choices, {value = entry.id, label = label})
        end
    end
    local store = self:GetStore()
    for key in pairs(store and store.sr or {}) do
        if not seen[key] then
            seen[key] = true
            tinsert(choices, {value = key, label = key})
        end
    end

    return choices
end

function RaidLoot:ParseItemInput(text)
    if type(text) ~= "string" then return nil, nil end
    text = strtrim(text)
    if text == "" then return nil, nil end
    local linkId, linkName = text:match("|Hitem:(%d+)[^|]*|h%[([^%]]+)%]|h")
    if linkId then return tonumber(linkId), self:CleanText(linkName, 60) end
    local numId = tonumber(text:match("^%d+$"))
    if numId and numId > 0 then
        local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(numId)) or (GetItemInfo and GetItemInfo(numId)) or ("Item #" .. numId)

        return numId, self:CleanText(name, 60)
    end

    return 0, self:CleanText(text, 60)
end

function RaidLoot:GetItemIcon(itemID)
    if type(itemID) == "number" and itemID > 0 then
        local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)) or (GetItemIcon and GetItemIcon(itemID))
        if icon then return icon end
    end

    return 134400
end

function RaidLoot:EncodePlayerSR(items)
    local parts = {}
    for _, item in ipairs(items or {}) do
        tinsert(parts, format("%d:%s", tonumber(item.id) or 0, self:CleanText(item.name or "", 40):gsub(":", " ")))
    end

    return table.concat(parts, ";")
end

function RaidLoot:DecodePlayerSR(text)
    local items = {}
    if type(text) ~= "string" or text == "" then return items end
    for token in (text .. ";"):gmatch("([^;]*);") do
        if token ~= "" and #items < self.MAXLIMIT then
            local idStr, name = token:match("^(%d+):(.*)$")
            local id = tonumber(idStr)
            name = self:CleanText(name or "", 60)
            if id and (id > 0 or name ~= "") then
                tinsert(items, {id = id, name = name ~= "" and name or ("Item #" .. id)})
            end
        end
    end

    return items
end

function RaidLoot:AddSoftReserve(raidKey, itemInput, targetName)
    if not self:IsSoftReserveEnabled() then return false, "LID_RAIDLOOTDISABLED" end
    local list = self:GetRaidList(raidKey, true)
    if not list then return false, "LID_NOGUILD" end
    local ownKey = self:OwnKey()
    local playerKey = targetName and self:MemberKey(targetName) or ownKey
    if not playerKey then return false, "LID_NOGUILD" end
    local isOfficer = GuildHelper:IsGuildOfficer()
    if playerKey ~= ownKey and not isOfficer then return false, "LID_RAIDLOOTLOCKED" end
    if list.locked and not isOfficer then return false, "LID_RAIDLOOTLOCKED" end
    local itemID, itemName = self:ParseItemInput(itemInput)
    if not itemName or itemName == "" then return false, "LID_RAIDLOOTBADITEM" end
    local slot = list.items[playerKey] or {name = targetName or self:OwnDisplayName(), rev = 0, list = {}}
    local limit = max(1, min(self.MAXLIMIT, tonumber(list.limit) or 1))
    if #slot.list >= limit then return false, "LID_RAIDLOOTLIMIT" end
    tinsert(slot.list, {id = itemID or 0, name = itemName})
    slot.name = targetName or slot.name or self:OwnDisplayName()
    slot.rev = max(self:Now(), (slot.rev or 0) + 1)
    list.items[playerKey] = slot
    self:BroadcastPlayerSR(list.key, playerKey, slot)
    self:Changed()

    return true
end

function RaidLoot:RemoveSoftReserve(raidKey, playerKey, index)
    local list = self:GetRaidList(raidKey, false)
    if not list or not playerKey then return false end
    local ownKey = self:OwnKey()
    local isOfficer = GuildHelper:IsGuildOfficer()
    if playerKey ~= ownKey and not isOfficer then return false end
    if list.locked and not isOfficer then return false end
    local slot = list.items[playerKey]
    if not slot or not slot.list or not slot.list[index] then return false end
    table.remove(slot.list, index)
    slot.rev = max(self:Now(), (slot.rev or 0) + 1)
    if #slot.list == 0 then
        slot.list = {}
    end
    self:BroadcastPlayerSR(list.key, playerKey, slot)
    self:Changed()

    return true
end

function RaidLoot:SetRaidConfig(raidKey, limit, locked)
    if not GuildHelper:IsGuildOfficer() then return false end
    local list = self:GetRaidList(raidKey, true)
    if not list then return false end
    list.limit = max(1, min(self.MAXLIMIT, tonumber(limit) or list.limit or 1))
    list.locked = locked == true
    list.rev = max(self:Now(), (list.rev or 0) + 1)
    self:BroadcastRaidConfig(list)
    self:Changed()

    return true
end

function RaidLoot:ClearRaidSR(raidKey)
    if not GuildHelper:IsGuildOfficer() then return false end
    local list = self:GetRaidList(raidKey, false)
    if not list then return false end
    local now = self:Now()
    for playerKey, slot in pairs(list.items) do
        slot.list = {}
        slot.rev = max(now, (slot.rev or 0) + 1)
        self:BroadcastPlayerSR(list.key, playerKey, slot)
    end
    self:Changed()

    return true
end

function RaidLoot:GetItemReservers(itemID, itemName, raidKey)
    if not self:IsSoftReserveEnabled() then return {} end
    local store = self:GetStore()
    if not store then return {} end
    local names, seen = {}, {}
    local lowName = type(itemName) == "string" and strlower(itemName) or nil
    local function scan(list)
        if not list or not list.items then return end
        for playerKey, slot in pairs(list.items) do
            for _, item in ipairs(slot.list or {}) do
                local match = (itemID and itemID > 0 and item.id == itemID) or (lowName and lowName ~= "" and strlower(item.name or "") == lowName)
                if match and not seen[playerKey] then
                    seen[playerKey] = true
                    tinsert(names, slot.name or playerKey)
                end
            end
        end
    end

    if raidKey then
        scan(store.sr[raidKey])
    else
        for _, list in pairs(store.sr) do scan(list) end
    end
    table.sort(names)

    return names
end

function RaidLoot:GetPlayerReserves(raidKey, playerName)
    if not self:IsSoftReserveEnabled() then return {} end
    local key = self:MemberKey(playerName)
    if not key then return {} end
    local list = self:GetRaidList(raidKey, false)
    local slot = list and list.items and list.items[key]
    local names = {}
    for _, item in ipairs(slot and slot.list or {}) do
        if item.name and item.name ~= "" then tinsert(names, item.name) end
    end

    return names
end

function RaidLoot:IsItemSoftReservedBy(itemID, playerName, itemName)
    if not self:IsSoftReserveEnabled() then return false end
    local key = self:MemberKey(playerName)
    if not key then return false end
    local store = self:GetStore()
    if not store then return false end
    local lowName = type(itemName) == "string" and strlower(itemName) or nil
    for _, list in pairs(store.sr) do
        local slot = list.items and list.items[key]
        if slot then
            for _, item in ipairs(slot.list or {}) do
                if (itemID and itemID > 0 and item.id == itemID) or (lowName and lowName ~= "" and strlower(item.name or "") == lowName) then
                    return true
                end
            end
        end
    end

    return false
end

function RaidLoot:CountActiveSR(raidKey)
    if not self:IsSoftReserveEnabled() then return 0 end
    local list = self:GetRaidList(raidKey or self.selectedRaid, false)
    if not list then return 0 end
    local total = 0
    for _, slot in pairs(list.items or {}) do
        total = total + #(slot.list or {})
    end

    return total
end

function RaidLoot:GetPlusOne(playerName)
    local store = self:GetStore()
    local key = self:MemberKey(playerName)
    if not store or not key then return 0 end

    return tonumber(store.plusOne[key]) or 0
end

function RaidLoot:SetPlusOne(playerName, count, fromRemote, rev)
    local store = self:GetStore()
    local key = self:MemberKey(playerName)
    if not store or not key then return false end
    if not fromRemote and not GuildHelper:IsGuildOfficer() then return false end
    count = max(0, floor(tonumber(count) or 0))
    local nextRev = rev or max(self:Now(), (store.plusOneRev or 0) + 1)
    if fromRemote and nextRev <= (store.plusOneRev or 0) then return false end
    store.plusOneRev = nextRev
    store.plusOne[key] = count > 0 and count or nil
    if not fromRemote and IsInGuild() then
        Sync:Send(format("RL~P1~%d~%s~%d", nextRev, key, count), "rl:p1:" .. key)
    end
    self:Changed()

    return true
end

function RaidLoot:ResetPlusOne(fromRemote, rev)
    local store = self:GetStore()
    if not store then return false end
    if not fromRemote and not GuildHelper:IsGuildOfficer() then return false end
    local nextRev = rev or max(self:Now(), (store.plusOneRev or 0) + 1)
    if fromRemote and nextRev <= (store.plusOneRev or 0) then return false end
    store.plusOneRev = nextRev
    wipe(store.plusOne)
    if not fromRemote and IsInGuild() then
        Sync:Send(format("RL~P1~%d~*RESET*~0", nextRev), "rl:p1:reset")
    end
    self:Changed()

    return true
end

function RaidLoot:BuildRollPattern()
    if self.rollPattern then return self.rollPattern end
    local tmpl = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    local escaped = tmpl:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    escaped = escaped:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    self.rollPattern = "^" .. escaped .. "$"

    return self.rollPattern
end

function RaidLoot:ParseRollMessage(text)
    if type(text) ~= "string" or not GuildHelper:CanAccessValue(text) then return nil end
    local player, value, minVal, maxVal = text:match(self:BuildRollPattern())
    if not player then return nil end

    return strtrim(player), tonumber(value), tonumber(minVal), tonumber(maxVal)
end

function RaidLoot:GetGroupChatChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    if IsInGuild and IsInGuild() then return "GUILD" end

    return nil
end

function RaidLoot:SendGroupChat(text)
    if type(text) ~= "string" or text == "" or #text > 255 then return false end
    if Groups and Groups.IsChatRestricted and Groups:IsChatRestricted() then return false end
    local channel = self:GetGroupChatChannel()
    if not channel then return false end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    pcall(send, text, channel)

    return true
end

function RaidLoot:StartRoll(itemInput, mode, seconds)
    local itemID, itemName = self:ParseItemInput(itemInput)
    if not itemName or itemName == "" then return false end
    local link = type(itemInput) == "string" and itemInput:match("(|c%x+|Hitem:[^|]+|h%[[^%]]+%]|h|r)")
    if not link and itemID and itemID > 0 and GetItemInfo then
        link = select(2, GetItemInfo(itemID))
    end
    local srEnabled = self:IsSoftReserveEnabled()
    if srEnabled then
        mode = (mode == "SR" or mode == "MS" or mode == "OS") and mode or "SR"
    else
        mode = (mode == "MS" or mode == "OS") and mode or "MS"
    end
    seconds = max(5, min(120, tonumber(seconds) or self.ROLLDEFAULTSEC))
    local reservers = self:GetItemReservers(itemID, itemName, self.selectedRaid)
    if #reservers == 0 then reservers = self:GetItemReservers(itemID, itemName) end
    local srMap = {}
    for _, name in ipairs(reservers) do
        local k = self:MemberKey(name)
        if k then srMap[k] = true end
    end
    self.activeRoll = {
        itemID = itemID or 0,
        itemName = itemName,
        itemLink = link or ("[" .. itemName .. "]"),
        icon = self:GetItemIcon(itemID),
        mode = mode,
        startedAt = GetTime(),
        duration = seconds,
        srMap = srMap,
        reservers = reservers,
        rolls = {},
    }
    local srPart = #reservers > 0 and (" · SR: " .. table.concat(reservers, ", ")) or ""
    local text = format("[GuildHelper] %s %s (%s, %ds)%s", GuildHelper:Trans("LID_RAIDLOOTROLLSTART"), self.activeRoll.itemLink, mode, seconds, srPart)
    self:SendGroupChat(text)
    self:Changed()

    return true
end

function RaidLoot:RecordRoll(playerName, rollValue, minVal, maxVal)
    local active = self.activeRoll
    if not active then return false end
    local key = self:MemberKey(playerName)
    if not key or active.rolls[key] then return false end
    if active.mode == "OS" and maxVal ~= 99 and maxVal ~= 100 then return false end
    if active.mode ~= "OS" and (minVal ~= 1 or maxVal ~= 100) then return false end
    local member = Members and Members.FindByName and Members:FindByName(playerName)
    active.rolls[key] = {
        key = key,
        name = (member and member.short) or playerName,
        class = member and member.classFile or nil,
        roll = rollValue,
        minVal = minVal,
        maxVal = maxVal,
        isSR = active.srMap[key] == true,
        plusOne = self:GetPlusOne(playerName),
    }
    self:Changed()

    return true
end

function RaidLoot:GetSortedRolls()
    local active = self.activeRoll
    local list = {}
    if not active then return list end
    for _, entry in pairs(active.rolls) do tinsert(list, entry) end
    table.sort(list, function(a, b)
        if a.isSR ~= b.isSR then return a.isSR end
        if a.plusOne ~= b.plusOne then return a.plusOne < b.plusOne end
        if a.roll ~= b.roll then return a.roll > b.roll end

        return strlower(a.name or "") < strlower(b.name or "")
    end)

    return list
end

function RaidLoot:AnnounceWinner(addPlusOne)
    local active = self.activeRoll
    if not active then return false end
    local sorted = self:GetSortedRolls()
    local winner = sorted[1]
    if not winner then return false end
    local tag = winner.isSR and " [SR]" or (winner.plusOne > 0 and (" (+" .. winner.plusOne .. ")") or "")
    local text = format("[GuildHelper] %s: %s (%d)%s — %s", GuildHelper:Trans("LID_RAIDLOOTWINNER"), winner.name, winner.roll, tag, active.itemLink)
    self:SendGroupChat(text)
    if addPlusOne and GuildHelper:IsGuildOfficer() then
        self:SetPlusOne(winner.name, winner.plusOne + 1, false)
    end
    self:Changed()

    return true
end

function RaidLoot:ClearRoll()
    self.activeRoll = nil
    self:Changed()
end

function RaidLoot:ScanBagConsumables()
    local flasks, pots, food = 0, 0, 0
    local numSlotsFn = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local itemInfoFn = C_Container and C_Container.GetContainerItemInfo
    local getItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not numSlotsFn or not itemInfoFn or not getItemInfoInstant then return flasks, pots, food end
    for bag = 0, 4 do
        local okN, slots = pcall(numSlotsFn, bag)
        for slot = 1, (okN and type(slots) == "number") and slots or 0 do
            local okI, info = pcall(itemInfoFn, bag, slot)
            if okI and type(info) == "table" and info.itemID and GuildHelper:CanAccessValues(info.itemID, info.stackCount) then
                local _, _, _, _, _, classID, subClassID = getItemInfoInstant(info.itemID)
                local count = tonumber(info.stackCount) or 1
                if classID == 0 and (subClassID == 2 or subClassID == 3) then
                    flasks = flasks + count
                elseif classID == 0 and subClassID == 1 then
                    pots = pots + count
                elseif classID == 0 and subClassID == 5 then
                    food = food + count
                end
            end
        end
    end

    return flasks, pots, food
end

function RaidLoot:ScanOwnPrep()
    local attunes = {}
    local isCompleted = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    for _, entry in ipairs(self.ATTUNEQUESTS) do
        local done = false
        if isCompleted then
            for _, qid in ipairs(entry.quests) do
                local ok, flag = pcall(isCompleted, qid)
                if ok and GuildHelper:CanAccessValue(flag) and flag == true then
                    done = true
                    break
                end
            end
        end
        if done then tinsert(attunes, entry.code) end
    end

    local flasks, pots, food = self:ScanBagConsumables()

    local buffs = 0
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
        for index = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", index)
            if not ok or not aura then break end
            if GuildHelper:CanAccessValue(aura) and type(aura) == "table" then buffs = buffs + 1 end
        end
    elseif UnitBuff then
        for index = 1, 40 do
            local ok, name = pcall(UnitBuff, "player", index)
            if not ok or not name then break end
            if GuildHelper:CanAccessValue(name) then buffs = buffs + 1 end
        end
    end

    return table.concat(attunes), flasks, pots, food, buffs
end

function RaidLoot:StoreOwnPrep()
    local ownKey = self:OwnKey()
    if not ownKey then return end
    local attunes, flasks, pots, food, buffs = self:ScanOwnPrep()
    local _, classFile = UnitClass("player")
    if not GuildHelper:CanAccessValue(classFile) then classFile = nil end
    self.checks[ownKey] = {
        key = ownKey,
        name = self:OwnDisplayName(),
        class = classFile,
        attunes = attunes,
        flasks = flasks,
        pots = pots,
        food = food,
        buffs = buffs,
        time = self:Now(),
    }

    return attunes, flasks, pots, food, buffs
end

function RaidLoot:RunRaidCheck()
    local now = GetTime()
    if self.lastCheckAt and now - self.lastCheckAt < self.CHECKCOOLDOWN then
        self:StoreOwnPrep()
        self:Changed()

        return false
    end
    self.lastCheckAt = now
    local attunes, flasks, pots, food, buffs = self:StoreOwnPrep()
    if IsInGuild() then
        Sync:Send("RL~CHK~Q", "rl:chk:q")
        Sync:Send(format("RL~CHK~%s~%d~%d~%d~%d", attunes or "", flasks or 0, pots or 0, food or 0, buffs or 0), "rl:chk:a")
    end
    self:Changed()

    return true
end

function RaidLoot:GetRaidCheckRows()
    local rows, seen = {}, {}
    local function addPlayer(name, classFile)
        local key = self:MemberKey(name)
        if not key or seen[key] then return end
        seen[key] = true
        local check = self.checks[key]
        tinsert(rows, {
            key = key,
            name = name,
            class = classFile or (check and check.class),
            check = check,
        })
    end

    if IsInRaid and IsInRaid() then
        for index = 1, GetNumGroupMembers() or 0 do
            local name, _, _, _, _, classFile = GetRaidRosterInfo(index)
            if GuildHelper:CanAccessValues(name, classFile) and name then addPlayer(name, classFile) end
        end
    elseif IsInGroup and IsInGroup() then
        addPlayer(self:OwnDisplayName(), select(2, UnitClass("player")))
        for index = 1, GetNumSubgroupMembers() or 0 do
            local unit = "party" .. index
            if UnitExists and UnitExists(unit) then
                local name = UnitName(unit)
                local _, classFile = UnitClass(unit)
                if GuildHelper:CanAccessValues(name, classFile) and name then addPlayer(name, classFile) end
            end
        end
    else
        addPlayer(self:OwnDisplayName(), select(2, UnitClass("player")))
        for _, check in pairs(self.checks) do
            addPlayer(check.name, check.class)
        end
    end

    table.sort(rows, function(a, b)
        if (a.check ~= nil) ~= (b.check ~= nil) then return a.check ~= nil end

        return strlower(a.name or "") < strlower(b.name or "")
    end)

    return rows
end

function RaidLoot:BroadcastPlayerSR(raidKey, playerKey, slot)
    if not IsInGuild() or not raidKey or not playerKey or not slot then return end
    local encoded = self:EncodePlayerSR(slot.list)
    local msg = format("RL~SR~%s~%s~%d~%s~%s", raidKey, playerKey, slot.rev or self:Now(), self:CleanText(slot.name or playerKey, 36), encoded)
    if #msg <= 253 then Sync:Send(msg, "rl:sr:" .. raidKey .. ":" .. playerKey) end
end

function RaidLoot:BroadcastRaidConfig(list)
    if not IsInGuild() or not list or not GuildHelper:IsGuildOfficer() then return end
    Sync:Send(format("RL~CFG~%s~%d~%d~%d", list.key, list.rev or self:Now(), list.limit or 1, list.locked and 1 or 0), "rl:cfg:" .. list.key)
end

function RaidLoot:PruneOldSR()
    local store = self:GetStore()
    if not store then return end
    local activePlanned = {}
    for _, entry in ipairs(Groups and Groups:GetList("S") or {}) do
        if entry.id then activePlanned[entry.id] = true end
    end
    local cutoff = self:Now() - self.SRKEEPDAYS * 86400
    for key, list in pairs(store.sr) do
        if key ~= self.DEFAULTRAID and not activePlanned[key] then
            local newest = tonumber(list and list.rev) or 0
            for _, slot in pairs(list and list.items or {}) do
                if (slot.rev or 0) > newest then newest = slot.rev end
            end
            if newest < cutoff then store.sr[key] = nil end
        end
    end
end

function RaidLoot:RequestSync()
    if not IsInGuild() or not self:IsSoftReserveEnabled() then return end
    local now = GetTime()
    if self.lastRequest and now - self.lastRequest < self.REQUESTCOOLDOWN then return end
    self.lastRequest = now
    Sync:Send("RL~Q", "rl:q")
end

function RaidLoot:AnswerQuery(asked)
    if not IsInGuild() or not self:IsSoftReserveEnabled() then return end
    local now = GetTime()
    if self.lastAnswer and now - self.lastAnswer < self.ANSWERCOOLDOWN then return end
    self.lastAnswer = now
    self:PruneOldSR()
    local store = self:GetStore()
    if not store then return end
    local ownKey = self:OwnKey()
    for _, list in pairs(store.sr) do
        if GuildHelper:IsGuildOfficer() and (list.rev or 0) > 0 and (self.heardCfg[list.key] or 0) < (asked or 0) then
            self:BroadcastRaidConfig(list)
        end
        local slot = ownKey and list.items and list.items[ownKey]
        if slot and slot.list and #slot.list > 0 then self:BroadcastPlayerSR(list.key, ownKey, slot) end
    end
end

function RaidLoot:OnMessage(message, sender)
    if type(message) ~= "string" then return end
    local store = self:GetStore()
    if not store then return end
    if message == "RL~Q" then
        if not self:IsSoftReserveEnabled() then return end
        local now = GetTime()
        if self.answerPending or (self.lastAnswer and now - self.lastAnswer < self.ANSWERCOOLDOWN) then return end
        self.answerPending = true
        local asked = now
        local delay = Sync and Sync.ScaleJitter and Sync:ScaleJitter(3, 12, 0.35, 45) or random(3, 12)
        C_Timer.After(delay, function()
            RaidLoot.answerPending = nil
            RaidLoot:AnswerQuery(asked)
        end)

        return
    end
    if message == "RL~CHK~Q" then
        local now = GetTime()
        if self.chkAnswerPending or (self.lastChkAnswer and now - self.lastChkAnswer < 30) then return end
        self.chkAnswerPending = true
        self.lastChkAnswer = now
        local attunes, flasks, pots, food, buffs = self:StoreOwnPrep()
        local delay = Sync and Sync.ScaleJitter and Sync:ScaleJitter(1, 3, 0.25, 45) or random(1, 3)
        C_Timer.After(delay, function()
            RaidLoot.chkAnswerPending = nil
            if IsInGuild() then
                Sync:Send(format("RL~CHK~%s~%d~%d~%d~%d", attunes or "", flasks or 0, pots or 0, food or 0, buffs or 0), "rl:chk:a")
            end
        end)

        return
    end
    local cAtt, cFl, cPo, cFo, cBu = message:match("^RL~CHK~([^~]*)~(%d+)~(%d+)~(%d+)~(%d+)$")
    if cAtt then
        local key = self:MemberKey(sender)
        if key then
            local short = Members and Members.ShortName and Members:ShortName(sender) or sender
            local member = Members and Members.FindByName and Members:FindByName(short)
            self.checks[key] = {
                key = key,
                name = (member and member.short) or short,
                class = member and member.classFile or nil,
                attunes = cAtt,
                flasks = tonumber(cFl) or 0,
                pots = tonumber(cPo) or 0,
                food = tonumber(cFo) or 0,
                buffs = tonumber(cBu) or 0,
                time = self:Now(),
            }
            self:Changed()
        end

        return
    end

    local cfgKey, cfgRev, cfgLim, cfgLock = message:match("^RL~CFG~([^~]+)~(%d+)~(%d+)~([01])$")
    if cfgKey then
        self.heardCfg[cfgKey] = GetTime()
        if GuildHelper.Bridge and not GuildHelper.Bridge:IsOfficerName(sender) then return end
        local list = self:GetRaidList(cfgKey, true)
        local rev = tonumber(cfgRev) or 0
        if list and rev > (list.rev or 0) then
            list.rev = rev
            list.limit = max(1, min(self.MAXLIMIT, tonumber(cfgLim) or 1))
            list.locked = cfgLock == "1"
            self:Changed()
        end

        return
    end

    local srRaid, srPlayer, srRev, srName, srData = message:match("^RL~SR~([^~]+)~([^~]+)~(%d+)~([^~]*)~(.*)$")
    if srRaid then
        local senderKey = self:MemberKey(sender)
        local isOfficer = GuildHelper.Bridge and GuildHelper.Bridge:IsOfficerName(sender)
        if senderKey ~= srPlayer and not isOfficer then return end
        local list = self:GetRaidList(srRaid, true)
        local rev = tonumber(srRev) or 0
        local current = list and list.items[srPlayer]
        if list and (not current or rev > (current.rev or 0)) then
            list.items[srPlayer] = {
                name = srName ~= "" and srName or srPlayer,
                rev = rev,
                list = self:DecodePlayerSR(srData),
            }
            self:Changed()
        end

        return
    end

    local p1Rev, p1Target, p1Count = message:match("^RL~P1~(%d+)~([^~]+)~(%d+)$")
    if p1Rev then
        if GuildHelper.Bridge and not GuildHelper.Bridge:IsOfficerName(sender) then return end
        if p1Target == "*RESET*" then
            self:ResetPlusOne(true, tonumber(p1Rev))
        else
            self:SetPlusOne(p1Target, tonumber(p1Count), true, tonumber(p1Rev))
        end
    end
end

function RaidLoot:AddTooltipLines(tooltip, itemID, itemName)
    if not tooltip or not IsInGuild() or not self:IsSoftReserveEnabled() then return end
    local reservers = self:GetItemReservers(itemID, itemName)
    if #reservers == 0 then return end
    tooltip:AddLine(format("|cff00ff96[GuildHelper]|r %s: %s", GuildHelper:Trans("LID_RAIDLOOTSR"), table.concat(reservers, ", ")), 1, 0.85, 0.25, true)
end

function RaidLoot:HookItemTooltips()
    if self.tooltipsHooked then return end
    self.tooltipsHooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if not data or not GuildHelper:CanAccessValue(data.id) or type(data.id) ~= "number" then return end
            RaidLoot:AddTooltipLines(tooltip, data.id)
        end)

        return
    end

    local function hookTip(tip)
        if not tip or not tip.HookScript or not tip.GetItem then return end
        tip:HookScript("OnTooltipSetItem", function(sel)
            local name, link = sel:GetItem()
            if not GuildHelper:CanAccessValues(name, link) then return end
            local id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
            if id or name then RaidLoot:AddTooltipLines(sel, id, name) end
        end)
    end
    hookTip(GameTooltip)
    hookTip(ItemRefTooltip)
end

function RaidLoot:SeedTestData()
    if not GuildHelper:IsDeveloper() then return end
    local list = self:GetRaidList(self.DEFAULTRAID, true)
    if not list then return end
    local now = self:Now()
    list.limit = 2
    list.locked = false
    list.rev = now
    list.items[self:OwnKey() or "player"] = {name = self:OwnDisplayName(), rev = now, list = {{id = 19019, name = "Thunderfury, Blessed Blade of the Windseeker"}}}
    list.items["testhealer-forever"] = {name = "Mirella", rev = now, list = {{id = 18820, name = "Talisman of Ephemeral Power"}}}
    self:SetPlusOne("Mirella", 1, false)
    self:StoreOwnPrep()
    self.checks["testhealer-forever"] = {key = "testhealer-forever", name = "Mirella", class = "PRIEST", attunes = "OMB", flasks = 2, pots = 10, food = 20, buffs = 8, time = now}
    self.activeRoll = {
        itemID = 18820,
        itemName = "Talisman of Ephemeral Power",
        itemLink = "[Talisman of Ephemeral Power]",
        icon = self:GetItemIcon(18820),
        mode = "SR",
        startedAt = GetTime(),
        duration = 20,
        srMap = {["testhealer-forever"] = true},
        reservers = {"Mirella"},
        rolls = {
            ["testhealer-forever"] = {key = "testhealer-forever", name = "Mirella", class = "PRIEST", roll = 74, minVal = 1, maxVal = 100, isSR = true, plusOne = 1},
            [self:OwnKey() or "player"] = {key = self:OwnKey() or "player", name = self:OwnDisplayName(), class = select(2, UnitClass("player")), roll = 92, minVal = 1, maxVal = 100, isSR = false, plusOne = 0},
        },
    }
    self:Changed()
    GuildHelper:MSG("RaidLoot test data loaded.")
end

function RaidLoot:OpenForRaid(raidKey, returnEntryKey)
    if not self:IsSoftReserveEnabled() then return false end
    self.selectedRaid = (type(raidKey) == "string" and raidKey ~= "") and raidKey or self.DEFAULTRAID
    self.subTab = "sr"
    if GuildHelper.Window and GuildHelper.Window.frame then
        GuildHelper.Window:SelectPage("raids")
        GuildHelper.Window.frame:Show()
    end
    self.returnToRaid = returnEntryKey
    if GuildHelper.Groups and GuildHelper.Groups.SetMode then GuildHelper.Groups:SetMode("T") end
    self:Refresh()

    return true
end

function RaidLoot:ReturnToPlannedRaid()
    local key = self.returnToRaid
    self.returnToRaid = nil
    if not GuildHelper.Groups then return end
    GuildHelper.Groups:SetMode("S")
    local entry = key and GuildHelper.Groups:Find(key)
    if entry then GuildHelper.Groups:Select(entry, true) end
end

function RaidLoot:Changed()
    if self.Refresh then self:Refresh() end
    if GuildHelper.RaidHistory and GuildHelper.RaidHistory.Refresh then GuildHelper.RaidHistory:Refresh() end
    if GuildHelper.Groups and GuildHelper.Groups.Refresh then GuildHelper.Groups:Refresh() end
end

GuildHelper:AddSlash("ghroll", function(args)
    RaidLoot.subTab = "roll"
    local item = strtrim(args or "")
    if item ~= "" then
        RaidLoot:StartRoll(item, RaidLoot.rollMode, RaidLoot.ROLLDEFAULTSEC)
    end
    if GuildHelper.Window and GuildHelper.Window.frame then
        GuildHelper.Window:SelectPage("raids")
        GuildHelper.Window.frame:Show()
    end
    if GuildHelper.Groups and GuildHelper.Groups.SetMode then GuildHelper.Groups:SetMode("T") end
    if item ~= "" and RaidLoot.rollBox then RaidLoot.rollBox:SetText(item) end
end)

GuildHelper:AddSlash("ghloottest", function() RaidLoot:SeedTestData() end)

RaidLoot.events = CreateFrame("Frame")
RaidLoot.events:RegisterEvent("PLAYER_LOGIN")
RaidLoot.events:RegisterEvent("PLAYER_GUILD_UPDATE")
RaidLoot.events:RegisterEvent("CHAT_MSG_SYSTEM")
RaidLoot.events:SetScript("OnEvent", function(_, event, arg1)
    if event == "CHAT_MSG_SYSTEM" then
        if RaidLoot.activeRoll then
            local player, val, minV, maxV = RaidLoot:ParseRollMessage(arg1)
            if player then RaidLoot:RecordRoll(player, val, minV, maxV) end
        end

        return
    end
    if event == "PLAYER_GUILD_UPDATE" and arg1 and arg1 ~= "player" then return end
    RaidLoot:HookItemTooltips()
    if event == "PLAYER_LOGIN" then
        C_Timer.After(12, function() RaidLoot:RequestSync() end)
    end
end)
