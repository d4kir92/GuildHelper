local _, GuildHelper = ...
local Sync = GuildHelper.Sync
local SyncDebug = {}
GuildHelper.SyncDebug = SyncDebug
SyncDebug.WIDTH = 640
SyncDebug.ROWHEIGHT = 20
SyncDebug.TOP = 68
SyncDebug.REFRESH = 0.5
SyncDebug.COLUMNS = {
    {"sent", "Sent", -280},
    {"received", "Recv", -220},
    {"dupes", "Dupes", -160},
    {"peak", "Peak/s", -106},
    {"bytes", "KB", -56},
    {"empty", "Empty", -16},
}

SyncDebug.ROWS = {
    {"bundle", "Login bundle (QB)"},
    {"map", "Guild map position"},
    {"info", "Info: item level, professions (I)"},
    {"specs", "Specs, main, Twitch (S/T/M)"},
    {"account", "Account characters (A)"},
    {"avatar", "Avatar (R)"},
    {"version", "Version (V)"},
    {"layer", "Layer (L)"},
    {"history", "Online history (H)"},
    {"recipes", "Recipes (P)"},
    {"query", "Info request (Q)"},
    {"events", "Events (EV)"},
    {"requests", "Wanted & Giveaway (RQ)"},
    {"guildlog", "Guild log (GL)"},
    {"raidhistory", "Raid history (RH)"},
    {"raidloot", "Raid loot & SR (RL)"},
    {"hardcore", "Hardcore (HC)"},
    {"polls", "Polls (PL)"},
    {"bank", "Guild bank (BK)"},
    {"groups", "Groups (F)"},
    {"orders", "Crafting orders (O)"},
    {"bridge", "Bridge (BR/GR)"},
    {"feedback", "Feedback"},
    {"unknown", "Other GuildHelper"},
    {"addons", "Other addons", true},
    {"none", "No addon message before", true},
}

SyncDebug.ROWLABELS = {}
for _, row in ipairs(SyncDebug.ROWS) do
    SyncDebug.ROWLABELS[row[1]] = row[2]
end

function SyncDebug:FormatDuration(seconds)
    seconds = max(0, floor(seconds or 0))
    local mins = floor(seconds / 60)
    local secs = seconds % 60
    if mins >= 60 then
        local hrs = floor(mins / 60)

        return format("%dh %02dm %02ds", hrs, mins % 60, secs)
    end
    if mins > 0 then return format("%dm %02ds", mins, secs) end

    return format("%ds", secs)
end

function SyncDebug:SummarizeVersions(senderMap)
    local byVersion = {}
    local unique = 0
    for senderKey, count in pairs(senderMap or {}) do
        unique = unique + 1
        local ver = Sync:GetSenderVersion(senderKey)
        local bucket = byVersion[ver]
        if not bucket then
            bucket = {ver = ver, senders = 0, msgs = 0}
            byVersion[ver] = bucket
        end
        bucket.senders = bucket.senders + 1
        bucket.msgs = bucket.msgs + count
    end

    local list = {}
    for _, bucket in pairs(byVersion) do tinsert(list, bucket) end
    table.sort(list, function(a, b)
        if a.msgs ~= b.msgs then return a.msgs > b.msgs end
        if a.senders ~= b.senders then return a.senders > b.senders end

        return a.ver < b.ver
    end)

    return unique, list
end

function SyncDebug:FormatVersionList(list, limit)
    if not list or #list == 0 then return "-" end
    local parts = {}
    local cap = limit or #list
    for index = 1, min(#list, cap) do
        local b = list[index]
        tinsert(parts, format("%s:%d(%d)", b.ver, b.senders, b.msgs))
    end
    if #list > cap then tinsert(parts, format("+%d", #list - cap)) end

    return table.concat(parts, ", ")
end

function SyncDebug:SortedSubs(stats)
    local list = {}
    for subKey, sub in pairs(stats and stats.subs or {}) do
        local total = (sub.sent or 0) + (sub.received or 0)
        if total > 0 then
            tinsert(list, {
                key = subKey,
                sent = sub.sent or 0,
                received = sub.received or 0,
                dupes = sub.dupes or 0,
                bytes = (sub.txBytes or 0) + (sub.rxBytes or 0),
                total = total,
            })
        end
    end
    table.sort(list, function(a, b)
        if a.total ~= b.total then return a.total > b.total end

        return a.key < b.key
    end)

    return list
end

function SyncDebug:SortedSenders(senderMap)
    local list = {}
    for senderKey, count in pairs(senderMap or {}) do
        tinsert(list, {key = senderKey, count = count, ver = Sync:GetSenderVersion(senderKey)})
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end

        return a.key < b.key
    end)

    return list
