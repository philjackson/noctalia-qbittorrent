# Noctalia plugin source: qBittorrent

This repository is a [Noctalia](https://noctalia.dev) plugin source containing
one plugin, `philjackson/qbittorrent`. It shows qBittorrent torrent counts in
the bar and opens a details panel with each torrent's progress, speeds and
peers.

![Torrent details panel](qbittorrent/screenshots/panel.png)

## Install

### From the community plugin store

When the plugin is available in the Noctalia community store, enable it from
**Settings → Plugins** or with:

```sh
noctalia msg plugins enable philjackson/qbittorrent
```

### From this source repository

Add this repository as a Noctalia plugin source, then enable the plugin:

```sh
noctalia msg plugins source add philjackson git https://github.com/philjackson/noctalia-qbittorrent
noctalia msg plugins enable philjackson/qbittorrent
```

Then open the plugin settings and set the qBittorrent URL and WebUI API key.
See [qbittorrent/README.md](qbittorrent/README.md) for usage, settings and
notes.

## Development

The plugin lives in `qbittorrent/`. Run its tests and lint from there:

```sh
cd qbittorrent
lua tests/stats_test.lua
lua tests/format_test.lua
lua tests/service_test.lua
noctalia plugins lint .
```

To hot-reload it locally, link the plugin directory into Noctalia's data
directory:

```sh
mkdir -p ~/.local/share/noctalia/plugins
ln -s "$PWD/qbittorrent" ~/.local/share/noctalia/plugins/qbittorrent
noctalia msg plugins enable philjackson/qbittorrent
```

## Layout

```text
catalog.toml             source catalog entry for the plugin
qbittorrent/
  plugin.toml            manifest: settings schema and entries
  service.luau           poller service
  widget.luau            bar widget
  panel.luau             torrent details panel
  lib/                   classification, formatting and theme helpers
  translations/en.json   strings and setting labels
  tests/                 Lua tests
  screenshots/           bar and panel screenshots
  thumbnail.webp         plugin store card image
```

## License

MIT — see [LICENSE](LICENSE).
