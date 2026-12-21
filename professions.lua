local _, GuildHelper = ...
local Window, Theme, Members, Sync = GuildHelper.Window, GuildHelper.Theme, GuildHelper.Members, GuildHelper.Sync
local Professions = {}
GuildHelper.Professions = Professions
local Recipes = GuildHelper.Recipes
Professions.skillSpells = {[129] = 3273, [164] = 2018, [165] = 2108, [171] = 2259, [182] = 2366, [185] = 2550, [186] = 2575, [197] = 3908, [202] = 4036, [333] = 7411, [356] = 7620, [393] = 8613, [755] = 25229, [773] = 45357, [794] = 78670}

function Professions:CreateList(parent, readOnly)
    local panel = CreateFrame("Frame", nil, parent)
    Theme:Panel(panel, "panel", "border", 7)
    local scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -16, 8)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(1, 1)
    scroll:SetScrollChild(body)
    local thumb = CreateFrame("Button", nil, panel)
    thumb:SetWidth(4)
    thumb:SetFrameLevel(scroll:GetFrameLevel() + 2)
    Theme:Round(thumb, "thumb", 2)
    thumb:Hide()
    local function updateThumb()
        GuildHelper.Dashboard:UpdateScrollThumb(scroll, thumb, scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll(), 8)
    end
    local function setOffset(offset)
        scroll:SetVerticalScroll(min(max(0, offset), scroll:GetVerticalScrollRange()))
        updateThumb()
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) setOffset(scroll:GetVerticalScroll() - delta * 36) end)
    scroll:SetScript("OnVerticalScroll", function()
        updateThumb()
        if panel.virtual then Professions:RenderVisibleRows(panel) end
    end)
    scroll:SetScript("OnScrollRangeChanged", function() setOffset(scroll:GetVerticalScroll()) end)
    scroll:SetScript("OnSizeChanged", function(_, width)
        body:SetWidth(max(1, width))
        updateThumb()
        if panel.virtual then Professions:RenderVisibleRows(panel) end
    end)
    Theme:BindScrollDrag(thumb, function()
        return scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange(), scroll:GetHeight() - 12 - thumb:GetHeight()
    end, setOffset)
    panel.scroll, panel.body, panel.rows = scroll, body, {}
    panel.readOnly = readOnly
    return panel
end

function Professions:AcquireRow(panel, slot, step)
    local row = panel.rows[slot]
    if row then return row end
    if panel.readOnly then
        row = CreateFrame("Frame", nil, panel.body)
        row.text = Theme:Text(row, 13, "text")
        row.text:SetWordWrap(true)
        if not panel.fitText then row.text:SetHeight(step - 2) end
    else
        row = Members:CreateButton(panel.body, "LID_FBALL")
        row.text.ghTrans = nil
        row.text:ClearAllPoints()
        row.selection = Theme:Fill(row:CreateTexture(nil, "ARTWORK"), "accent")
        row.selection:SetPoint("TOPLEFT", 1, -5)
        row.selection:SetPoint("BOTTOMLEFT", 1, 5)
        row.selection:SetWidth(3)
        if not row.native then
            row:SetScript("OnEnter", function(button) Theme:SetKey(button.fill, button.selected and "rowSelected" or "hover") end)
            row:SetScript("OnLeave", function(button) Theme:SetKey(button.fill, button.selected and "rowSelected" or "control") end)
        end
        row:SetScript("OnClick", function(button)
            if Recipes.LinkClick(button) then return end
            if button.onClick then button.onClick(button.entryKey) end
        end)
    end
    if panel.maxLines then row.text:SetMaxLines(panel.maxLines) end
    row:SetHeight(step - 2)
    row.text:SetPoint("LEFT", 8, 0)
    row.text:SetPoint("RIGHT", -8, 0)
    row.text:SetJustifyH("LEFT")
    panel.rows[slot] = row
    return row
end

function Professions:PopulateRow(panel, row, entry, offset, width, step, onClick, selected)
    row.text:SetText(entry.label)
    if not width then row.text:SetWordWrap(entry.sub == nil) end
    local lift = entry.sub and 7 or 0
    if entry.sub and not row.sub then
        row.sub = Theme:Text(row, 11, "muted")
        row.sub:SetJustifyH("LEFT")
        row.sub:SetWordWrap(false)
    end
    if row.sub then
        row.sub:SetText(entry.sub or "")
        row.sub:SetShown(entry.sub ~= nil)
    end
    if not width then row:SetHeight(entry.sub and 38 or step - 2) end
    if entry.value then
        if not row.value then
            row.value = Theme:Text(row, 13, "text")
            row.value:SetJustifyH("RIGHT")
        end
        row.value:SetPoint("RIGHT", -8, entry.valueTop and lift or 0)
        row.value:SetText(entry.value)
    end
    if row.value then row.value:SetShown(entry.value ~= nil) end
    local texture = entry.icon or (entry.material and Recipes:MaterialIcon(entry.material)) or (entry.id and Recipes:Icon(entry.id))
    if entry.prefix then
        if not row.prefix then
            row.prefix = Theme:Text(row, 13, "text")
            row.prefix:SetPoint("LEFT", 8, 0)
            row.prefix:SetWidth(30)
            row.prefix:SetJustifyH("RIGHT")
        end
        row.prefix:SetText(entry.prefix)
    end
    if row.prefix then row.prefix:SetShown(entry.prefix ~= nil) end
    if texture then
        if not row.icon then
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(20, 20)
        end
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", entry.prefix and 43 or 7, 0)
        row.icon:SetTexture(texture)
    end
    if row.icon then row.icon:SetShown(texture ~= nil) end
    local inset = entry.prefix and 70 or ((texture or entry.member) and 35 or 8)
    local rowStep = entry.sub and 40 or step
    if entry.sub then
        row.sub:ClearAllPoints()
        row.sub:SetPoint("LEFT", inset, -8)
        row.sub:SetPoint("RIGHT", -8, -8)
    end
    row.text:ClearAllPoints()
    if width then
        row.text:SetPoint("LEFT", inset, 0)
        row.text:SetWidth(max(1, width - inset - 8))
        local height = max(texture and 20 or 16, ceil(row.text:GetStringHeight())) + 4
        row:SetHeight(height)
        rowStep = height + 2
        offset = offset + (entry.gap or 0)
    else
        row.text:SetPoint("LEFT", inset, lift)
        if entry.value then
            row.text:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
        else
            row.text:SetPoint("RIGHT", -8, 0)
        end
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -offset)
    row:SetPoint("TOPRIGHT", panel.body, "TOPRIGHT", 0, -offset)
    if not panel.readOnly then
        if entry.member then
            if not row.avatar then
                row.avatar = Members:CreateAvatar(row, 22, 11)
                row.avatar:SetPoint("LEFT", 7, 0)
            end
            local r, g, b = Members:GetClassColor(entry.member)
            Members:FillAvatar(row.avatar, entry.member, Members:GetData(entry.member), r, g, b)
        end
        if row.avatar then row.avatar:SetShown(entry.member ~= nil) end
        row.member = entry.member
        if entry.member and not row.memberTip then
            row.memberTip = true
            row:HookScript("OnEnter", function(button)
                if button.member then Members:ShowTooltip(button) end
            end)
            row:HookScript("OnLeave", function(button)
                if button.member and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
            end)
        end
        row.entryKey = entry.key
        row.onClick = onClick
        row.selected = selected == entry.key
        row.selection:SetShown(row.selected)
        if not row.native then
            Theme:SetKey(row.fill, row.selected and "rowSelected" or (row:IsMouseOver() and "hover" or "control"))
        end
    end
    if panel.readOnly then row:EnableMouse(entry.material ~= nil) end
    Recipes:SetTooltip(row, entry.id or entry.order and entry.order.recipe, entry.material)
    row:Show()
    return offset + rowStep
