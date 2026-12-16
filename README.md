# Sahara

**A hand-warmer for your MacBook.** On cold winter days, aluminium gets icy. Sahara
puts a closed-loop load on your CPU and GPU to warm the whole case up — and watches the
temperatures the whole time so it never overheats your Mac.

<img src="docs/assets/image.png" alt="Pixel-art campfire glowing in the dark" width="100%">

## Install

Sahara runs on macOS 13 or later, on Apple Silicon and Intel.

**Install script** (prebuilt universal binary, no Xcode needed):

```sh
curl -fsSL https://raw.githubusercontent.com/kanavgoyal898/Sahara/main/scripts/install.sh | sh
```

The script downloads the latest release, verifies its SHA-256 checksum, and installs
`sahara` to `/usr/local/bin`, or to `~/.local/bin` if that isn't writable. Set
`SAHARA_VERSION=0.5.3` to pin a version or `SAHARA_INSTALL_DIR=...` to choose where it goes.

**Homebrew:**

```sh
brew tap kanavgoyal898/sahara https://github.com/kanavgoyal898/Sahara
brew trust --formula kanavgoyal898/sahara/sahara
brew install sahara
```

Homebrew 7 and later only load formulae from third-party taps after you trust
them; the `brew trust` line trusts just this one formula. Skip it on older
Homebrew versions, which don't have the command.

**From source** (needs Swift 6 / Xcode 16 or newer):

```sh
git clone https://github.com/kanavgoyal898/Sahara.git
cd Sahara
make install                 # installs to /usr/local/bin; use PREFIX="$HOME/.local" for a user install
```

To update, run `sahara update`. It upgrades a Homebrew install with `brew upgrade sahara`,
and replaces a copy from the install script or `make install` in place, after checking the
download against its published SHA-256 checksum. `sahara update --check` only reports
whether a newer release is out. A source checkout updates with `git pull && make install`.

To uninstall, run `brew uninstall sahara`, `make uninstall`, or delete the `sahara` binary.

## Usage

```sh
sahara                         # setup menu, then the live dashboard
sahara start --preset toasty   # cozy (32 °C) · warm (34 °C) · toasty (36 °C)
sahara start --target 35 -d 1h # custom case temperature and duration (10s–2h)
sahara start --gentle          # low priority, two cores free, no GPU
sahara status                  # temperatures, thermal pressure, power, readiness
sahara status --sensors        # every raw temperature sensor
sahara schedule add --ready-by 9:00 --days weekdays   # warm before you sit down
sahara update                  # install the latest release
sahara start --no-interactive  # plain progress lines (automatic when piped)
```

```
╭─ Sahara ──────────────────────────────────────────────────── warm · running ─╮
│                                                                              │
│ CPU        71.4 °C                    Target   72.0 °C                       │
│ History    ▁▁▂▂▂▃▃▃▃▄▄▄▄▅▅▅▅▅▆▆▆▆▆▆▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇ │
│            last 65 s                                       60.2 °C – 71.4 °C │
│                                                                              │
│ Effort     ███████████████████████████████████░░░░░░░░░░░░░░░░░░░░░░░░░  58% │
│                                                                              │
│ Battery    33.1 °C                    Power    AC 100%                       │
│ Thermal    nominal                    Cores    9                             │
│ Time left  24:10                      Session  30:00                         │
│                                                                              │
╰──────────────────────────────────────────────────────────────────────────────╯
  ↑↓ target   1 cozy   2 warm   3 toasty   p pause   q quit
```


### How it warms

Heat comes from the chip near the hinge, and it takes time to spread through the
aluminium. Sahara steers by the battery temperature, which sits under the palm
rests, so it warms the whole case rather than just the hinge. It runs every core
and the GPU, keeps raising the chip's heat while the case is below target, and
eases off once the fans pass 45% of their range, because faster fans blow the heat
out of the vents instead of into the case. From a 23 °C case on an M3 Pro, it gains
about 6–7 °C in the first 15 minutes, so the cozy target takes about 20–25 minutes;
the case warms more slowly as it gets closer.

| Preset | Case temperature |
|--------|------------------|
| `cozy` (default) | 32 °C |
| `warm` | 34 °C |
| `toasty` | 36 °C |

`--target` sets a custom case temperature from 30 to 37 °C. Sessions last 45
minutes unless you choose otherwise. On Macs without a battery temperature sensor
(desktop Macs), Sahara steers by the CPU instead, with matching presets.

Running `sahara` with no options in a terminal opens a short menu to pick warmth
and duration. Passing any of `--preset`, `--target` or `--duration` skips it.

The dashboard fits whatever terminal it's in and redraws the moment you resize it.
A taller window gets a taller temperature graph, and a short one drops spacing
and secondary rows first, so the key hints are always visible. On wide terminals
the box grows to 120 columns and is centred beyond that; below 44 columns it
switches to a compact view.

While a session runs, the dashboard responds to these keys:

