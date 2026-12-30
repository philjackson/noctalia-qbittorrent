--!nonstrict
-- qBittorrent — torrent details panel.
--
-- Dropdown opened from the bar widget, laid out like the AI Usage panel: a
-- header with actions, filter tabs, a scrollable card per torrent, and a footer
-- with the last update time and total transfer speeds. Data comes from the
-- poller service through noctalia.state.

local format = require("./lib/format.luau")
local stats = require("./lib/stats.luau")
local theme = require("./lib/theme.luau")

local tr = noctalia.tr

local MUTED = "on_surface/0.8"
local FAINT = "on_surface/0.6"
local TRACK = "on_surface/0.08"

local TABS = {
    { id = "all", labelKey = "panel.tabs.all" },
    { id = "downloading", labelKey = "panel.tabs.downloading" },
    { id = "seeding", labelKey = "panel.tabs.seeding" },
    { id = "completed", labelKey = "panel.tabs.completed" },
}

local STATE_KEYS = {
    downloading = "downloading",
    metaDL = "fetching",
    forcedMetaDL = "fetching",
    stalledDL = "stalled",
    checkingDL = "checking",
    stoppedDL = "paused",
    pausedDL = "paused",
    queuedDL = "queued",
    forcedDL = "forced",
    allocating = "allocating",
    uploading = "seeding",
    stalledUP = "stalled",
    checkingUP = "checking",
    queuedUP = "queued",
    forcedUP = "forced",
    stoppedUP = "paused",
    pausedUP = "paused",
    moving = "moving",
    checkingResumeData = "checking",
    error = "error",
    missingFiles = "missing_files",
}

local isOpen = false
local filter = "all"
local hoveredTab = nil
local render

local function trim(value)
    return (tostring(value or ""):match("^%s*(.-)%s*$"))
end

local function configUrl()
    local url = trim(noctalia.getConfig("url") or "")
    return (url:gsub("/+$", ""))
end

local function requestRefresh()
    noctalia.state.set("command", { action = "refresh", at = noctalia.nowMs() })
end

local function openWebUI()
    local url = configUrl()
    if url ~= "" then
        noctalia.runAsync({ "xdg-open", url })
    end
end

local function readState()
    local status = noctalia.state.get("status")
    local url = configUrl()
    local apiKey = trim(noctalia.getConfig("api_key") or "")
    if status == nil then
        status = (url ~= "" and apiKey ~= "") and "connecting" or "unconfigured"
    end
    local torrents = noctalia.state.get("torrents")
    if type(torrents) ~= "table" then
        torrents = nil
    end
    return {
        status = status,
        stats = noctalia.state.get("stats"),
        torrents = torrents,
        error = tostring(noctalia.state.get("error") or ""),
        updatedAt = tonumber(noctalia.state.get("updated_at")),
        polling = noctalia.state.get("polling") == true,
        configured = url ~= "" and apiKey ~= "",
    }
end

local function matches(torrent, id)
    if id == "downloading" then
        return stats.isDownloading(torrent)
    elseif id == "seeding" then
        return stats.isSeeding(torrent)
    elseif id == "completed" then
        return stats.isCompleted(torrent)
    end
    return true
end

local function categoryRank(torrent)
    local category = stats.category(torrent)
    if category == "downloading" then
        return 1
    elseif category == "seeding" then
        return 2
    elseif category == "completed" then
        return 3
    end
    return 4
end

