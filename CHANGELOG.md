# Changelog

All notable changes to this project are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.5.4] - 2026-12-17

### Fixed
- A session that warms the case now stops after three readings in a row without a
  battery temperature. Before, it kept heating without its 40 °C battery stop.
- Heating is cut when the case is already above its target: effort falls to zero
  between the target and 1 °C above it. Before, Sahara kept the CPU at 55 °C or
  more however warm the case was.
- A schedule is no longer lost when launchd refuses its replacement, for example
  over SSH with nobody logged in. The old schedule is put back instead.
- Replacing a schedule while its warm-up is running works. Before, launchd refused
  the new one because the old one was still shutting down.
- Memory no longer grows while the GPU heats. It grew by about 2 MB every second
  on an M3 Pro, which adds up to gigabytes over a full session.
- The Mac no longer goes to sleep from inactivity during a session, which cut
  unattended warm-ups short. Time spent asleep with the lid closed now counts
  toward the session, so it can't resume hours later.
- A scheduled warm-up missed while the Mac slept is skipped instead of running
  whenever the Mac next wakes.
- A setup menu left open no longer blocks scheduled warm-ups.
- After a GPU error the CPU takes over the GPU's share of the effort. Before, the
  first 40% of effort produced no heat.
- Heating picks up again after Ctrl-Z and `fg`. Before, the session went on without
  heating. Ctrl-Z is off in the dashboard, where it left the terminal unusable.
- One failed sensor read at startup no longer makes a MacBook steer by the CPU for
  the whole session.
- On Macs without a battery sensor, `sahara schedule add` refuses `--target`, which
  would fail every time it ran, and shows the targets and lead time they really use.
- `sahara schedule add` refuses a `--ready-by` warm-up whose `--duration` would end
  before that time.
- A schedule added through a relative `PATH` entry such as `.` now saves a full path.
- The README's user install command works in zsh: `make install PREFIX="$HOME/.local"`.

### Changed
- `sahara schedule remove` only removes warm-ups that start at the given time.
  Before, `remove 9:00` could delete one that starts at 8:30. It now names that
  one and shows the command that removes it.

## [0.5.3] - 2026-12-10

### Added
- `sahara update` installs the latest release: with `brew upgrade sahara` for a
  Homebrew install, or by replacing a standalone binary in place once the
  download matches its published checksum and reports the new version.
  `--check` only reports whether one is out.

### Changed
- The GPU heats with matrix multiplication (Metal Performance Shaders) of
  single-precision random matrices instead of a multiply-add shader, with two
  batches queued so it never waits. On an M3 Pro the GPU drew about 25 W against
  13.3 W. Matrix size adapts so a batch stays under about 8 ms.
- The GPU fills the first 40% of the effort range and the CPU the rest, instead
  of both following one effort level. Duty-cycled, the GPU clocks down to about
  2 W, so it now runs flat out while the CPU takes the ups and downs.

## [0.5.2] - 2026-12-09

### Fixed
- Effort no longer swings between 0% and 100% every couple of minutes once the
  fans pass 45%. A slow fan governor now caps effort to hold the fans near 45%,
  and the case controller only stops raising its CPU aim instead of lowering it.
  Fans take about two minutes to respond, and moving the aim for them made the
  controller overshoot in both directions.

## [0.5.1] - 2026-12-08

### Changed
- The case controller eases off once the fans pass 45% of their range again,
  instead of 90%. In matched 15-minute runs from a 22.5 °C case, 45% warmed the
  case to 31.9 °C against 29.7 °C, even though it spent some time eased off.

### Removed
- `--quiet`, which only selected the 45% threshold that is now the default.

## [0.5.0] - 2026-12-07

### Added
- GPU heating with Metal: short compute batches driven by the same effort level
  and watchdog as the CPU. Always on, except with `--gentle`. `sahara status`
  shows whether the GPU can be used.
- `--gentle`: low priority, two cores left free and no GPU, for when the Mac is busy.

### Changed
- Warms much faster. Worker threads run at user-initiated priority instead of
  utility (about 28% more work in a benchmark). In chassis mode the CPU aim starts
  at 75 °C (was 65) and may reach 82 °C (was 80), and the fans may reach 90% of
  their range (was 25%) before Sahara eases off, so the fans get louder. `--quiet`
  eases off at 45% instead.
- GPU die sensors now count toward the hottest-die reading, so the 95 °C emergency
  stop covers the GPU too.
- Heavier load per core: workers now run 16 independent vector arithmetic chains
  instead of one dependent scalar chain, which left most of each core idle. In a
  60-second benchmark on an M3 Pro this did about 34 times the arithmetic and
  heated the chip about 1.5 times faster at the same effort. Effort control, the
  watchdog and every safety check are unchanged.

