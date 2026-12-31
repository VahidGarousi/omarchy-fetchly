# Fetchly — Omarchy Shell Plugin

Bar widget for the [Fetchly](https://github.com/VahidGarousi/Fetchly) media downloader on Omarchy 4.5 / 4.6+.

- Shows active download count directly in the bar (supports horizontal, vertical, and transparent bars).
- Left-click opens a compact popup showing active/total downloads with **Open Fetchly** and **Start daemon / Refresh** buttons.
- Right-click launches the Fetchly desktop app directly.
- Includes English (`en`) and Persian (`fa`, RTL) translations via `Commons.Translations`.
- Zero idle polling: queries only the local user-owned UNIX socket (`$XDG_RUNTIME_DIR/ytdl.sock`) when you open the popup or click **Refresh**.

> Source of truth lives in [`VahidGarousi/Fetchly/omarchy-plugin/`](https://github.com/VahidGarousi/Fetchly/tree/main/omarchy-plugin) and is mirrored to [`VahidGarousi/omarchy-fetchly`](https://github.com/VahidGarousi/omarchy-fetchly) for the Omarchy Plugin Marketplace.

## Install

### Option 1: Omarchy Marketplace / CLI

```bash
git clone https://github.com/VahidGarousi/omarchy-fetchly.git \
  ~/.config/omarchy/plugins/io.github.vahidgarousi.fetchly
omarchy-shell shell rescanPlugins
omarchy bar put io.github.vahidgarousi.fetchly --section right
```

### Option 2: Validate locally

```bash
omarchy plugin validate ~/.config/omarchy/plugins/io.github.vahidgarousi.fetchly
```

## Usage

- **Left-click** the bar icon (`󰇚`) to open the popup and check queue status.
- **Open Fetchly** launches the desktop app (`fetchly.desktop`, `~/.local/opt/Fetchly/bin/Fetchly`, `fetchly`, or `ytdl`).
- **Start daemon** runs `ytdl daemon` when the background daemon is stopped; **Refresh** re-queries `$XDG_RUNTIME_DIR/ytdl.sock` when online.
- **Right-click** the bar icon to launch Fetchly immediately.

## External Dependencies

- [Fetchly](https://github.com/VahidGarousi/Fetchly) desktop app and/or `ytdl` CLI daemon (`uv tool install git+https://github.com/VahidGarousi/Fetchly.git`)
- `python3` (used only to query the local `$XDG_RUNTIME_DIR/ytdl.sock` UNIX socket)
- Nerd Font glyph (`󰇚`, included with Omarchy)

## Privacy & Security

- Talks only to your local user-owned UNIX socket (`$XDG_RUNTIME_DIR/ytdl.sock`) with a 1-second timeout and a 256 KiB response cap.
- Makes **no** network requests, writes **no** `/tmp` PID files, and requires **no** elevated privileges.
- All dynamic text uses `textFormat: Text.PlainText`.

## Removal

```bash
rm -rf ~/.config/omarchy/plugins/io.github.vahidgarousi.fetchly
# Remove the "io.github.vahidgarousi.fetchly" entry from ~/.config/omarchy/shell.json
omarchy-shell shell rescanPlugins
```

## License

MIT — see [LICENSE](LICENSE).