local function sortedFiltered(torrents, id)
    local list = {}
    for _, torrent in ipairs(torrents) do
        if matches(torrent, id) then
            list[#list + 1] = torrent
        end
    end
    table.sort(list, function(a, b)
        local rankA, rankB = categoryRank(a), categoryRank(b)
        if rankA ~= rankB then
            return rankA < rankB
        end
        if rankA == 1 or rankA == 2 then
            local speedA = (tonumber(a.dlspeed) or 0) + (tonumber(a.upspeed) or 0)
            local speedB = (tonumber(b.dlspeed) or 0) + (tonumber(b.upspeed) or 0)
            if speedA ~= speedB then
                return speedA > speedB
            end
        end
        local nameA = tostring(a.name or ""):lower()
        local nameB = tostring(b.name or ""):lower()
        if nameA ~= nameB then
            return nameA < nameB
        end
        return tostring(a.hash or "") < tostring(b.hash or "")
    end)
    return list
end

local function stateLabel(state)
    local key = STATE_KEYS[state]
    if key ~= nil then
        return tr("panel.state." .. key)
    end
    return state ~= "" and state or "—"
end

local function isErrorState(state)
    return state == "error" or state == "missingFiles"
end

local function stateGlyph(state, category)
    if isErrorState(state) then
        return "alert-circle"
    end
    if category == "downloading" then
        return "download"
    elseif category == "seeding" then
        return "upload"
    elseif category == "completed" then
        return "circle-check"
    end
    return "clock"
end

-- A down/up speed pair. Zero speeds stay visible in a muted colour so both
-- columns are always there, and active speeds stand out in their category hue.
local function speedBadge(glyphName, role, speed)
    local active = speed > 0
    return ui.row({ gap = 3, align = "center" }, {
        ui.glyph({ name = glyphName, size = 10, color = active and role or FAINT }),
        ui.label({
            text = format.speed(speed),
            fontSize = 11,
            fontWeight = active and "medium" or nil,
            color = active and role or FAINT,
            maxLines = 1,
        }),
    })
end

local function torrentName(torrent)
    local name = tostring(torrent.name or "")
    if name == "" then
        local hash = tostring(torrent.hash or "")
        return hash ~= "" and hash or "—"
    end
    return name
end

local function tagsText(tags)
    local clean = trim(tags or "")
    if clean == "" then
        return nil
    end
    return (clean:gsub(",%s*", " · "))
end

local function torrentCard(torrent, roles)
    local category = stats.category(torrent)
    local bad = isErrorState(torrent.state)
    local role = nil
    if category == "downloading" then
        role = roles.downloading
    elseif category == "seeding" then
        role = roles.seeding
    end
    local accent = bad and "error" or role or "on_surface"
    local progress = format.clamp01(torrent.progress)
    local name = torrentName(torrent)

    local top = ui.row({ gap = 6, align = "center", tooltip = name }, {
        ui.glyph({ name = stateGlyph(torrent.state, category), size = 13, color = accent }),
        ui.label({
            text = name,
            fontSize = 12,
            fontWeight = "semibold",
            color = "on_surface",
            maxLines = 1,
            flexGrow = 1,
        }),
        ui.label({
            text = format.percent(progress),
            fontSize = 14,
            fontWeight = "semibold",
            color = accent,
            textAlign = "right",
            maxLines = 1,
        }),
    })

    local bar = ui.progress({
        progress = progress,
        fill = bad and "error" or (role or "on_surface/0.6"),
        track = TRACK,
        radius = 3,
        height = 5,
    })

    local sizeText = format.bytes(torrent.size)
    if category == "downloading" and (tonumber(torrent.amount_left) or 0) > 0 then
        sizeText = tr("panel.left", { amount = format.bytes(torrent.amount_left) }) .. " · " .. sizeText
    end
    local summary = ui.label({
        text = stateLabel(torrent.state) .. " · " .. sizeText,
        fontSize = 11,
        color = MUTED,
        maxLines = 1,
        flexGrow = 1,
    })

    local rightItems = {
        speedBadge("arrow-down", roles.downloading, tonumber(torrent.dlspeed) or 0),
        speedBadge("arrow-up", roles.seeding, tonumber(torrent.upspeed) or 0),
    }
    local transferChildren = { summary }
    if #rightItems > 0 then
        transferChildren[#transferChildren + 1] = ui.row({ gap = 8, align = "center", justify = "end" }, rightItems)
    end
    local transferRow = ui.row({ gap = 8, align = "center" }, transferChildren)

    local leftDetails = {}
    local categoryText = trim(torrent.category or "")
    if categoryText ~= "" then
        leftDetails[#leftDetails + 1] = ui.row({ gap = 3, align = "center" }, {
            ui.glyph({ name = "folder", size = 10, color = FAINT }),
            ui.label({ text = categoryText, fontSize = 10, color = FAINT, maxLines = 1 }),
        })
    end
    local tags = tagsText(torrent.tags)
    if tags ~= nil then
        leftDetails[#leftDetails + 1] = ui.row({ gap = 3, align = "center" }, {
            ui.glyph({ name = "tag", size = 10, color = FAINT }),
            ui.label({ text = tags, fontSize = 10, color = FAINT, maxLines = 1 }),
        })
    end

    local rightDetails = {}
    if category == "downloading" then
        local eta = format.eta(torrent.eta)
        if eta ~= nil then
            rightDetails[#rightDetails + 1] = ui.row({ gap = 3, align = "center" }, {
                ui.glyph({ name = "clock", size = 10, color = FAINT }),
                ui.label({ text = tr("panel.eta", { eta = eta }), fontSize = 10, color = FAINT, maxLines = 1 }),
            })
        end
    end
    rightDetails[#rightDetails + 1] = ui.label({
        text = tr("panel.ratio", { ratio = format.ratio(torrent.ratio) }),
        fontSize = 10,
        color = FAINT,
        maxLines = 1,
    })
    rightDetails[#rightDetails + 1] = ui.label({
        text = tr("panel.seeds", {
            connected = math.floor(tonumber(torrent.num_seeds) or 0),
            total = math.floor(tonumber(torrent.num_complete) or 0),
        }),
        fontSize = 10,
        color = FAINT,
        maxLines = 1,
    })
    rightDetails[#rightDetails + 1] = ui.label({
        text = tr("panel.peers", {
            connected = math.floor(tonumber(torrent.num_leechs) or 0),
            total = math.floor(tonumber(torrent.num_incomplete) or 0),
        }),
        fontSize = 10,
        color = FAINT,
        maxLines = 1,
    })

    local detailChildren = {}
    if #leftDetails > 0 then
        detailChildren[#detailChildren + 1] = ui.row({ gap = 8, align = "center" }, leftDetails)
        detailChildren[#detailChildren + 1] = ui.spacer({ flexGrow = 1 })
    end
    detailChildren[#detailChildren + 1] = ui.row({ gap = 8, align = "center", justify = "end" }, rightDetails)
    local detailRow = ui.row({ gap = 6, align = "center" }, detailChildren)

    return ui.column({
        key = "torrent-" .. tostring(torrent.hash ~= "" and torrent.hash or name),
        gap = 5,
        padding = 10,
        radius = 10,
        fill = "surface_container",
        border = "outline_variant/0.16",
        borderWidth = 1,
    }, { top, bar, transferRow, detailRow })
end

local function tabCount(id, summary, torrents)
    if type(summary) == "table" then
        if id == "all" then
            return math.floor(tonumber(summary.total) or 0)
        end
        return math.floor(tonumber(summary[id]) or 0)
    end
    if id == "all" then
        return #torrents
    end
    local n = 0
    for _, torrent in ipairs(torrents) do
        if matches(torrent, id) then
            n = n + 1
        end
    end
    return n
end

local function tabChip(tab, active, count)
    local key = "tab-" .. tab.id
    local hovered = hoveredTab == key
    return ui.row({
        key = key,
        gap = 4,
        align = "center",
        justify = "center",
        paddingH = 6,
        paddingV = 4,
        minHeight = 28,
        flexGrow = 1,
        radius = 8,
        fill = hovered and "hover" or (active and "primary/0.12" or "surface_container/0.00"),
        border = hovered and "hover" or (active and "primary/0.24" or "outline_variant/0.00"),
        borderWidth = 1,
        onHover = function(state)
            local nextHover = state == "true" and key or nil
            if state ~= "true" and hoveredTab ~= key then
                return
            end
            if hoveredTab ~= nextHover then
                hoveredTab = nextHover
                render()
            end
        end,
        onClick = function()
            if filter ~= tab.id then
                filter = tab.id
                hoveredTab = nil
                render()
            end
        end,
    }, {
        ui.label({
            text = tr(tab.labelKey),
            fontSize = 11,
            fontWeight = active and "bold" or "medium",
            color = hovered and "on_hover" or (active and "primary" or "on_surface"),
            maxLines = 1,
        }),
        ui.label({
            text = tostring(count),
            fontSize = 10,
            fontWeight = "medium",
            color = hovered and "on_hover" or (active and "primary" or FAINT),
            maxLines = 1,
        }),
    })
end

local function statusCard(glyphName, color, title, detail, action)
    local children = {
        ui.glyph({ name = glyphName, size = 22, color = color }),
        ui.label({
            text = title,
            fontSize = 13,
            fontWeight = "semibold",
            color = color == "error" and "error" or "on_surface",
            textAlign = "center",
            maxLines = 3,
        }),
    }
    if detail ~= nil and detail ~= "" then
        children[#children + 1] = ui.label({
            text = detail,
            fontSize = 11,
            color = MUTED,
            textAlign = "center",
            maxLines = 3,
        })
    end
    if action ~= nil then
        children[#children + 1] = ui.button({
            key = "status-action",
            glyph = action.glyph,
            text = action.label,
            variant = "primary",
            controlSize = "sm",
            onClick = action.onClick,
        })
    end
    return ui.column({
        key = "status-card",
        gap = 8,
        padding = 14,
        radius = 10,
        fill = "surface_container",
        border = "outline_variant/0.16",
        borderWidth = 1,
        align = "center",
        justify = "center",
        flexGrow = 1,
    }, children)
end

local function updatedLabel(updatedAt)
    if type(updatedAt) ~= "number" then
        return nil
    end
    local ok, text = pcall(function()
        return noctalia.formatTime(noctalia.timeFormat(), updatedAt)
    end)
    if not ok or type(text) ~= "string" or text == "" then
        return nil
    end
    return tr("panel.updated", { time = text })
end

local function header(state)
    local url = configUrl()
    return ui.row({ key = "header", gap = 8, paddingH = 4, align = "center" }, {
        ui.glyph({ name = "download", size = 18, color = "primary" }),
        ui.label({ text = tr("panel.title"), fontSize = 14, fontWeight = "bold", color = "on_surface" }),
        ui.spacer({ flexGrow = 1 }),
        ui.row({ gap = 4, align = "center" }, {
            ui.button({
                key = "action-refresh",
                glyph = "refresh",
                variant = "ghost",
                controlSize = "sm",
                tooltip = tr(state.polling and "panel.refreshing" or "panel.refresh"),
                enabled = not state.polling,
                onClick = requestRefresh,
            }),
            ui.button({
                key = "action-webui",
                glyph = "external-link",
                variant = "ghost",
                controlSize = "sm",
                tooltip = tr("panel.open_webui"),
                enabled = url ~= "",
                onClick = openWebUI,
            }),
            ui.button({
                key = "action-settings",
                glyph = "settings",
                variant = "ghost",
                controlSize = "sm",
                tooltip = tr("panel.settings"),
                onClick = function()
                    noctalia.openSettings()
                end,
            }),
            ui.button({
                key = "action-close",
                glyph = "x",
                variant = "ghost",
                controlSize = "sm",
                tooltip = tr("panel.close"),
                onClick = function()
                    panel.close()
                end,
            }),
        }),
    })
end

local function footer(state)
    local children = {}
    local hasContent = false
    local updated = updatedLabel(state.updatedAt)
    if updated ~= nil then
        hasContent = true
        children[#children + 1] = ui.row({ gap = 3, align = "center" }, {
            ui.glyph({ name = "clock", size = 10, color = MUTED }),
            ui.label({ text = updated, fontSize = 11, color = MUTED, maxLines = 1 }),
        })
        children[#children + 1] = ui.spacer({ flexGrow = 1 })
    end
    local down, up = 0, 0
    for _, torrent in ipairs(state.torrents or {}) do
        down = down + (tonumber(torrent.dlspeed) or 0)
        up = up + (tonumber(torrent.upspeed) or 0)
    end
    local roles = theme.roles()
    if hasContent or type(state.torrents) == "table" then
        hasContent = true
        children[#children + 1] = speedBadge("arrow-down", roles.downloading, down)
        children[#children + 1] = speedBadge("arrow-up", roles.seeding, up)
    end
    if not hasContent then
        return nil
    end
    return ui.row({ key = "footer", gap = 8, paddingH = 4, align = "center" }, children)
end

render = function()
    if not isOpen then
        return
    end
    local state = readState()
    local torrents = state.torrents or {}
    local roles = theme.roles()
    local hasTorrents = type(state.torrents) == "table"
    local showList = hasTorrents and (state.status == "ok" or state.status == "unreachable")

    local rootChildren = { header(state) }

    if showList then
        local summary = type(state.stats) == "table" and state.stats or nil
        local tabNodes = {}
        for _, tab in ipairs(TABS) do
            tabNodes[#tabNodes + 1] = tabChip(tab, filter == tab.id, tabCount(tab.id, summary, torrents))
        end
        rootChildren[#rootChildren + 1] = ui.row({
            key = "tabs",
            gap = 4,
            padding = 3,
            radius = 10,
            fill = "surface_container/0.50",
            align = "center",
        }, tabNodes)
    end

    if showList and state.status == "unreachable" then
        rootChildren[#rootChildren + 1] = ui.row({
            key = "stale-banner",
            gap = 8,
            align = "start",
            padding = 10,
            radius = 10,
            fill = "error/0.07",
            border = "error/0.16",
            borderWidth = 1,
        }, {
            ui.glyph({ name = "alert-triangle", size = 14, color = "error" }),
            ui.label({
                text = tr("panel.stale", { detail = state.error }),
                fontSize = 11,
                color = MUTED,
                flexGrow = 1,
                maxLines = 2,
            }),
        })
    end

    if showList then
        local list = sortedFiltered(torrents, filter)
        local cards = {}
        for _, torrent in ipairs(list) do
            cards[#cards + 1] = torrentCard(torrent, roles)
        end
        if #cards == 0 then
            if #torrents == 0 then
                cards[1] = statusCard("download", MUTED, tr("panel.empty"), tr("panel.empty_hint"), nil)
            else
                cards[1] = statusCard("circle-check", MUTED, tr("panel.empty_filter"), nil, nil)
            end
        end
        rootChildren[#rootChildren + 1] = ui.scroll({
            key = "torrents-scroll",
            gap = 8,
            align = "stretch",
            flexGrow = 1,
        }, cards)
    elseif state.status == "auth_failed" then
        rootChildren[#rootChildren + 1] = statusCard(
            "key-off",
            "error",
            tr("widget.auth_failed", { detail = state.error }),
            nil,
            {
                label = tr("panel.open_settings"),
                glyph = "settings",
                onClick = function()
                    noctalia.openSettings()
                end,
            }
        )
    elseif state.status == "unreachable" then
        rootChildren[#rootChildren + 1] = statusCard(
            "cloud-off",
            "error",
            tr("widget.unreachable", { detail = state.error }),
            nil,
            { label = tr("panel.refresh"), glyph = "refresh", onClick = requestRefresh }
        )
    elseif state.status == "connecting" then
        rootChildren[#rootChildren + 1] = statusCard("download", MUTED, tr("widget.connecting"), nil, nil)
    else
        rootChildren[#rootChildren + 1] = statusCard(
            "settings",
            MUTED,
            tr("panel.unconfigured"),
            nil,
            {
                label = tr("panel.open_settings"),
                glyph = "settings",
                onClick = function()
                    noctalia.openSettings()
                end,
            }
        )
    end

    local foot = footer(state)
    if foot ~= nil then
        rootChildren[#rootChildren + 1] = foot
    end

    panel.render(ui.column({
        key = "root",
        gap = 6,
        paddingH = 10,
        paddingV = 8,
        align = "stretch",
        flexGrow = 1,
    }, rootChildren))
end

function onOpen(_context)
    isOpen = true
    filter = "all"
    hoveredTab = nil
    requestRefresh()
    render()
end

function onClose()
    isOpen = false
    hoveredTab = nil
end

function onKey(chord, pressed)
    if pressed and tostring(chord):lower() == "r" then
        requestRefresh()
    end
end

noctalia.state.watch("status", function()
    render()
end)
noctalia.state.watch("torrents", function()
    render()
end)
noctalia.state.watch("updated_at", function()
    render()
end)
noctalia.state.watch("error", function()
    render()
end)
noctalia.state.watch("polling", function()
    render()
end)
