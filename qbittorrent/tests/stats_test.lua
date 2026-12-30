-- Run from the plugin root:  lua tests/stats_test.lua
-- Plain Lua 5.x is enough: lib/stats.luau sticks to the Lua/Luau common subset.

local stats = assert(loadfile("lib/stats.luau"))()

local checks = 0

local function equal(name, got, want)
    checks = checks + 1
    assert(got == want, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
end

local function torrent(state)
    return { state = state }
end

-- Every state qBittorrent 5.3 reports, plus the 4.x names.
local all = stats.summarize({
    torrent("downloading"),
    torrent("metaDL"),
    torrent("forcedMetaDL"),
    torrent("stalledDL"),
    torrent("checkingDL"),
    torrent("stoppedDL"),
    torrent("queuedDL"),
    torrent("forcedDL"),
    torrent("uploading"),
    torrent("stalledUP"),
    torrent("checkingUP"),
    torrent("queuedUP"),
    torrent("forcedUP"),
    torrent("stoppedUP"),
    torrent("moving"),
    torrent("checkingResumeData"),
    torrent("error"),
    torrent("missingFiles"),
})
equal("downloading count", all.downloading, 8)
equal("seeding count", all.seeding, 5)
equal("completed count", all.completed, 6)
equal("total count", all.total, 18)
equal("downloading + completed covers the library", all.downloading + all.completed, 14)

local legacy = stats.summarize({ torrent("pausedDL"), torrent("pausedUP"), torrent("allocating") })
equal("4.x pausedDL is downloading", legacy.downloading, 2)
equal("4.x pausedUP is completed", legacy.completed, 1)
equal("4.x pausedUP is not seeding", legacy.seeding, 0)

local empty = stats.summarize({})
equal("empty list downloading", empty.downloading, 0)
equal("empty list total", empty.total, 0)
equal("nil list total", stats.summarize(nil).total, 0)

local junk = stats.summarize({ "nope", 7, false })
equal("non-table entries are skipped", junk.total, 0)
equal("missing state is not downloading", stats.summarize({ {} }).downloading, 0)

equal("unknown state is downloading", stats.isDownloading(torrent("somethingNew")), false)
equal("unknown state is completed", stats.isCompleted(torrent("somethingNew")), false)

-- Panel categories: seeding is its own accent, completed is finished + idle.
equal("category downloading", stats.category(torrent("downloading")), "downloading")
equal("category stoppedDL", stats.category(torrent("stoppedDL")), "downloading")
equal("category seeding", stats.category(torrent("uploading")), "seeding")
equal("category stalledUP", stats.category(torrent("stalledUP")), "seeding")
equal("category completed", stats.category(torrent("stoppedUP")), "completed")
equal("category other", stats.category(torrent("moving")), "other")
equal("category junk", stats.category("nope"), "other")

local clean = stats.sanitize({
    hash = "abc",
    name = "Example",
    state = "downloading",
    progress = 0.5,
    dlspeed = 100,
    upspeed = 20,
    size = 1000,
    amount_left = 500,
    eta = 60,
    ratio = 0.1,
    category = "radarr",
    tags = "a, b",
    ignored = { "big", "blob" },
})
equal("sanitize hash", clean.hash, "abc")
equal("sanitize name", clean.name, "Example")
equal("sanitize state", clean.state, "downloading")
equal("sanitize progress", clean.progress, 0.5)
equal("sanitize dlspeed", clean.dlspeed, 100)
equal("sanitize drops raw extra fields", clean.ignored, nil)
equal("sanitize defaults missing strings", clean.tags, "a, b")
equal("sanitize nil", stats.sanitize("nope"), nil)
local sanitized = stats.sanitizeList({ { hash = "1", state = "downloading" }, "nope", { hash = "2", state = "uploading" } })
equal("sanitizeList length", #sanitized, 2)
equal("sanitizeList keeps order", sanitized[2].hash, "2")
equal("sanitizeList defaults missing numbers", sanitized[1].dlspeed, 0)

print(string.format("stats_test: %d checks passed", checks))
