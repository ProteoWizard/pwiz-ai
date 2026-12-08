# TODO-20261130_koina_ccs.md

## Branch Information
- **Branch**: `Skyline/work/20261130_koina_ccs`
- **Base**: `master`
- **Created**: 2026-11-30
- **Status**: In Progress
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: (pending - the developer asked for no PR yet)
- **Checkout**: `C:\dev\pwiz-cvupdate` (reused; its previous branch's PR #5002 was merged)

## Objective

Predict collisional cross sections for target peptides with the CCS models on Koina
(https://koina.wilhelmlab.org) and use them as ion mobility targets: in ion mobility libraries,
in Koina-built spectral libraries, and in timsTOF method export before any data exists.

Proposal (design, benchmark datasets and results):
https://claude.ai/artifact/Dwy9H6npabPgvRpMkCQhaE ("Koina CCS Prediction in Skyline").

## Milestones

1. [x] **Benchmark** (analysis, no PR). Results in the proposal; scripts and tables in
   `ai/.tmp/sessions/20261130-koinaccs/` (not committed).
   - Drift tube, NIST RM 8321 (537 peptides): IM2Deep bias -0.05%, median abs 0.99%;
     AlphaPeptDeep +1.62%, 2.04% (1.33% after bias).
   - timsTOF, DIA-PASEF tutorial FragPipe results (6,181 precursors): AlphaPeptDeep -0.44%,
     0.93%; IM2Deep -2.33%, 2.34% (0.79% after bias).
   - timsTOF, PXD028735 K562 (42,735 precursors, MSFragger): AlphaPeptDeep -0.53%, 1.07%;
     IM2Deep -2.65%, 2.66% (0.92% after bias).
   - Conclusion: the models differ by a ~2% scale offset, not in quality. Default to
     AlphaPeptDeep (unbiased on the Mason-Schamp conversion Skyline uses for export); add a
     per-library offset fitted from measured rows.
   - TWIMS dropped for now: every Synapt run in PXD028735 ramps the wave velocity, so no CCS
     calibration applies. Lietz 2014 (Synapt G2, ~8,800 peptides) is available only on request.
2. [x] **Model and converter** - committed `bfed6c2c17` (local, not pushed).
   - `KoinaCcsModel` (third `KoinaModel` subclass; AlphaPeptDeep_ccs_generic, IM2Deep).
   - `KoinaSequenceRules` / `UnimodSequenceRules`: per-model length and (UNIMOD id, site)
     lists checked against the live server; ProForma N-terminal prefix for AlphaPeptDeep,
     first-residue form for IM2Deep (which silently ignores a prefix).
   - `KoinaHelpers.EncodeSequence` takes the rules; the Prosit path is unchanged.
   - `TimsCcsConverter` in `Shared/CommonUtil`; CarafeSharp's `TimsMobility` delegates to it.
   - `KoinaHelpers.ReadScalarOutputs` shared by the iRT and CCS outputs.
   - Test: `TestKoinaCcsModel` (Test.csproj); `KoinaCcsQuery` replay type in TestUtil.
   - The Options combo was moved to milestone 3 after review: nothing read it yet.
3. [x] **Ion mobility library** - committed `c1a87da826` (local, not pushed).
   - [x] "Predict CCS" button in Edit Ion Mobility Library (`KoinaCcsPredictor` does the work:
     one Koina row per peptide and charge, copied to every label type).
   - [x] Per-library offset: median library/predicted ratio over precursors that already have a
     value, applied when at least `MIN_CALIBRATION_PRECURSORS` (10) overlap.
   - [x] `TimsCcsFunctionsProvider` passed to the timsTOF isolation list / method exporters.
   - [x] CCS model choice in Tools > Options > Koina, default `AlphaPeptDeep_ccs_generic`.
   - [x] `TestKoinaCcsPrediction` (TestFunctional): responses recorded from the live server in
     `TestFunctional/KoinaCcsPredictionTest.data/koinaCcsQueries.json`, replayed offline;
     passes in en, ja, fr, zh-CHS.
   - [x] Converter comparison: on 53,987 PXD028735 timsTOF precursors, Mason-Schamp with
     `TimsCcsConverter`'s constants matches Bruker's CCS for the same 1/K0 within 0.0005%,
     so the export path and the raw-file path agree.
   - **Changed from the proposal:** no Source column. It would be the first `.imsdb` schema
     change and would thread a new field through the core `IonMobilityAndCCS` type. A
     prediction is already marked by being CCS-only (no measured mobility); "Use Results"
     already replaces any value for a precursor it measures; prediction only fills precursors
     with no value.
4. [ ] **Spectral library and command line** - "Include predicted CCS" on the Build Library
   Koina page; `--ionmobility-library-predict=<model>`.
5. [ ] **Documentation** - prm-PASEF from predictions, window guidance.

## Decisions

- Store predictions as CCS, convert at use time (vendor converter with a raw file, Mason-Schamp
  without one).
- One unknown modification fails a whole Koina request, so the CCS models use verified
  (UNIMOD id, site) lists rather than "any UNIMOD id".
- Heavy labels are predicted from the light sequence; the milestone 3 caller sends one precursor
  per (peptide, charge) and copies the value to every label type.

## Found along the way (not yet filed)

- Skyline converts drift time to CCS for Waters runs with a ramped wave velocity, using a
  `mob_cal.csv` that cannot apply (values ~2.2x too high on PXD028735).
- BlibBuild cannot map MSFragger scan numbers to Waters native IDs
  (`merged=... function=... block=...`) in combined-IMS mzML, though the pepXML has `native_id`.
- `--import-search-cutoff-score` appeared not to filter MSFragger pepXML: 1e-14 and 1e-4 both
  gave 49,207 peptides on the PXD028735 timsTOF search. Not investigated.

## Demo deck (2026-12-08)

- Deck: https://claude.ai/artifact/7j2qssfXaJv2tNLw6G6MTA ("Predicted CCS in Skyline", 11 slides, private).
- Screens captured from `TestKoinaCcsPrediction` with temporary pauses:
  `ai/.tmp/sessions/20261130-koinaccs/demo_pauses.py` inserts six `PauseTest` calls (CRLF-aware,
  plus a temporary Tools > Options > Koina stop); run with
  `Run-Tests.ps1 -SourceRoot C:\dev\pwiz-cvupdate -TestName TestKoinaCcsPrediction -AiConnector -EnableInternet -ShowUI`.
  Pauses reverted with `git checkout --` and Skyline rebuilt afterwards.
- Raw captures in `ai/.tmp/sessions/20261130-koinaccs/demo/raw/`, 2x nearest-neighbour copies in
  `demo/x2/` (`upscale_2x.py`).
- The first capture found the CCS model combo too narrow ("AlphaPeptDeep_ccs" cut off). Fix:
  NCE and CCS model column moved to x=197/200 and widened to 182 px in `ToolOptionsUI.resx`
  (and the NCE overrides in the ja / zh-Hans resx). Not committed yet.
- Wording to consider: the library grid is labelled "Measured peptides", which no longer fits
  rows that hold predictions.
- Real-data section (6 slides, `pasef-*`): the DIA-PASEF tutorial's small test data set
  re-extracted with predicted instead of spectral-library ion mobility. Temporary driver
  `demo_pasef.py` patches `DiaSwathTutorialTest.cs` (after the tutorial saves, it creates an
  `.imsdb` next to the document, runs Predict CCS, re-imports and pauses); reverted and rebuilt.
  Run with `-TestName TestDiaPasefTutorial -AiConnector -EnableInternet -ShowUI`.
  Crops in `demo/pasef/` (`demo_crops.py`); numbers from `compare_pasef.py` on
  `demo/pasef_baseline.csv` vs `demo/pasef_predicted.csv`.
- Results (83 precursors predicted, unscaled, resolving power 30 = +/-3.3% of 1/K0): 49 targets,
  predicted vs library CCS median -0.65%, median abs 1.39%, 44 of 49 inside the window;
  q <= 0.01 195 vs 195 of 294 target results; median dotp 0.885 vs 0.884; area ratio median 0.994
  (10th pct 0.725). Miss: VIGQNEAVDAVSNAIR -6.1% lost 79-92% of its area in every replicate;
  re-imported at resolving power 15, replicate 0 went from 10,228 to 106,995 (library IM 127,143).
- Manage Results' replicate ListBox is not settable over the MCP (`set_form_value` and
  `send_key_stroke` both refuse it); re-import works on the first item, which is selected by default.

## Benchmark data

Large raw data in `G:\koina-ccs-benchmark` (D: was nearly full). Delete when milestone 3's
converter comparison is done.