### Removed
- The choice between chassis and cpu modes. Sahara always warms the whole case,
  steering by battery temperature, and picks CPU steering by itself on Macs
  without a battery sensor. Presets and `--target` are case temperatures; the
  setup menu, dashboard, help and `status` no longer mention modes, and
  "chassis" now reads "case". The `--mode`/`-m` option is gone from `start` and
  `schedule add`. Scheduled warm-ups saved by 0.4.0 (which passed `--mode`) are
  rewritten automatically the next time `sahara start` or `sahara schedule` runs.
- `--no-gpu` and `--cores`. Sahara always heats with every core and the GPU; `--gentle` is the
  one way to go easy on a busy Mac (low priority, two cores free, no GPU).

## [0.4.0] - 2026-12-06

### Added
- `sahara schedule add|list|remove`: scheduled warm-ups as per-user launchd jobs,
  with `--ready-by` (starts early by the mode's warm-up time), `--days`
  (daily, weekdays, weekends or a day list), logs in `~/Library/Logs/Sahara/`, and
  an optional `pmset` command to wake the Mac first. No admin rights needed.
- Only one session heats at a time: `start` refuses (exit code 2) while another
  Sahara session is running.

### Changed
- The dashboard responds to the terminal's size: it redraws the moment the window
  is resized, grows to 120 columns (centred on wider terminals), gives spare rows
  to a taller history graph (up to 8 rows), and in short windows drops spacing and
  secondary rows first instead of cutting off the bottom, so the key hints always
  show.

## [0.3.0] - 2026-12-06

### Added
- Chassis mode, now the default: steers by battery temperature (under the palm
  rests) instead of the CPU, through a slow outer loop that sets the CPU's aim and
  eases off when the fans speed up so heat stays in the case. Chassis presets are
  32/34/36 °C, clamped to 30–37 °C, with a 45-minute default session. It uses every core by default
  (detected at run time) so it puts out enough heat to warm the case.
- `--mode chassis|cpu`, and a mode question in the setup menu.
- Fan speeds read from the SMC without root, shown in the dashboard and `sahara status`.
- The session summary reports the chassis temperature change in chassis mode.

### Changed
- Redesigned the live dashboard: a bordered box that fits the terminal (44–80
  columns), full-width history graph and effort gauge, an aligned two-column
  layout, and the session state in the title bar. Narrow terminals get a compact
  view, and resizing redraws cleanly.

### Fixed
- README: Homebrew 7+ needs `brew trust --formula kanavgoyal898/sahara/sahara`
  before installing from the tap.

## [0.2.0] - 2026-12-05

### Added
- Live full-screen dashboard with a temperature sparkline, effort gauge, battery,
  thermal state and time left.
- Keyboard controls while running: adjust target, switch preset, pause/resume, quit.
- Setup menu when `sahara` is run with no options in a terminal.
- `--no-interactive` for plain output; used automatically when not on a terminal.
- `SessionControl` in SaharaCore for live target, pause and stop changes.
- `swift-format` configuration, `.editorconfig`, a CI lint step and `CONTRIBUTING.md`.
- Prebuilt universal binaries on GitHub Releases, a one-line install script, a
  Homebrew formula updated on every release, and `make install`.

### Changed
- Removed all emojis from CLI output and documentation; warnings and errors are
  now prefixed with `warning:` and `error:`.
- README architecture and safety diagrams are now Mermaid.
- Restructured sources to one type per file, with tests mirroring the source tree.
  The executable target is now `SaharaCLI`; the binary is still `sahara`.

## [0.1.0] - 2026-12-05

### Added
- `sahara start` with `cozy` / `warm` / `toasty` presets, custom targets (40–85 °C),
  durations (10 s–2 h), configurable worker count, and a live status line.
- `sahara status` showing CPU and battery temperatures, thermal pressure, power,
  readiness and raw sensors.
- Apple Silicon temperature reading via IOHID without root.
- Layered safety: PI control toward target, emergency stops (CPU 95 °C, battery 40 °C,
  serious/critical thermal pressure), sensor fail-safe, battery and Low Power Mode
  guards, time limits, and a load watchdog.
- GitHub Actions CI on macOS.

[Unreleased]: https://github.com/kanavgoyal898/Sahara/compare/v0.5.4...HEAD
[0.5.4]: https://github.com/kanavgoyal898/Sahara/compare/v0.5.3...v0.5.4
[0.5.3]: https://github.com/kanavgoyal898/Sahara/compare/v0.5.2...v0.5.3
[0.5.2]: https://github.com/kanavgoyal898/Sahara/compare/v0.5.1...v0.5.2
[0.5.1]: https://github.com/kanavgoyal898/Sahara/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/kanavgoyal898/Sahara/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/kanavgoyal898/Sahara/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/kanavgoyal898/Sahara/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/kanavgoyal898/Sahara/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/kanavgoyal898/Sahara/releases/tag/v0.1.0