end

function Professions:RenderVisibleRows(panel)
    local virtual = panel.virtual
    if not virtual then return end
    local entries, tops, bottoms, sepOffsets = virtual.entries, virtual.tops, virtual.bottoms, virtual.sepOffsets
    local count = #entries
    local scrollTop = panel.scroll:GetVerticalScroll() or 0
    local viewHeight = panel.scroll:GetHeight() or 0
    if viewHeight <= 0 then viewHeight = 600 end
    local scrollBottom = scrollTop + viewHeight

    local low, high, first = 1, count, count + 1
    while low <= high do
        local mid = floor((low + high) / 2)
        if bottoms[mid] > scrollTop then
            first = mid
            high = mid - 1
        else
            low = mid + 1
        end
    end

    local slot = 0
    for index = first, count do
        if tops[index] >= scrollBottom then break end
        slot = slot + 1
        local row = self:AcquireRow(panel, slot, virtual.step)
        self:PopulateRow(panel, row, entries[index], tops[index], nil, virtual.step, virtual.onClick, virtual.selected)
    end
    for index = slot + 1, #panel.rows do
        local row = panel.rows[index]
        row.member = nil
        row.entryKey = nil
        row.onClick = nil
        row:Hide()
    end

    panel.separators = panel.separators or {}
    local sepSlot = 0
    for _, sepY in ipairs(sepOffsets) do
        if sepY >= scrollTop - 10 and sepY <= scrollBottom + 10 then
            sepSlot = sepSlot + 1
            local separator = panel.separators[sepSlot]
            if not separator then
                separator = Theme:Line(panel.body, "divider")
                separator:SetHeight(1)
                panel.separators[sepSlot] = separator
            end
            separator:ClearAllPoints()
            separator:SetPoint("TOPLEFT", 4, -sepY)
            separator:SetPoint("TOPRIGHT", -4, -sepY)
            separator:Show()
        end
    end
    for index = sepSlot + 1, #panel.separators do panel.separators[index]:Hide() end
end

