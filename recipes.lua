local _, GuildHelper = ...
local Sync = GuildHelper.Sync
local Trade = C_TradeSkillUI
local Recipes = {pending = {}, sent = {}, names = {}, itemNames = {}, itemRequests = {}, bindingRequests = {}, icons = {}, outputs = {}, outputLinks = {}, requirements = {}, materialSearch = {}, shareable = {}, lowerNames = {}, itemInfoGen = 0, verifiedTokenPrefix = "0"}
GuildHelper.Recipes = Recipes
Recipes.SERVICES = {[0] = 633, [1] = 3012}
Recipes.SERVICEBYSKILL = {[633] = 0, [3012] = 1}
function Recipes:GetServiceSkill(id)
    return id and self.SERVICES[id]
end


function Recipes:Name(id)
    local service = self:GetServiceSkill(id)
    if service then return Sync:GetProfessionName(service, Sync.professionNames[service] and Sync.professionNames[service].enUS or tostring(service)) end
    if self.names[id] then return self.names[id] end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or GetSpellInfo and GetSpellInfo(id)
    if not name and Trade and Trade.GetRecipeInfo then
        local info = Trade.GetRecipeInfo(id)
        name = info and info.name
    end
    self.names[id] = name
    return name or tostring(id)
end

function Recipes:LowerName(id)
    local cached = self.lowerNames[id]
    if cached then return cached end
    local lower = strlower(self:Name(id))
    if self.names[id] then self.lowerNames[id] = lower end
    return lower
end

function Recipes:LoadSchematic(id)
    if not Trade or not Trade.GetRecipeSchematic then return end
    local ok, schematic = pcall(Trade.GetRecipeSchematic, id, false)
    if not ok or not schematic then
        self.outputs[id] = false
        self.requirements[id] = {materials = true, list = false}
        return
    end
    local output = schematic.outputItemID
    if output == 0 then output = nil end
    local itemType = Enum and Enum.TradeskillRecipeType and Enum.TradeskillRecipeType.Item or 1
    if not output and schematic.recipeType ~= itemType then output = 0 end
    self.outputs[id] = output or false
    local slots = schematic.reagentSlotSchematics
    if not slots then
        self.requirements[id] = {materials = true, list = false}
        return
    end
    local requirements = {}
    for _, slot in ipairs(slots) do
        if slot.required and not slot.hiddenInCraftingForm then
            local options = {}
            for _, reagent in ipairs(slot.reagents) do
                if reagent.itemID then
                    tinsert(options, reagent.itemID)
                elseif reagent.currencyID then
                    tinsert(options, -reagent.currencyID)
                end
            end
            if #options == 0 then
                self.requirements[id] = {materials = true, list = false}
                return
            end
            tinsert(requirements, {quantity = slot.quantityRequired, options = options})
        end
    end
    self.requirements[id] = {materials = true, list = requirements}
end

function Recipes:Output(id)
    if self:GetServiceSkill(id) then return nil end
    local outputs = GHTAB and GHTAB.RECIPEOUTPUTS
    if outputs and outputs[id] ~= nil then return outputs[id] end
    local cached = self.outputs[id]
    if cached ~= nil then return cached or nil end
    self:LoadSchematic(id)
    return self.outputs[id] or nil
end

function Recipes:CanShare(id, key)
    local known = self.shareable[id]
    if known ~= nil then return known end
    local item = self:Output(id)
    if item == 0 then
        self.shareable[id] = true
        return true
    end
    if not item then return end
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not getInfo then return end
    local binding = select(14, getInfo(item))
    if binding == nil then
        self.bindingRequests[item] = self.bindingRequests[item] or {}
        if key then self.bindingRequests[item][key] = true end
        return
    end
    local onAcquire = Enum and Enum.ItemBind and Enum.ItemBind.OnAcquire or 1
    local shareable = binding ~= onAcquire
    self.shareable[id] = shareable
    return shareable
end

function Recipes:CanSee(data, key, id)
    local shareable = self:CanShare(id)
    if shareable ~= nil then return shareable end
    return data.recipeVerified and data.recipeVerified[key]
end

function Recipes:CanOrder(data, id)
    local service = self:GetServiceSkill(id)
    if service then
        for _, profession in ipairs(data and data.professions or {}) do
            if Sync:GetProfessionID(profession[1], profession[4]) == service then return true end
        end

        return false
    end
    for key, recipes in pairs(data and data.recipes or {}) do
        if recipes[id] ~= nil and self:CanSee(data, key, id) then return true end
    end
    return false
end

function Recipes:Icon(id)
    if self:GetServiceSkill(id) then return Sync.classProfessions[self:GetServiceSkill(id)] end
    if self.icons[id] then return self.icons[id] end
    local item = self:Output(id)
    local getIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
    local icon = item and item > 0 and getIcon and getIcon(item)
    if not icon then
        local getSpellIcon = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
        if getSpellIcon then icon = getSpellIcon(id) end
    end
    self.icons[id] = icon
    return icon or 134400
end

