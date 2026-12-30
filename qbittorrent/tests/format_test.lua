-- Run from the plugin root:  lua tests/format_test.lua

local format = assert(loadfile("lib/format.luau"))()

local checks = 0

local function equal(name, got, want)
    checks = checks + 1
    assert(got == want, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
end

equal("percent 0", format.percent(0), "0%")
equal("percent 0.1975", format.percent(0.197529), "20%")
equal("percent 1", format.percent(1), "100%")
equal("percent clamps high", format.percent(1.5), "100%")
equal("percent clamps low", format.percent(-1), "0%")
equal("percent nil", format.percent(nil), "0%")

equal("ratio small", format.ratio(0.04963), "0.05")
equal("ratio zero", format.ratio(0), "0.00")
equal("ratio negative", format.ratio(-1), "0.00")
equal("ratio large", format.ratio(1234.5), "1234")

equal("bytes 0", format.bytes(0), "0 B")
equal("bytes 1023", format.bytes(1023), "1023 B")
equal("bytes 1 KB", format.bytes(1024), "1.00 KB")
equal("bytes 8.1 GB", format.bytes(8692968779), "8.10 GB")
equal("bytes 10.1 GB", format.bytes(10832751947), "10.1 GB")
equal("bytes 500 MB", format.bytes(500 * 1024 * 1024), "500 MB")
equal("bytes nil", format.bytes(nil), "0 B")

equal("speed 0", format.speed(0), "0 B/s")
equal("speed 492693", format.speed(492693), "481 KB/s")

equal("eta seconds", format.eta(45), "45s")
equal("eta hours only", format.eta(2 * 3600), "2h")
equal("eta 4h 11m", format.eta(15079), "4h 11m")
equal("eta one minute", format.eta(75), "1m")
equal("eta hours only", format.eta(2 * 3600), "2h")
equal("eta days", format.eta(26 * 3600), "1d 2h")
equal("eta unknown qBittorrent value", format.eta(8640000), nil)
equal("eta negative", format.eta(-1), nil)
equal("eta nil", format.eta(nil), nil)

equal("clamp01 low", format.clamp01(-0.5), 0)
equal("clamp01 high", format.clamp01(1.5), 1)
equal("clamp01 mid", format.clamp01(0.25), 0.25)

print(string.format("format_test: %d checks passed", checks))
