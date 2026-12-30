--!nonstrict
-- Pure classification helpers shared by the plugin's entries.
--
-- State names are the strings qBittorrent's Web API reports in each torrent's
-- `state` field. The categories mirror qBittorrent's own sidebar filters (5.x;
-- the older 4.x names for stopped torrents are accepted too):
--
--   downloading  every incomplete torrent: downloading, queued, stalled, forced,
--                checking, fetching metadata, and stopped (paused)
--   seeding      complete torrents that are running and offering data
--   completed    every complete torrent, so it includes seeding and stopped ones
--
-- `downloading` and `completed` therefore partition the library, and `seeding`
-- is a subset of `completed`. Torrents in a state outside these sets (moving,
-- errored, missing files) only count towards `total`, as in qBittorrent.

local M = {}

M.DOWNLOADING_STATES = {
    downloading = true,
    metaDL = true,
    forcedMetaDL = true,
    stalledDL = true,
    checkingDL = true,
    stoppedDL = true,
    pausedDL = true, -- qBittorrent 4.x name for stoppedDL
    queuedDL = true,
    forcedDL = true,
    allocating = true, -- qBittorrent 4.x only
}

M.SEEDING_STATES = {
    uploading = true,
    stalledUP = true,
    checkingUP = true,
    queuedUP = true,
    forcedUP = true,
}

M.COMPLETED_STATES = {
    stoppedUP = true,
    pausedUP = true, -- qBittorrent 4.x name for stoppedUP
}

local function state(torrent)
    if type(torrent) ~= "table" then
        return ""
    end
    return torrent.state or ""
end

function M.isDownloading(torrent)
    return M.DOWNLOADING_STATES[state(torrent)] == true
end

function M.isSeeding(torrent)
    return M.SEEDING_STATES[state(torrent)] == true
end

function M.isCompleted(torrent)
    return M.SEEDING_STATES[state(torrent)] == true or M.COMPLETED_STATES[state(torrent)] == true
end

-- Counts a list of torrents as decoded from GET /api/v2/torrents/info.
function M.summarize(torrents)
    local counts = { downloading = 0, seeding = 0, completed = 0, total = 0 }
    for _, torrent in ipairs(torrents or {}) do
        if type(torrent) == "table" then
            counts.total = counts.total + 1
            if M.isDownloading(torrent) then
                counts.downloading = counts.downloading + 1
            end
            if M.isSeeding(torrent) then
                counts.seeding = counts.seeding + 1
            end
            if M.isCompleted(torrent) then
                counts.completed = counts.completed + 1
            end
        end
    end
    return counts
end

-- Category used for colour and per-row glyph in the panel. Completed here means
-- finished-but-not-uploading; the filter tab of that name uses isCompleted so it
-- also covers seeding torrents.
function M.category(torrent)
    if M.isDownloading(torrent) then
        return "downloading"
    end
    if M.isSeeding(torrent) then
        return "seeding"
    end
    if M.isCompleted(torrent) then
        return "completed"
    end
    return "other"
end

local function toNumber(value)
    return type(value) == "number" and value or 0
end

local function toString(value)
    return type(value) == "string" and value or ""
end

-- Trims a torrent returned by /api/v2/torrents/info down to the fields the
-- panel displays, so the state channel stays small even with large libraries.
function M.sanitize(torrent)
    if type(torrent) ~= "table" then
        return nil
    end
    return {
        hash = toString(torrent.hash),
        name = toString(torrent.name),
        state = toString(torrent.state),
        progress = toNumber(torrent.progress),
        dlspeed = toNumber(torrent.dlspeed),
        upspeed = toNumber(torrent.upspeed),
        size = toNumber(torrent.size),
        amount_left = toNumber(torrent.amount_left),
        eta = toNumber(torrent.eta),
        ratio = toNumber(torrent.ratio),
        num_seeds = toNumber(torrent.num_seeds),
        num_leechs = toNumber(torrent.num_leechs),
        num_complete = toNumber(torrent.num_complete),
        num_incomplete = toNumber(torrent.num_incomplete),
        category = toString(torrent.category),
        tags = toString(torrent.tags),
        added_on = toNumber(torrent.added_on),
        completion_on = toNumber(torrent.completion_on),
    }
end

function M.sanitizeList(torrents)
    local out = {}
    for _, torrent in ipairs(torrents or {}) do
        local clean = M.sanitize(torrent)
        if clean ~= nil then
            out[#out + 1] = clean
        end
    end
    return out
end

return M