function Recipes:IsNewer(token, previous)
    if not previous then return true end
    local stamp, serial = token:match("^(%d+)%.(%d+)$")
    local oldStamp, oldSerial = previous:match("^(%d+)%.(%d+)$")
    stamp, oldStamp = tonumber(stamp), tonumber(oldStamp)
    return stamp > oldStamp or (stamp == oldStamp and tonumber(serial) > tonumber(oldSerial))
end

function Recipes:NextToken(entry)
    local stamp, serial = time(), 1
    if entry.recipeClock then
        local oldStamp, oldSerial = entry.recipeClock:match("^(%d+)%.(%d+)$")
        oldStamp = tonumber(oldStamp)
        if oldStamp >= stamp then stamp, serial = oldStamp, tonumber(oldSerial) + 1 end
    end
    entry.recipeClock = format("%d.%d", stamp, serial)
    return entry.recipeClock
end

function Recipes:Prune(entry, professions, own)
    if not entry or not entry.recipes then return end
    local active = {}
    for _, profession in ipairs(professions) do
        active[tostring(Sync:GetProfessionID(profession[1], profession[4]) or profession[1])] = true
    end
    local changed = false
    for key in pairs(entry.recipes) do
        if not active[key] then
            entry.recipes[key] = nil
            if entry.recipeVerified then entry.recipeVerified[key] = nil end
            changed = true
            if own then
                entry.recipeRemovals = entry.recipeRemovals or {}
                local token = self:NextToken(entry)
                entry.recipeRemovals[key] = token
                self:SendRemoval(key, token)
            end
        end
    end
    return changed
end

Recipes.REMOVAL_KEEP = 30 * 86400
Recipes.REMOVAL_REPLAY_COOLDOWN = 1800

function Recipes:PruneRemovals(entry)
    local removals = entry and entry.recipeRemovals
    if not removals then return end
    local cutoff = time() - self.REMOVAL_KEEP
    for key, token in pairs(removals) do
        local stamp = type(token) == "string" and tonumber(token:match("^(%d+)%."))
        if not stamp or stamp < cutoff then removals[key] = nil end
    end
    if next(removals) == nil then entry.recipeRemovals = nil end
end

function Recipes:SendRemoval(key, token)
    local guild = Sync:GetGuildKey()
    if guild then Sync:Send(format("P!~%s~%s", key, token), "P!~" .. tostring(key), nil, guild) end
end

function Recipes:ReplayRemovals(entry, force)
    self:PruneRemovals(entry)
    local removals = entry and entry.recipeRemovals
    if not removals or next(removals) == nil then return end
    local guild = Sync:GetGuildKey()
    if not guild then return end
    local now = GetTime()
    if not force and self.lastRemovalReplayGuild == guild and self.lastRemovalReplayAt and now - self.lastRemovalReplayAt < self.REMOVAL_REPLAY_COOLDOWN then return end
    self.lastRemovalReplayGuild = guild
    self.lastRemovalReplayAt = now
    for key, token in pairs(removals) do
        self:SendRemoval(key, token)
    end
end

