# Island

A dynamic island for Omarchy. It hangs from the top of the screen over the middle of the bar, on
the overlay layer, with no exclusive zone, so **windows never move**: clicks outside the island go
straight through to whatever is under it.

| State | What it shows |
|---|---|
| **Compact** | The clock, always; privacy icons only while something is in use; a running timer's ring and countdown, or a meeting's "in 8m", on the right. Working agents ride outside on the left as a bubble so the pill stays calm |
| **Bubbles** | Working agents (with their spinner) and secondary live activities (headset, timer, music) split off beside the island as droplets; click one to open it, middle-click music/timer to pause |
| **Alert** | An agent needs you (permission, a question, an error) or a server is in trouble: the island opens, glows (amber: it asks; red: it failed), nudges and chimes. **Go to it** opens the agent's exact place |
| **Permission card** | Claude Code (in a terminal **and inside T3 Code**), Codex (in a terminal) and OpenCode ask right on the island: what it wants to run, write or edit (diffs in color), and **Deny · Always · Allow** (keys N · A · Y). The agent's own prompt stays live, so answering there works too |
| **Question card** | When Claude asks you something (AskUserQuestion), its options become buttons on the island (keys 1–6; several questions one after another; multi-select with Send). "Answer in the terminal / T3 Code instead" hands it back |
| **Headset** | A connected Bluetooth headset rides along as a bubble with its battery ring; a peek when it connects, a warning when its battery runs low |
| **Home** | Changes with what's running. **Now**: each AI session that's working, needs you or just failed (click: straight to that session), the player with ⏮ ⏯ ⏭, a running timer with pause / stop. Then your next event and prayer, quick controls (Silence, Night light, Stay awake, Reminder), warnings, and pills for privacy, headset and your servers (the worst one first) |
| **AI** | A tile per agent with its 5-hour / weekly limits, then the live sessions |
| **Media** | Like iOS's Now Playing: the artwork large, title and artist centred, a thin progress bar, and one big play button between previous and next. Your Bluetooth headset's battery below |
| **Weather** | Now and today (feels like, humidity, wind, rain), and your world clocks |
| **Calendar** | Month with a dot per calendar, the day's agenda, **Join** for Meet / Teams / Zoom; a reminder 5 minutes before each event |
| **Prayer** | Next prayer with its countdown, today's timetable, Hijri date. Two short banners (like the charger one: the mosque in a ring, the time on the right): 15 minutes before (`prayerSoonMinutes`) and when it's time. The clock is never covered |
| **Plugins** | Your installed Omarchy plugins (and built-in panels) with one-click **Open** (Omagen, Voxtype, Lock Screen Explorer, etc.) and Enable / Disable |
| **Privacy** | Like Android's indicators: when an app uses your camera, microphone, screen (sharing or recording) or location, its icon sits in a pill on the closed island for as long as it lasts, the app is named at the top of the open island and on Home, and a short banner says so when it starts |
| **Battery** | Animated ring & banner when plugging/unplugging the charger, when battery drops low, and when switching power profiles |
| **Clock** | The time stays in the middle of the closed island, and at the top of the open island on every page, with the weather |
| **Peek** | A short banner: an agent finished, a server recovered, a new track, time's up, battery/profile change, prayer. Clicking one goes where it's about, like a notification: the agent's thread or window, the app using your mic, the player, the meeting link |
| **Open** | Home · Calendar · AI · Media · Timer · Prayer · Weather · Servers · Plugins: one topic per page, in the order you reach for them; the open tab shows its name, the others just their icon, with an inline dot when something on them is live |

## Agents

**Where a click goes.** An agent inside T3 Code opens its exact thread (`t3code://threads/…`,
the same link T3's own notifications use; OpenCode sessions are matched to their thread through
T3's state); in a terminal, the terminal window that runs it (tmux: your terminal switches to
that pane); in the Antigravity IDE, its window (the one named after the project first). A session
on your server opens its T3 thread, or the Servers page.

