--!nonstrict
-- Small, pure formatters for the torrent panel. Kept free of host calls so the
-- same code runs in tests with plain Lua.

local M = {}

function M.clamp01(value)
    local n = tonumber(value) or 0
    if n < 0 then
        return 0
    elseif n > 1 then
        return 1
    end
    return n
end

function M.percent(progress)
    return string.format("%d%%", math.floor(M.clamp01(progress) * 100 + 0.5))
end

function M.ratio(ratio)
    local r = tonumber(ratio) or 0
    if r < 0 then
        r = 0
    end
    if r >= 1000 then
        return string.format("%.0f", r)
    end
    return string.format("%.2f", r)
end

local UNITS = { "B", "KB", "MB", "GB", "TB", "PB" }

function M.bytes(value)
    local n = tonumber(value) or 0
    if n < 0 then
        n = 0
    end
    local unit = 1
    while n >= 1024 and unit < #UNITS do
        n = n / 1024
        unit = unit + 1
    end
    if unit == 1 then
        return string.format("%d B", math.floor(n + 0.5))
    end
    local digits = n >= 100 and 0 or (n >= 10 and 1 or 2)
    return string.format("%." .. digits .. "f %s", n, UNITS[unit])
end

function M.speed(value)
    local n = tonumber(value) or 0
    if n <= 0 then
        return "0 B/s"
    end
    return M.bytes(n) .. "/s"
end

-- qBittorrent reports 8640000 seconds (100 days) when the ETA is unknown.
local ETA_UNKNOWN = 8640000

-- Returns nil when the ETA is unknown, a formatted duration otherwise.
function M.eta(seconds)
    local s = tonumber(seconds)
    if s == nil or s < 0 or s >= ETA_UNKNOWN then
        return nil
    end
    s = math.floor(s)
    if s < 60 then
        return s .. "s"
    end
    local minutes = s // 60
    if minutes < 60 then
        return minutes .. "m"
    end
    local hours = minutes // 60
    local remMinutes = minutes % 60
    if hours < 24 then
        if remMinutes == 0 then
            return hours .. "h"
        end
        return hours .. "h " .. remMinutes .. "m"
    end
    local days = hours // 24
    local remHours = hours % 24
    if remHours == 0 then
        return days .. "d"
    end
    return days .. "d " .. remHours .. "h"
end

return M
