# Chromatogram extractor reads disposed spectra queue after cancel

## Branch Information
- **Branch**: `Skyline/work/20261221_spectra_extract_after_dispose`
- **Base**: `master`
- **Created**: 2026-12-21
- **Status**: In Progress
- **Module**: `skyline`
- **PR**: [#5174](https://github.com/ProteoWizard/pwiz/pull/5174)
- **Exception Fingerprint**: `f917939aeb156ca3`
- **Exception ID**: 76388

## Objective

Fix `ObjectDisposedException` in `SpectraChromDataProvider.Spectra.NextSpectrum()`
(26.1.0.266, exception 76388). Cherry-pick to `Skyline/skyline_26_1`.

## Root cause

`SetRequestOrder` starts `ExtractChromatograms()` on a "Chromatogram extractor"
thread. `Dispose()` sets `_isDisposing`, takes `_disposeLock`, disposes `_spectra`
(and its `MemoryBlockingCollection`) and nulls `_collectors`. `_disposeLock` keeps
Dispose from running during extraction, but nothing keeps extraction from starting
after Dispose. A late extractor thread then takes the lock and calls
`_spectra.NextSpectrum()` -> `Take()` on the disposed collection. The `_isDisposing`
check sits inside the loop, after `NextSpectrum()`. The catch in `SetRequestOrder`
rethrows because `_collectors == null`, which only Dispose sets, confirming the order.

## Tasks

- [x] Return early from `ExtractChromatograms()` when `_isDisposing`, inside `_disposeLock`
- [x] Build; CodeInspection; tcinspect; TestRetentionTimeFilter
- [x] /code-review medium (no findings)
- [x] Create PR with `Cherry pick to release` label

## Progress Log

### 2026-12-21 - Session Start

Added the guard. No reproducing test: forcing the extractor thread to start after
Dispose would need a test-only delay hook.