end

function SyncDebug:GetGuildVersionCensus()
    local onlineCounts, knownCounts = {}, {}
    local onlineTotal, knownTotal = 0, 0
    local onlineKeys = {}
    local numMembers = GetNumGuildMembers and GetNumGuildMembers() or 0
    for index = 1, numMembers do
        local name, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(index)
        if GuildHelper:CanAccessValues(name, isOnline) and type(name) == "string" and isOnline then
            local key = Sync:GetKey(name)
            onlineKeys[key] = true
            onlineTotal = onlineTotal + 1
            local ver = Sync:GetSenderVersion(key)
            onlineCounts[ver] = (onlineCounts[ver] or 0) + 1
        end
    end

    local store = Sync:GetStore()
    for key, entry in pairs(store or {}) do
        if type(entry) == "table" and type(entry.version) == "string" and entry.version ~= "" then
            knownTotal = knownTotal + 1
            knownCounts[entry.version] = (knownCounts[entry.version] or 0) + 1
        end
    end

    local function formatCounts(counts)
        local list = {}
        for ver, cnt in pairs(counts) do tinsert(list, {ver = ver, cnt = cnt}) end
        table.sort(list, function(a, b)
            if a.cnt ~= b.cnt then return a.cnt > b.cnt end

            return a.ver < b.ver
        end)
        local parts = {}
        for _, item in ipairs(list) do tinsert(parts, format("%s=%d", item.ver, item.cnt)) end

        return #parts > 0 and table.concat(parts, ", ") or "-"
    end

    return onlineTotal, formatCounts(onlineCounts), knownTotal, formatCounts(knownCounts)
end