| Key | Action |
|-----|--------|
| `↑` / `↓` (or `+` / `-`) | Raise or lower the target by 1 °C, within the safe range |
| `1` `2` `3` | Switch to cozy, warm or toasty |
| `p` or space | Pause or resume heating (the session timer keeps running) |
| `q`, Esc or Ctrl-C | Stop. Sahara winds the load down and prints a summary |

Press Ctrl-C a second time to exit immediately.

### Scheduled warm-ups

Have the Mac warm when you sit down, instead of waiting half an hour:

```sh
sahara schedule add 8:30                            # every day at 8:30
sahara schedule add --ready-by 9:00 --days weekdays # starts at 8:30, warm by 9:00
sahara schedule add 7pm --days mon,wed,fri --preset warm --duration 1h
sahara schedule list
sahara schedule remove 8:30                         # or --all
```

`--ready-by` starts early by how long warming takes, 30 minutes, so its `--duration`
can't be shorter than that. Days can be `daily` (the default), `weekdays`, `weekends`, or a
list such as `mon,wed,fri`. Adding the same time and days again replaces that
schedule. `schedule remove` takes the start time, which `schedule list` shows.

Each schedule is a per-user launchd job in `~/Library/LaunchAgents`, so it needs
no admin rights and survives restarts. It runs a normal unattended session, logged
to `~/Library/Logs/Sahara/`, with every safety check in place: on battery or in
Low Power Mode it simply doesn't start. Only one Sahara session heats at a time,
so a scheduled warm-up never stacks on one you started by hand.

launchd runs jobs only while the Mac is awake. A warm-up missed during sleep is
skipped, not run late: it has to start within 10 minutes of its time. `schedule add` prints an optional
`sudo pmset repeat wakeorpoweron ...` command that wakes the Mac a minute before.
macOS keeps a single repeating wake time, so that replaces any you set before.
Once a session starts, the Mac stays awake until it ends, unless you close the lid
or put it to sleep yourself.

Schedule from an installed `sahara` (Homebrew or the install script). A schedule
made from a development build stops working when that build is cleaned, and
`schedule list` warns about it.

| Exit code | Meaning                                    |
|-----------|--------------------------------------------|
| `0`       | Finished, you stopped it, or a scheduled warm-up was skipped for being late |
| `1`       | A schedule couldn't be saved or found, or an update failed |
| `2`       | Refused to start (a safety check failed, or another session is running) |
| `3`       | Stopped mid-session by a safety check      |
| `64`      | Invalid arguments                          |

## Safety

Several independent safety layers sit between Sahara and your hardware. Any one of
them can stop the heating.

| Layer | Behaviour |
|-------|-----------|
| **Closed-loop control** | A PI controller steers the *hottest* CPU die sensor toward the target. It backs off as it nears the target and stops heating entirely 3 °C above it. Ramp-up is capped at 10 %/s. When warming the case, effort also falls to zero as the case goes from its target to 1 °C above it. |
| **Fan cap** | When warming the case, a slow governor caps effort to hold the fans near 45% of their range, so heat stays in the case instead of going out the vents. It eases effort down gradually, never below 25%, rather than cutting it outright. |
| **Target ceiling** | CPU targets are clamped to 40–85 °C; Apple Silicon is designed to run up to about 100 °C. Case targets are clamped to 30–37 °C, below the 40 °C battery stop, and the CPU aim that warms the case stays within 55–82 °C, below the CPU ceiling. |
| **Emergency stop** | Stops if any chip die sensor (CPU or GPU) reaches 95 °C or the battery reaches 40 °C. |
| **macOS thermal pressure** | Stops at `serious`/`critical`; caps effort at 30 % under `fair`. |
| **Sensor fail-safe** | Without CPU readings (for example on Intel Macs), effort is capped at 40 % and macOS thermal pressure guides it. Stops after 3 consecutive sensor failures. When warming the case, a missing battery reading counts as one. |
| **Power** | Refuses on battery unless `--allow-battery` is set, and stops below 30 % charge. Refuses in Low Power Mode unless `--allow-low-power` is set. |
| **Time limit** | Defaults to 45 minutes; the maximum is 2 hours. Time the Mac spends asleep counts. |
| **One session at a time** | A per-user lock stops a second session, such as a scheduled warm-up, from starting while one is running. |
| **Watchdog** | Worker threads stop on their own if the control loop goes quiet for 3 s, so a hang can never leave your CPU pinned. If the loop recovers, for example after Ctrl-Z and `fg`, they start again from zero. |
| **GPU** | Heats with matrix multiplication, the GPU's most power-hungry work, in batches of at most ~8 ms so the screen keeps drawing, with the same 3 s watchdog as the CPU. The GPU takes the first 40% of the effort range and the CPU the rest, so the GPU keeps running flat out while the CPU eases off. A GPU error stops it for the session; the CPU then takes the whole effort range, and Sahara says so. `--gentle` leaves it out. |
| **Stays usable** | Workers run at user-initiated priority, below the interface's own threads. Every core is used by default. `--gentle` drops to low priority, leaves two cores free and skips the GPU. |

