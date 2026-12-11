# LaunchdLens

launchd never tells you when a scheduled job fails. A LaunchAgent can exit with
status 127 every night for weeks and nothing will say a word. LaunchdLens is a free,
read-mostly monitor for **your** LaunchAgents (`~/Library/LaunchAgents`): a CLI and a
menu bar app that answer one question — *which of my scheduled jobs are failing, and why?*

It is not a plist editor. It never modifies your jobs.

## ☁️ LaunchdLens Cloud — cloud monitoring (waitlist open)

LaunchdLens only watches your Mac while it's awake. LaunchdLens Cloud is the hosted version: your scheduled jobs ping the cloud when they finish, and if a ping goes missing, you get notified (LINE / Email) — so a silently failed backup, report, or cert renewal doesn't go unnoticed. Free tier includes 5 monitors.

👉 Learn more: https://muse.ai/s/launchdlens-cloud-xoxt6xruxqqnihu/7VVeyxItYrOu4hx_j3aKXXTzN5Rj_2dGfuu0rxMq2qQ
📋 Join the waitlist: https://docs.google.com/forms/d/e/1FAIpQLSfsvwX4P35amHk4P6CworfatGJ6uz9lX63o0f0lgJOQwcfVgQ/viewform

## Install

With [Homebrew](https://brew.sh):

```sh
brew tap kymistudio/tap
brew trust kymistudio/tap
brew install --cask kymistudio/tap/launchdlens
```

Homebrew asks you to trust third-party taps once; `brew trust` does that.

Or download `LaunchdLens-<version>.dmg` from the
[latest release](https://github.com/kymistudio/launchdlens/releases/latest), open it and drag
LaunchdLens to Applications.

LaunchdLens is signed with a Developer ID and notarized by Apple, so it opens without
Gatekeeper warnings. The download contains the menu bar app; for the `launchdlens` CLI,
see [Build from source](#build-from-source).

Requires macOS 14 Sonoma or later on Apple Silicon.

## CLI

```
$ launchdlens
   LABEL               SCHEDULE          RUNS  EXIT  HINT
✗  com.example.backup  daily 04:00       4     127   command not found
✓  com.example.sync    every 3600s       812   0
○  com.example.report  weekly Sat 03:00  -     -     not loaded

2 vendor jobs hidden (use --all to show)
```

| Command | What it does |
|---|---|
| `launchdlens` | table of your jobs: status, schedule, runs, last exit code, short hint |
| `launchdlens --failed` | only failing jobs; **exit status 1 if any fail**, 0 otherwise (scriptable); failing vendor jobs do not affect the exit status unless `--all` is given; jobs marked **handled** in the menu bar app are excluded |
| `launchdlens show <label>` | full detail (including the **Next** and **Last run** lines), the fix hint, and the tail of the job's stderr/stdout logs |
| `--json` | machine-readable output for `list` and `show` |
| `--all` | include vendor jobs (programs inside an `.app` bundle or under `/Library/`) |
| `--version`, `--help` | print the version, or the usage text |

Exit status 2 means a usage error or an unknown label (for example `launchdlens show <label>`
with no such job).

Example hint for exit 127: *command not found — launchd's PATH is only
/usr/bin:/bin:/usr/sbin:/sbin; use absolute paths or set EnvironmentVariables.PATH*.

## Menu bar app

A `checklist` icon in the menu bar. When something fails it gets a red badge with the
count and VoiceOver reads "LaunchdLens: N failing jobs". The menu lists failing jobs
first. Each job has a submenu that starts with three read-only lines (**Next**, **Last run**,
**Command**; see below) and then offers **Open Log**, **Reveal plist in Finder**, **Copy
`launchctl print` command**, and **Run Now…** (asks for confirmation, then runs
`launchctl kickstart gui/<uid>/<label>`) and **Remove…** (asks for confirmation,
runs `launchctl bootout gui/<uid>/<label>` if the job is loaded, then moves the plist
to the Trash; the program, logs and history are untouched, and putting the plist back
from the Trash plus `launchctl bootstrap` undoes it). The footer has Refresh and a "Show vendor
jobs" toggle. The app polls every 60 seconds and sends a notification when a job newly
fails; if you deny notifications the app keeps working.

## Build from source

Requires macOS 14+ and the Xcode Command Line Tools (full Xcode is not needed).

```
swift build -c release        # CLI: .build/release/launchdlens
swift test
scripts/bundle.sh             # build/LaunchdLens.app (ad-hoc signed)
```

## How failure detection works

LaunchdLens reads `launchctl print gui/<uid>/<label>` for every plist and tracks each
job's run counter and last exit code. A *new failure* is a job whose run counter went
up and whose last run failed (non-zero exit or killed by a signal), or a job that is
already failing the first time LaunchdLens sees it. A notification fires once per new
failing run. If launchd's run counter resets (for example after a reboot) and the job is
still failing, that counts as a new failure and notifies again. Vendor jobs (updaters) never notify. launchd does
not expose the last-run time, so history timestamps are the poll times at which a new
run was noticed. State lives in `~/Library/Application Support/LaunchdLens/history.json`.

**Mark as Handled.** In the menu bar app, a failing job's submenu has "Mark as Handled": the red badge ignores it until that job runs again (a later failing run counts as new and notifies as usual; a success or a reboot clears it). Handled jobs stay in the list, greyed and shown as `failed (exit N) · handled`, with "Unmark Handled" to undo. The CLI follows these marks read-only: `~` in the table, `handled` in the HINT column, `"handled": true` in `--json`, and `--failed` skips them. Empty `{}` plists (placeholders left by updaters) are treated as vendor jobs.

**Job info lines.** The top of each job's submenu (and `launchdlens show`) tells you when the job
runs next, when it last ran and what it executes, e.g. `Next: tomorrow 04:00`,
`Last run: about 04:44 today · ok`, `Command: /bin/zsh -i ~/Projects/…/scripts/run_daily.sh`
(the `Command` line is menu-only; home is shown as `~` and long lines are shortened in the
middle). *Next* is computed from `StartCalendarInterval` (launchd's own rules: a missing key is a
wildcard, weekday 0 and 7 are Sunday, day and weekday match when either does); interval jobs show
`every 5 min` because launchd does not expose its timer, and other jobs show `kept alive`,
`at next login` or `not scheduled` (`not loaded` when launchd has not loaded the job). *Last run*
is the time LaunchdLens noticed the run (hence "about"), with `ok` or `exit N`; it reads
`not seen yet` until the app has observed a run, and it cannot see runs while the app is not
running.

## What it does not do

No plist editing, no system LaunchDaemons, no network access, no telemetry. LaunchdLens is not
read-only: the only actions that change anything are **Run Now…** and **Remove…**
(which moves the plist to the Trash, never deletes it), and only after you confirm.

## Privacy

Everything runs locally. LaunchdLens makes no network requests and sends no telemetry.
It reads your plists and `launchctl print` output. Its only stored state is the history
file at `~/Library/Application Support/LaunchdLens/history.json` (delete it to reset).

## Support
LaunchdLens is free. If it
helps you, you can pay what you want for the same signed build on
[Gumroad](https://kymistudio.gumroad.com). It covers the Apple Developer ID needed for signing and
notarization, and ongoing maintenance.

## License

MIT — see [LICENSE](LICENSE).