**Servers.** This laptop is always first. Each server's actions are behind **More**: Rename (type
the name, Enter to save), Remove (press twice; the laptop can't be removed), Reboot and Power off
(press twice). A server needs passwordless `sudo systemctl` over key-only SSH, as the health check
uses.

**Your own events.** The calendar's **Add event** takes a title, a start time on the selected
day, a length and an optional place. Pick **Add to**: **My events** (kept in
`neger7lost-island-events.json` on this machine), or a connected Google / Outlook account (see
*Sign in to Google and Outlook* below). They remind you like the others. A × removes one from My events.

**Ask.** The top of the AI page sends a request to your assistant: it starts a T3 thread in the
folder set by `assistantProject` in `neger7lost-island.json`, and that agent has its tools there
(for example `omarchy-reminder`).

**Errors and interruptions.** The island never shows "working" after a turn ended, and never
"finished" for one that failed:
- T3 Code: read from T3's own run record (`bin/island-t3`, read-only, every 2 s while T3 is
  open): running, finished, failed or interrupted, the moment it happens. T3's sleep inhibitor
  (held a minute after every run) is only a fallback when that record can't be read.
- Esc / Ctrl+C or a denied permission (no Stop event): settled quietly by Claude's idle notice.
- API errors (rate limit, overloaded, signed out…): an error, in words, never "finished".
- Codex / Antigravity / OpenCode aborts and cancels: quiet, not "finished"; their errors and
  OpenCode's shutdowns: errors; OpenCode retries: still working, with the reason.
- A killed agent takes its card with it; a session with no process to watch settles after 10
  silent minutes; one whose turn failed shows **Error** on Home and the AI page for 10 minutes.
  The same error across several sessions is one line with a count (×3).

Found automatically: whatever of **Claude Code, Codex, Antigravity (agy + IDE), OpenCode and
T3 Code** is installed shows up on its own, with live sessions from `ps` and exact states from
small hooks.

```sh
bin/island-setup status              # installed / connected, per agent
bin/island-setup connect all         # or: claude codex antigravity opencode
bin/island-setup disconnect all
```

| Agent | Hook | Rings |
|---|---|---|
| Claude Code | `~/.claude/settings.json` (async) | 5h · Week |
| Codex | `~/.codex/hooks.json` (async; Codex asks you to trust new hooks once) | from the Agents panel |
| Antigravity | a `neger7lost-island` group in `~/.gemini/config/hooks.json` | Week |
| OpenCode | `~/.config/opencode/plugins/neger7lost-island.js` (symlink) | — |
| T3 Code | nothing extra: it runs Claude Code / Codex, whose hooks fire inside it, and its "Agents are working" sleep inhibitor tells the island when a turn ends | — |

Two hooks wait for you: PermissionRequest (Claude Code, Codex) and, for Claude, a PreToolUse hook
on AskUserQuestion. They hold the request until you answer on the island, and step aside at once
(the agent's own prompt decides) if the island isn't running, if you hand it back, or if you answer
in the agent first. Claude Code runs hooks alongside T3 Code's approval UI and takes whichever
answers first, so this works inside T3 too; Codex inside T3 is left to T3. If the shell restarts
while an agent waits, the card comes back.

Each file is backed up (`*.bak-island-<time>`) before it changes, and only the island's own
entries are touched. The hook never decides anything for an agent and always exits 0. Headless
runs (`claude -p`, `agy -p`, `codex exec`, `opencode run`) are ignored. The usage rings come from
the Agents panel's cache in `~/.cache/omarchy/agent-usage/`, so the island makes no API calls.

## Servers

Type `user@host` (or `user@host:port`) on the Servers page, or:

```sh
bin/island-setup vps-add root@203.0.113.7 "My VPS" 22
bin/island-setup vps-add local "This laptop"     # this machine, no SSH
```

`bin/island-vps` signs in with **your SSH key only** (`BatchMode`, never a password), keeps one
multiplexed connection warm (`ControlPersist=300`), and runs a fixed, read-only POSIX `sh` script
that reads `/proc`, `df` and `ps`. The health probe is the only thing it runs on the server. A host it has
never seen is added to `known_hosts` on first contact (`StrictHostKeyChecking=accept-new`); a
changed host key is refused. If you see *Permission denied (publickey)*, press **Copy my SSH key**
(`ssh-copy-id`) once.

**Agents on a server** show up next to the island too. The island hooks are installed on the server
(`island-setup connect` there, with `~/.local/share/neger7lost-island`), and each health poll also
reads that server's agent state file. Those sessions are listed like local ones, labeled with the
server. They can't raise permission cards (an answer can't reach the server from here), and clicking
them doesn't focus a window on this laptop.