function SyncDebug:ShowRowTooltip(line, anchor)
    if not GameTooltip then return end
    local stats = Sync.stats[line.key]
    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.ROWLABELS[line.key] or line.key, 1, 0.82, 0)
    if not stats then
        GameTooltip:AddLine("No traffic recorded yet.", 0.7, 0.7, 0.7)
        GameTooltip:Show()

        return
    end

    local rx = stats.received or 0
    local dupes = stats.dupes or 0
    local dupePct = rx > 0 and floor(dupes * 100 / rx + 0.5) or 0
    GameTooltip:AddDoubleLine("Sent / Recv:", format("%d / %d", stats.sent or 0, rx), 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Traffic (Sent / Recv):", format("%s / %s", Sync:FormatBytes(stats.txBytes), Sync:FormatBytes(stats.rxBytes)), 0.8, 0.8, 0.8, 1, 1, 1)
    if dupes > 0 then
        GameTooltip:AddDoubleLine("Duplicates (Recv):", format("%d (%d%%)", dupes, dupePct), 0.8, 0.8, 0.8, 1, 0.55, 0.2)
    end
    GameTooltip:AddDoubleLine("Peak rate (msg/s):", format("%d/s", stats.peak or 0), 0.8, 0.8, 0.8, 1, 1, 1)

    local chParts = {}
    for ch, cnt in pairs(stats.channels or {}) do
        tinsert(chParts, format("%s:%d", ch, cnt))
    end
    table.sort(chParts)
    if #chParts > 0 then
        GameTooltip:AddDoubleLine("Channels:", table.concat(chParts, ", "), 0.8, 0.8, 0.8, 0.9, 0.9, 0.9)
    end

    local subs = self:SortedSubs(stats)
    if #subs > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(line.key == "addons" and "Top prefixes:" or "Sub-types:", 1, 0.82, 0)
        for index = 1, min(#subs, 10) do
            local s = subs[index]
            local extra = s.dupes > 0 and format(" (%d dup)", s.dupes) or ""
            GameTooltip:AddDoubleLine(
                "  " .. s.key,
                format("Sent:%d Recv:%d%s  %s", s.sent, s.received, extra, Sync:FormatBytes(s.bytes)),
                0.9, 0.9, 0.9, 1, 1, 1
            )
        end
    end

    if line.key ~= "addons" and line.key ~= "none" then
        local unique, versions = self:SummarizeVersions(stats.senders)
        if unique > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(format("Senders: %d unique", unique), 1, 0.82, 0)
            for index = 1, min(#versions, 6) do
                local b = versions[index]
                GameTooltip:AddDoubleLine(
                    "  " .. b.ver,
                    format("%d senders, %d msgs", b.senders, b.msgs),
                    0.75, 0.9, 1, 1, 1, 1
                )
            end
            local senders = self:SortedSenders(stats.senders)
            GameTooltip:AddLine("Top senders:", 1, 0.82, 0)
            for index = 1, min(#senders, 5) do
                local s = senders[index]
                GameTooltip:AddDoubleLine("  " .. s.key .. " (" .. s.ver .. ")", tostring(s.count), 0.9, 0.9, 0.9, 1, 1, 1)
            end
        end
    end

    GameTooltip:Show()
end

function SyncDebug:CreateRow(frame, index, row)
    local y = -self.TOP - (index - 1) * self.ROWHEIGHT
    local line = {key = row[1]}
    local hit = CreateFrame("Frame", nil, frame)
    hit:SetSize(self.WIDTH - 46, self.ROWHEIGHT)
    hit:SetPoint("TOPLEFT", frame, "TOPLEFT", 34, y)
    hit:EnableMouse(true)
    local highlight = hit:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(hit)
    highlight:SetColorTexture(1, 1, 1, 0.08)
    hit:SetScript("OnEnter", function(sel)
        if line.key ~= "total" then SyncDebug:ShowRowTooltip(line, sel) end
    end)
    hit:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    line.hit = hit

    if not row[3] then
        local check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        check:SetSize(22, 22)
        check:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, y + 1)
        check:SetScript("OnClick", function(sel)
            Sync:SetMuted(line.key, not sel:GetChecked())
            SyncDebug:Update()
        end)

        line.check = check
    end

    line.label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.label:SetPoint("TOPLEFT", frame, "TOPLEFT", 36, y - 4)
    line.label:SetText(row[2])
    line.values = {}
    for _, column in ipairs(self.COLUMNS) do
        local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("TOPRIGHT", frame, "TOPRIGHT", column[3], y - 4)
        text:SetJustifyH("RIGHT")
        line.values[column[1]] = text
    end

    return line
end

function SyncDebug:CreateButton(frame, label, x, onClick, width)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(width or 100, 22)
    button:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, 10)
    button:SetText(label)
    button:SetScript("OnClick", onClick)

    return button
end

function SyncDebug:SetAll(muted)
    for _, row in ipairs(self.ROWS) do
        if not row[3] then Sync:SetMuted(row[1], muted) end
    end

    self:Update()
end

function SyncDebug:BuildReport()
    local lines = {}
    local now = GetTime()
    local elapsed = max(1, now - (Sync.statsStarted or now))
    local ownVer = GuildHelper.GetVersion and GuildHelper:GetVersion() or "?"
    local guildName = GetGuildInfo and GetGuildInfo("player") or "-"
    local wowVer = GetBuildInfo and select(1, GetBuildInfo()) or "?"
    local isForever = GuildHelper.IsForever and GuildHelper:IsForever() and "Forever" or "Standard"
    local onlineTotal, onlineVers, knownTotal, knownVers = self:GetGuildVersionCensus()
    local t = Sync.traffic

    local ghSent, ghRecv, ghDupes, ghTxB, ghRxB, ghEmpty = 0, 0, 0, 0, 0, 0
    local catList = {}
    for _, row in ipairs(self.ROWS) do
        local key = row[1]
        local s = Sync.stats[key]
        if s then
            local total = (s.sent or 0) + (s.received or 0)
            if total > 0 or (s.empty or 0) > 0 then
                tinsert(catList, {key = key, label = row[2], stats = s, total = total})
            end
            if key ~= "addons" and key ~= "none" then
                ghSent = ghSent + (s.sent or 0)
                ghRecv = ghRecv + (s.received or 0)
                ghDupes = ghDupes + (s.dupes or 0)
                ghTxB = ghTxB + (s.txBytes or 0)
                ghRxB = ghRxB + (s.rxBytes or 0)
                ghEmpty = ghEmpty + (s.empty or 0)
            end
        end
    end

    table.sort(catList, function(a, b)
        if a.total ~= b.total then return a.total > b.total end

        return a.key < b.key
    end)

    local ghTotal = ghSent + ghRecv
    local ghDupePct = ghRecv > 0 and floor(ghDupes * 100 / ghRecv + 0.5) or 0
    tinsert(lines, format("GuildHelper Addon Messages Report (v%s, WoW %s %s)", tostring(ownVer), tostring(wowVer), isForever))
    tinsert(lines, format(
        "Guild: %s | Running: %s (since %s) | Queue: %d",
        tostring(guildName), self:FormatDuration(elapsed), tostring(Sync.statsClock or ""), #Sync.queue
    ))
    tinsert(lines, format(
        "GuildHelper Total: Sent=%d (%s) Recv=%d (%s) Dupes=%d (%d%%) Avg=%.2f msg/s Peak=%d msg/s (%s %s) Empty=%d",
        ghSent, Sync:FormatBytes(ghTxB), ghRecv, Sync:FormatBytes(ghRxB), ghDupes, ghDupePct,
        ghTotal / elapsed, t.ghPeak or 0, t.ghPeakCat or "-", t.ghPeakClock or "-", ghEmpty
    ))
    if (t.legacyDropped or 0) > 0 or (t.unknownQueryDropped or 0) > 0 then
        tinsert(lines, format(
            "Filtered: legacy(<%d.0.0)=%d, unverified-queries=%d",
            Sync.MIN_SYNC_MAJOR or 1, t.legacyDropped or 0, t.unknownQueryDropped or 0
        ))
    end
    local block = Sync.GetActiveBlock and Sync:GetActiveBlock()
    if block then
        tinsert(lines, format(
            "Sync status: PAUSED (requires >= v%s, reason: %s)",
            tostring(block.min or "?"), tostring(block.reason or "")
        ))
    end
    tinsert(lines, format("Online guildies (%d): %s", onlineTotal, onlineVers))
    tinsert(lines, format("Known GH versions (%d): %s", knownTotal, knownVers))

    local replayParts = {}
    local rq = GuildHelper.Requests
    if rq and rq.replayAt then
        local cnt = 0
        for _ in pairs(rq.replay or {}) do cnt = cnt + 1 end
        tinsert(replayParts, format("RQ:%d(in %.1fs)", cnt, max(0, rq.replayAt - now)))
    end
    local rh = GuildHelper.RaidHistory
    if rh and rh.replayAt then
        local cnt = 0
        for _ in pairs(rh.replay or {}) do cnt = cnt + 1 end
        tinsert(replayParts, format("RH:%d(in %.1fs)", cnt, max(0, rh.replayAt - now)))
    end
    local ev = GuildHelper.Events
    if ev and ev.replayAt then
        local cnt = 0
        for _ in pairs(ev.replay or {}) do cnt = cnt + 1 end
        tinsert(replayParts, format("EV:%d(in %.1fs)", cnt, max(0, ev.replayAt - now)))
    end
    if #replayParts > 0 then
        tinsert(lines, "Active local replays: " .. table.concat(replayParts, ", "))
    end

    tinsert(lines, "")
    tinsert(lines, "=== Categories ===")
    for _, item in ipairs(catList) do
        local s = item.stats
        local rx = s.received or 0
        local dup = s.dupes or 0
        local pct = rx > 0 and floor(dup * 100 / rx + 0.5) or 0
        local unique, vers = self:SummarizeVersions(s.senders)
        local verStr = unique > 0 and format(" | senders=%d [%s]", unique, self:FormatVersionList(vers, 5)) or ""
        tinsert(lines, format(
            "- %s: Sent=%d Recv=%d Dup=%d(%d%%) Peak=%d/s Size=%s Empty=%d%s",
            item.key, s.sent or 0, rx, dup, pct, s.peak or 0,
            Sync:FormatBytes((s.txBytes or 0) + (s.rxBytes or 0)), s.empty or 0, verStr
        ))
    end

    tinsert(lines, "")
    tinsert(lines, "=== Sub-types (GuildHelper) ===")
    local shownSubs = 0
    for _, item in ipairs(catList) do
        if item.key ~= "addons" and item.key ~= "none" and item.total > 0 then
            local subs = self:SortedSubs(item.stats)
            if #subs > 0 then
                local parts = {}
                for index = 1, min(#subs, 10) do
                    local sub = subs[index]
                    local dStr = sub.dupes > 0 and format("/%ddup", sub.dupes) or ""
                    tinsert(parts, format("%s=%d sent/%d recv%s(%s)", sub.key, sub.sent, sub.received, dStr, Sync:FormatBytes(sub.bytes)))
                end
                tinsert(lines, format("- %s: %s", item.key, table.concat(parts, ", ")))
                shownSubs = shownSubs + 1
            end
        end
    end
    if shownSubs == 0 then tinsert(lines, "(none)") end

    tinsert(lines, "")
    tinsert(lines, "=== Top senders (top 3 GH categories) ===")
    local shownSenders = 0
    for _, item in ipairs(catList) do
        if shownSenders >= 3 then break end
        if item.key ~= "addons" and item.key ~= "none" and (item.stats.received or 0) > 0 then
            local senders = self:SortedSenders(item.stats.senders)
            if #senders > 0 then
                local parts = {}
                for index = 1, min(#senders, 8) do
                    local sn = senders[index]
                    tinsert(parts, format("%s(%s)=%d", sn.key, sn.ver, sn.count))
                end
                tinsert(lines, format("- %s: %s", item.key, table.concat(parts, ", ")))
                shownSenders = shownSenders + 1
            end
        end
    end
    if shownSenders == 0 then tinsert(lines, "(none)") end

    tinsert(lines, "")
    tinsert(lines, "=== Bursts (>=10 GH msg/s) ===")
    if #t.bursts == 0 then
        tinsert(lines, "(none)")
    else
        for _, b in ipairs(t.bursts) do
            local dur = max(1, floor((b.endT or b.startT) - b.startT + 0.5))
            local bcats = {}
            for k, v in pairs(b.cats) do tinsert(bcats, {k = k, v = v}) end
            table.sort(bcats, function(a, c) return a.v > c.v end)
            local catParts = {}
            for index = 1, min(#bcats, 4) do
                tinsert(catParts, format("%s=%d", bcats[index].k, bcats[index].v))
            end
            local unique, vers = self:SummarizeVersions(b.senders)
            local trigStr = "(no query <20s)"
            if b.trigger then
                local tv = b.trigger.senderKey and Sync:GetSenderVersion(b.trigger.senderKey) or (b.trigger.dir == "TX" and tostring(ownVer) or "?")
                local dirLabel = b.trigger.dir == "TX" and "SENT" or "RECV"
                trigStr = format("%s %s %s by %s(%s) [%s]", b.trigger.clock, dirLabel, b.trigger.sub, b.trigger.sender, tv, b.trigger.payload)
            end
            tinsert(lines, format(
                "- %s..%s (%ds): peak=%d/s msgs=%d | %s | senders=%d [%s] | trigger: %s",
                b.startClock, b.endClock, dur, b.peakRate, b.totalMsgs,
                table.concat(catParts, ","), unique, self:FormatVersionList(vers, 4), trigStr
            ))
        end
    end

    tinsert(lines, "")
    tinsert(lines, "=== Recent queries (last 15) ===")
    if #t.queries == 0 then
        tinsert(lines, "(none)")
    else
        local startIdx = max(1, #t.queries - 14)
        for index = startIdx, #t.queries do
            local q = t.queries[index]
            local ver = q.senderKey and Sync:GetSenderVersion(q.senderKey) or (q.dir == "TX" and tostring(ownVer) or "?")
            local dirLabel = q.dir == "TX" and "SENT" or "RECV"
            tinsert(lines, format("- %s %s %s by %s(%s): %s", q.clock, dirLabel, q.sub, q.sender, ver, q.payload))
        end
    end

    local addonStats = Sync.stats.addons
    if addonStats and ((addonStats.sent or 0) + (addonStats.received or 0)) > 0 then
        tinsert(lines, "")
        tinsert(lines, "=== Top other addon prefixes ===")
        local subs = self:SortedSubs(addonStats)
        local parts = {}
        for index = 1, min(#subs, 10) do
            local sub = subs[index]
            tinsert(parts, format("%s=%d sent/%d recv(%s)", sub.key, sub.sent, sub.received, Sync:FormatBytes(sub.bytes)))
        end
        tinsert(lines, table.concat(parts, ", "))
    end

    return table.concat(lines, "\n")
end

function SyncDebug:EnsureReportFrame()
    if self.reportFrame then return self.reportFrame end
    local popup = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplateWithInset")
    popup:SetSize(700, 480)
    popup:SetPoint("CENTER")
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetClampedToScreen(true)
    popup:SetMovable(true)
    popup:EnableMouse(true)
    popup:RegisterForDrag("LeftButton")
    popup:SetScript("OnDragStart", popup.StartMoving)
    popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
    if popup.TitleText then popup.TitleText:SetText("GuildHelper addon messages report") end

    local hint = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", popup, "TOPLEFT", 14, -30)
    hint:SetText("Press Ctrl+C to copy this report and share it for analysis")

    local scroll = CreateFrame("ScrollFrame", nil, popup, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", popup, "TOPLEFT", 14, -48)
    scroll:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -34, 42)

    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject("ChatFontNormal")
    box:SetWidth(640)
    box:SetScript("OnEscapePressed", function() popup:Hide() end)
    scroll:SetScrollChild(box)

    self:CreateButton(popup, "Refresh", 14, function()
        SyncDebug:ShowReport()
    end, 100)

    self:CreateButton(popup, "Select all", 120, function()
        box:SetFocus()
        box:HighlightText()
    end, 100)

    local close = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
    close:SetSize(100, 22)
    close:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -14, 10)
    close:SetText("Close")
    close:SetScript("OnClick", function() popup:Hide() end)

    self.reportFrame = popup
    self.reportScroll = scroll
    self.reportBox = box

    return popup
end

function SyncDebug:ShowReport()
    local popup = self:EnsureReportFrame()
    local text = self:BuildReport()
    self.reportBox:SetText(text)
    if self.reportScroll and self.reportScroll.UpdateScrollChildRect then self.reportScroll:UpdateScrollChildRect() end
    popup:Show()
    self.reportBox:SetFocus()
    self.reportBox:HighlightText()
end

function SyncDebug:Create()
    local rows = #self.ROWS + 1
    local frame = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(self.WIDTH, self.TOP + (rows + 1) * self.ROWHEIGHT + 50)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if frame.TitleText then frame.TitleText:SetText("GuildHelper addon messages") end

    local summary = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -29)
    summary:SetTextColor(0.85, 0.9, 1)
    self.summary = summary

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -46)
    hint:SetText("Checkbox = send to guild (hover row for details)")
    for _, column in ipairs(self.COLUMNS) do
        local header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", column[3], -46)
        header:SetText(column[2])
    end

    self.lines = {}
    for index, row in ipairs(self.ROWS) do
        self.lines[index] = self:CreateRow(frame, index, row)
    end

    self.total = self:CreateRow(frame, rows, {"total", "Total", true})
    self.total.label:SetFontObject("GameFontNormalSmall")
    local force = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    force:SetSize(22, 22)
    force:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -self.TOP - rows * self.ROWHEIGHT - 4)
    force:SetScript("OnClick", function(sel) GuildHelper:SetConfig("SYNCFORCEBUNDLE", sel:GetChecked() and true or nil) end)
    local forceLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    forceLabel:SetPoint("LEFT", force, "RIGHT", 4, 0)
    forceLabel:SetText("Bundle at login even if old versions are online")
    self.force = force
    self:CreateButton(frame, "All on", 12, function() SyncDebug:SetAll(false) end, 90)
    self:CreateButton(frame, "All off", 108, function() SyncDebug:SetAll(true) end, 90)
    self:CreateButton(frame, "Reset", 204, function()
        Sync:ResetStats()
        SyncDebug:Update()
    end, 90)
    self:CreateButton(frame, "Copy report", 300, function() SyncDebug:ShowReport() end, 115)

    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < SyncDebug.REFRESH then return end
        elapsed = 0
        SyncDebug:Update()
    end)

    frame:SetScript("OnShow", function() Sync.reportEmpty = true end)
    frame:SetScript("OnHide", function() Sync.reportEmpty = nil end)
    self.frame = frame
end

function SyncDebug:Update()
    if self.frame == nil then return end
    self.force:SetChecked(GuildHelper:GetConfig("SYNCFORCEBUNDLE", false) == true)
    local elapsed = max(0, GetTime() - (Sync.statsStarted or GetTime()))
    local t = Sync.traffic
    self.summary:SetText(format(
        "Running: %s   |   GH Peak: %d/s   |   Bursts (>=10/s): %d   |   Queue: %d",
        self:FormatDuration(elapsed), t.ghPeak or 0, #t.bursts, #Sync.queue
    ))

    local totals = {sent = 0, received = 0, dupes = 0, peak = t.ghPeak or 0, bytes = 0, empty = 0}
    for _, line in ipairs(self.lines) do
        if line.check then line.check:SetChecked(not Sync.muted[line.key]) end
        local stats = Sync.stats[line.key]
        local sent = stats and stats.sent or 0
        local received = stats and stats.received or 0
        local dupes = stats and stats.dupes or 0
        local peak = stats and stats.peak or 0
        local bytes = stats and ((stats.txBytes or 0) + (stats.rxBytes or 0)) or 0
        local empty = stats and stats.empty or 0

        totals.sent = totals.sent + sent
        totals.received = totals.received + received
        totals.dupes = totals.dupes + dupes
        totals.bytes = totals.bytes + bytes
        totals.empty = totals.empty + empty

        line.values.sent:SetText(sent)
        line.values.sent:SetTextColor(1, 1, 1)
        line.values.received:SetText(received)
        line.values.received:SetTextColor(1, 1, 1)

        line.values.dupes:SetText(dupes)
        if dupes > 0 and received > 0 and dupes * 100 >= received * 30 then
            line.values.dupes:SetTextColor(1, 0.55, 0.2)
        else
            line.values.dupes:SetTextColor(1, 1, 1)
        end

        line.values.peak:SetText(peak > 0 and format("%d/s", peak) or "0/s")
        if peak >= 20 then
            line.values.peak:SetTextColor(1, 0.35, 0.35)
        elseif peak >= 10 then
            line.values.peak:SetTextColor(1, 0.6, 0.2)
        else
            line.values.peak:SetTextColor(1, 1, 1)
        end

        line.values.bytes:SetText(bytes >= 1024 and format("%.0f", bytes / 1024) or (bytes > 0 and "<1" or "0"))
        line.values.bytes:SetTextColor(1, 1, 1)

        line.values.empty:SetText(empty)
        if empty > 0 then
            line.values.empty:SetTextColor(1, 0.5, 0)
        else
            line.values.empty:SetTextColor(1, 1, 1)
        end
    end

    self.total.values.sent:SetText(totals.sent)
    self.total.values.received:SetText(totals.received)
    self.total.values.dupes:SetText(totals.dupes)
    self.total.values.peak:SetText(format("%d/s", totals.peak))
    self.total.values.bytes:SetText(totals.bytes >= 1024 and format("%.0f", totals.bytes / 1024) or (totals.bytes > 0 and "<1" or "0"))
    self.total.values.empty:SetText(totals.empty)
end

function SyncDebug:Toggle()
    if self.frame == nil then
        self:Create()
        Sync.reportEmpty = true
    elseif self.frame:IsShown() then
        self.frame:Hide()

        return
    else
        self.frame:Show()
    end

    self:Update()
end
