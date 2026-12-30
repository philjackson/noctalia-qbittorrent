--!nonstrict
-- qBittorrent — poller service.
--
-- Polls the qBittorrent Web API on a fixed interval and publishes the result
-- through noctalia.state for the plugin's other entries:
--
--   status      "unconfigured" | "connecting" | "ok" | "auth_failed" | "unreachable"
--   stats       { downloading, seeding, completed, total } from the last successful poll
--   torrents    trimmed list of torrents from the last successful poll
--   updated_at  Unix seconds of the last successful poll
--   polling     true while a request is in flight
--   error       detail about the current failure, "" while healthy
--
-- While qBittorrent is unreachable or rejects the key the last counts and list
-- stay published and polling backs off, so the widget and panel can keep
-- showing them. The panel can request an immediate poll by publishing
-- command = { action = "refresh", at = ... }.

local statsModule = require("./lib/stats.luau")
local summarize = statsModule.summarize
local sanitizeList = statsModule.sanitizeList

local BACKOFF_MS = 30000 -- wait this long between polls while failing
local REQUEST_MAX_MS = 45000 -- a request older than this is treated as lost (host timeout is 30 s)

local generation = 0 -- bumped when a request is abandoned so its late callback is ignored
local inflight = false
local inflightSinceMs = 0
local refreshQueued = false
local lastStats = nil
local lastTorrents = nil
local lastUpdatedAt = nil

local function publish(status, detail)
    noctalia.state.set("status", status)
    noctalia.state.set("stats", lastStats)
    noctalia.state.set("torrents", lastTorrents)
    noctalia.state.set("updated_at", lastUpdatedAt)
    noctalia.state.set("error", detail or "")
end

local function settings()
    local url = noctalia.string.trim(tostring(noctalia.getConfig("url") or ""))
    url = (url:gsub("/+$", ""))
    local apiKey = noctalia.string.trim(tostring(noctalia.getConfig("api_key") or ""))
    local seconds = tonumber(noctalia.getConfig("refresh_seconds")) or 5
    return url, apiKey, math.max(1, math.min(300, math.floor(seconds)))
end

local function fail(status, detail)
    publish(status, detail)
end

local function poll()
    if inflight then
        refreshQueued = true
        return
    end

    local url, apiKey = settings()
    if url == "" or apiKey == "" then
        publish("unconfigured", "")
        return
    end

    inflight = true
    refreshQueued = false
    inflightSinceMs = tonumber(noctalia.nowMs()) or 0
    generation = generation + 1
    local mine = generation
    noctalia.state.set("polling", true)

    local accepted = noctalia.http({
        url = url .. "/api/v2/torrents/info",
        method = "GET",
        headers = {
            "Authorization: Bearer " .. apiKey,
            "Accept: application/json",
        },
    }, function(res)
        if mine ~= generation then
            return -- abandoned before the response arrived
        end
        inflight = false
        noctalia.state.set("polling", false)

        local status = type(res) == "table" and tonumber(res.status) or 0
        if type(res) ~= "table" or not res.ok or status < 200 or status >= 300 then
            -- qBittorrent answers 403 (pre-2.17) or 401 for a bad API key.
            fail((status == 401 or status == 403) and "auth_failed" or "unreachable", "HTTP " .. tostring(status))
        else
            local torrents = noctalia.json.decode(res.body)
            if type(torrents) ~= "table" then
                fail("unreachable", "unexpected response")
            else
                lastTorrents = sanitizeList(torrents)
                lastStats = summarize(lastTorrents)
                lastUpdatedAt = math.floor((tonumber(noctalia.nowMs()) or 0) / 1000)
                publish("ok", "")
            end
        end

        if refreshQueued then
            refreshQueued = false
            poll()
        end
    end)

    if not accepted then
        generation = generation + 1
        inflight = false
        refreshQueued = false
        noctalia.state.set("polling", false)
        fail("unreachable", "request rejected")
    end
end

local function intervalMs()
    local status = noctalia.state.get("status")
    if status == "auth_failed" or status == "unreachable" then
        return BACKOFF_MS
    end
    local _, _, seconds = settings()
    return seconds * 1000
end

function update()
    -- Watchdog: never let a missing callback wedge the poller.
    if inflight and ((tonumber(noctalia.nowMs()) or 0) - inflightSinceMs) > REQUEST_MAX_MS then
        generation = generation + 1
        inflight = false
        refreshQueued = false
        noctalia.state.set("polling", false)
        fail("unreachable", "timeout")
    end

    poll()
    noctalia.setUpdateInterval(intervalMs())
end

noctalia.state.watch("command", function(value)
    if type(value) ~= "table" then
        return
    end
    if value.action == "refresh" then
        poll()
    end
end)

-- A fresh runtime never trusts counts that were fetched under other settings.
noctalia.state.set("polling", false)
local url, apiKey = settings()
if url == "" or apiKey == "" then
    publish("unconfigured", "")
else
    publish("connecting", "")
end
update()