CPU, memory, disk (every real mount), swap, load, network ↓↑, failed systemd units, running
containers, reboot-required, the busiest processes, and sparklines for CPU and memory. Sampled
every 20 s while closed and every few seconds while the Servers page is open. Crossing a threshold
or going unreachable raises an alert; recovering shows a peek.

## Calendars (Google, Microsoft, others)

Each calendar's private iCal address, pasted on the Calendar page (or
`bin/island-calendar add <url> [name]`):

- Google: calendar.google.com → Settings → the calendar → *Secret address in iCal format*
- Outlook.com: Settings → Calendar → Shared calendars → *Publish a calendar* → ICS
- Microsoft 365 (work/school): the same in outlook.office.com, if your organisation allows publishing

The links are kept in `~/.config/omarchy/neger7lost-island-calendars.json` (mode 600), only ever
sent to the calendar's own server over HTTPS, at most every 10 minutes, and never printed.
`bin/island-calendar` parses them itself (time zones, Windows zone names, RRULE / EXDATE /
moved occurrences); `tests/calendar_test.py` covers it.

## Sign in to Google and Outlook (to add events there)

Reading uses the iCal links above. Adding events uses OAuth, and you approve it yourself on Google's
or Microsoft's page: the island never sees your password. Each side needs a client ID you create once.

**Google**: console.cloud.google.com → create a project → *APIs & Services* → enable *Google Calendar
API* → *OAuth consent screen* (External; add your own email as a test user) → *Credentials* →
*Create credentials* → *OAuth client ID* → type **Desktop app**. Copy the client ID (and secret).

**Outlook / Microsoft 365**: entra.microsoft.com → *App registrations* → *New registration* →
*Accounts in any organizational directory and personal Microsoft accounts* → Redirect URI
**Public client (mobile & desktop)**, `http://localhost`. Under *API permissions* add the
delegated **Calendars.ReadWrite** and **User.Read** (and **offline_access**). Copy the application (client) ID.

Then save each client once (the secret is optional for Outlook):

    echo '{"client_id":"…","client_secret":"…"}' | bin/island-oauth setup google
    echo '{"client_id":"…","tenant":"common"}'   | bin/island-oauth setup outlook

On the Calendar page, *Add event* now shows **Connect Google** / **Connect Outlook**; approve in the
browser, then pick the account under **Add to**. `bin/island-oauth status` lists the connections
(never tokens), `bin/island-oauth logout <google|outlook>` forgets one. Tokens live in
`~/.config/omarchy/neger7lost-island-oauth.json` (mode 600) and are sent only to Google's or
Microsoft's own endpoints. An event added to Google or Outlook shows on the island after the next
calendar refresh (up to 10 minutes).

## Today: prayer times, weather, world clocks

`bin/island-today`: prayer times from api.aladhan.com once a day, for the location in
`~/.config/omarchy/prayer-location.json` (shared with the old Prayer Times plugin); the weather
from api.open-meteo.com every 30 minutes for that city; world clocks from `worldClocks`.
Turn either off with `"prayer": false` / `"weather": false`.

## The bar's middle

The island owns the center of the bar. Anything that lands in centerBegin / center / centerEnd is
moved out through the shell's own IPC (`bin/island-bar-guard`): widgets the island already shows
(clock, world clocks, weather, prayer times, Omarchy indicators, Omagen) into the tray drawer,
anything else to the start of the right section, and the island's slot back alone in the middle.
`"guardCenter": false` turns this off.

## Privacy indicators

