# Contributing to Sahara

Thanks for helping keep MacBooks warm, safely.

## Getting started

```sh
git clone https://github.com/kanavgoyal898/Sahara.git
cd Sahara
swift build
swift test
```

You need macOS 13 or later and Swift 6 (Xcode 16 or newer).

## Conventions

- **Layout.** Each file declares one primary type and is named after it, for
  example `SafetyPolicy.swift`. Extensions that add a protocol conformance go in
  `Type+Protocol.swift`. Tests mirror the `Sources/SaharaCore` folders, and test
  doubles live in `Tests/SaharaCoreTests/TestDoubles/`.
- **Naming.** Modules and types use `UpperCamelCase`; functions and properties use
  `lowerCamelCase`. The C module is prefixed with `C` (`CIOHID`).
- **Architecture.** Logic belongs in `SaharaCore` behind protocols so it can be
  tested without real sensors or real CPU load. `SaharaCLI` handles parsing and
  output only.
- **Formatting.** Run `swift format format -i -r Sources Tests Package.swift`
  before committing. CI runs `swift format lint --strict`.
- **Safety first.** Any change that affects how much heat Sahara generates needs
  tests for its limits. Never raise `SafetyLimits.targetCeiling` or the emergency
  thresholds without discussion.

## Commits and pull requests

- Use [Conventional Commits](https://www.conventionalcommits.org/), for example
  `feat(safety): ...` or `fix(control): ...`.
- Keep each commit buildable, with passing tests.
- Update `CHANGELOG.md` under **Unreleased** for user-visible changes.
- CI must be green before merging.
