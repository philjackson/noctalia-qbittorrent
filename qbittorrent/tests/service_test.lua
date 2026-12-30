-- Run from the plugin root:  lua tests/service_test.lua
-- Drives service.luau with a fake noctalia host, so the poller's state machine is
-- checked without a shell or a qBittorrent instance.

local checks = 0

local function equal(name, got, want)
    checks = checks + 1
    assert(got == want, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
end

local function trim(s)
    return (tostring(s):match("^%s*(.-)%s*$"))
end

-- Builds a host with the given settings and a scriptable http(), then loads the
-- service the way the shell does: the top level runs once, update() is called by us.
local function boot(config, http)
    local host = {
        state = {},
        watchers = {},
        calls = {},
        intervals = {},
        now = 1000000,
    }

    local noctalia = {
        string = { trim = trim },
        state = {
            set = function(key, value)
                host.state[key] = value
            end,
            get = function(key)
                return host.state[key]
            end,
            watch = function(key, fn)
                host.watchers[key] = fn
            end,
        },
        getConfig = function(key)
            return config[key]
        end,
        nowMs = function()
            return host.now
        end,
        setUpdateInterval = function(ms)
            table.insert(host.intervals, ms)
        end,
        http = function(request, callback)
            table.insert(host.calls, request)
            return http(request, callback)
        end,
        json = {
            decode = function(body)
                if body == "garbage" then
                    return nil, "parse error"
                end
                local torrents = {}
                for state in body:gmatch("[a-zA-Z]+") do
                    table.insert(torrents, { state = state })
                end
                return torrents
            end,
        },
    }

    local env = setmetatable({
        noctalia = noctalia,
        require = function(path)
            assert(path == "./lib/stats.luau", "unexpected require: " .. path)
            return assert(loadfile("lib/stats.luau"))()
        end,
    }, { __index = _G })

    local chunk = assert(loadfile("service.luau", "t", env))
    chunk()

    return setmetatable(host, { __index = env })
end

local configured = { url = "http://qbt.example:8085/", api_key = " qbt_test ", refresh_seconds = 7 }

-- Responses are delivered synchronously; the callback is what the host would call later.
local function respondWith(status, ok, body)
    return function(request, callback)
        callback({ ok = ok, status = status, body = body })
        return true
    end
end

-- Not configured: no request, no counts.
local host = boot({ url = "", api_key = "" }, function()
    error("must not request")
end)
equal("unconfigured: status", host.state.status, "unconfigured")
equal("unconfigured: stats", host.state.stats, nil)
equal("unconfigured: torrents", host.state.torrents, nil)
equal("unconfigured: updated_at", host.state.updated_at, nil)
equal("unconfigured: error", host.state.error, "")
equal("unconfigured: polling", host.state.polling, false)

-- A healthy poll.
host = boot(configured, respondWith(200, true, "downloading stalledDL stoppedUP uploading"))
equal("ok: status", host.state.status, "ok")
equal("ok: downloading", host.state.stats.downloading, 2)
equal("ok: seeding", host.state.stats.seeding, 1)
equal("ok: completed", host.state.stats.completed, 2)
equal("ok: total", host.state.stats.total, 4)
equal("ok: torrents published", #host.state.torrents, 4)
equal("ok: torrent state kept", host.state.torrents[2].state, "stalledDL")
equal("ok: updated_at is now in seconds", host.state.updated_at, 1000)
equal("ok: polling cleared", host.state.polling, false)
equal("ok: error", host.state.error, "")
equal("ok: interval follows refresh_seconds", host.intervals[#host.intervals], 7000)
equal("ok: one request per update", #host.calls, 1)
equal("ok: url trimmed of trailing slash", host.calls[1].url, "http://qbt.example:8085/api/v2/torrents/info")
local authHeader, acceptHeader = host.calls[1].headers[1], host.calls[1].headers[2]
equal("ok: bearer header", authHeader, "Authorization: Bearer qbt_test")
equal("ok: accept header", acceptHeader, "Accept: application/json")
-- The panel asks for an immediate poll by publishing a command.
host.watchers.command({ action = "refresh", at = 1000001 })
equal("ok: command refresh polls once", #host.calls, 2)
host.watchers.command("not a table")
equal("ok: junk command ignored", #host.calls, 2)

-- A rejected key: 403 (qBittorrent before WebAPI 2.17) and 401 both mean auth_failed.
for _, status in ipairs({ 401, 403 }) do
    host = boot(configured, respondWith(status, true, ""))
    equal("auth " .. status .. ": status", host.state.status, "auth_failed")
    equal("auth " .. status .. ": error", host.state.error, "HTTP " .. status)
    equal("auth " .. status .. ": backoff", host.intervals[#host.intervals], 30000)
end

-- Network failure, server error, and a non-JSON body are all "unreachable" with detail.
host = boot(configured, respondWith(0, false, ""))
equal("network failure: status", host.state.status, "unreachable")
equal("network failure: error", host.state.error, "HTTP 0")
equal("network failure: backoff", host.intervals[#host.intervals], 30000)

host = boot(configured, respondWith(500, true, ""))
equal("server error: status", host.state.status, "unreachable")
equal("server error: error", host.state.error, "HTTP 500")

host = boot(configured, respondWith(200, true, "garbage"))
equal("bad body: status", host.state.status, "unreachable")
equal("bad body: error", host.state.error, "unexpected response")

host = boot(configured, function()
    return false
end)
equal("rejected request: status", host.state.status, "unreachable")
equal("rejected request: error", host.state.error, "request rejected")

-- After a success, a failure keeps the last counts published (the widget dims them).
local replies = {
    { ok = true, status = 200, body = "downloading" },
    { ok = false, status = 0, body = "" },
}
local replyIndex = 0
host = boot(configured, function(_, callback)
    replyIndex = replyIndex + 1
    callback(replies[replyIndex])
    return true
end)
equal("stale: counts before failure", host.state.stats.downloading, 1)
host.now = host.now + 8000
host.update()
equal("stale: status after failure", host.state.status, "unreachable")
equal("stale: counts kept", host.state.stats.downloading, 1)
equal("stale: torrents kept", #host.state.torrents, 1)
equal("stale: detail", host.state.error, "HTTP 0")

-- In-flight guarding: a slow transport gets one request at a time; the watchdog reclaims it.
local pending = {}
host = boot(configured, function(request, callback)
    table.insert(pending, callback)
    return true
end)
equal("in-flight: first request sent", #pending, 1)
host.now = host.now + 7000
host.update()
equal("in-flight: second update does not poll", #pending, 1)
host.now = host.now + 60000
host.update()
equal("watchdog: marks unreachable", host.state.status, "unreachable")
equal("watchdog: explains itself", host.state.error, "timeout")
equal("watchdog: request re-sent", #pending, 2)
pending[1]({ ok = true, status = 200, body = "downloading" })
equal("watchdog: late reply of the abandoned request is ignored", host.state.status, "unreachable")
pending[2]({ ok = true, status = 200, body = "downloading" })
equal("watchdog: current reply is applied", host.state.status, "ok")
equal("watchdog: counts applied", host.state.stats.downloading, 1)

-- Interval is clamped to the setting's documented range.
host = boot({ url = "http://qbt.example", api_key = "k", refresh_seconds = 0 }, respondWith(200, true, ""))
equal("interval min clamp", host.intervals[#host.intervals], 1000)

-- A refresh command while a request is in flight is queued and runs right after it finishes.
local latest
host = boot(configured, function(request, callback)
    latest = callback
    return true
end)
local commandCalls = #host.calls
host.watchers.command({ action = "refresh", at = 1000001 })
equal("queued refresh: still one call in flight", #host.calls, commandCalls)
equal("queued refresh: polling true", host.state.polling, true)
latest({ ok = true, status = 200, body = "downloading" })
equal("queued refresh: polled again after completion", #host.calls, commandCalls + 1)
equal("queued refresh: polling true for queued request", host.state.polling, true)

print(string.format("service_test: %d checks passed", checks))
