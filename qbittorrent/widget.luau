--!nonstrict
-- qBittorrent — bar widget.
--
-- Three glyph + count pairs fed by the poller service through noctalia.state:
-- downloading, seeding and completed. Hovering a pair explains what it counts;
-- hovering the capsule around them summarizes, or explains why there are no
-- counts to show. Click opens the torrent panel.

local theme = require("./lib/theme.luau")

local tr = noctalia.tr
local trp = noctalia.trp

local ITEMS = {
    { id = "downloading", glyph = "download", labelKey = "widget.row.downloading" },
    { id = "seeding", glyph = "upload", labelKey = "widget.row.seeding" },
    { id = "completed", glyph = "circle-check", labelKey = "widget.row.completed" },
}

local MUTED_ALPHA = 0.5

local function count(stats, id)
    return tonumber(type(stats) == "table" and stats[id] or nil) or 0
end

local function glyph(name, color)
    return ui.glyph({ name = name, color = color })
end

-- Colour for one category's icon: downloading green, seeding blue, completed
-- keeps the widget's default foreground. Zero and stale counts keep their hue
-- but fade so active counts stand out. The counts themselves always use the
-- bar's normal text colour; only the icons carry the category colour.
local function iconColor(role, n, muted)
    if role == nil then
        if muted or n == 0 then
            return "on_surface/" .. tostring(MUTED_ALPHA)
        end
        return nil
    end
    if muted or n == 0 then
        return theme.fade(role, MUTED_ALPHA)
    end
    return role
end

-- One icon + number pair, carrying its own tooltip.
local function statCell(item, stats, isVertical, muted, role)
    local n = count(stats, item.id)
    local label = { key = "label-" .. item.id, text = tostring(n), maxLines = 1 }
    if isVertical then
        label.fontSize = 10
        label.textAlign = "center"
    end
    local cell = isVertical and ui.column or ui.row
    return cell({
        key = "stat-" .. item.id,
        gap = isVertical and 2 or 4,
        align = "center",
        tooltip = trp("widget.tooltip." .. item.id, n),
    }, { glyph(item.glyph, iconColor(role, n, muted)), ui.label(label) })
end

local function renderStats(stats, isVertical, stale, detail)
    local roles = theme.roles()
    local container = isVertical and ui.column or ui.row
    local children = {}
    if stale then
        children[1] = glyph("alert-circle", "error")
    end
    for _, item in ipairs(ITEMS) do
        children[#children + 1] = statCell(item, stats, isVertical, stale, roles[item.id])
    end
    barWidget.render(container({ gap = isVertical and 2 or 8, align = "center" }, children))

    if stale then
        barWidget.setTooltip(tr("widget.stale", { detail = detail }))
        return
    end
    local rows = {}
    for _, item in ipairs(ITEMS) do
        rows[#rows + 1] = { key = tr(item.labelKey), value = tostring(count(stats, item.id)) }
    end
    barWidget.setTooltip(rows)
end

-- No counts to show yet: a single glyph that says why.
local function renderStatusGlyph(status, isVertical, detail)
    local name, color, tip
    if status == "auth_failed" then
        name, color, tip = "key-off", "error", tr("widget.auth_failed", { detail = detail })
    elseif status == "unreachable" then
        name, color, tip = "cloud-off", "error", tr("widget.unreachable", { detail = detail })
    elseif status == "connecting" then
        name, color, tip = "download", "on_surface_variant", tr("widget.connecting")
    else
        name, color, tip = "settings", "on_surface_variant", tr("widget.unconfigured")
    end
    local container = isVertical and ui.column or ui.row
    barWidget.render(container({ gap = 4, align = "center" }, { glyph(name, color) }))
    barWidget.setTooltip(tip)
end

local function render()
    local status = noctalia.state.get("status")
    local stats = noctalia.state.get("stats")
    local detail = tostring(noctalia.state.get("error") or "")
    local isVertical = barWidget.isVertical()

    if status == nil then
        -- The poller has not published yet; go by the settings.
        local url = noctalia.string.trim(tostring(noctalia.getConfig("url") or ""))
        local apiKey = noctalia.string.trim(tostring(noctalia.getConfig("api_key") or ""))
        status = (url ~= "" and apiKey ~= "") and "connecting" or "unconfigured"
    end

    if type(stats) == "table" and (status == "ok" or status == "unreachable") then
        renderStats(stats, isVertical, status ~= "ok", detail)
    else
        renderStatusGlyph(status, isVertical, detail)
    end
end

noctalia.state.watch("status", render)
noctalia.state.watch("stats", render)
noctalia.state.watch("error", render)

function update()
    noctalia.setUpdateInterval(5000)
    render()
end

function onClick()
    noctalia.togglePanel("philjackson/qbittorrent:panel")
end

render()
