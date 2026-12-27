# Osprey and CarafeSharp: swap decoys (2nd and penultimate residues) as an option

## Branch Information
- **Branch**: `Skyline/work/20261226_osprey_swap_decoys` (checkout `D:\Users\brendanx\proj\pwiz-decoy`)
- **Base**: `master`
- **Status**: In progress - swap is an OPTION (`--decoy-method swap`), reverse stays the default; local commits, not pushed; suites and full regression pass
- **Created**: 2026-12-26
- **Module**: `osprey`
- **PR**: [#5198](https://github.com/ProteoWizard/pwiz/pull/5198); Java fork [maccoss/Carafe#14](https://github.com/maccoss/Carafe/pull/14)

## Why

The decoy construction study (`todos/completed/2026/12/TODO-20261225_osprey_decoy_strategy_mutated.md`, SEA-AD,
82 files, protein boost off) measured six constructions against entrapment:

| Arm | FDP at q 1% | Precursors at measured FDP 1% |
|---|---|---|
| B Osprey-generated reversal, copied spectra (current `DecoyGenerator`) | 2.34% | 84,947 |
| D swap of 2nd and penultimate residues, copied spectra | 1.36% | 86,848 |
| E-rev predicted reversal (current CarafeSharp library decoys) | 0.85% | 91,656 |
| E-swap predicted swap | 0.86% | 92,021 |

A swap beats reversal when spectra are copied (1 point less optimism, +2.2% detections) and matches it when spectra
are predicted (+0.4%). One construction for both paths: Osprey's generated decoys and CarafeSharp's library decoys
become the same sequences, so a gendecoy and a libdecoy search of one library differ only in copied vs predicted
spectra.

## Design

- Swap the residues at the 2nd and penultimate positions (the positions DIA-NN 1.7.12 mutates; DIA-NN mutates
  them, which measured worst, arm C). Composition and precursor m/z are kept; both termini stay in place.
- If the two residues are the same (or I/L), or the swap fails the collision or similarity gate, try (2, n-2),
  (1, n-3), (2, n-3), then the old reversal, then cycles 1..10. Modifications move with their residues. (Arm D fell
  back to DIA-NN mutation for the 8% where its single swap was not possible and kept modified residues in place;
  the full-scale run below checks the shipped construction itself.)
- **Default stays reverse** (decided 2026-12-26): one 82-file dataset is not enough to change the default. This
  PR adds swap as an option so it can merge while swap is tested on more datasets; nothing is re-recorded.
- Osprey: `DecoyMethod.Swap`, opt-in (`OspreyConfig.DEFAULT_DECOY_METHOD` stays `Reverse`); `DecoyGenerator.Candidates` is the
  one ordered candidate list for `Generate` and `GenerateAllWithCollisionDetection`; the log counts swapped,
  reversed and cycled decoys.
- CarafeSharp: `EntrapmentSequences.GenerateSwapDecoy`, off by default (`EntrapmentFastaSettings.SwapDecoys`),
  `-swap_decoys` turns it on; the DecoyPairs method is `swap` (the reversal is checked first).
- Java Carafe fork (maccoss/Carafe): the same rule in `EntrapmentFastaGear.generateSwapDecoy`, off by default,
  `-swap_decoys`. The fork's reversal (5c342955, 2026-06-28) was written to match Osprey's
  `DecoyGenerator` of the time, so the swap keeps the two consistent.
- Osprey `--decoy-method reverse|swap` (default reverse) is the one user choice, for whichever path makes the decoys:
  `DecoyGenerator` for a `-l` library without decoys, the CarafeSharp digest for `--fasta`. Refused with
  `--decoys-in-library`. CarafeSharp's `--swap-decoys` is not hosted by Osprey. The unimplemented `Shuffle`
  member is gone from `DecoyMethod`.
- Rust osprey: not changed; cross-implementation comparisons with it have ended.
- Entrapment is unchanged: a shuffle of the target, or foreign-species peptides with `--entrapment-fasta`.
  Shuffled and foreign entrapment are expected to return later as another way of measuring FDP.

## Plan

- [x] Unit tests (Osprey, CarafeSharp) updated: reversal tests pass `DecoyMethod.Reverse`; new swap tests
- [x] Osprey regression unchanged with the reverse default (nothing to re-record)
- [x] CarafeSharp vs Java fork: 33/33 comparison builds byte-identical, default and `-swap_decoys`
- [ ] More datasets with `--decoy-method swap` before any default change (Astral, TDP-43, CHS, Stellar at scale)
- [ ] Subset fixture tests: at 337 targets the q floor makes 1% pass/fail turn on a few ranks (see below)
- [x] SEA-AD 82 files, generated decoys, shipped defaults otherwise: 1.38% at q 1% (arm D 1.36%, reverse 2.34%)
- [x] Docs: `pwiz_tools/Osprey/docs/01-decoy-generation.md`, CarafeSharp `05-carafe-comparison.md`
- [x] Java fork: swap decoys, local branch `swap-decoys` in `D:\Users\brendanx\proj\Carafe-mm` (not pushed)
- [x] Osprey `--decoy-method reverse|swap`

## Progress Log

### 2026-12-26 - Started

Branch created from master 4ea14b4124. Osprey and CarafeSharp changes written; build and tests running.

### 2026-12-26 - Unit tests pass; 82-file run started

- Osprey: the full suite failed only the 6 tests that pinned the reversal or the old default; they now ask for
  `DecoyMethod.Reverse` (or expect `Swap`). New `DecoyConstructionTest.SwapDecoyExchangesTheSecondAndPenultimateResidues`.
  The decoy-related classes pass 82/82; Release build and inspection clean.
- CarafeSharp: 114/114 and inspection clean. The Carafe comparisons (`TestFixtureBuildsMatchCarafe`,
  `EntrapmentFastaParityTest`) pass `-reverse_decoys`; the help page was regenerated for it. New `TestSwapDecoys`.
- The similarity gate shapes the fallbacks: an inward swap ((2, n-2) or (1, n-3)) keeps 6 of the 2(n-1) b/y ions,
  over the 0.4 limit below nine residues, so short peptides whose first swap fails go straight to the reversal.
- SEA-AD 82 files, generated decoys, boost off, exe `_bin\swapdecoy-7c487d13f2` (recipe of arm B; master moved only
  by update checks since the arms' exe): `Start-SwapGenRun.ps1`, `chain-swapgen.log` in
  `ai/.tmp/sessions/20261121-tdp43/`. Decoy constructions: 3,049,492 swapped (98.75%), 32,347 reversed, 6,165
  cycled, 0 excluded. Expected near arm D (1.36% at q 1%).

### 2026-12-26 - Java fork converted; byte parity with CarafeSharp

- maccoss/Carafe branch `swap-decoys` (0b9a662, ad41929; local): swap decoys by default, `-reverse_decoys`, the
  DecoyPairs method label `swap`. `mvn test` (JDK 21, Maven 3.9.9 in `D:\Users\brendanx\tools`): 179 run, 0
  failures, 4 skipped (opt-in integration tests).
- All 25 CarafeSharp comparison builds (13 fixture builds in `EntrapmentFastaBuilderTest`, 12 stage-1 builds of
  the `carafesharp-testfiles-v1` package) match byte for byte between the Java jar and CarafeSharp with swap
  decoys (`swap_parity.py`; outputs in `D:\Users\brendanx\test\carafe-swap-parity`). `-reverse_decoys` on the
  jar reproduces the package's reversed `gated-lib` build exactly.
- CarafeSharp: the fixture builds now compare swap decoys with the jar's (new SHA-256s); the package's stage-1
  builds and the 2.2.0 GUI signatures were written with reversed decoys and keep `-reverse_decoys`. A swap
  version of the package (v2, 1.5 GB upload) is not needed for coverage.

### 2026-12-26 - --decoy-method added; suites pass

- pwiz e8f5b24adb (local): `--decoy-method swap|reverse` sets `DecoyMethod` for `DecoyGenerator` and, with
  `--fasta`, `EntrapmentFastaSettings.SwapDecoys` for the digest; refused with `--decoys-in-library`; other values
  refused. `Shuffle` removed. Help pages regenerated; `docs/01-decoy-generation.md` rewritten for swap.
- Osprey 685/685, CarafeSharp 114/114, inspection clean on both. The CarafeSharp reconciliation SHA-256 was
  regenerated with the Java jar (identical to CarafeSharp's).
- The `--fasta` subset tests (`SubsetPipelineTest.LibraryBuild`) reported 0 precursors at 1% with swap decoys and
  118 with reverse. Cause: at 337 targets a run's q floor is 1/(targets above its first decoy); the first swapped
  decoy ranks 100th (floor 0.0101), the first reversed one 103rd (0.0098), and even reverse passes nothing in run
  21. No top-ranked swap decoy sits on its own target's apex. The tests check the command's mechanics, so they pass
  `--decoy-method reverse`, with the reason in `LibraryBuildArgs`. Reproduction in `D:\Users\brendanx\test\swap-subset`.

### 2026-12-26 - 82-file result: the shipped swap matches arm D

SEA-AD 82 files, generated decoys, protein boost off, exe 7c487d13f2 (15:33 to 20:00). Pass 2, combined FDP
2E/(T+E) at reported q, and targets at a measured FDP of 1%:

| Decoys | FDP at q 0.5% | FDP at q 1% | FDP at q 2% | Precursors at FDP 1% |
|---|---|---|---|---|
| B, generated reverse | 1.34% | 2.34% | 4.23% | 84,947 |
| D, swap with copied spectra (one pair, DIA-NN mutation fallback) | 0.69% | 1.36% | 2.80% | 86,848 |
| Shipped swap (this branch) | 0.68% | 1.38% | 2.79% | 87,083 |

- Against generated reverse: 0.96 points less over-optimism at q 1%, and 2.5% more precursors at a true 1% FDP.
- Tail ratio (entrapment targets over entrapment decoys above the decoy score quantile): 1.23 at the top 1% and
  1.29 at the top 0.1%, against B's 1.58 / 1.87 and D's 1.26 / 1.32. The remaining optimism is the copied
  spectrum's (predicted-spectrum decoys, arms E, read 0.85-0.86%).
- Per-file medians (every 10th file): FDP 1.18% at run q 1% (range 1.01-1.37%); D 1.11%, B 1.83%.
- Readouts: `arm-fdp-swapgen.log`, `decoyarm-diag-swapgen.log`, `decoyarm-perfile-swapgen.log` in
  `ai/.tmp/sessions/20261121-tdp43/`. Run folder trimmed to every 10th file's scores and features (180 to 20 GB).

### 2026-12-26 - Swap made an option; reverse stays the default

- Decision: one dataset is not enough to change the default. Swap stays in as `--decoy-method swap` (Osprey) and
  `-swap_decoys` (CarafeSharp, Java fork); everything defaults to reverse, so the regression results do not change
  and the `--fasta` subset tests run unpinned again.
- CarafeSharp: the Carafe comparisons are back to the reversed references; four `-swap_decoys` fixture builds
  (train, lib, lib-nogate, foreign) compare swap decoys with the fork's. All 33 builds byte-identical with the fork
  (outputs in `D:/Users/brendanx/test/carafe-optin-parity`).
- Code review (medium) findings: fixed the planner's label order (reversal before swap, in both implementations),
  the `--fasta` mapping (`== DecoyMethod.Swap`), and two `DecoyGenerator` doc comments. Moot with the reverse
  default: the SearchIdentity cache-key change. Dropped: the duplicated swap rule in Osprey and CarafeSharp (the
  Osprey copy also maps modifications and fragments; the byte comparison covers CarafeSharp's), the repeated
  target ladder per candidate (swap is opt-in), and ja/zh entries (new strings go in English only, as in other
  Osprey PRs).
- Java fork: bd35c1c (local) makes swap opt-in; mvn test 179 run, 0 failures.

### 2026-12-26 - Full regression passes unchanged

`regression-parallel.ps1 -Dataset All` on 8d3c263cff: 49 PASS / 0 FAIL / 0 SKIP in 1 h 14 min, nothing re-recorded
(log `ai/.tmp/sessions/20261121-tdp43/optin-regression-all.log`). Ready for PR on approval.