`bin/island-privacy` (every 5 s, all local, read-only):
- **microphone**: PipeWire capture streams fed by a real microphone (visualizers that only
  record what your speakers play don't count)
- **camera**: PipeWire camera streams, and your processes holding `/dev/video*` open
- **screen**: portal screen sharing, and screen recorders (gpu-screen-recorder, wf-recorder, OBS…)
- **location**: active GeoClue clients, when GeoClue is installed (on a system without it, apps
  can't ask the desktop for your location, so there is nothing to show)

`"privacy": false` turns it off.

## This laptop

The Servers page always includes this laptop (the same probe, run locally, no SSH) after your
servers. Its CPU never raises an alert (laptops spike all the time); memory and disk do.
`"watchLaptop": false` hides it.

## Settings

`~/.config/omarchy/neger7lost-island.json`, applied live:

| Key | Default | |
|---|---|---|
| `sound` / `soundOnDone` / `volume` | `true` / `true` / `0.8` | Chimes (synthesized, `tools/make-sounds.py`) |
| `autoOpen` | `true` | Open on an alert (otherwise it only glows) |
| `peekOnDone` | `true` | Banner when an agent finishes |
| `peekOnTrackChange` | `true` | Banner with the artwork when the track changes |
| `headset` / `headsetLowBattery` | `true` / `15` | Bluetooth headset bubble, and the % that warns |
| `prayer` / `prayerAlert` | `true` / `true` | Prayer times, and the chime at each prayer |
| `weather` | `true` | Weather on Home and at the top of the open island |
| `remindMinutes` | `5` | Calendar reminder lead time |
| `worldClocks` | your Elsewhen cities | `[{"name": "Dubai", "zone": "Asia/Dubai"}]` |
| `guardCenter` | `true` | Keep the bar's middle for the island |
| `privacy` | `true` | Camera / mic / screen / location indicators |
| `watchLaptop` | `true` | This laptop on the Servers page |
| `clockFormat` | `"ddd  h:mm AP"` | Qt date format |
| `compactWidth` | `210` | Width of the closed island and of its bar slot |
| `color` | `"#000000"` | Or `"theme"` for the theme's background |
| `hideOnFullscreen` | `true` | Alerts still show |
| `collapseDelay` | `1200` | ms after the pointer leaves |
| `agents` | `{}` | e.g. `{"opencode": false}` to hide one |
| `vps` | `[]` | `[{"name", "host", "port", "identity"}]` |
| `vpsInterval` | `20` | seconds |
| `thresholds` | `{"cpu":90,"memory":90,"disk":90}` | alert above these (%) |
| `screen` | `""` | monitor name; empty follows focus |

## Mouse, keys, IPC

Click opens (on an agent that needs you: the Agents page); a click anywhere outside, or on the
time at its top, closes it · right-click: Servers · middle-click:
play/pause · scroll on the closed island: player volume · scroll over the tabs: switch tab · `Esc`
closes. Click a session or tile to jump to its window.

```sh
omarchy-shell island toggle | open home|ai|media|timer|calendar|prayer|weather|servers | close | dismiss | go
omarchy-shell island allow | always | deny          # answer the permission card
omarchy-shell island pick 2                         # answer a one-question card with option 2
omarchy-shell island timer 300 | stopwatch | stopTimer
omarchy-shell island test permission|input|done|error|server|bt|question|event    # preview, with sound
```

Suggested keybindings, in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + I", "Island", "omarchy-shell -q island toggle")
o.bind("SUPER + ALT + Y", "Island: allow", "omarchy-shell -q island allow")
o.bind("SUPER + ALT + N", "Island: deny", "omarchy-shell -q island deny")
```

## Bar

The `neger7lost.island` bar widget is an empty slot as wide as the closed island, so the island
covers nothing. It replaces `omarchy.clock` in the bar's center; to undo:

```sh
omarchy bar put omarchy.clock --section center
```

## Development

`tests/run.sh` runs the model tests (node), the hook (including a full answer round trip) and the
SSH-target checks. The island is a `keepLoaded` panel: QML edits only take effect after
`omarchy restart shell` (plugin reloads keep the running copy). JSON (strings, settings) reloads
live.

Ideas borrowed (and rewritten) from ofa14-prog's Dynamic Island: answering permissions from the
island by racing the agent's own prompt, bubbles, the timer, Claude's spinner.
