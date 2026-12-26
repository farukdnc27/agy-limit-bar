# AGY Limit Bar

A lightweight, zero-dependency, native macOS menu bar app to track **Antigravity (`agy usage`)** quota limits in real time.

Built with pure Objective-C + Cocoa (`~80 KB` native binary, minimal memory footprint, native macOS Light & Dark mode, automatic English / Turkish UI localization).

## Features
- **Live Menu Bar Indicator:** Shows remaining quotas directly in the top macOS menu bar (`G 64% · C 100%`) with 3 display modes:
  - `G + C` — Gemini & Claude/GPT 5-hour remaining
  - `5h / Wk` — Gemini 5-hour / Weekly remaining
  - `Min` — Lowest remaining percentage across all groups
- **Native Popover Dashboard:**
  - Separate cards for **Gemini Models** and **Claude & GPT Models**
  - Color-coded progress bars (green `>= 50%`, orange `20–49%`, red `< 20%`)
  - Human-friendly reset countdowns (e.g., `Resets: 2h 14m (23:38)`)
  - Automatic warning icon in the menu bar when any quota drops below `20%`
- **Local CLI or Remote SSH Support:**
  - Works out of the box with a locally installed `agy` CLI (`~/.local/bin/agy`, `/opt/homebrew/bin/agy`, `/usr/local/bin/agy`)
  - Optionally queries `agy usage` from a remote machine over passwordless SSH via in-app **Settings (`⚙`)**
- **Quality of Life:**
  - Configurable auto-refresh (`2 / 5 / 10 / 15 min`) + automatic refresh on Mac wake
  - Local offline cache via `NSUserDefaults`
  - One-click **Launch at Login** toggle (`LaunchAgent`)
  - Optional custom **Panel / Dashboard** link button (`http://` / `https://`)

## Requirements
- macOS 12+ (Apple Silicon or Intel)
- Xcode Command Line Tools (`xcode-select --install`)
- `agy` CLI installed locally **or** available on a remote host via passwordless SSH (`~/.ssh/config`)

## Install

```bash
git clone https://github.com/farukdnc27/agy-limit-bar.git
cd agy-limit-bar
bash build-and-install.sh
```

The script compiles the native binary, packages `/Applications/AGY Limit Bar.app`, registers the login `LaunchAgent`, and starts the app in your menu bar.

## Configuration

Click the menu bar item and open **`⚙` (Settings)**:
- **Remote SSH Host (optional):** Leave empty to use the local `agy` CLI. Enter an SSH host alias (e.g. `my-server`) to pull usage over passwordless SSH.
- **Remote `agy` CLI Path:** Defaults to `~/.local/bin/agy`.
- **Subtitle / Account Label (optional):** Optional label shown under the popover title.
- **Dashboard Link URL (optional):** Must be `http://` or `https://`; shows a `Panel ↗` button in the footer when configured.

You can also configure settings from the terminal:

```bash
defaults write com.agylimitbar.app sshHost "my-server"
defaults write com.agylimitbar.app remoteAgyPath "~/.local/bin/agy"
defaults write com.agylimitbar.app accountLabel "Pro Plan"
defaults write com.agylimitbar.app panelURL "https://example.com"
```

## Security & Privacy
- **No secrets or credentials stored:** The app never requests, reads, or stores API keys, OAuth tokens, or passwords. It only invokes `agy usage` and parses the returned percentages and reset timestamps.
- **Zero telemetry:** No analytics, no third-party SDKs, no outbound network calls other than `agy usage` (or your configured SSH host) and clicking your optional dashboard link.
- **Input hardening:** Strict allowlist validation is enforced on SSH host aliases (with `--` argument separation to prevent SSH option injection), remote CLI paths (to prevent shell metacharacter injection), and dashboard URLs (`http`/`https` only).

## Uninstall

```bash
bash uninstall.sh
```

## License

MIT — see [LICENSE](LICENSE).