function Recipes:Publish(key, recipes, response)
    local guild = Sync:GetGuildKey()
    if not guild then return end
    local records, packets = {}, {}
    for id, materials in pairs(recipes) do
        if self:CanShare(id, key) then
            tinsert(records, tostring(id) .. (materials ~= true and ":" .. materials or ""))
        end
    end
    table.sort(records)
    local payload = ""
    local limit = (response and 175 or 205) - #key
    for _, record in ipairs(records) do
        if #record > limit then return end
        if #payload + #record + 1 > limit then
            tinsert(packets, payload)
            payload = ""
        end
        payload = payload == "" and record or payload .. "," .. record
    end
    tinsert(packets, payload)
    if #packets > 256 then return end
    local name = Sync:GetOwnName()
    local entry = name and Sync:GetEntry(name)
    if not entry then return end
    local token = self.verifiedTokenPrefix .. self:NextToken(entry)
    for index, packet in ipairs(packets) do
        local message = format("P~%s~%s~%d~%d~%s", key, token, index, #packets, packet)
        if response then
            tinsert(response, message)
        else
            Sync:Send(message, nil, nil, guild)
        end
    end
    return #records
end

Recipes.WHISPER_MIN_VERSION = "1.0.6"
Recipes.ANSWER_COOLDOWN = 1800
Recipes.PULL_INTERVAL_WHISPER = 3
Recipes.PULL_INTERVAL_GUILD = 6
Recipes.PULL_MAX_WHISPER = 40
Recipes.PULL_MAX_GUILD = 10
Recipes.PULL_STALE_AGE = 3600
Recipes.lastGuildRecipeAt = 0

function Recipes:HasCraftingProfession(data)
    if not data or type(data.professions) ~= "table" then return false end
    for _, prof in ipairs(data.professions) do
        local id = Sync.GetProfessionID and Sync:GetProfessionID(prof[1], prof[4]) or prof[4]
        if (Sync.IsCraftingProfession and Sync:IsCraftingProfession(id)) or id == 185 or id == 129 or (id and self.SERVICEBYSKILL[id]) then
            return true
        end
    end

    return false
end

function Recipes:SupportsWhisperPull(name)
    if not name or not Sync.IsVersionAtLeast then return false end
    local ver = Sync:GetSenderVersion(name)

    return Sync:IsVersionAtLeast(ver, self.WHISPER_MIN_VERSION)
end

function Recipes:BuildCrafterTarget(fullName, seen, cooldowns, now)
    if not GuildHelper:CanAccessValue(fullName) or type(fullName) ~= "string" or fullName == "" or Sync:IsOwnSender(fullName) then return nil end
    local shortName = strsplit("-", fullName)
    local lowerKey = Sync:GetKey(shortName)
    if seen[lowerKey] or not Sync:IsModernSender(fullName) then return nil end
    seen[lowerKey] = true
    local data = Sync:GetData(shortName)
    if not self:HasCraftingProfession(data) then return nil end
    local reqKey = self:PlayerRequestKey(shortName)
    local lastPulled = reqKey and cooldowns[reqKey] or 0
    if now - lastPulled < self.PULL_STALE_AGE then return nil end
    local hasRecipes = data and type(data.recipes) == "table" and next(data.recipes) ~= nil

    return {
        name = fullName,
        short = shortName,
        online = true,
        remote = false,
        missing = not hasRecipes,
        lastPulled = lastPulled,
    }
end

function Recipes:GetOnlineCrafterTargets()
    local whisperTargets, guildTargets = {}, {}
    local seen = {}
    local cooldowns = GuildHelper:GetConfig("RECIPE_REQUEST_TIMES", {})
    local now = time()
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    for index = 1, total do
        local fullName, _, _, _, _, _, _, _, online = GetGuildRosterInfo(index)
        if online and GuildHelper:CanAccessValue(online) then
            local entry = self:BuildCrafterTarget(fullName, seen, cooldowns, now)
            if entry then
                tinsert(self:SupportsWhisperPull(fullName) and whisperTargets or guildTargets, entry)
            end
        end
    end
    local sortFn = function(a, b)
        if a.missing ~= b.missing then return a.missing end
        if a.lastPulled ~= b.lastPulled then return a.lastPulled < b.lastPulled end

        return a.short < b.short
    end
    table.sort(whisperTargets, sortFn)
    table.sort(guildTargets, sortFn)

    return whisperTargets, guildTargets
end

function Recipes:IsMemberOnline(fullName)
    if type(fullName) ~= "string" or fullName == "" then return false end
    local targetKey = Sync:GetKey(fullName)
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    for index = 1, total do
        local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(index)
        if GuildHelper:CanAccessValues(name, online) and type(name) == "string" and Sync:GetKey(name) == targetKey then
            return online == true
        end
    end

    return false
end

function Recipes:PumpPullQueue()
    if self.pullTimer or not self.pullQueue or #self.pullQueue == 0 then return end
    if Sync.IsDisabled and Sync:IsDisabled() then
        wipe(self.pullQueue)

        return
    end
    local guild = Sync:GetGuildKey()
    if not guild or self.pullGuild ~= guild then
        wipe(self.pullQueue)

        return
    end
    local sentAny = false
    while #self.pullQueue > 0 do
        local item = tremove(self.pullQueue, 1)
        if item and item.member and self:IsMemberOnline(item.member.name or item.member.short) then
            self:RequestPlayer(item.member, true)
            sentAny = true
            break
        end
    end
    if not sentAny or #self.pullQueue == 0 then return end
    local nextItem = self.pullQueue[1]
    local delay = nextItem and nextItem.whisper and self.PULL_INTERVAL_WHISPER or self.PULL_INTERVAL_GUILD
    self.pullTimer = true
    C_Timer.After(delay, function()
        Recipes.pullTimer = false
        Recipes:PumpPullQueue()
    end)
end

function Recipes:Request()
    local guild = Sync:GetGuildKey()
    local now = GetTime()
    if not guild or (Sync.IsDisabled and Sync:IsDisabled()) then return end
    if self.pullTimer or (self.pullQueue and #self.pullQueue > 0) then return end
    if self.requestGuild == guild and now - self.requestTime < 300 then return end
    self.requestGuild, self.requestTime = guild, now
    local whisperTargets, guildTargets = self:GetOnlineCrafterTargets()
    local queue = {}
    for index = 1, min(#whisperTargets, self.PULL_MAX_WHISPER) do
        tinsert(queue, {member = whisperTargets[index], whisper = true})
    end
    for index = 1, min(#guildTargets, self.PULL_MAX_GUILD) do
        tinsert(queue, {member = guildTargets[index], whisper = false})
    end
    if #queue == 0 then return end
    self.pullGuild = guild
    self.pullQueue = queue
    self:PumpPullQueue()
end

function Recipes:ScheduleRespond(guild, attempt)
    local online = Sync.GetOnlineGuildCount and Sync:GetOnlineGuildCount() or 0
    local delay
    if attempt == 0 then
        local maxDelay = min(240, max(15, floor(online * 1.5)))
        delay = 4 + random() * (maxDelay - 4)
    else
        local backoffMax = min(30, max(10, floor(online * 0.25)))
        delay = 4 + random() * (backoffMax - 4)
    end
    C_Timer.After(delay, function()
        if Sync.IsDisabled and Sync:IsDisabled() then
            Recipes.respondPending = nil

            return
        end
        if Sync:GetGuildKey() ~= guild then
            Recipes.respondPending = nil

            return
        end
        if attempt < 6 and GetTime() - (Recipes.lastGuildRecipeAt or 0) < 3 then
            Recipes:ScheduleRespond(guild, attempt + 1)

            return
        end
        Recipes.respondPending = nil
        local name = Sync:GetOwnName()
        local data = name and Sync:GetData(name)
        Recipes:ReplayRemovals(data)
        Recipes.sent[guild] = Recipes.sent[guild] or {}
        local sent = Recipes.sent[guild]
        local nowTs = GetTime()
        for key, recipes in pairs(data and data.recipes or {}) do
            if not sent[key] or nowTs - sent[key] >= Recipes.ANSWER_COOLDOWN then
                Recipes:Publish(key, recipes)
                sent[key] = nowTs
            end
        end
    end)
end

function Recipes:Respond()
    local guild = Sync:GetGuildKey()
    if not guild or (Sync.IsDisabled and Sync:IsDisabled()) then return end
    if self.respondPending or (self.responseGuild == guild and GetTime() - self.responseTime < self.ANSWER_COOLDOWN) then return end
    self.responseGuild, self.responseTime = guild, GetTime()
    self.respondPending = true
    self:ScheduleRespond(guild, 0)
end

function Recipes:PlayerRequestKey(name)
    local guild = Sync:GetGuildKey()
    return guild and (guild .. "~" .. Sync:GetKey(name))
end

function Recipes:RequestPlayer(member, silent)
    if not member or member.remote or not member.online or (GuildHelper.Members and GuildHelper.Members.IsSelf and GuildHelper.Members:IsSelf(member)) then return end
    if Sync.IsDisabled and Sync:IsDisabled() then return end
    local key = self:PlayerRequestKey(member.short)
    if not key then return end
    local cooldowns = GuildHelper:GetConfig("RECIPE_REQUEST_TIMES", {})
    local now = time()
    if cooldowns[key] and now - cooldowns[key] < 3600 then return end
    for target, stamp in pairs(cooldowns) do
        if now - stamp >= 3600 then cooldowns[target] = nil end
    end
    cooldowns[key] = now
    self.playerRequests = self.playerRequests or {}
    local request = {id = format("%d.%09d", now, random(1, 999999999)), received = 0, deadline = GetTime() + 120, status = "waiting", seen = {}}
    self.playerRequests[key] = request
    local function expire()
        if self.playerRequests[key] ~= request or (request.status ~= "waiting" and request.status ~= "receiving") then return end
        local remaining = request.deadline - GetTime()
        if remaining > 0 then
            C_Timer.After(remaining, expire)
        else
            request.status = request.total and "incomplete" or "timeout"
            request.seen = nil
            if self.onProgress then self.onProgress() end
        end
    end
    C_Timer.After(120, expire)
    local targetName = member.name or member.short
    local whisperTarget = self:SupportsWhisperPull(targetName) and targetName or nil
    Sync:Send(format("P?~%s~%s", Sync:GetKey(member.short), request.id), nil, nil, Sync:GetGuildKey(), whisperTarget)
    if not silent and self.onProgress then self.onProgress() end
end

function Recipes:RespondToPlayer(sender, target, id, channel, fullSender)
    local own = Sync:GetOwnName()
    if not own or Sync:GetKey(own) ~= target then return end
    local key = self:PlayerRequestKey(sender)
    if not key then return end
    self.playerAnswers = self.playerAnswers or {}
    local now = GetTime()
    if self.playerAnswers[key] and now - self.playerAnswers[key] < 3600 then return end
    self.playerAnswers[key] = now
    local guild = Sync:GetGuildKey()
    local data = Sync:GetData(own)
    self:PruneRemovals(data)
    local packets = {}
    for skill, token in pairs(data and data.recipeRemovals or {}) do
        tinsert(packets, format("P!~%s~%s", skill, token))
    end
    local shared = 0
    for skill, recipes in pairs(data and data.recipes or {}) do
        if (self:Publish(skill, recipes, packets) or 0) > 0 then shared = shared + 1 end
    end
    local replyTarget = channel == "WHISPER" and (fullSender or sender) or nil
    Sync:Send(format("PA~%s~%d~%d", id, #packets, shared), nil, nil, guild, replyTarget)
    for _, packet in ipairs(packets) do
        Sync:Send(format("PX~%s~%s", id, packet), nil, nil, guild, replyTarget)
    end
end

function Recipes:ReceivePlayerResponse(sender, id, total, shared, packet)
    local key = self:PlayerRequestKey(sender)
    local request = self.playerRequests and self.playerRequests[key]
    if not request or request.id ~= id then return end
    if total then
        if request.status ~= "waiting" or total > 4096 or shared > total then return end
        request.total, request.shared = total, shared
        request.status = total > 0 and "receiving" or "empty"
    else
        if request.status ~= "receiving" or request.seen[packet] then return end
        if not packet:match("^P[!~]") or not self:OnMessage(packet, sender, true) then return end
        request.seen[packet] = true
        request.received = request.received + 1
        if request.received == request.total then request.status = request.shared > 0 and "complete" or "empty" end
    end
    request.deadline = GetTime() + 120
    if request.status ~= "receiving" then request.seen = nil end
    if self.onProgress then self.onProgress() end
end

function Recipes:StoreSnapshot(sender, key, token, recipes)
    local entry = Sync:GetEntry(sender)
    if not entry then return end
    entry.recipeVersions = entry.recipeVersions or {}
    entry.recipeVersions[key] = token
    entry.recipeVerified = entry.recipeVerified or {}
    entry.recipeVerified[key] = recipes ~= nil and token:sub(1, 1) == self.verifiedTokenPrefix or nil
    entry.recipes = entry.recipes or {}
    local previous = entry.recipes[key]
    entry.recipes[key] = recipes
    if previous or recipes then Sync:Notify() end
end

function Recipes:OnMessage(message, sender, response, channel, fullSender)
    if #message > 255 then return end
    if not response then
        if channel ~= "WHISPER" and (strsub(message, 1, 2) == "P~" or strsub(message, 1, 2) == "P!" or strsub(message, 1, 3) == "PX~") then
            self.lastGuildRecipeAt = GetTime()
        end
        if message == "P?" and channel ~= "WHISPER" then return self:Respond() end
        local target, id = message:match("^P%?~([^~]+)~(%d+%.%d+)$")
        if target and #id <= 23 then return self:RespondToPlayer(sender, target, id, channel, fullSender) end
        local ack, total, shared = message:match("^PA~(%d+%.%d+)~(%d+)~(%d+)$")
        if ack then return self:ReceivePlayerResponse(sender, ack, tonumber(total), tonumber(shared)) end
        local transfer, packet = message:match("^PX~(%d+%.%d+)~(.+)$")
        if transfer then return self:ReceivePlayerResponse(sender, transfer, nil, nil, packet) end
    end
    local removedKey, removedToken = message:match("^P!~([^~]+)~(%d+%.%d+)$")
    if removedKey then
        local entry = Sync:GetData(sender)
        local applied = entry and entry.recipeVersions and entry.recipeVersions[removedKey]
        if #removedKey <= 60 and #message <= 255 and self:IsNewer(removedToken, applied) then
            self:StoreSnapshot(sender, removedKey, removedToken, nil)
        end
        return #removedKey <= 60
    end
    local key, token, part, total, payload = message:match("^P~([^~]+)~(%d+%.%d+)~(%d+)~(%d+)~([%d:.,%-]*)$")
    part, total = tonumber(part), tonumber(total)
    if not key or #key > 60 or not part or not total or total > 256 or part < 1 or part > total or #message > 255 then return end
    local guild = Sync:GetGuildKey()
    if not guild then return end
    if self.pendingGuild ~= guild then
        self.pendingGuild = guild
        wipe(self.pending)
    end
    local entry = Sync:GetData(sender)
    local applied = entry and entry.recipeVersions and entry.recipeVersions[key]
    if not self:IsNewer(token, applied) then return true end
    local bucket = Sync:GetKey(sender) .. "~" .. key
    local pending = self.pending[bucket]
    if pending and pending.token ~= token and not self:IsNewer(token, pending.token) then return true end
    if not pending or pending.token ~= token or GetTime() - pending.started > 600 then
        pending = {token = token, total = total, started = GetTime(), parts = {}, count = 0}
        self.pending[bucket] = pending
    end
    if pending.total ~= total or pending.parts[part] then return end
    pending.parts[part] = payload
    pending.count = pending.count + 1
    if pending.count ~= total then return true end
    self.pending[bucket] = nil
    local recipes = {}
    for _, chunk in ipairs(pending.parts) do
        for record in chunk:gmatch("[^,]+") do
            local id, materials = record:match("^(%d+):(.*)$")
            id = tonumber(id or record:match("^%d+$"))
            if not id or id < 1 or id > 2147483647 then return end
            if materials and materials ~= "" and materials ~= "-" and not materials:match("^%d+%.%d+[:%d.]*$") then return end
            recipes[id] = materials or true
        end
    end
    self:StoreSnapshot(sender, key, token, recipes)
    return true
end

function Recipes:CaptureModern()
    if (Trade.IsNPCCrafting and Trade.IsNPCCrafting()) or (Trade.IsTradeSkillLinked and Trade.IsTradeSkillLinked()) or (Trade.IsTradeSkillGuild and Trade.IsTradeSkillGuild()) then return end
    if Trade.IsTradeSkillReady and not Trade.IsTradeSkillReady() then return end
    local profession = Trade.GetBaseProfessionInfo()
    local key = profession and profession.professionID
    if not key or key <= 0 then return end
    local ids = Trade.GetAllRecipeIDs()
    if not ids or #ids == 0 then return end
    local last = self.modernScan
    local now = GetTime()
    if last and last.key == key and last.count == #ids and now - last.time < 60 then return end
    self.modernScan = {key = key, count = #ids, time = now}
    local recipes = {}
    for _, id in ipairs(ids) do
        local info = Trade.GetRecipeInfo(id)
        if not info then
            self.modernScan = nil
            return
        end
        if info.learned then
            self.names[id] = info.name
            recipes[id] = true
        end
    end
    return tostring(key), recipes
end

function Recipes:CaptureClassic(craft)
    local getLine = craft and GetCraftDisplaySkillLine or GetTradeSkillLine
    local getCount = craft and GetNumCrafts or GetNumTradeSkills
    local getInfo = craft and GetCraftInfo or GetTradeSkillInfo
    local getLink = craft and GetCraftRecipeLink or GetTradeSkillRecipeLink
    local getReagentCount = craft and GetCraftNumReagents or GetTradeSkillNumReagents
    local getReagentInfo = craft and GetCraftReagentInfo or GetTradeSkillReagentInfo
    local getReagentLink = craft and GetCraftReagentItemLink or GetTradeSkillReagentItemLink
    if not getLine or not getCount or not getInfo or not getLink or not getReagentCount or not getReagentInfo or not getReagentLink then return end
    if not craft and ((IsTradeSkillLinked and IsTradeSkillLinked()) or (IsTradeSkillGuild and IsTradeSkillGuild())) then return end
    local line, rank = getLine()
    if not line or not rank or rank <= 0 then return end
    local key = tostring(Sync:GetProfessionID(line) or line)
    if #key > 60 or key:find("~", 1, true) then return end
    local recipes = {}
    for index = 1, getCount() do
        local name, kind, craftKind = getInfo(index)
        if craft then kind = craftKind end
        if name and kind and kind ~= "header" and kind ~= "subheader" and kind ~= "unlearned" and kind ~= "unavailable" then
            local link = getLink(index)
            local id = link and tonumber(link:match("|Henchant:(%d+)") or link:match("|Hspell:(%d+)") or link:match("|Htrade:(%d+)"))
            if id then
                self.names[id] = name
                local getItem = craft and GetCraftItemLink or GetTradeSkillItemLink
                local itemLink = getItem and getItem(index)
                local output = itemLink and tonumber(itemLink:match("|Hitem:(%d+)"))
                local getIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
                if output or (craft and getItem) then
                    GHTAB = GHTAB or {}
                    GHTAB.RECIPEOUTPUTS = GHTAB.RECIPEOUTPUTS or {}
                    GHTAB.RECIPEOUTPUTS[id] = output or 0
                end
                if output and getIcon then self.icons[id] = getIcon(output) or self.icons[id] end
                local materials = {}
                for reagent = 1, getReagentCount(index) do
                    local _, _, quantity = getReagentInfo(index, reagent)
                    local reagentLink = getReagentLink(index, reagent)
                    local item = reagentLink and tonumber(reagentLink:match("|Hitem:(%d+)"))
                    if not item or not quantity then
                        materials = nil
                        break
                    end
                    tinsert(materials, format("%d.%d", item, quantity))
                end
                recipes[id] = materials and table.concat(materials, ":") or "-"
            end
        end
    end
    if not next(recipes) then return end
    return key, recipes
end

function Recipes:Capture(craft)
    local guild = Sync:GetGuildKey()
    local name = guild and Sync:GetOwnName()
    if not name then return end
    local modern = not craft and Trade and Trade.GetBaseProfessionInfo and Trade.GetAllRecipeIDs and Trade.GetRecipeInfo
    local key, recipes
    if modern then
        key, recipes = self:CaptureModern()
    else
        key, recipes = self:CaptureClassic(craft)
    end
    if not key then return end
    local entry = Sync:GetEntry(name)
    if not entry then return end
    entry.recipes = entry.recipes or {}
    local previous = entry.recipes[key] or {}
    local changed = entry.recipes[key] == nil
    if not modern then
        for id, materials in pairs(previous) do
            if recipes[id] == nil or recipes[id] == "-" then recipes[id] = materials end
        end
    end
    for id, materials in pairs(recipes) do
        if previous[id] ~= materials then changed = true end
    end
    for id in pairs(previous) do
        if recipes[id] == nil then changed = true end
    end
    entry.recipes[key] = recipes
    self.sent[guild] = self.sent[guild] or {}
    local sent = self.sent[guild]
    if changed or not sent[key] or GetTime() - sent[key] >= self.ANSWER_COOLDOWN then
        self:Publish(key, recipes)
        sent[key] = GetTime()
    end
    if changed then Sync:Notify() end
end

function Recipes:QueueItemRefresh(keys)
    self.bindingKeys = self.bindingKeys or {}
    for key in pairs(keys or {}) do self.bindingKeys[key] = true end
    if self.bindingPending then return end
    self.bindingPending = true
    local guild = Sync:GetGuildKey()
    C_Timer.After(0.5, function()
        local updates = self.bindingKeys
        self.bindingKeys, self.bindingPending = nil, nil
        if not guild or guild ~= Sync:GetGuildKey() then return end
        local name = Sync:GetOwnName()
        local data = name and Sync:GetData(name)
        for key in pairs(updates) do
            local recipes = data and data.recipes and data.recipes[key]
            if recipes then self:Publish(key, recipes) end
        end
        if self.onItemLoaded then self.onItemLoaded() end
    end)
end

function Recipes:ItemName(id)
    local cached = self.itemNames[id]
    if cached then return cached, true end
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name = getInfo and getInfo(id)
    if name then
        self.itemNames[id] = name
        return name, true
    end
    self.itemRequests[id] = true
    return "#" .. id, false
end

function Recipes:OutputDisplay(id)
    local item = self:Output(id)
    if item and item > 0 then
        local name, loaded = self:ItemName(item)
        return loaded and name or self:Name(id), self:MaterialIcon(item)
    end
    return self:Name(id), self:Icon(id)
end

function Recipes:OutputLink(id)
    local cached = self.outputLinks[id]
    if cached ~= nil then return cached or nil end
    local item = self:Output(id)
    local link
    if Trade and Trade.GetRecipeOutputItemData then
        local ok, output = pcall(Trade.GetRecipeOutputItemData, id)
        local hyperlink = ok and output and output.hyperlink
        if hyperlink and hyperlink:find("|Hitem:", 1, true) then link = hyperlink end
    end
    if link then
        self.outputLinks[id] = link
        return link
    end
    if item and item > 0 then return "item:" .. item end
    if self.outputs[id] == false or item == 0 then self.outputLinks[id] = false end
end

function Recipes.ShowTooltip(owner)
    local material, recipe = owner.ghTooltipMaterial, owner.ghTooltipRecipe
    local link = recipe and Recipes:OutputLink(recipe)
    local currency = material and material < 0 and GameTooltip.SetCurrencyByID and -material
    if material and material > 0 then link = "item:" .. material end
    local spell = not link and not material and GameTooltip.SetSpellByID and recipe
    if not link and not currency and not spell then return end
    if not GameTooltip:IsOwned(owner) then GameTooltip:SetOwner(owner, "ANCHOR_CURSOR") end
    if currency then
        GameTooltip:SetCurrencyByID(currency)
    elseif link then
        GameTooltip:SetHyperlink(link)
    else
        GameTooltip:SetSpellByID(spell)
    end
    GameTooltip:Show()
end

function Recipes:LearnedAt(id)
    local skills = GuildHelper.RecipeSkills
    return skills and id and skills[id]
end

function Recipes:ItemLink(id)
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local link = getInfo and select(2, getInfo(id))
    if not link then self.itemRequests[id] = true end
    return link
end

function Recipes:ChatLink(recipe, material)
    if material and material < 0 then
        local getCurrency = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyLink or GetCurrencyLink
        return getCurrency and getCurrency(-material, 0)
    elseif material and material > 0 then
        return self:ItemLink(material)
    elseif recipe then
        local link = self:OutputLink(recipe)
        if link and link:find("|H", 1, true) then return link end
        local item = link and tonumber(link:match("item:(%d+)"))
        if item then return self:ItemLink(item) end
        local getSpell = C_Spell and C_Spell.GetSpellLink or GetSpellLink
        return getSpell and getSpell(recipe)
    end
end

function Recipes.LinkClick(owner)
    if not IsModifiedClick or not IsModifiedClick("CHATLINK") then return false end
    if not owner.ghTooltipRecipe and not owner.ghTooltipMaterial then return false end
    local link = Recipes:ChatLink(owner.ghTooltipRecipe, owner.ghTooltipMaterial)
    local insert = ChatEdit_InsertLink or ChatFrameUtil and ChatFrameUtil.InsertLink
    if not link or not insert then return false end
    return insert(link) and true or false
end

function Recipes.HideTooltip(frame)
    if GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
end

function Recipes:RefreshTooltip(owner)
    owner.ghTooltipAt = GetTime()
    if owner.ghTooltipPending then return end
    owner.ghTooltipPending = true
    local function fire(delay)
        C_Timer.After(delay, function()
            local remaining = 0.12 - (GetTime() - (owner.ghTooltipAt or 0))
            if remaining > 0.005 then
                fire(remaining)
                return
            end
            owner.ghTooltipPending = nil
            if owner:IsVisible() and owner:IsMouseOver() and (owner.ghTooltipRecipe or owner.ghTooltipMaterial) then
                Recipes.ShowTooltip(owner)
            end
        end)
    end
    fire(0.12)
end

function Recipes:SetTooltip(owner, recipe, material)
    if owner.ghTooltipRecipe == recipe and owner.ghTooltipMaterial == material then return end
    owner.ghTooltipRecipe, owner.ghTooltipMaterial = recipe, material
    if (recipe or material) and not owner.ghTooltipBound then
        owner.ghTooltipBound = true
        if owner:GetObjectType() ~= "Button" then owner:HookScript("OnMouseUp", Recipes.LinkClick) end
        owner:HookScript("OnEnter", Recipes.ShowTooltip)
        owner:HookScript("OnLeave", Recipes.HideTooltip)
        owner:HookScript("OnHide", Recipes.HideTooltip)
        if not GameTooltip.supportsItemComparison then owner.UpdateTooltip = Recipes.ShowTooltip end
    end
    if GameTooltip:IsOwned(owner) then
        GameTooltip:Hide()
        if recipe or material then self:RefreshTooltip(owner) end
    elseif owner.ghTooltipPending then
        owner.ghTooltipAt = GetTime()
    end
end

function Recipes:Requirements(id, materials)
    if materials ~= true and (type(materials) ~= "string" or materials == "-") then return end
    local cached = self.requirements[id]
    if cached and cached.materials == materials then return cached.list or nil end
    if materials == true then
        self:LoadSchematic(id)
        cached = self.requirements[id]
        return cached and cached.list or nil
    end
    local requirements = {}
    for item, quantity in materials:gmatch("(%d+)%.(%d+)") do
        tinsert(requirements, {quantity = tonumber(quantity), options = {tonumber(item)}})
    end
    self.requirements[id] = {materials = materials, list = requirements}
    return requirements
end

function Recipes:MaterialIcon(id)
    if id > 0 then
        local getIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
        if getIcon then return getIcon(id) or 134400 end
    else
        local currency = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(-id)
        if currency then return currency.iconFileID or 134400 end
    end
    return 134400
end

function Recipes:MaterialNames(requirement)
    local names, seen, ids, complete = {}, {}, {}, true
    for _, id in ipairs(requirement.options) do
        local name
        if id > 0 then
            local loaded
            name, loaded = self:ItemName(id)
            if not loaded then complete = false end
        else
            local currency = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(-id)
            name = currency and currency.name or ("#" .. -id)
            if not currency or not currency.name then complete = false end
        end
        if not seen[id] then
            seen[id] = true
            tinsert(names, name)
            tinsert(ids, id)
        end
    end
    return names, ids, complete
end

function Recipes:MatchesMaterials(id, materials, query)
    local cached = self.materialSearch[id]
    if cached and cached.materials == materials and (cached.complete or cached.gen == self.itemInfoGen) then
        return cached.text:find(query, 1, true) ~= nil
    end
    local requirements = self:Requirements(id, materials)
    if not requirements then
        self.materialSearch[id] = {materials = materials, text = "", complete = true}
        return false
    end
    local terms, complete = {}, true
    for _, requirement in ipairs(requirements) do
        local names, _, loaded = self:MaterialNames(requirement)
        if not loaded then complete = false end
        tinsert(terms, table.concat(names, "\n"))
    end
    local text = strlower(table.concat(terms, "\n"))
    self.materialSearch[id] = {materials = materials, text = text, complete = complete, gen = self.itemInfoGen}
    return text:find(query, 1, true) ~= nil
end

function Recipes:Materials(id, materials)
    local requirements = self:Requirements(id, materials)
    if not requirements then return end
    local rows = {}
    for _, requirement in ipairs(requirements) do
        local names, ids = self:MaterialNames(requirement)
        tinsert(rows, {label = names[1], prefix = format("%dx", requirement.quantity), material = ids[1]})
        for index = 2, #names do
            tinsert(rows, {label = names[index], prefix = "/", material = ids[index]})
        end
    end
    return rows, requirements
end

local events = CreateFrame("Frame")
local function Register(event)
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then
        pcall(events.RegisterEvent, events, event)
    end
end

Register("TRADE_SKILL_SHOW")
Register("TRADE_SKILL_LIST_UPDATE")
Register("TRADE_SKILL_UPDATE")
Register("CRAFT_SHOW")
Register("CRAFT_UPDATE")
Register("TRADE_SKILL_CLOSE")
Register("CRAFT_CLOSE")
Register("GET_ITEM_INFO_RECEIVED")
Register("NEW_RECIPE_LEARNED")
events:SetScript("OnEvent", function(_, event, itemID, success)
    if event == "NEW_RECIPE_LEARNED" then
        Recipes.modernScan = nil
        return
    end
    if event == "GET_ITEM_INFO_RECEIVED" then
        local keys = Recipes.bindingRequests[itemID]
        local requested = Recipes.itemRequests[itemID]
        Recipes.bindingRequests[itemID], Recipes.itemRequests[itemID] = nil, nil
        if success then
            Recipes.itemInfoGen = Recipes.itemInfoGen + 1
            if keys or requested then Recipes:QueueItemRefresh(keys) end
        end
        return
    end
    if event == "TRADE_SKILL_CLOSE" or event == "CRAFT_CLOSE" then
        Recipes.capture = nil
        return
    end
    local capture = event
    Recipes.capture = capture
    if Recipes.scanPending then return end
    Recipes.scanPending = true
    C_Timer.After(0.25, function()
        Recipes.scanPending = false
        local latest = Recipes.capture
        if latest then Recipes:Capture(latest:sub(1, 6) == "CRAFT_") end
    end)
end)