## How it works

Every second, Sahara runs one pass of this control loop:

```mermaid
flowchart LR
    S["Sensors<br/>IOHID die and battery temps,<br/>SMC fan speeds,<br/>macOS thermal state, power"]
    P{"Safety policy"}
    O["Case controller<br/>sets the CPU aim"]
    C["PI controller<br/>duty 0 to 1"]
    L["Load generator<br/>N threads: spin duty x 100 ms,<br/>sleep the rest"]
    X(["Stop: load to zero,<br/>workers joined"])

    S --> P
    P -- "proceed (with cap)" --> O
    O -- "CPU aim" --> C
    P -- abort --> X
    C --> L
    L -. "heat" .-> S
```

The case controller raises the CPU aim while the battery is below target, lowers it
(three times faster) once it's above, and stops raising it once the fans pass 45% of
their range, since faster fans carry the heat out of the vents. A separate, slow fan
governor caps effort to hold the fans near 45%: fans take a couple of minutes to respond,
so it eases off gradually instead of cutting effort outright. On Macs without a battery sensor the
CPU aim is simply the target.

The safety checks run in this order on every tick, and the first one that fails
stops the session:

```mermaid
flowchart TD
    A[Tick] --> B{"Low Power Mode on<br/>and not allowed?"}
    B -- yes --> Z([Abort])
    B -- no --> C{"On battery and not allowed,<br/>or charge below 30%?"}
    C -- yes --> Z
    C -- no --> D{"Thermal pressure<br/>serious or critical?"}
    D -- yes --> Z
    D -- no --> E{"CPU at or above 95 °C,<br/>or battery at or above 40 °C?"}
    E -- yes --> Z
    E -- no --> F{"3 sensor failures in a row<br/>(no battery reading counts<br/>when warming the case)?"}
    F -- yes --> Z
    F -- no --> G["Proceed: cap 100%,<br/>40% with no CPU sensor,<br/>30% under fair pressure"]
```

* **`SaharaCore`** holds all of the logic behind small protocols (`TemperatureSource`,
  `SystemStateProvider`, `PowerProvider`, `LoadSink`, `SessionClock`), so it can be
  tested with mocks.
* **`CIOHID`** is a tiny C shim over the IOHID event system. It reads Apple Silicon
  die and battery sensors **without `sudo`**.
* **`SaharaCLI`** builds the `sahara` executable on
  [swift-argument-parser](https://github.com/apple/swift-argument-parser).

> **Note:** reading temperatures relies on private IOKit symbols, which is the same
> approach used by popular menu-bar monitors. If a future macOS removes them, Sahara
> falls back to thermal-pressure-only mode with reduced effort.

## Project layout

```
Sources/
  CIOHID/            C shim over the private IOHID temperature API
  CSMC/              C shim that reads fan speeds from the SMC
  SaharaCore/        All logic, one public type per file
    Configuration/   Heat modes and presets
    Control/         PI heat controller
    Load/            CPU load generator and its protocol
    Safety/          Safety policy, limits, readings and decisions
    Schedule/        Warm-up schedules as launchd jobs
    Sensors/         Temperature, thermal-state and power providers
    Session/         Control loop, clock, configuration, results, session lock
  SaharaCLI/         The `sahara` executable
    Commands/        `start`, `status` and `schedule`
    Extensions/      ArgumentParser conformances
    Interactive/     Dashboard, key input, menus and setup wizard
    Output/          Terminal, live status line, formatting
    Support/         Signal handling and locating the executable
Tests/
  SaharaCoreTests/   Mirrors SaharaCore, plus TestDoubles/
  SaharaCLITests/    Key parsing, commands, sparkline, formatting
docs/assets/         Images used in the docs
Formula/             Homebrew formula (generated on release)
scripts/             Install, release-notes and formula scripts
```

## Development

```sh
swift build
swift test
swift run sahara status
make format                  # format sources
make lint                    # check formatting
make universal               # universal binary in dist/sahara
```

### Releasing

1. Move the **Unreleased** notes in `CHANGELOG.md` under a new version heading, and
   bump `version` in `Sources/SaharaCLI/Sahara.swift` to match.
2. Open a pull request with those changes (`main` only accepts pull requests that
   pass CI), squash-merge it, then tag the merge commit and push the tag:
   `git tag -a v0.5.3 -m "Sahara 0.5.3" && git push origin v0.5.3`.
3. The [release workflow](.github/workflows/release.yml) tests, builds and signs a
   universal binary, publishes the GitHub release with its checksum, and commits the
   updated Homebrew formula to `main` using the `FORMULA_DEPLOY_KEY` deploy key, the
   one exemption from the pull-request rule.

See [CONTRIBUTING.md](CONTRIBUTING.md) for conventions. CI lints, builds with
warnings as errors, and runs the tests on every push and pull request.

## License

[MIT](LICENSE)