function Professions:ShowRows(panel, entries, onClick, selected, splits)
    local step = panel.rowStep or (panel.readOnly and 36 or 30)
    local width = panel.fitText and panel.body:GetWidth()
    panel.separators = panel.separators or {}
    if not width then
        local tops, bottoms, sepOffsets = {}, {}, {}
        local offset, divider = 0, 1
        for index, entry in ipairs(entries) do
            if splits and index == splits[divider] then
                sepOffsets[#sepOffsets + 1] = offset + 4
                offset = offset + 10
                divider = divider + 1
            end
            local rowStep = entry.sub and 40 or step
            tops[index] = offset
            bottoms[index] = offset + rowStep
            offset = offset + rowStep
        end
        panel.virtual = {
            entries = entries,
            tops = tops,
            bottoms = bottoms,
            sepOffsets = sepOffsets,
            onClick = onClick,
            selected = selected,
            step = step,
        }
        panel.body:SetHeight(max(1, offset))
        panel.scroll:SetVerticalScroll(min(panel.scroll:GetVerticalScroll(), panel.scroll:GetVerticalScrollRange()))
        self:RenderVisibleRows(panel)
        return
    end

    panel.virtual = nil
    for _, separator in ipairs(panel.separators) do separator:Hide() end
    local offset, divider = 0, 1
    for index, entry in ipairs(entries) do
        if splits and index == splits[divider] then
            local separator = panel.separators[divider]
            if not separator then
                separator = Theme:Line(panel.body, "divider")
                separator:SetHeight(1)
                panel.separators[divider] = separator
            end
            separator:ClearAllPoints()
            separator:SetPoint("TOPLEFT", 4, -offset - 4)
            separator:SetPoint("TOPRIGHT", -4, -offset - 4)
            separator:Show()
            offset = offset + 10
            divider = divider + 1
        end
        local row = self:AcquireRow(panel, index, step)
        offset = self:PopulateRow(panel, row, entry, offset, width, step, onClick, selected)
    end
    for index = #entries + 1, #panel.rows do panel.rows[index]:Hide() end
    panel.body:SetHeight(max(1, offset))
    panel.scroll:SetVerticalScroll(min(panel.scroll:GetVerticalScroll(), panel.scroll:GetVerticalScrollRange()))
end

Professions.EMPTYSKILLS = {skills = {}, seen = {}, keys = {}, highestRank = 0}

function Professions:GetSkillIcon(id)
    self.skillIcons = self.skillIcons or {}
    local icon = id and self.skillIcons[id]
    if icon then return icon end
    local spell = self.skillSpells[id]
    local getTexture = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
    icon = spell and getTexture and getTexture(spell)
    icon = icon or Sync.classProfessions[id] or "Interface\\Icons\\Trade_BlackSmithing"
    if id then self.skillIcons[id] = icon end
    return icon
end

function Professions:GetSkillSet(professions, uncached)
    if not professions then return self.EMPTYSKILLS end
    local cache = self.skillCache
    if not cache then
        cache = setmetatable({}, {__mode = "k"})
        self.skillCache = cache
    end
    local set = not uncached and cache[professions]
    if set then return set end
    set = {skills = {}, seen = {}, keys = {}, highestRank = 0}
    local seen = set.seen
    for _, skill in ipairs(professions) do
        local id = Sync:GetProfessionID(skill[1], skill[4])
        local key = id or skill[1]
        local name = Sync:GetProfessionName(id, skill[1])
        local icon = self:GetSkillIcon(id)
        if not seen[key] then tinsert(set.keys, {key = key, name = name, icon = icon}) end
        local rank, cap = skill[2] or 0, skill[3] or 0
        local entry = {label = name, key = key, strKey = tostring(key), icon = icon, rank = rank, cap = cap, value = format("%d/%d", rank, cap)}
        if not seen[key] or rank > seen[key].rank then seen[key] = entry end
        set.highestRank = max(set.highestRank, rank)
        tinsert(set.skills, entry)
    end
    if not uncached then cache[professions] = set end
    return set
end

function Professions.ByMember(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    if a.member.online ~= b.member.online then return a.member.online end
    return a.key < b.key
end

function Professions:BuildSelectedCrafters(selected, recipeContexts, filter)
    selected.crafters, selected.members = {}, {}
    local id = selected.id
    local share = Recipes.shareable[id]
    for _, ctx in ipairs(recipeContexts) do
        local data = ctx.data
        local member = ctx.member
        local bestSkill, bestMaterials
        for key, skill in pairs(ctx.seen) do
            if not filter or filter == key then
                local recipeKey = skill.strKey
                local known = data.recipes[recipeKey]
                local materials = known and known[id]
                if materials ~= nil and (ctx.own or share == true or (share ~= false and Recipes:CanSee(data, recipeKey, id))) and (not bestSkill or skill.rank > bestSkill.rank) then
                    bestSkill, bestMaterials = skill, materials
                end
            end
        end
        if bestSkill then
            local status = member.online and GuildHelper:Trans("LID_ONLINE") or (FRIENDS_LIST_OFFLINE or PLAYER_OFFLINE or "")
            local zone = member.zone and member.zone ~= "" and ("  -  " .. member.zone) or ""
            local crafter = {key = member.name, label = Members:NameWithTwitch(member), sub = status .. zone, member = member, materials = bestMaterials, rank = bestSkill.rank, value = bestSkill.value}
            selected.members[member.name] = crafter
            tinsert(selected.crafters, crafter)
        end
    end
    table.sort(selected.crafters, self.ByMember)
end

function Professions:AddLateCrafters(lateResults, recipeContexts, filter)
    local shareable = Recipes.shareable
    for _, result in ipairs(lateResults) do
        local id = result.id
        local share = shareable[id]
        for i = 1, result.firstCtx - 1 do
            local ctx = recipeContexts[i]
            local data = ctx.data
            local member = ctx.member
            for key, skill in pairs(ctx.seen) do
                if not filter or filter == key then
                    local recipeKey = skill.strKey
                    local known = data.recipes[recipeKey]
                    local materials = known and known[id]
                    if materials ~= nil and (ctx.own or share == true or (share ~= false and Recipes:CanSee(data, recipeKey, id))) then
                        if materials ~= "-" then result.materials = materials end
                        if result.last ~= member.name then
                            result.last = member.name
                            result.count = result.count + 1
                        end
                    end
                end
            end
        end
    end
end

function Professions:UpdateSelection(keepCrafters, skipResultsRefresh)
    local page = self.page
    if not page or not page:IsVisible() then return end
    local state = page.state
    if not state then return self:Update() end
    local results, recipeContexts, byRecipe, filter = state.results, state.recipeContexts, state.byRecipe, state.filter
    local selected
    for _, result in ipairs(results) do
        if result.key == page.selected then
            selected = result
            break
        end
    end
    if not byRecipe then selected = selected or results[1] end
    if byRecipe and selected and (not keepCrafters or not selected.crafters) then
        self:BuildSelectedCrafters(selected, recipeContexts, filter)
    end
    page.selected = selected and selected.key
    local crafter = selected and selected.members and selected.members[page.selectedCrafter]
    page.selectedCrafter = crafter and crafter.key
    page.member = crafter and crafter.member or selected and selected.member
    self:UpdateRequestNotice()
    page.whisper:SetEnabled(page.member ~= nil and not Members:IsSelf(page.member))
    self:UpdateWhisperAlt(page)
    if not skipResultsRefresh and page.results.virtual and page.results.virtual.selected ~= page.selected then
        page.results.virtual.selected = page.selected
        self:RenderVisibleRows(page.results)
    end
    local details = {}
    local recipe = selected and selected.id
    local panel = page.details
    panel.recipeHeader:SetShown(recipe ~= nil)
    Recipes:SetTooltip(panel.recipeOutput, recipe)
    page.crafters:SetShown(recipe ~= nil)
    panel.scroll:SetPoint("TOPLEFT", 8, recipe and -(108 + page.craftersHeight) or -8)
    panel.scroll:SetShown(byRecipe and true or false)
    page.browser:SetShown(not byRecipe)
    if byRecipe then page.recipeSearch:ClearFocus() end
    page.order:Show()
    self:ResizeDetails(page, page:GetWidth())
    page.byMaterial:SetShown(byRecipe and true or false)
    panel:SetPoint("BOTTOMRIGHT", page.order, "TOPRIGHT", 0, 8)
    page.orderRecipe, page.orderRequirements = recipe, nil
    if recipe then
        local name, icon = Recipes:OutputDisplay(recipe)
        panel.recipeTitle:SetText(name)
        panel.recipeIcon:SetTexture(icon)
        local learnedAt = Recipes:LearnedAt(recipe)
        panel.recipeSkill:SetText(learnedAt and format(GuildHelper:Trans("LID_RECIPELEARNEDAT"), learnedAt) or "")
        if keepCrafters and page.crafters.virtual and page.crafters.virtual.entries == selected.crafters then
            page.crafters.virtual.selected = page.selectedCrafter
            self:RenderVisibleRows(page.crafters)
        else
            self:ShowRows(page.crafters, selected.crafters, function(key)
                page.selectedCrafter = key
                self:UpdateSelection(true)
                Recipes:RequestPlayer(page.member)
            end, page.selectedCrafter)
        end
        details, page.orderRequirements = Recipes:Materials(recipe, crafter and crafter.materials or selected.materials)
        if not details then
            details = {{label = GuildHelper:Trans("LID_NODATA")}}
        elseif #details == 0 then
            details = {{label = GuildHelper:Trans("LID_RECIPE_NOMATERIALS")}}
        end
    end
    if not byRecipe then self:ShowPlayerRecipes(page, selected) end
    local service = not byRecipe and filter and Recipes.SERVICEBYSKILL[filter]
    if service then page.orderRecipe, page.orderRequirements = service, {} end
    local canOrder = page.member and not Members:IsSelf(page.member) and page.orderRequirements ~= nil
        and Recipes:CanOrder(Members:GetData(page.member), page.orderRecipe)
    page.order:SetEnabled(canOrder)
    if page.order.native then
        page.order:SetAlpha(canOrder and 1 or 0.55)
    else
        Theme:SetKey(page.order.fill, canOrder and "accent" or "control")
        Theme:SetKey(page.order.text, canOrder and "accentText" or "muted")
    end
    self:ShowRows(page.details, details)
end

function Professions:Update()
    local page = self.page
    if not page or not page:IsVisible() then return end
    local counts, filters, results, recipes = {}, {}, {}, {}
    local query = strlower(strtrim(page.search:GetText()))
    local byRecipe = page.byRecipe:GetChecked()
    local byMaterial = byRecipe and page.byMaterial:GetChecked()
    local missing, captured = false, false
    local materialMiss, materialHit, nameHits, recipeContexts, lateResults = {}, {}, {}, {}, {}
    local shareable, lowerNames, materialSearch, itemInfoGen = Recipes.shareable, Recipes.lowerNames, Recipes.materialSearch, Recipes.itemInfoGen
    local function addCrafters(ctx, ctxIndex)
        local data = ctx.data
        local member = ctx.member
        for key, skill in pairs(ctx.seen) do
            if not page.filter or page.filter == key then
                local recipeKey = skill.strKey
                local known = data.recipes[recipeKey]
                if known then captured = true else missing = true end
                if known and (query ~= "" or page.focusName) then
                    for id, materials in pairs(known) do
                        local nameMatches = nameHits[id]
                        if nameMatches == nil then
                            if query == "" then
                                nameMatches = true
                            else
                                local lower = lowerNames[id]
                                nameMatches = (lower or Recipes:LowerName(id)):find(query, 1, true) ~= nil
                            end
                            nameHits[id] = nameMatches
                        end
                        local result = recipes[id]
                        local matched = nameMatches or result ~= nil and result.matched
                        if not matched and byMaterial then
                            if materialHit[id] == materials then
                                matched = true
                            elseif materialMiss[id] ~= materials then
                                local cachedMat = materialSearch[id]
                                local hit
                                if cachedMat and cachedMat.materials == materials and (cachedMat.complete or cachedMat.gen == itemInfoGen) then
                                    hit = cachedMat.text:find(query, 1, true) ~= nil
                                else
                                    hit = Recipes:MatchesMaterials(id, materials, query)
                                end
                                if hit then
                                    matched = true
                                    materialHit[id] = materials
                                else
                                    materialMiss[id] = materials
                                end
                            end
                        end
                        local share = shareable[id]
                        if matched and not ctx.own and share ~= true and (share == false or not Recipes:CanSee(data, recipeKey, id)) then
                            matched = false
                        end
                        if matched then
                            if not result then
                                result = {key = id, recipe = Recipes:Name(id), id = id, count = 0}
                                recipes[id] = result
                            end
                            if not result.matched then
                                result.matched = true
                                tinsert(results, result)
                                if not nameMatches and ctxIndex > 1 then
                                    result.firstCtx = ctxIndex
                                    tinsert(lateResults, result)
                                end
                            end
                            if materials ~= "-" then result.materials = materials end
                            if result.last ~= member.name then
                                result.last = member.name
                                result.count = result.count + 1
                            end
                        end
                    end
                end
            end
        end
    end
    Members:ScanRemote()
    local all = Members:GetAll()
    local roster = all
    if page.focusName then
        roster = {}
        for _, member in ipairs(all) do
            if member.name == page.focusName then
                roster[1] = member
                break
            end
        end
    end
    local onlineOnly = page.online:GetChecked()
    local store = Sync:GetStore()
    for _, member in ipairs(roster) do
        local data = Members:GetData(member, store)
        local own = Members:IsSelf(member)
        local set
        if own then
            set = self:GetSkillSet(Sync:GetOwnProfessions())
        else
            set = self:GetSkillSet(data and data.professions)
        end
        local skills, seen, highestRank = set.skills, set.seen, set.highestRank
        for _, info in ipairs(set.keys) do
            local filter = counts[info.key]
            if not filter then
                filter = {key = info.key, name = info.name, count = 0, icon = info.icon}
                counts[info.key] = filter
                tinsert(filters, filter)
            end
            filter.count = filter.count + 1
        end
        if #skills > 0 and (not onlineOnly or member.online) then
            if byRecipe then
                if not member.remote then
                    if data and data.recipes then
                        local ctx = {member = member, data = data, own = own, seen = seen}
                        local ctxIndex = #recipeContexts + 1
                        recipeContexts[ctxIndex] = ctx
                        addCrafters(ctx, ctxIndex)
                    elseif not page.filter or seen[page.filter] then
                        missing = true
                    end
                end
            elseif (not page.filter or seen[page.filter]) and (query == "" or strlower(member.name):find(query, 1, true) or strlower(member.short):find(query, 1, true)) then
                local status = member.online and GuildHelper:Trans("LID_ONLINE") or (FRIENDS_LIST_OFFLINE or PLAYER_OFFLINE or "")
                local zone = member.zone and member.zone ~= "" and ("  -  " .. member.zone) or ""
                local filterSkill = page.filter and seen[page.filter]
                tinsert(results, {key = member.name, label = Members:NameWithTwitch(member), sub = status .. zone, member = member, skills = skills, seen = seen, rank = filterSkill and filterSkill.rank or highestRank, value = filterSkill and filterSkill.value})
            end
        end
    end
    if page.filter and not counts[page.filter] then
        page.filter = false
        return self:Update()
    end
    if #lateResults > 0 then
        self:AddLateCrafters(lateResults, recipeContexts, page.filter)
    end
    table.sort(filters, function(a, b) return a.name < b.name end)
    for _, filter in ipairs(filters) do filter.label = format("%s  (%d)", filter.name, filter.count) end
    local filterSplits
    filters, filterSplits = Sync:GroupProfessions(filters, function(entry) return entry.key end)
    tinsert(filters, 1, {key = false, label = GuildHelper:Trans("LID_FBALL")})
    for index, split in ipairs(filterSplits) do filterSplits[index] = split + 1 end
    if byRecipe then
        table.sort(results, function(a, b)
            if a.recipe ~= b.recipe then return a.recipe < b.recipe end
            return a.key < b.key
        end)
    else
        table.sort(results, self.ByMember)
    end
    local total = #results
    for index = total, 101, -1 do results[index] = nil end
    if byRecipe then
        for _, result in ipairs(results) do
            result.label = format("%s  (%d)", result.recipe, result.count)
        end
    end
    local selected
    for _, result in ipairs(results) do
        if result.key == page.selected then
            selected = result
            break
        end
    end
    if not byRecipe then selected = selected or results[1] end
    page.selected = selected and selected.key
    page.state = {results = results, recipeContexts = recipeContexts, byRecipe = byRecipe, filter = page.filter}
    page.empty:SetText(GuildHelper:Trans(byRecipe and (query == "" and not page.focusName and "LID_RECIPESEARCH" or "LID_RECIPENOMATCH") or "LID_NODATA"))
    page.empty:SetShown(#results == 0)
    local notice = byRecipe and (missing or not captured) and GuildHelper:Trans("LID_RECIPEDATAMISSING") or ""
    if total > #results then
        local count = format("%d / %d", #results, total)
        notice = notice ~= "" and notice .. "  (" .. count .. ")" or count
    end
    page.baseNotice = notice
    self:ShowRows(page.filters, filters, function(key)
        page.filter = key
        if page.results then page.results.scroll:SetVerticalScroll(0) end
        self:Update()
    end, page.filter, filterSplits)
    self:ShowRows(page.results, results, function(key)
        if page.selected ~= key then
            page.selectedCrafter = nil
            page.crafters.scroll:SetVerticalScroll(0)
        end
        page.selected = key
        page.details.scroll:SetVerticalScroll(0)
        self:UpdateSelection()
        if not byRecipe then Recipes:RequestPlayer(page.member) end
    end, page.selected)
    self:UpdateSelection(false, true)
end

function Professions:UpdateRequestNotice()
    local page = self.page
    if not page or not page:IsVisible() then return end
    local key = page.member and Recipes:PlayerRequestKey(page.member.short)
    local request = key and Recipes.playerRequests and Recipes.playerRequests[key]
    if not request then
        page.notice:SetText(page.baseNotice or "")
    elseif request.status == "receiving" then
        page.notice:SetText(format(GuildHelper:Trans("LID_RECIPE_SYNC_RECEIVING"), request.received, request.total))
    else
        page.notice:SetText(GuildHelper:Trans("LID_RECIPE_SYNC_" .. request.status:upper()))
    end
end

Professions.CRAFTERSHEIGHT = 130
Professions.CRAFTERSMIN = 50

function Professions:LayoutCrafters(page, height)
    local details = page.details
    local limit = max(self.CRAFTERSMIN, floor((details:GetHeight() or 0) - 168))
    height = floor(min(max(tonumber(height) or self.CRAFTERSHEIGHT, self.CRAFTERSMIN), limit > self.CRAFTERSMIN and limit or 600))
    page.craftersHeight = height
    page.crafters:SetHeight(height)
    details.recipeHeader:SetHeight(96 + height)
    details.craftersDivider:SetPoint("TOPLEFT", 0, -(73 + height))
    details.craftersDivider:SetPoint("TOPRIGHT", 0, -(73 + height))
    details.craftersMaterials:SetPoint("TOPLEFT", 0, -(81 + height))
    if details.recipeHeader:IsShown() then details.scroll:SetPoint("TOPLEFT", 8, -(108 + height)) end
end

function Professions:CreateCraftersGrip(page)
    local grip = CreateFrame("Button", nil, page.crafters)
    grip:SetPoint("BOTTOMLEFT", 8, -4)
    grip:SetPoint("BOTTOMRIGHT", -8, -4)
    grip:SetHeight(10)
    grip:SetFrameLevel(page.crafters:GetFrameLevel() + 6)
    local bar = CreateFrame("Frame", nil, grip)
    bar:SetSize(36, 4)
    bar:SetPoint("CENTER", 0, 1)
    Theme:Round(bar, "thumb", 2)
    bar:SetAlpha(0.5)
    grip:SetScript("OnEnter", function() bar:SetAlpha(1) end)
    grip:SetScript("OnLeave", function() if not grip.dragging then bar:SetAlpha(0.5) end end)
    grip:SetScript("OnMouseDown", function()
        local _, y = GetCursorPosition()
        grip.dragging = true
        grip.startY, grip.startHeight = y / page.crafters:GetEffectiveScale(), page.craftersHeight
        grip:SetScript("OnUpdate", function()
            local _, cursor = GetCursorPosition()
            self:LayoutCrafters(page, grip.startHeight + grip.startY - cursor / page.crafters:GetEffectiveScale())
        end)
    end)
    grip:SetScript("OnMouseUp", function()
        grip.dragging = nil
        grip:SetScript("OnUpdate", nil)
        if not grip:IsMouseOver() then bar:SetAlpha(0.5) end
        GuildHelper:SetConfig("PROFCRAFTERSHEIGHT", page.craftersHeight)
    end)
end

function Professions:ResizeDetails(page, pageWidth)
    local width = page.byRecipe:GetChecked() and max(300, min(380, floor(pageWidth * 0.36))) or max(310, floor(pageWidth * 0.48))
    page.details:SetWidth(width)
    page.order:SetWidth(width)
    page.buttonWidth = width
    if page.details.craftersDivider then self:LayoutCrafters(page, page.craftersHeight) end
    self:LayoutWhisper(page)
end

function Professions:LayoutWhisper(page)
    local width = page.buttonWidth or page.whisper:GetWidth()
    local alt = page.whisperAlt and page.whisperAlt.target
    local half = floor((width - 6) / 2)
    page.whisper:SetWidth(alt and half or width)
    if not page.whisperAlt then return end
    page.whisperAlt:SetShown(alt ~= nil)
    page.whisperAlt:SetWidth(width - 6 - half)
end

function Professions:UpdateWhisperAlt(page)
    local alt = Members:GetOnlineAlt(page.member)
    page.whisperAlt.target = alt
    if alt then page.whisperAlt.text:SetText(format(GuildHelper:Trans("LID_WHISPERALT"), Members:ColoredName(alt))) end
    self:LayoutWhisper(page)
end

function Professions:ShowPlayerRecipes(page, selected)
    local skills, splits = Sync:GroupProfessions(selected and selected.skills or {}, function(entry) return entry.key end)
    local memberName = page.member and page.member.name
    if page.browserMember ~= memberName or page.browserFilter ~= page.filter then
        page.browserMember, page.browserFilter = memberName, page.filter
        page.skill, page.playerRecipe = page.filter or nil, nil
    end
    local skill
    for _, entry in ipairs(skills) do
        if entry.key == page.skill then skill = entry break end
    end
    skill = skill or skills[1]
    local skillKey = skill and skill.key
    if page.skill ~= skillKey then page.playerRecipe = nil end
    page.skill = skillKey
    self:ShowRows(page.skills, skills, function(key)
        page.skill, page.playerRecipe = key, nil
        self:UpdateSelection()
    end, skillKey, splits)
    page.rank:SetShown(skill ~= nil)
    if skill then
        page.rank:SetMinMaxValues(0, max(1, skill.cap))
        page.rank:SetValue(skill.rank)
        page.rank.text:SetText(format("%s  %d/%d", skill.label, skill.rank, skill.cap))
    end

    local data = page.member and Members:GetData(page.member)
    local query = strlower(strtrim(page.recipeSearch:GetText()))
    local entries, recipe, hasRecipes = {}, nil, false
    local own = Members:IsSelf(page.member)
    for _, profession in ipairs(skills) do
        if profession.key == skillKey or query ~= "" then
            local key = tostring(profession.key)
            local known = data and data.recipes and data.recipes[key]
            hasRecipes = hasRecipes or known ~= nil
            for id, materials in pairs(known or {}) do
                if (own or Recipes:CanSee(data, key, id)) and (query == "" or Recipes:LowerName(id):find(query, 1, true) or Recipes:MatchesMaterials(id, materials, query)) then
                    local name = Recipes:Name(id)
                    local label = query ~= "" and (name .. "  |cffaaaaaa" .. profession.label .. "|r") or name
                    local entry = {key = key .. ":" .. id, id = id, label = label, materials = materials}
                    tinsert(entries, entry)
                    if page.playerRecipe == entry.key then recipe = entry end
                end
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.label ~= b.label then return a.label < b.label end
        return a.key < b.key
    end)
    recipe = recipe or entries[1]
    local id = recipe and recipe.id
    local recipeKey = recipe and recipe.key
    if page.playerRecipe ~= recipeKey then page.reagents.scroll:SetVerticalScroll(0) end
    page.playerRecipe = recipeKey
    self:ShowRows(page.playerRecipes, entries, function(value)
        page.playerRecipe = value
        page.reagents.scroll:SetVerticalScroll(0)
        self:UpdateSelection()
    end, recipeKey)
    page.recipeEmpty:SetShown(#entries == 0)
    page.recipeEmpty:SetText(GuildHelper:Trans(hasRecipes and "LID_RECIPENOMATCH" or "LID_NODATA"))
    local rows, requirements
    if recipe then rows, requirements = Recipes:Materials(id, recipe.materials) end
    page.orderRecipe, page.orderRequirements = id, requirements
    if recipe and (not rows or #rows == 0) then
        rows = {{label = GuildHelper:Trans(rows and "LID_RECIPE_NOMATERIALS" or "LID_NODATA")}}
    end
    self:ShowRows(page.reagents, rows or {})
end

function Professions:Focus(member)
    self.focus = member
    Window:SelectPage("professions")
end

function Professions:Refresh()
    if not self.page or not self.page:IsVisible() then return end
    Members:ScanIfNeeded()
    self:Update()
end

function Professions:Build(content)
    local title = Window:CreatePageTitle(content, "LID_PROFESSIONS")
    local page = CreateFrame("Frame", nil, content)
    page:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    page:SetPoint("BOTTOMRIGHT", -Window.PADDING, Window.PADDING)
    self.page = page
    page.filter = false
    page.scope = Members:CreatePill(content)
    page.scope:SetPoint("LEFT", title, "RIGHT", 12, 0)
    page.scope:SetScript("OnClick", function()
        page.focusName, page.selected, page.selectedCrafter = nil, nil, nil
        page.filter = false
        page.scope:Hide()
        page.filters.scroll:SetVerticalScroll(0)
        page.results.scroll:SetVerticalScroll(0)
        page.details.scroll:SetVerticalScroll(0)
        self:Update()
    end)
    page.scope:Hide()
    page.search = GuildHelper.Groups:CreateBox(page, 80)
    page.search:SetPoint("TOPLEFT", 0, -5)
    page.search:SetWidth(240)
    local placeholder = Theme:Text(page.search, 13, "muted")
    local inset = page.search:GetTextInsets()
    placeholder:SetPoint("LEFT", max(5, inset), 0)
    Theme:SetTrans(placeholder, "LID_SEARCHPLACEHOLDER")
    page.search:SetScript("OnTextChanged", function(box, userInput)
        placeholder:SetShown(box:GetText() == "")
        if page.results then page.results.scroll:SetVerticalScroll(0) end
        if userInput then
            self:QueueUpdate()
        else
            self:Update()
        end
    end)
    page.online = GuildHelper.Settings:CreateCheck(page)
    page.online:SetPoint("LEFT", page.search, "RIGHT", 14, 0)
    local onlineLabel = Theme:Text(page.online, 13, "text")
    Theme:SetTrans(onlineLabel, "LID_ONLINEONLY")
    onlineLabel:SetPoint("LEFT", page.online, "RIGHT", 6, 0)
    page.online:SetScript("OnClick", function(button)
        if not Theme:IsNative() then button:SetChecked(not button:GetChecked()) end
        if page.results then page.results.scroll:SetVerticalScroll(0) end
        self:Update()
    end)

    page.byRecipe = GuildHelper.Settings:CreateCheck(page)
    page.byRecipe:SetPoint("LEFT", onlineLabel, "RIGHT", 14, 0)
    local recipeLabel = Theme:Text(page.byRecipe, 13, "text")
    Theme:SetTrans(recipeLabel, "LID_RECIPESEARCH")
    recipeLabel:SetPoint("LEFT", page.byRecipe, "RIGHT", 6, 0)
    page.byRecipe:SetScript("OnClick", function(button)
        if not Theme:IsNative() then button:SetChecked(not button:GetChecked()) end
        page.selected, page.selectedCrafter = nil, nil
        page.search:SetText("")
        page.results.scroll:SetVerticalScroll(0)
        page.details.scroll:SetVerticalScroll(0)
        if button:GetChecked() then Recipes:Request() end
        self:Update()
    end)

    page.byMaterial = GuildHelper.Settings:CreateCheck(page)
    page.byMaterial:SetPoint("LEFT", recipeLabel, "RIGHT", 14, 0)
    local materialLabel = Theme:Text(page.byMaterial, 13, "text")
    Theme:SetTrans(materialLabel, "LID_RECIPESEARCHMATERIALS")
    materialLabel:SetPoint("LEFT", page.byMaterial, "RIGHT", 6, 0)
    page.byMaterial:SetScript("OnClick", function(button)
        if not Theme:IsNative() then button:SetChecked(not button:GetChecked()) end
        page.results.scroll:SetVerticalScroll(0)
        self:Update()
    end)
    page.byMaterial:Hide()

    page.filters = self:CreateList(page)
    page.filters:SetPoint("TOPLEFT", 0, -44)
    page.filters:SetPoint("BOTTOMLEFT", 0, 26)
    page.filters:SetWidth(214)
    page.details = self:CreateList(page, true)
    page.details:SetPoint("TOPRIGHT", 0, -44)
    page.details:SetWidth(244)
    local browser = CreateFrame("Frame", nil, page.details)
    browser:SetAllPoints()
    page.browser = browser
    page.skills = self:CreateList(browser)
    page.skills:SetPoint("TOPLEFT", 8, -8)
    page.skills:SetPoint("TOPRIGHT", -8, -8)
    page.skills:SetHeight(102)
    page.rank = CreateFrame("StatusBar", nil, browser)
    page.rank:SetPoint("TOPLEFT", page.skills, "BOTTOMLEFT", 0, -6)
    page.rank:SetPoint("TOPRIGHT", page.skills, "BOTTOMRIGHT", 0, -6)
    page.rank:SetHeight(21)
    page.rank:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    Theme:Track(page.rank:GetStatusBarTexture(), "texture", "accent")
    local rankBackground = Theme:Fill(page.rank:CreateTexture(nil, "BACKGROUND"), "barBg")
    rankBackground:SetAllPoints()
    page.rank.text = Theme:Text(page.rank, 13, "text")
    page.rank.text:SetPoint("CENTER")
    page.recipeSearch = GuildHelper.Groups:CreateBox(browser, 80)
    page.recipeSearch:SetPoint("TOPLEFT", page.rank, "BOTTOMLEFT", 0, -8)
    page.recipeSearch:SetPoint("TOPRIGHT", page.rank, "BOTTOMRIGHT", 0, -8)
    local recipePlaceholder = Theme:Text(page.recipeSearch, 13, "muted")
    local recipeInset = page.recipeSearch:GetTextInsets()
    recipePlaceholder:SetPoint("LEFT", max(5, recipeInset), 0)
    Theme:SetTrans(recipePlaceholder, "LID_PLAYERRECIPESEARCH")
    local split = CreateFrame("Frame", nil, browser)
    split:SetSize(1, 1)
    split:SetPoint("TOP", page.recipeSearch, "BOTTOM", 0, -24)
    page.playerRecipes = self:CreateList(browser)
    page.playerRecipes:SetPoint("TOPLEFT", page.recipeSearch, "BOTTOMLEFT", 0, -24)
    page.playerRecipes:SetPoint("TOPRIGHT", split, "TOPLEFT", -4, 0)
    page.playerRecipes:SetPoint("BOTTOMLEFT", 8, 8)
    page.reagents = self:CreateList(browser, true)
    page.reagents:SetPoint("TOPLEFT", split, "TOPRIGHT", 4, 0)
    page.reagents:SetPoint("BOTTOMRIGHT", -8, 8)
    local recipeHeading = Theme:Text(browser, 12, "muted")
    recipeHeading:SetPoint("BOTTOMLEFT", page.playerRecipes, "TOPLEFT", 0, 3)
    Theme:SetTrans(recipeHeading, "LID_RECIPE")
    local materialHeading = Theme:Text(browser, 12, "muted")
    materialHeading:SetPoint("BOTTOMLEFT", page.reagents, "TOPLEFT", 0, 3)
    Theme:SetTrans(materialHeading, "LID_RECIPE_MATERIALS")
    page.recipeEmpty = Theme:Text(page.playerRecipes, 12, "muted")
    page.recipeEmpty:SetPoint("LEFT", 8, 0)
    page.recipeEmpty:SetPoint("RIGHT", -8, 0)
    page.recipeEmpty:SetWordWrap(true)
    page.recipeSearch:SetScript("OnTextChanged", function(box, userInput)
        recipePlaceholder:SetShown(box:GetText() == "")
        page.playerRecipes.scroll:SetVerticalScroll(0)
        if userInput then
            if page.recipeSearchPending then return end
            page.recipeSearchPending = true
            C_Timer.After(0.15, function()
                page.recipeSearchPending = nil
                self:UpdateSelection()
            end)
        else
            self:UpdateSelection()
        end
    end)
    local header = CreateFrame("Frame", nil, page.details)
    header:SetPoint("TOPLEFT", 16, -10)
    header:SetPoint("TOPRIGHT", -16, -10)
    header:SetHeight(184)
    header:Hide()
    page.details.recipeHeader = header
    local kind = Theme:Text(header, 11, "muted")
    kind:SetPoint("TOPLEFT")
    Theme:SetTrans(kind, "LID_RECIPE", true)
    local skill = Theme:Text(header, 11, "muted")
    skill:SetPoint("TOPRIGHT")
    skill:SetJustifyH("RIGHT")
    page.details.recipeSkill = skill
    local recipeIcon = header:CreateTexture(nil, "ARTWORK")
    recipeIcon:SetSize(24, 24)
    recipeIcon:SetPoint("TOPLEFT", 0, -15)
    page.details.recipeIcon = recipeIcon
    local recipeTitle = Theme:Text(header, 16, "text")
    recipeTitle:SetPoint("TOPLEFT", 31, -14)
    recipeTitle:SetPoint("TOPRIGHT", 0, -14)
    recipeTitle:SetHeight(36)
    recipeTitle:SetJustifyH("LEFT")
    recipeTitle:SetJustifyV("TOP")
    recipeTitle:SetWordWrap(true)
    page.details.recipeTitle = recipeTitle
    local output = CreateFrame("Frame", nil, header)
    output:SetPoint("TOPLEFT", recipeIcon)
    output:SetPoint("BOTTOMRIGHT", recipeTitle)
    output:EnableMouse(true)
    page.details.recipeOutput = output
    local crafter = Theme:Text(header, 12, "muted")
    crafter:SetPoint("TOPLEFT", 0, -52)
    Theme:SetTrans(crafter, "LID_ORDER_CRAFTERS")
    page.crafters = self:CreateList(page.details)
    page.crafters:SetPoint("TOPLEFT", 8, -78)
    page.crafters:SetPoint("TOPRIGHT", -8, -78)
    page.crafters:Hide()
    local divider = Theme:Line(header, "divider")
    divider:SetHeight(1)
    local materials = Theme:Text(header, 12, "muted")
    Theme:SetTrans(materials, "LID_RECIPE_MATERIALS")
    page.details.craftersDivider, page.details.craftersMaterials = divider, materials
    self:CreateCraftersGrip(page)
    self:LayoutCrafters(page, GuildHelper:GetConfig("PROFCRAFTERSHEIGHT", self.CRAFTERSHEIGHT))
    page.results = self:CreateList(page)
    page.results:SetPoint("TOPLEFT", page.filters, "TOPRIGHT", 8, 0)
    page.results:SetPoint("TOPRIGHT", page.details, "TOPLEFT", -8, 0)
    page.results:SetPoint("BOTTOMLEFT", page.filters, "BOTTOMRIGHT", 8, 0)

    page.empty = Theme:Text(page.results, 13, "muted")
    page.notice = Theme:Text(page, 12, "muted")
    page.notice:SetPoint("BOTTOMLEFT", 2, 5)
    page.notice:SetPoint("BOTTOMRIGHT", page.results, "BOTTOMRIGHT", 0, -16)
    page.notice:SetJustifyH("LEFT")
    page.empty:SetPoint("CENTER")
    page.whisper = Members:CreateButton(page, "LID_WHISPER", true)
    page.whisper:SetPoint("BOTTOMRIGHT")
    page.whisper:SetScript("OnClick", function() Members:Whisper(page.member) end)
    page.whisperAlt = Members:CreateButton(page, "LID_WHISPER")
    page.whisperAlt.text.ghTrans = nil
    page.whisperAlt:SetPoint("RIGHT", page.whisper, "LEFT", -6, 0)
    page.whisperAlt:SetScript("OnClick", function(button) Members:Whisper(button.target) end)
    page.whisperAlt:HookScript("OnEnter", function(button)
        if not button.target then return end
        GameTooltip:SetOwner(button, "ANCHOR_TOP")
        GameTooltip:SetText(format(GuildHelper:Trans("LID_WHISPERALTTIP"), page.member and page.member.short or "", Members:StatusName(button.target)), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    page.whisperAlt:HookScript("OnLeave", function() GameTooltip:Hide() end)
    page.whisperAlt:Hide()
    page.order = Members:CreateButton(page, "LID_ORDER_NEW", true)
    page.order:SetPoint("BOTTOMRIGHT", page.whisper, "TOPRIGHT", 0, 4)
    page.order:SetScript("OnClick", function()
        if page.member and page.orderRecipe then
            GuildHelper.Orders:Compose(page.member, page.orderRecipe, page.orderRequirements)
        end
    end)
    page.order:Hide()
    page:SetScript("OnSizeChanged", function(_, width) self:ResizeDetails(page, width) end)
    self:ResizeDetails(page, page:GetWidth())
    content.OnPageShow = function()
        local focus = self.focus
        if focus then
            self.focus = nil
            page.focusName = focus.name
            page.selected, page.selectedCrafter, page.filter = focus.name, nil, false
            Members:SetPillText(page.scope, Members:NameWithTwitch(focus) .. "  ×")
            page.scope:Show()
            page.byRecipe:SetChecked(false)
            page.online:SetChecked(false)
            page.search:SetText("")
            page.filters.scroll:SetVerticalScroll(0)
            page.results.scroll:SetVerticalScroll(0)
            page.details.scroll:SetVerticalScroll(0)
        end
        Members:RequestRoster()
        self:Refresh()
        if page.byRecipe:GetChecked() then
            Recipes:Request()
        else
            Recipes:RequestPlayer(page.member)
        end
    end
    content.OnPageHide = function()
        page.search:ClearFocus()
        page.recipeSearch:ClearFocus()
    end
end

Window:SetPageBuilder("professions", function(page) Professions:Build(page) end)
Window:OnRebuild(function() Professions.page, Professions.skillCache = nil, nil end)
function Professions:QueueUpdate(rescan)
    if not self.page or not self.page:IsVisible() then return end
    if rescan then
        self.rescanQueued = true
    else
        self.plainQueued = true
    end
    if self.updateQueued then return end
    self.updateQueued = true
    C_Timer.After(rescan and 0.5 or 0.2, function()
        local scan, plain = self.rescanQueued, self.plainQueued
        self.updateQueued, self.rescanQueued, self.plainQueued = nil, nil, nil
        if not self.page or not self.page:IsVisible() then return end
        if scan and Members:RosterChanged() then
            Members:Scan()
        elseif not plain then
            return
        end
        self:Update()
    end)
end

function Professions:QueueDataUpdate(delay)
    if self.dataQueued or not self.page or not self.page:IsVisible() then return end
    self.dataQueued = true
    C_Timer.After(delay, function()
        self.dataQueued = nil
        self:QueueUpdate()
    end)
end

Sync:OnUpdate(function() Professions:QueueDataUpdate(1) end)
Recipes.onProgress = function() Professions:UpdateRequestNotice() end
Recipes.onItemLoaded = function()
    Professions:QueueDataUpdate(2)
    local orders = GuildHelper.Orders
    if orders and orders.page and orders.page:IsVisible() then orders:Refresh() end
end
local events = CreateFrame("Frame")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_GUILD_UPDATE" and arg1 and arg1 ~= "player" then return end
    Professions:QueueUpdate(true)
end)
