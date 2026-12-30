# qBittorrent

Show how the torrents in a qBittorrent instance are doing in the Noctalia bar,
with a dropdown panel listing every torrent's progress, speeds and peers.

## Plugin

| Field | Value |
| --- | --- |
| ID | `philjackson/qbittorrent` |
| Entries | Bar widget: `bar`; panel: `panel`; service: `poller` |

## Requirements

- qBittorrent 5.2 or newer with the WebUI enabled (API key support).
- `xdg-open` on `PATH` to open the qBittorrent WebUI from the panel.
- Noctalia with plugin API 43 or newer.

## Usage

Add `philjackson/qbittorrent:bar` to a bar in **Settings → Bar**. The widget
shows three icons with counts that match qBittorrent's sidebar filters:

| Icon | Count | Means |
| --- | --- | --- |
| `download` | Downloading | Torrents that are not finished yet: downloading, queued, stalled, forced, checking, fetching metadata and paused |
| `upload` | Seeding | Complete torrents that are running and uploading to peers |
| `circle-check` | Completed | Torrents that are fully downloaded, including seeding and paused ones |

The downloading and seeding icons are tinted green and blue using the active
theme's accent roles, picked at render time so the colours follow theme
changes. The completed icon and all three counts use the bar's normal text
colour. When a count is zero, or the counts are stale, its icon is faded so
active counts stand out.

Hover an icon for an explanation of its count; hover the widget itself for a
summary. Click the widget to open the torrent details panel.

The panel opens attached below the widget with filter tabs for **All**,
**Downloading**, **Seeding** and **Completed**, and a scrollable card for each
torrent. Each card shows the state, progress, size and amount left, download
and upload speeds (zero speeds stay visible in a muted colour), ETA, category,
tags, ratio, and connected seeds and peers. The footer shows the last update
time and combined download and upload speeds.

The header has refresh, open qBittorrent WebUI, settings and close buttons.
Press `R` while the panel is open to poll qBittorrent immediately. Click
outside the panel or press Escape to close it.

To open the panel from a terminal:

```sh
noctalia msg panel-toggle philjackson/qbittorrent:panel
```

While qBittorrent is unreachable, the widget keeps the last counts (dimmed,
with a warning icon), the panel keeps the last list with a warning banner, and
polling backs off to every 30 seconds.

## Settings

| Setting | Type | Default | Description |
| --- | --- | --- | --- |
| `url` | `string` | *(empty)* | Address of the qBittorrent WebUI, for example `http://localhost:8080` |
| `api_key` | `string` | *(empty)* | WebUI API key starting with `qbt_`, generated in qBittorrent under **Tools → Options → Web UI → API Key** |
| `refresh_seconds` | `int` | `5` | How often the poller asks qBittorrent for torrent states, in seconds (`1`–`300`) |

## Notes

The poller service sends `GET <url>/api/v2/torrents/info` with the configured
API key as a bearer token and reads the JSON response. It makes no other
network calls, writes no files, and keeps its state in memory. The API key is
stored in the plugin settings in Noctalia's configuration.

The panel's external-link button opens the configured WebUI URL with
`xdg-open` (declared in `dependencies`). That is the only process the plugin
spawns.

## Screenshots

![Bar widget showing downloading, seeding and completed counts](screenshots/bar.png)

![Torrent details panel with filter tabs and per-torrent cards](screenshots/panel.png)

## Tests

Run the tests from the `qbittorrent` directory:

```sh
lua tests/stats_test.lua
lua tests/format_test.lua
lua tests/service_test.lua
```

They cover torrent classification, formatting helpers and the poller state
machine against a fake host; no qBittorrent instance or credentials are needed.
