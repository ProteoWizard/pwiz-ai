# TODO-20260504_im_error.md

## Branch Information
- **Branch**: `Skyline/work/20261006_im_error_net10` (was `Skyline/work/20260504_im_error`)
- **Base**: `master` (the .NET 10 port branch `Skyline/work/20260612_net8_port` merged into
  master and is defunct; master merged in and PR retargeted 2026-10-12)
- **Created**: 2026-05-04
- **Module**: `skyline`
- **Status**: PR #4787 open against master. Brendan's peak-size feedback implemented
  2026-12-08 (`d9de30af2e`, ChromPeak 56 bytes, per-point arrays dropped). Open: IMSFiltering
  tutorial screenshots (uncommitted), TeamCity, human re-review; repopulate is a follow-up PR
- **GitHub Issue**: [#4183](https://github.com/ProteoWizard/pwiz/issues/4183)
- **Source Issue**: [skyline.ms #774](https://skyline.ms/home/issues/issues-details.view?issueId=774)
- **PR**: [#4787](https://github.com/ProteoWizard/pwiz/pull/4787) (opened 2026-10-06 with base
  `Skyline/work/20260612_net8_port`; retargeted to `master` 2026-10-12). Supersedes
  [#4301](https://github.com/ProteoWizard/pwiz/pull/4301) (base master, closed 2026-10-06; its
  review history stays there)
- **HEAD (current)**: `753378df26` (origin/master merged in 2026-10-12; build green)
- **HEAD (old branch, #4301)**: `03185408f4` (master merge 2026-10-01, on top of `7e3163eecb`)
- **HEAD (historical, 2026-06-13)**: `35447af24` (2nd master sync, 0 behind origin/master as of 2026-06-13). Commits
  since 1st merge: `3754a390b` (apex-of-valid + scale source + decode guard), `07f4ea1ef`
  (Full Scan CCS-error target + golden refresh), `35447af24` (merge origin/master, 9 commits,
  no conflicts). Post-merge green: apex-of-valid + v19-compat unit tests, FullScanGraphTest,
  IonMobilityTest. Full fr suite running separately (developer) to surface other stale goldens.
- **Tip commits (2026-06-30..07-01), tail after the master syncs above → HEAD `001dae78b`:**
  `fbc1b2659` (tutorial screenshot seam), `21f719dba` (observed IM/CCS % error → 2 decimals:
  `Formats.PercentError` + `ObservedValueFormatter` extracted for unit-testing),
  `516d8b133` (merged the observed-IM tooltip into the existing IM-filtering shot, no figure
  renumbering; header reworded then reverted), `001dae78b` (tooltip IM row uses axis-style label
  "Drift Time (ms)" via `IonMobilityUnitsL10NString`; dynamic mobilogram-width floor
  `EffectiveColumnFraction` so the "Intensity" X-axis title isn't clipped). All green:
  build + CodeInspection + FullScanGraphTest + ChromPeakTest. "inspect" + `/pw-self-review`
  running as of 2026-07-01.

## Objective

Add a precision/error sense to ion mobility filtering during chromatogram extraction,
parallel to the existing mass-error machinery on the m/z dimension.

Per JohnF (skyline.ms #774): the intensity center of gravity of IM values across the IM
extraction band, compared against the target IM, surfaced to the user. Originally framed
as **% error in IM/CCS**; see design pivot below.

## Review feedback from Nick (2026-07-14) — DONE (commits `30ca73b5c`, `3c1f83626`, pushed 2026-07-24)
Nick + his Claude flagged the core observed-IM accumulation on PR #4301. Resolved:
- **Accumulation**: dropped `IonMobilityIntensityBins` / `CogIonMobility` (rank-index COG) and the
  whole in-extraction idotp guard; observed IM is now a running intensity-weighted mean of raw IM
  values in native units, like `MeanMassError` (John's requested IM center of gravity, done right).
  Averaging IM is exact for the linear converters (1/K0, drift time via Mason-Schamp) and negligible
  for TWIMS over a narrow peak (Jensen ~0.01%); observed CCS derived per-peak where charge is available.
- **Per-channel**: `SpectrumFilterPair` records each channel's own faithful observed IM; the isotope
  plumbing (`SetExpectedIsotopeProportions`) is gone.
- **Interference**: NOT re-added in IM space. Rationale settled with Brian: the observed-IM error is
  measured only within the IM filter window, so interference bias is bounded by ~half the window
  (clipping only ever shows up as a large near-ceiling error, a conservative lower bound). Predicted-
  abundance weighting at the precursor level is the light-touch interference guard we keep.
- **Surfacing** (product call: users want the ion's IM/CCS, not per-isotope): observed IM/CCS/error is
  a derived aggregate on `PrecursorResult` (databinding layer — no model/cache/serialization change),
  MS1 isotopes abundance-weighted, with an offset-corrected MS2-fragment fallback for MS2-only data.
  Per-transition Document Grid columns removed (`TransitionResult`); the per-transition observed IM
  stored on `TransitionChromInfo` stays as the internal substrate.
- Verified green: build, IntensityAccumulator, FullScanGraph (goldens refreshed), ChromPeak,
  IonMobilityUnit, IonMobility (+ new precursor-aggregate assertion), caption/tooltip gates, CodeInspection.
- REMAINING: auto-generated report-column docs (`Reports-*.html`) regenerate (columns moved
  transition→precursor); reply to Nick summarizing the interference/windowing reasoning.

## Mobilopeak metrics (area/height/FWHM) — Tier 1 shipped, Tier 2 deferred
- Tier 1 (tooltip): `MobilogramPeakMetrics` (baseline-subtracted area/height, FWHM gated on >=3 bins
  above half-max) + observed-IM tooltip rows, computed from display-time `PlotY2D`. Committed
  (`be430dc78`, merged/pushed at `9135e8981`). Independent of the extraction histogram, so unaffected
  by Nick's refactor.
- Tier 2 (persisted per-peak columns pinned to observed IM): DEFERRED — depended on
  `IonMobilityIntensityBins`, which Nick's refactor removes. Revisit after the core is settled.

## Design pivot (2026-05-08, commit `d20822236`)

The model was inverted from storing **per-peak/per-time error percentages** to storing
**absolute observed IM (raw units) and observed CCS (sq Å)**, with the error percent
**derived at report time** in `TransitionResult`. Rationale:

- Storing the absolute observed value is more useful and future-proof (graphs, QC) than a
  pre-divided percentage, and lets the target change without recomputing the cache.
- **Per-scan reduction** = center-of-gravity over the **linear bin index** of the
  (IM → summed intensity) histogram, not a raw average of IM values. This avoids the
  non-linear-IM averaging trap (e.g. 1/K0), where averaging mobility values directly is
  not physically meaningful.
- **Per-peak reduction** = COG over the RT-index across the peak window.
- **Target CCS** comes from the active reader's IM→CCS converter applied to the target IM,
  not from a stored `CollisionalCrossSectionSqA`.

## Surfaced columns (Document Grid, `TransitionResult`)

- **Observed Ion Mobility** (raw units) — `ObservedIonMobility`
- **Observed CCS** (sq Å) — `ObservedCcs`
- **Ion Mobility Error Percent** — derived: `100 * (observed - target) / target`
- **CCS Error Percent** — derived likewise against converter-derived target CCS

Plus: **observed IM visualized in the Full Scan graph** (commit `a080538e7`).

**Important user-facing caveat**: `ObservedCcs` only populates when the source file exposes
the vendor IM→CCS conversion. Open formats (mzML, mz5) do not, so Observed CCS / CCS Error
will be blank for those — by design, asserted in the functional test.

## Scope

**In scope (done):**
- Data path: extraction → cache → ChromPeak / TransitionChromInfo → Document Grid columns
- Cache format bump v19 → v20 (per-time-point observed IM stored as scaled integers;
  `ChromPeak` struct 52 → 60 bytes); v19 caches still load (compat test)
- idotp quality guards on observed-IM extraction (isotope-envelope + tiered windowed)
- FAIMS gate (no spurious values when the filter is a single CV, not a scanned band)
- Tests across drift time, 1/K0, FAIMS CV

**Deferred (track separately):**
- Graph panes parallel to `MassErrorHistogramGraphPane`, `MassErrorPeptideGraphPane`,
  `MassErrorReplicateGraphPane` (i.e. `IonMobilityErrorHistogramGraphPane` etc.)
- AutoQC tracking utility (called out in PR description as motivation)

## Implementation status

### Phase 1 — Accumulation [DONE]
- [x] `IntensityAccumulator` reduces per-scan IM via COG over linear bin index
- [x] Wired from `SpectrumFilterPair`; gated on non-FAIMS and IM filter present

### Phase 2 — Per-spectrum delivery [DONE]
- [x] `ExtractedSpectrum` carries observed IM; `SpectrumFilterPair.FilterSpectrumList` populates

### Phase 3 — Persistence [DONE]
- [x] `ChromCollector` / `TimeIntensities` carry observed-IM lists; transforms preserve them
- [x] Cache v19 → v20; protobuf field 6 reused as `observedIonMobilities` (float)
- [x] `ChromData.Interpolate` rebuilds from `RawTimeIntensities` so observed IM survives
- [x] Per-peak observed IM/CCS on `ChromPeak`; per-peak COG-RT-index over the window
- [x] `TransitionChromInfo.ObservedIonMobility` / `ObservedCcs`; `Equivalent`/`EquivalentTolerant` extended
- [x] CCS computed at peak detection via the active reader's converter

### Phase 4 — Reporting [DONE]
- [x] `ObservedIonMobility`, `ObservedCcs`, `IonMobilityErrorPercent`, `CcsErrorPercent` columns
- [x] Captions + tooltips in resx/Designer (English; ja/zh-CHS handled by translators)
- [x] Observed IM visualized in Full Scan graph
- [x] Regenerated report column reference docs

### Phase 5 — Tests [DONE]
- [x] `IntensityAccumulatorTest` — COG weighted-mean reduction
- [x] `ChromPeakTest` — observed IM/CCS round-trip, scale helpers, v19 cache compat, interpolate/truncate preserve
- [x] `ChromTransitionTest` — missing-observed-IM flag
- [x] `IonMobilityUnitTest.TestFaimsGateSuppressesObservedIonMobilityTracking`
- [x] Functional `IonMobilityTest` — observed IM populates after IM-filtered reimport
- [x] `PerfMeasuredInverseK0` — observed IM assertion on real 1/K0 data
- Verified green this session: build (Debug x64), IntensityAccumulator, FAIMS gate, v19 compat,
  functional IonMobilityTest

### Phase 6 — Release notes [N/A on branch]
- Skyline release notes are generated at Skyline-daily release time from commit messages
  (per ai/docs/release-guide.md) and posted to the skyline.ms wiki/announcements — there is
  no per-feature release-notes file in the repo. Ensure the squash-merge commit message is
  user-facing and descriptive; that is the release-note source material.

## Self-review + master sync + bug fixes (2026-06-10/11)

- Merged `origin/master` (branch was 61 behind). One conflict, `ChromCollector.cs`,
  resolved by combining master's `_ownsTimes` single-time-mode guards with this branch's
  observed-IM handling. Merge commit `7e7ae6650`. Built + tested green.
- `/pw-self-review` (fresh-context agent) ran clean-scoped against `origin/master...HEAD`.
  Findings and disposition:
  - **[HIGH] scale-0 corruption (real, fixed).** Per-time observed-IM encode scale was
    sourced from the optional CCS converter (`_ionMobilityConverter?.IonMobilityUnits`),
    which is null for IM data with no vendor CCS calibration (mzML/mz5). Fix: capture the
    data reader's units (`provider.IonMobilityUnits`) into `_ionMobilityUnits` and scale
    from that; converter remains optional and only gates observed *CCS*. Added a `scale==0`
    decode guard in `TimeIntensitiesGroup` (zero scale → null, never NaN/Inf).
  - **Per-peak reduction bug (found via test-first, fixed).** Strengthening the functional
    assertion to reject non-finite/zero observed IM turned `IonMobilityTest` red: per-peak
    observed IM was read at the intensity **COG-RT** scan, which (with background
    subtraction) can land on a shoulder/gap scan whose per-scan observed IM is 0/NaN even
    when the peak has valid IM. Per Pratt: *IM is only observable at the RT peak apex.* Fix:
    read observed IM at the **apex-of-valid** - the highest-intensity scan that carries a
    valid (>0) observed IM - so a gap at the literal max scan can't suppress an otherwise-
    measurable IM; report **null** (never a fabricated 0) only when no valid IM exists in the
    window. Extracted into testable `ChromPeak.ApexObservedIonMobility(...)`. Mass error still
    uses the intensity-weighted mean (unchanged, now its own loop). Red→green confirmed;
    apex-vs-COG rationale (SNR, interference robustness, physical meaning) discussed/defended.
  - **[MEDIUM] report vs Full Scan tooltip target CCS** — per Pratt, library/explicit CCS is
    ground truth, so `TransitionResult.CcsErrorPercent` (stored CCS) is correct; the Full
    Scan tooltip's `converter(targetIM)` target should be aligned to it. **Still TODO.**
  - [LOW] `MissingObservedIonMobility` flag written but never read — defer.

### Tests added/changed this session
- `IonMobilityTest`: assertion now requires observed IM finite & positive (the red→green
  verifier for the apex-reduction bug).
- `ChromPeakTest.TestObservedIonMobilityZeroScaleDecodesToNull`: decode guard verifier.
- `ChromPeakTest.TestApexObservedIonMobilityOfValid`: apex-of-valid reduction (normal,
  gap/NaN at max → fallback to strongest valid scan, none-valid → null, windowing).

## Full Scan tooltip CCS target + property-sheet golden (2026-06-12)

- **[MEDIUM] fixed.** Per Pratt: the "error" is observed vs *what we were told to filter on*.
  Target CCS = the given library/explicit CCS (ground truth); if only IM was given, no CCS
  error. Both `GraphFullScan` spots (dotted-line tooltip + properties pane) now compute CCS
  error against the given CCS (`imFilter`/`chromInfo.IonMobility.CollisionalCrossSectionSqA`),
  matching `TransitionResult.CcsErrorPercent`, instead of `converter(targetIM)`.
- **`FullScanGraphTest` golden updated** (`ObservedIonMobility` now populates for the Waters
  mzML data: 3.45/3.381/5.727 msec, each inside its IM filter range and near target - real-
  data confirmation of the scale fix; no `ObservedCcs` since the format has no CCS converter).
- **`FullScanGraphTest` was already red on the branch** (verified at pre-merge tip
  `b1764e48c`, merge `7e7ae6650`, and post-fix `3754a390b`): the branch's own observed-IM
  Full Scan feature (`a080538e7`) added `ObservedIonMobility` and shifted the precursor
  `PeakRetentionTime` to 32.95 but never updated this golden. NOT a merge effect and NOT my
  fix - the golden was stale (33.03) since `a080538e7`. (An earlier confident "the merge
  shifted RT" guess was wrong; values were verified across all three commits.) My fix's only
  effect here: the *product* pane's observed IM now appears (3.45) where it was suppressed.
- **Open:** other branch functional tests may be similarly red from the observed-IM feature
  without golden updates - a broader sweep is warranted before the PR.

## Self-review v2 + SONAR fix (2026-06-13/14)

- Fresh `/pw-self-review` on the full `origin/master...HEAD` diff confirmed the apex-of-valid,
  Full Scan CCS-target, and v19/proto/concurrency fixes correct.
- **Honesty correction:** the scale-SOURCE change (`_ionMobilityConverter?.IonMobilityUnits`
  → `provider.IonMobilityUnits`) is a **no-op** - both resolve to
  `_ionMobilityFunctionsProvider?.IonMobilityUnits ?? none`. The real "0 observed IM" fix was
  apex-of-valid. Verified `MsDataFileImpl.IonMobilityUnits` (line 722) reports real units
  independent of CCS conversion, and the extraction path always has a `DataFileInstrumentInfo`
  (`SpectraChromDataProvider.cs:133`), so converter-less mzML IM data already gets the right
  scale - the first review's "scale-0 HIGH" was a false alarm. Keep the change (clearer intent)
  + decode guard (backstop); make the PR description accurate rather than rewrite the commit.
- **Resolved the long-standing pre/post-cache question:** the per-peak `ChromPeak` reduction
  reads the **in-memory** `InterpolatedTimeIntensities` (`PeakIntegrator.cs:84/101`), not a
  cache round-trip. So the decode guard (cache-path only) does NOT mask anything at peak level.
- **[MEDIUM] SONAR fixed.** `trackIonMobility` excluded only FAIMS, so Waters SONAR
  (`waters_sonar`, m/z filtering on IMS hardware) was tracked and surfaced a meaningless
  per-peak ObservedIonMobility (in-memory, so the scale-0 guard didn't hide it). Fix: gate
  extraction on `RawTimeIntensities.IsTrackedObservedIonMobilityUnit(units)` (true only for
  drift time / 1-K0 - same source of truth as the cache scale), so FAIMS, SONAR, none, unknown
  are all excluded and the extraction gate can't disagree with the scale. Units come from the
  data file, so robust without a CCS converter.
  - Tests: predicate added to `ChromPeakTest.TestObservedIonMobilityScaleHelpers`;
    `PerfWatersSonarTest` now asserts no transition carries observed IM (nightly perf verifier).
  - Verified: build, scale-helpers + FAIMS-gate unit tests, IonMobilityTest, FullScanGraphTest
    all green (drift path unbroken). Committed `c1acdb2bc`.
  - **`PerfWatersSonarTest` red→green PROVEN on real Waters SONAR data**: pre-fix gate surfaced
    5 spurious observed-IM values (Actual:5 ≠ 0 → red); fixed gate → 0 (green, 6.7s).

## PR #4301 + Copilot round 1 (2026-06-14)
- Pushed; opened [#4301](https://github.com/ProteoWizard/pwiz/pull/4301) (base master). Branch
  later got a GitHub "Update branch" master-merge (`e0395aab9`); pulled + rebuilt green.
- Copilot review (9 comments, no low-confidence section). Addressed in `845f207ce`:
  - CacheFormat v20 history comment (observed IM/CCS, not "ion mobility error")
  - TimeIntensities.ObservedIonMobilities doc comment (FAIMS + SONAR + non-tracked units)
  - PauseAndContinueForm no-link visibility reset (reused-instance label bug)
  - 3 threads replied + resolved; 6 ja/zh-CHS auto-generated-help comments replied with the
    translation-process rationale and left unresolved for the human reviewer.
- Fresh Copilot re-review requested after the fix commit.

## Copilot round 2 (2026-06-14, commit `1b5b7329d`)
- 2nd review (developer-requested) found 3 NEW real findings, all fixed:
  - **CI-breaker:** `PerfMeasuredInverseK0.cs:126` had a `PauseTest()` - forbidden outside
    TestFunctional.cs by CodeInspectionTest (Level.Error). Switched to
    `PauseForManualTutorialStep()` (sanctioned wrapper; keeps the instructions).
  - Full Scan properties pane set `PeakRetentionTime` even for an empty chrom info (showed a
    misleading 0) - now guarded on `!chromInfo.IsEmpty`.
  - Properties pane re-ran the vendor CCS conversion - now reads stored
    `TransitionChromInfo.ObservedCcs`, matching the Document Grid.
- **Process miss (owned):** I had not run `CodeInspection` before opening the PR; it would
  have caught the PauseTest. Confirmed it failed (1 failure), fixed, now green. Added
  CodeInspection to the pre-PR gate ([[feedback_run_codeinspection_pre_pr]]).
- 3 threads replied + resolved; Copilot re-requested.

## Stream read/write symmetry fix (2026-06-15, commit `0f71bd5b0`)
- Both my self-review v2 and Copilot flagged the legacy interpolated-stream asymmetry:
  `WriteToStream` skips null mass-error/observed-IM arrays per transition, but `ReadFromStream`
  read one for every transition when the group flag was set → desync on a *mixed* group.
- Per Pratt's suggestion: **`ReadFromStream` now honors the per-transition `MissingMassErrors`
  / `MissingObservedIonMobility` flags** (previously write-only), symmetric with the write skip.
  Backward-compatible (uniform groups have no Missing flags → unchanged). The dead flags are
  now read.
- Added `ChromPeakTest.TestInterpolatedTimeIntensitiesMixedGroupStreamRoundTrip` -
  **red→green proven** (pre-fix: transition after the gap was corrupted). Verified: build,
  new test, ChromTransition flag tests, CodeInspection, IonMobilityTest all green.
- 3 Copilot stream threads replied + resolved; Copilot re-requested.
- Also pending in the working tree (NOT mine - Pratt's ReSharper cleanups, build clean):
  redundant `(Label)` cast in `PauseAndContinueForm.cs`; redundant `null` arg in
  `IntensityAccumulatorTest.cs`.

## Copilot round 3 + cosmetic cleanup (2026-06-15/16, commit `be50e7c69`)
- Copilot's pass on `20b2a96d8` had no correctness findings - 3 cosmetic items, all fixed:
  - `TimeIntensitiesGroup` WriteToStream comment reworded to describe the real
    HasObservedIonMobilities / MissingObservedIonMobility gating (not "older readers skip").
  - `Survivers` -> `Survivors` typo in the IntensityAccumulatorTest helper (call + def).
  - Build + TestIntensityAccumulator + CodeInspection green; threads replied + resolved.
- PR #4301 now has **0 unresolved review threads** (the 6 ja/zh auto-help threads resolved too).
- Note: Copilot review is now opt-in/billed (not auto); did not re-trigger it for cosmetics.

## Observed IM/CCS % error precision fix (2026-06-30)
- Found while watching the SmallMolLibraries mobilogram view: a real observed-vs-target gap
  (observed IM 33.79 vs target 33.805; CCS 260.88 vs 261) rendered as "0% error" in the
  Full Scan observed-IM tooltip and the properties pane.
- Root cause: the value+percent-error formatter reused the ppm-grade `Formats.MASS_ERROR`
  ("0.#"), rounding sub-0.05% differences to "0".
- Fix: added `Formats.PercentError` ("0.##", 2 decimals) and extracted the formatting out of
  `GraphFullScan` into `ObservedValueFormatter.FormatWithPercentError` (now unit-testable;
  GraphFullScan can't be referenced from the Test project - it derives from DigitalRune's
  DockableForm). Red→green via new unit test `TestObservedIonMobilityCcsErrorPrecision`.
  FullScanGraphTest property-sheet expectations updated to 2 decimals (-2.77 / 3.74 / 0.18).
- NOTE: precision is a display choice (2 decimals). Easy to revisit if a different convention
  is wanted.

## Tutorial screenshot of the new capability (2026-06-29, commit `fbc1b2659`)
- Goal: a figure showing observed IM **and CCS** in the mobilogram. DriftTimePredictor is
  Agilent `.d` but IM-only (no CCS calibration in those 2015 files); SmallMolLibraries is
  Agilent `.d` lipidomics **with** single-field CCS calibration -> observed CCS populates.
- Implemented option (b1) - a screenshot seam (precedent: GraphFullScan already has a
  `#region Test support` with TestGetTooltipTable / TestGetMobilogramTooltipTable / TestMouseClick):
  - `CursorTrackingTip.ShowAt(anchor, table, keepVisible)` - stage the tip without a live mouse
    move and hold it past the 3 s auto-hide (OnParentMouseMove shares it).
  - `GraphFullScan.ShowObservedIonMobilityTooltipForScreenshot()` - builds the observed-IM line
    tooltip via the existing GetIonMobilityLineTooltipTable and shows it on the dotted line.
  - `SmallMolLibrariesTutorialTest` adds a post-filter "...observed ion mobility and CCS tooltip"
    shot on the Agilent heatmap.
  - Verified: build, FullScanGraphTest, CodeInspection green. NOT verified locally: the actual
    figure capture (needs a SmallMolLibrariesTutorialTest screenshot run with the Agilent perf data).
- **Resolved (2026-06-30, commit `516d8b133`):** folded the tooltip into the existing "Full scan
  graph with IM filtering" shot (#19) instead of a separate figure - the inserted figure had
  shifted the one downstream shot (LipidCreator tool store) by one, so the stored screenshots
  were off by one. Merging removes the inserted index: no renumbering, no near-duplicate heatmap.
  Also reworded the tooltip header "Observed at Peak" -> "Observed Ion Mobility at Peak".
- **Doc follow-up (remaining):** re-capture s-19 (now carries the observed-IM/CCS tooltip) in
  en/ja/zh-CHS and update its caption; no figure renumbering needed.

## /code-review max findings + fixes (2026-09-24, uncommitted)

Max-effort review of the branch vs master (23 correctness findings survived verification).
Fixed test-first (red -> green) in the working tree:
- **.sky persistence (#1)**: observed IM/CCS were never written to the .sky, so they vanished
  on save/reopen. New DocumentFormat 26.12 (`OBSERVED_ION_MOBILITY`): `observed_ion_mobility` /
  `observed_ccs` attributes on transition_peak (Skyline_Current.xsd), `TransitionPeak` proto
  fields 28/29, reader/writer, `TransitionChromInfo.ChangeObservedIonMobility`, Equals/GetHashCode.
  Verified by IonMobilityTest save/reopen in both XML and compact formats.
- **3.6-era cache misread (#2)**: v11 caches wrote zero-filled mass-error slots for
  MissingMassErrors transitions; ReadFromStream now uses the stream length to tell the layouts apart.
- **Share as 3.6 (#3)**: interpolated groups written to cache format < v20 drop observed IM
  (`InterpolatedTimeIntensities.RemoveObservedIonMobilities`) and the group flag.
- **v19-or-older peaks (#4)**: `ChromPeak.StructSerializer` masks the observed IM/CCS known bits
  when the on-disk size has no room for the values.
- **Rescore scale 0 (#5)**: CachedChromatogramDataProvider captures IM units before
  ReleaseMemory(); IonMobilityTest rescores 3x (the loss only shows on the 3rd).
- **CCS lost on re-integration (#6)**: ChangePeak keeps stored CCS while observed IM is
  unchanged.
- **EquivalentTolerant (#8)**: observed IM compared within one cache quantization step, only
  when both sides have it; CCS not compared.
- **IntegrateWithoutBackground (#9)**: now reports apex-of-valid observed IM.
- **Full Scan opt step (#14)**: TryGetCurrentTargetChromInfo matches OptimizationStep (no test).
- **Grid % error format (#15)**: PercentError (0.##) on PrecursorResult error columns.
- **Ungated pause (#11)**: PerfMeasuredInverseK0 pause replaced by a commented PauseTest.
- Conventions: em dashes, braceless multi-line if, StringAssert -> AssertEx.Contains.

Committed `f1f68ea37c`. Second round, committed `7e3163eecb` (2026-09-25):
- **HE offset (#10)**: `ObservedIonMobilityCalculator.Calculate` takes the offset extraction used
  (explicit per-transition, else the precursor's from settings) since results store only the
  shifted window; target is the precursor IM; with MS1 filtering off, precursor transitions are
  treated as high-energy channels. Observed CCS no longer computed for fragment-source chromatograms.
- **Tooltip mobility peak metrics**: computed from the current transition's mobilogram (shared,
  cached with the mobilogram pane), not the whole frame. Tooltip CCS now the stored value.
- Column tooltips/help pages say observed IM is read at the peak apex.
- Dropped (Brian agreed): in-window centroid bias (#7), rescore CCS loss, converter threading.

## PR status review (2026-10-01)
- Pulled the master merge `03185408f4` (#4748, #4743, #4669; no conflicts). Working tree clean.
- Review threads: 0 unresolved. Nick's 2026-07-14 review addressed (reply posted 2026-08-11);
  Copilot's 2026-09-25 pass on the `/code-review max` fixes answered the same evening.
- No approving review yet. CI on the merge push: TeamCity bt209 build 4197793 and CodeQL
  (csharp, c-cpp, java-kotlin) were still running when checked.
- Added the missing `skyline:` title prefix and `skyline` label to the PR.

## Moved to the .NET 10 port branch (2026-10-06)
- New work targets the port branch, so the branch's own 42 commits were rebased with
  `--onto origin/Skyline/work/20260612_net8_port origin/master` (the port contains current
  master). `294ee432b6` dropped as already upstream.
- Conflicts were mechanical: `ChromCollector.cs` doc comments (merged both),
  `SpectraChromDataProvider.cs` (port style drops `(float?)null` casts), and the SDK-style
  `Test`/`SkylineTester`/`Skyline.csproj` (kept the port's; globbing picks up the new files).
  No csproj diff vs the port. Cache format: port still at v19, so v20 does not collide.
- A rebase rewrites an open PR's branch, which needs a force-push - forbidden by the
  version-control rules (Nick had pushed to it). So the rebased commits went to a NEW branch
  and PR #4787; #4301 was closed with a pointer.
- Green on the port (Debug, net10.0-windows): build; ChromPeakTest + ChromTransitionTest (26);
  TestIntensityAccumulator; TestIonMobility; TestFullScanGraph; CodeInspection.
- Checkout setup needed for the port build in `C:\Dev\ObservedIM`: `MSBUILDDISABLENODEREUSE=1`
  (mis-cased `observedim` session path caused WFO1000) and `i-agree-to-the-vendor-licenses.bat`
  (msparser extraction for MascotShim).

## Retargeted to master (2026-10-12)
- The port branch merged into master and is defunct. Merged origin/master (`753378df26`),
  retargeted #4787 to master; the PR diff is the branch's own 66 files.
- Inspection: CodeInspectionTest green. Full ReSharper found 1 branch issue (unused using in
  IonMobilityTest, fixed `1c8dd32d60`); the other 474 are in files the branch does not touch
  (mostly unresolved-symbol errors in ProteowizardWrapper/SkylineTester/CommonUtil - local
  reference resolution, not verified against master's TeamCity inspection).

## Nick's review round 2 (2026-10-13) - six inline comments
1. `CachedChromatogramDataProvider.cs:75` - Rescore must not read anything not in the .skyd.
   `RawFileCcsConverter` reopens the raw file for CCS of re-picked peaks.
2. `TimeIntensitiesGroup.cs:206` - InterpolatedTimeIntensities (legacy format) should never
   carry ObservedIonMobilities.
3. `ChromCacheBuilder.cs:1408` - is `MissingObservedIonMobility` per transition ever real?
4. `IntensityAccumulator.cs:42` - separate IM-bearing intensity denominator vs `TotalIntensity`.
5. `GraphFullScan.cs:4507` - one-method `ObservedValueFormatter` class; move onto GraphFullScan. DONE in e9e34436c8 (formatter asserts moved to TestFullScanGraph: Test.csproj cannot reference DockableForm).
6. `PrecursorResult.cs:121` - skip `_cachedValues` for ObservedImValues. DONE (7d827f1a2f):
   measured on WatersImsMse (Debug) - Calculate ~5 us/row, but `GetPrecursorHighEnergyOffset`
   ~42 us/22 KB (32 us of it `settings.GetIonMobilities`), paid even when the offset is 0.
   Dropped the cache and made the offset lookup lazy: fetched only when there are no MS1
   channels or no MS1 target. Brian replied on the thread.

## Cache format restructure (2026-10-13, A/B/D done in b553531ef2, C in 0171cfdb62)
Goals: Rescore/manual re-integration get exact vendor CCS for ANY re-picked apex from the .skyd
alone; non-IM users pay nothing in memory or on disk; IM<->CCS stays with the vendor APIs.

Costs found in the current branch (every user pays):
- `TransitionChromInfo` +8 bytes (`_observedIonMobility`, `_observedCcs`) per chrom info, in
  memory - the big one for large documents.
- `ChromPeak` 52 -> 60 bytes on disk for every new .skyd (format v20).

Measured vendor IM->CCS conversion (2026-10-13, Debug, single thread, 100k calls, varying
IM/m/z/charge): Waters `HDMSe_Short_noLM.raw` 0.079 us/call (first call 0.56 ms), Bruker
`diaPASEF.d` 0.077 us/call (first call 0.18 ms). Both run in managed code in the .NET readers.
Per-point conversion at import is negligible (~30M calls ~ 2.4 s CPU per large file).

Plan:
- [x] A. Per-point observed CCS alongside per-point observed IM, converted with the vendor API at
      import, stored only in the protobuf (raw-times) .skyd and only for precursor chromatograms
      with tracked IM. A peak's CCS is read at its apex point, like its IM. Removes
      `RawFileCcsConverter`, `openRawFile`, `GetPreviousObservedCcs`,
      `GetObservedCcsForUnchangedIonMobility` (answers Nick #1). Done: converted in
      `ChromDataSet.Load` (read thread, file open); protobuf `observedCcs100X = 7`; `ChromPeak`
      reads IM and CCS at the same apex point. PerfImportPrmPasefTest rescores with the raw file
      hidden; CCS may move by <= 0.005 (stored rounding).
- [x] B. Drop the observed-IM section from InterpolatedTimeIntensities (legacy layout) and, if
      nothing else needs it, `MissingObservedIonMobility` (Nick #2, #3). Keep the Skyline 3.6
      mass-error slot fix. Done: also removed `has_observed_ion_mobilities` group flag and
      `RemoveObservedIonMobilities` (minimizer change now identical to master).
- [ ] C. **REVERTED 2026-10-19 in `083afd4a04`** ("Changed peak observed IM/CCS back to storage
      in the 60-byte ChromPeak", following the v16 peak shape pattern; StructSizeTest pins the
      offsets). The branch is back to two floats in a 60-byte ChromPeak. Superseded by Brendan's
      scaled-error proposal below. Original step C, for reference:
      Per-peak observed IM/CCS out of the fixed-size `ChromPeak` struct into an IM-only
      block; ChromPeak back to 52 bytes on disk (was ~3.4-3.9% of every .skyd). Done 2026-10-14
      in 0171cfdb62: in-memory struct keeps the 2 floats; on disk a fast prefix serializer writes
      52 bytes and clears the observed flags. Group flag `has_observed_peak_values` (0x200); block
      location/count prepended to `CacheHeaderStruct` (older readers still parse it). No per-group
      index on disk: block is in peak order, reader maps StartPeakIndex -> offset at load.
      Not in the scores block, because scores are shared between groups (dedupe). Writers: builder,
      joiner (whole-block copy), file-removal optimize, minimizer (+ `.observed` temp stream through
      `Minimize`/`WriteStructs`; callers updated, positional Stream args). Covered by
      WatersImsMseTest round trip (join of 2 files, remove file + reload, minimize v20, minimize v19
      drops values keeps peaks) plus ChromPeakTest serializer test.
- [x] D. `TransitionChromInfo` observed IM/CCS behind the existing `IonMobility` reference so
      non-IM chrom infos carry nothing extra. Done: one `object _ionMobility` field holds the
      filter or an `IonMobilityWithObserved` wrapper; non-IM size identical to master.
- [x] E. Nick #4: kept the separate IM-bearing denominator (`ObservedIonMobilityIntensity`,
      `IntensityAccumulator.cs:38`); Brian replied it guards spectra with no IM value that pass
      the window. (#5 done in e9e34436c8, #6 done in 7d827f1a2f.)
- [x] Reply to Nick's six threads (Brian replied to all six, 2026-10-13).

## IMSFiltering tutorial update (2026-11-18/19, uncommitted in C:\Dev\ObservedIM)
- Full Scan graph in MS1 view now shows the precursor's observed IM/CCS (same
  `ObservedIonMobilityCalculator.Calculate` as the Document Grid) plus mobilogram area/height/FWHM;
  dashed target line and filter follow `MsDataFileScanHelper.DisplayedTransition` (clicked
  transition if its Source matches the scan type, else the first that does). Red->green in
  `FullScanGraphTest.TestMs1ShowsPrecursorObservedIonMobility`; precursor golden now 3.377 (-2.89%).
  TestFullScanGraph, TestFullScanProperties, CodeInspection green after the 2026-11-19 master merge.
- `DriftTimePredictorTutorialTest`: data moved to `tutorials/IMSFiltering/`, new s-26 (MS1
  observed-IM tooltip) and s-28 (pivoted "Observed CCS" report); old s-26 is now s-27.
- **Screenshots in the working tree are NOT usable**: the 2026-11-19 run was over RDP at 125%
  scaling (log: `Screen ... 1536x864`, `TerminalServerSession=True`), so shots are 1.25x and
  stretched. Content is right (s-26 shows 24.607 ms / CCS 517.54, both 0.41%, plus metrics).
  **Next**: rerun `Run-Tests.ps1 -TestName TestDriftTimePredictorTutorial -TakeScreenshots
  -SourceRoot 'C:\Dev\ObservedIM'` at the physical console (100%, 1920x1200); check the log's
  Screen line first; keep the desktop clear for the whole run.
- Then: s-26 heatmap labels `precursor+++` / `[M+1]` / `[M+2]` overlap (cosmetic; adjust zoom or
  label layout); reword index.html "less than half a row, well under 1%" (actual gap 0.10 ms vs
  ~0.16 ms rows); resolve the `<!-- TODO: confirm the water replicate statement -->`; ja/zh-CHS.

## Brendan's peak-size feedback (2026-12-01) - DONE in this PR (repopulate is a follow-up)
Relayed by Brian from conversation with Brendan: "reduce the extra peak info size by recording
just the error using the integer-encoded method in mass error. and if a peak is reintegrated we
ought to clear the error values." Discussed 2026-12-01/02 (session 3e6b0fb5); Brian's own notes
were lost in a Windows-update reboot, this section is the recovered record.

**1. Store the error as a scaled short, like mass error** (`short _massError` = ppm x10, `To10x`)
- IM % error x100 as a short: 0.01% resolution, +/-327% range. Ample: observed can't sit more than
  ~half the filter window from nominal. Absolute observed values need not be stored: the nominal
  is already in the .skyd (extraction IM in `ChromTransition`, nominal CCS in
  `ChromGroupHeaderInfo`), so observed = nominal x (1 + error).
- ChromPeak (`Pack=4`) has a free 2-byte gap after `_pointsAcross` (offset 34, before `_stdDev`
  at 36). v19 files never set the `observed_*_known` flags, so gap contents there are ignored.
  - Two floats (current branch): 60 bytes (+8 vs master)
  - IM error short in the gap + CCS error short: 56 bytes (+4)
  - IM error only, in the gap: 52 bytes (+0)
- CCS error is not derivable from IM error for drift time (Mason-Schamp t0 offset needs the vendor
  calibration); identical for 1/K0. Keeping CCS error costs the second short.
- Caveat: a stored error is relative to the filter center at extraction. If the library changes
  without reimport, reports must show that error, not recompute against the new library value.

**2. Reintegration: recompute vs clear**
- Current branch recomputes: manual/imported boundaries and imputation go through
  `TransitionGroupDocNode.ChangePeak` -> `CalcPeak` -> `ChromPeak.IntegratePeak`, which reads the
  per-point IM/CCS arrays at the new apex; `TransitionChromInfo.ChangePeak` replaces the values;
  `ChromPeak.EMPTY` clears on peak removal; a v19 cache (no arrays) clears.
- Per-point values are not constant: each is the intensity-weighted mean IM of whatever was in the
  window in that scan (near-constant across an elution, noise-driven elsewhere, pulled toward an
  interferer). But within one elution they are nearly redundant, and on a moved peak the value is
  still clipped by the original filter window, so it isn't the new ion's true IM anyway.
- Clearing (Brendan) lets the per-point IM and CCS arrays (`observedIonMobilitiesScaled`,
  `observedCcs100X`, plus `ChromDataSet.AddObservedCcs`) go - more disk saved than the peak
  bytes, since they are per point rather than per peak. Discussion ended leaning toward clear.

**Decided (Brian, 2026-12-08): clear, including on Rescore.** Rescore re-picks every peak from
the .skyd, so without the per-point arrays it necessarily drops observed IM/CCS document-wide;
that is accepted. In exchange, offer an optional mechanism to repopulate observed IM/CCS by
reading the raw data. Clicking a different candidate peak still works (values stored per
candidate in ChromPeak, set at import).
- Re-import alone is not enough: it re-picks untouched peaks from fresh data, but user-set peaks
  are re-integrated at their saved boundaries via `CalcPeak` from the cached points
  (`TransitionGroupDocNode.cs:1587-1613`), which no longer carry IM - so manual peaks stay blank.
  It also re-extracts everything.
- Agreed (2026-12-08): read a few frames around the apex RT, not a single frame, and take the
  same apex-of-valid choice extraction makes (strongest frame with a valid IM), so the result
  tracks a fresh import instead of one noisy sample. Window (agreed): frames inside the peak
  boundaries at >= half the apex height, capped at ~5 - adapts to peak width, stays on the top.
- **Repopulate goes in a FOLLOW-UP PR** (decided 2026-12-08). This PR does only the ChromPeak
  shrink and drops the per-point arrays.
- Proposed: a "repopulate observed ion mobility" command that, per replicate file, opens the raw
  file and reads only the IM frames around each chosen peak's apex RT, reduces them through the same
  `IntensityAccumulator` path within the stored IM filter, converts CCS with the vendor API, and
  writes the error into `TransitionChromInfo` (.sky only, not the cache). Must also exist as a
  SkylineCmd argument working through MCP RunCommand. Design not yet confirmed.

**Open decisions (Brian, possibly with Brendan):**
- [x] Clear or recompute on reintegration -> clear (see above)
- [ ] Repopulate mechanism (follow-up PR): UI placement, CLI argument
- [x] Keep CCS error (56 bytes) -> yes: the error is relative to the chromatogram's CCS
      (Brian), which always exists when the vendor converter does (the target IM is converted to
      CCS at `SrmSettings.cs:1121`/`1183`)
- [x] Implemented 2026-12-08 in `d9de30af2e` (on top of master merge `5379fced19`):
  - ChromPeak `short _observedIonMobilityError` at offset 34 (old padding) and
    `short _observedCcsError` at 52; percent x100 vs the extraction filter's IM and CCS
    (`ToPercentError100x`, null when out of the short's range); `GetStructSize(Twenty)` = 56;
    StructSerializer clears both for older sizes (the gap is undefined padding there)
  - `PeakIntegrator`, `IntegrateWithoutBackground` and the ChromPeak ctor take an
    `IonMobilityFilter` (import: `ChromData.Key`; cache: `ChromatogramInfo.GetIonMobilityFilter()`);
    `TransitionChromInfo` decodes with its own filter; tolerance now one 0.01% step
  - Proto fields 6/7/11 and `RawTimeIntensities` scale removed; `ChromCacheBuilder` and
    `CachedChromatogramDataProvider` back to master
  - Rescore expectations flipped to "cleared" in IonMobilityTest and PerfImportBrukerPrmPasefTest
  - Passed: ChromPeakTest set, StructSizeTest, IntensityAccumulator, WatersImsMse (5),
    TestIonMobility, TestPeakIntegrator, BrukerPrmPasefImportTest, CodeInspection
  - `.sky` TransitionPeak fields 28/29 stay absolute floats (decoded values), by design

## Remaining before merge
- [x] Push branch; open PR #4301; Copilot rounds + `/pw-respond`; Nick's review addressed
- [x] `/code-review max` on the branch (2026-09-24/25, fixes in `f1f68ea37c`, `7e3163eecb`)
- [x] Rebase onto the .NET 10 port branch; open PR #4787; close #4301
- [x] Settle and implement Brendan's peak-size feedback (see section above)
- [ ] `/code-review medium` (or high: file format change) on the branch before re-review
- [ ] TeamCity green on #4787 (includes PerfWatersSonarTest and the full en-US/fr functional
      suite, not yet rerun on the port)
- [ ] Request human re-review (Nick reviewed in July; code changed a lot since)
- [ ] Re-capture tutorial s-19 (SmallMolLibraries; now shows the observed-IM/CCS tooltip) in
      en/ja/zh-CHS and update its caption
- [ ] Produce Release/test build for the requesting user (skyline.ms #774)
- [ ] (Optional) No-converter IM test data to red→green the scale-source fix end to end
      (current functional data has a converter, so that fix is verified by code + the
      decode-guard unit test, not yet by an end-to-end no-converter import)

## Decisions Log
- **2026-05-04**: Algorithm = intensity-weighted COG of IM across the extraction band.
- **2026-05-04**: Compute CCS during extraction (file present), not at report time.
- **2026-05-04**: Defer graph panes until the data path lands.
- **2026-05-08**: **Pivoted** to absolute observed IM/CCS storage; error % derived at report
  time. Per-scan COG over linear bin index (not raw IM average) to avoid non-linear-IM
  (1/K0) averaging. Target CCS from active reader's converter. (commit `d20822236`)
- **2026-10-13**: Rescore never opens the raw file (Nick). Per-point vendor CCS stored at import
  instead of our own IM->CCS curve (IM<->CCS stays with vendor APIs). All observed IM/CCS
  storage IM-only so non-IM users pay nothing. Supersedes the 2026-09 "rescore CCS loss" drop.

## Notes
- Long-standing request (skyline.ms #774, opened 2021-03-04 by Brian Pratt).
- POST-RELEASE PATCH phase: enhancement is not for the release branch, no cherry-pick.
  Lands on the .NET 10 port branch (which is to become master).
- IMoffset branch (`Skyline/work/20261017_asymmetric_im_windows`, was `wip/im-window-offset`) is conceptually related (IM filter window
  machinery) but does not overlap with this error-measurement work.
