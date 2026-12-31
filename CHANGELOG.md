# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.5.0] - 2026-12-31

### Added
- `--current-xcode` flag: excludes simulator runtimes newer than the simulator SDK of the selected
  Xcode (`xcode-select` or `DEVELOPER_DIR`). Useful on CI machines with several Xcode versions
  installed. The limit is applied before resolving `latest`. With `--pairs`, both the iPhone and
  the Apple Watch must satisfy their SDK limits. The command fails if the SDK version cannot be read.
- `--scheme` option: only returns simulators that `xcodebuild -showdestinations` lists for the
  given scheme, so the scheme's deployment target and supported platforms are respected. The filter
  is applied before resolving `latest`. With `--pairs`, the iPhone must be a destination of the scheme.
- `--project` and `--workspace` options to locate the scheme. They require `--scheme` and are
  mutually exclusive.

### Changed
- `-m latest` now selects the newest major *and* minor version and ignores any `-s` value.
  Previously it selected all minor versions of the newest major version unless `-s latest` was given.
- `--boot-state` now also applies to `--list-all` output, not only to the first match.
- Unavailable simulators (`isAvailable == false`) are no longer included in `--list-all` output.
- Shorter help texts for `--major-os-version` and `--sub-os-version`.

### Fixed
- Runtimes are now sorted numerically by version instead of alphabetically, so e.g. iOS 17 is
  preferred over iOS 9.

[0.5.0]: https://github.com/a7ex/FindSimulator/compare/0.4...0.5.0

