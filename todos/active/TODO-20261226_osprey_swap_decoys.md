# Osprey and CarafeSharp: swap decoys (2nd and penultimate residues), default for generated decoys

## Branch Information
- **Branch**: `Skyline/work/20261228_osprey_swap_default` (the default change; merged 2026-12-28 as 5a14504c01, #5200, deleted); the option itself was
  `Skyline/work/20261226_osprey_swap_decoys`, merged 2026-12-27 as 289621bb99 (#5198) and deleted
- **Base**: `master`
- **Status**: Swap is the default for GENERATED decoys on the branch; a `--fasta` library build still reverses.
  Merged (#5200). TODO stays active until the 82-file SEA-AD, TDP-43 and CHS arms are recorded
- **Created**: 2026-12-26
- **Module**: `osprey`
- **PR**: [#5200](https://github.com/ProteoWizard/pwiz/pull/5200) (merged 2026-12-28); earlier [#5198](https://github.com/ProteoWizard/pwiz/pull/5198) (merged 2026-12-27); Java fork [maccoss/Carafe#14](https://github.com/maccoss/Carafe/pull/14)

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

## Test plan: should swap replace reverse as the default?

Written 2026-12-27, revised the same day. Runs after the cohort-tuned library experiment
(`TODO-20261226_osprey_cohort_tuned_library.md`) has finished on each machine, boost off and protein-best both.
This is the "more datasets" item above; it is a plan, not yet a go-ahead for the runs.

**Decision this plan makes**: whether `--decoy-method swap` becomes the default for generated decoys (and
`-swap_decoys` for CarafeSharp library decoys), decided on three Astral cohorts instead of SEA-AD alone.

**Two questions, both needed for a change of default**
1. Calibration and detections: with generated decoys (copied spectra), does swap read closer to the reported q
   than reverse, without losing precursors at a measured FDP of 1%, on all three cohorts?
2. Independence from the entrapment construction: every measurement so far used shuffled entrapment, an anagram
   of its own target. A swap decoy is also a composition-preserving permutation of its target, so its scores may
   track shuffled entrapment more closely than a reversal does, and the measured FDP would then improve because
   the decoys resemble the entrapment, not because the FDR estimate improved. Hypothesis, untested. Foreign-species
   (Arabidopsis) entrapment is not a permutation of anything in the library, so a swap gain that holds against it
   is a real gain; one that shrinks or vanishes is the construction match.

**Arms per cohort**: two entrapment sources by three decoy sources.

| Entrapment | lib (predicted decoys, Carafe default reversal) | gen-reverse | gen-swap |
|---|---|---|---|
| shuffle (the cohort-lib library) | the runs going now; no new run | new search | new search |
| Arabidopsis (new library, same tuned model) | new search | new search | new search |

Same machine assignments as the cohort-tuned experiment:

| Cohort | Machine | cohort-lib library | Comparator run (shuffle, lib arm) |
|---|---|---|---|
| SEA-AD 82 | UW25 | `...-seaadtuned-split-sized-master` | `seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2` |
| TDP-43 163 | UW8 | `...-tdp43tuned-split-sized-master` | `tdp43-163files-libdecoy-r1.0-default-tdp43tuned-split-boostoff`, `...-split-best` |
| CHS 446 | MACS2 | `...-chstuned-split-sized-master` | `chs-446files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`, `...-best` |

**Held equal across arms**: the cohort-lib targets (same RT and fragments, same tuned model), entrapment ratio
1.0, file set, thread and parallel-file settings, model diagnostics on, `-FdrBenchPass both`,
`-KeepScoresParquet`. Within an entrapment row only the decoys differ; within a decoy column only the entrapment.

**Setup**
1. Exe: one snapshot of master at or after 289621bb99 (the #5198 squash), built `-VendorReader` where a machine
   reads .raw directly (UW8, UW25), under `_bin\swapdecoy-<sha>`; the same commit on all three machines. The lib
   arm ran on `cohorttuned-0b33b24ae2`, so first check on two files per cohort that the new exe reproduces its
   per-file first-pass counts. If it does not, re-run the shuffle lib arm on the new exe before comparing.
2. Shuffle gendecoy library per cohort, `target+entrapment-r1.0-<build>-gendecoy`, derived from the cohort-lib
   TSV by dropping the decoy rows and keeping its pairing manifest and `assign.tsv`. No prediction and no GPU.
   Build check: target and entrapment precursor keys, m/z, RT and fragments identical to the cohort-lib TSV.
3. Arabidopsis library per cohort: a Carafe build with the cohort's tuned model and `-entrapment_db <Arabidopsis
   FASTA>` (co-located foreign peptides, absence filter and similarity gate; "Natural (foreign-species)
   entrapment" in `ai/docs/osprey-library-generation-guide.md`), ratio 1.0, predicted decoys, plus its gendecoy
   variant by the same row drop. Needs a GPU for prediction (UW8 built the CHS tuned library). Checks before
   searching:
   - Target rows (keys, m/z, RT, fragments) identical to the shuffle cohort-lib library, so the target side of
     the two rows is the same.
   - The split-sized protein assignment (shared and own halves for the protein-boost readout) applies to foreign
     entrapment: `assign.tsv` and the pairing manifest cover every foreign peptide. Not yet confirmed; if the
     split builder supports only shuffled entrapment, the Arabidopsis row reports combined FDP with boost off only.
   - Co-location rate and the number dropped by the absence filter, against the guide's Stellar figures.
4. Runner: `Run-SeaAd.ps1`, `Run-Tdp43.ps1` and `Run-Chs.ps1` have no decoy-method parameter. Add `-DecoyMethod
   reverse|swap` to the module and all three wrappers (it must reach the banner, the START line and the default
   out-dir name), and confirm it on the `-WhatIf` command line. `Run-Tdp43.ps1` dropped an undeclared `-LinkUpTo`
   without an error on 2026-12-27, so an unconfirmed wrapper argument cannot be trusted. The Arabidopsis library
   must also reach the out-dir name.

**Runs** (each new arm): boost off, then the protein-best re-read with `-LinkUpTo Features -LinkFrom <that run>
-ProteinBoost best`. A different decoy or entrapment set changes Stages 1-4, so each arm is a full search.

| Cohort | One boost-off search (measured, lib arm) | Five new arms, boost off + protein-best re-read each |
|---|---|---|
| SEA-AD 82 | UW25 to report | UW25 to report |
| TDP-43 163 | 10 h 21 min | about 75 h (5 x 10.3 h + 5 re-reads at about 5 h), estimated |
| CHS 446 | about 18 h expected | about 125 h, estimated |

Order on each machine: the Arabidopsis gen-reverse and gen-swap arms first (question 2 is the new one), then the
Arabidopsis lib arm, then the shuffle gen arms. CHS is the long pole; if it has to be cut, cut its protein-best
re-reads before any arm. Ask about pausing Windows Update before starting; D: needs about 270 GB per TDP-43 arm
before trimming, so trim each finished arm before the next.

**Readout** (per cohort, entrapment and boost mode, the decoy arms side by side; pass 2, experiment-wide):
- Calibration: combined, shared-half, own-half and weighted FDP at q 0.5%, 1% and 2%; counting-noise interval;
  tail ratio (entrapment targets over entrapment decoys above the decoy score quantile, top 1% and 0.1%).
- Detections: targets at q 1%; precursors kept at shared-half (weighted under a boost) FDP 1%; proteins at q 1%.
- The swap effect per entrapment: (gen-reverse FDP - gen-swap FDP) at q 1% under shuffle and under Arabidopsis,
  with intervals. Question 2 is answered by whether that difference survives the change of entrapment.
- Per file: first-pass targets at run q 1% (gen arms against lib, all files); per-run FDP medians on every
  10th file. Per-run q union is not experiment FDR; the experiment-wide rows are the ones to quote.
- CHS: the same split by nanoparticle.

**What would change the default**: on all three cohorts and under both boost settings, gen-swap reads closer
to q than gen-reverse at q 1% with no loss of precursors at a measured FDP of 1%, **against Arabidopsis
entrapment as well as shuffled**. SEA-AD on the HeLa-lib already showed 1.38% against 2.34% with 2.5% more
precursors under shuffled entrapment (2026-12-26 entry). Outcomes:
- Swap better under both entrapments on all cohorts: propose swap as the default (a separate PR; regression
  re-recorded; CarafeSharp `-swap_decoys` default decided alongside from the lib-arm results).
- Swap better under shuffle only: the gain is the construction match; reverse stays, and the finding is written
  up here because it also bears on shuffle-entrapment FDP measurements elsewhere.
- Mixed across cohorts, or a detection loss: reverse stays; each such cohort gets its own entry.

- [ ] Exe snapshot of master at or after 289621bb99; two-file lib-decoy check per cohort
- [ ] Shuffle gendecoy library per cohort, build checked
- [ ] Arabidopsis library (predicted decoys and gendecoy variant) per cohort, built with the tuned model; checks above
- [ ] `-DecoyMethod` in the module and three wrappers, confirmed in `-WhatIf`
- [ ] TDP-43 (UW8): five new arms, boost off and protein-best
- [ ] SEA-AD (UW25): the same
- [ ] CHS (MACS2): the same
- [ ] Readout table per cohort (two entrapments by three decoy arms); decision on the default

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

### 2026-12-27 - Merged; kept active for the cohort test plan

PR #5198 merged as 289621bb99 after the Osprey Perf/Regression gate passed on 8d3c263cff (TeamCity build 4326197)
and all 20 GitHub checks were green. Shipped: `--decoy-method reverse|swap` (default reverse) for Osprey-generated
decoys and the `--fasta` digest, and CarafeSharp `-swap_decoys`. The work branch is deleted (local, in the
`pwiz-decoy` worktree, now on master, and remote). This TODO stays in `active/` for the three-cohort test plan
above, which starts after the cohort-tuned library experiment. maccoss/Carafe#14 (the Java fork option) is still open.

### 2026-12-27 - SEA-AD on UW25: setup done (exe, runner, both libraries); arms queued behind the control re-read

- **Exe**: master 289621bb99 built `-VendorReader`, snapshot `D:\test\osprey-runs\_bin\swapdecoy-289621bb99`
  (v26.1.2.361). Two-file lib-decoy check on the tuned split library: 59,574 and 67,434 first-pass targets,
  identical to `cohorttuned-0b33b24ae2`, so the existing shuffle lib arm is the comparator as it stands.
- **Runner**: `-DecoyMethod reverse|swap` added to `OspreyDatasetRun.psm1` and the three wrappers (pwiz-ai
  43f85ab1). It reaches the command line, the banner, START/DONE and the folder name (`...-default-swap<Tag>`),
  and is refused with `-DecoyMode libdecoy`. Confirmed on SEA-AD `-WhatIf`; TDP-43 and CHS only parse-checked here.
  The library is not in the folder name, so it goes in `-Tag` (`-arab-...`, `-shuffle-...`).
- **Shuffle gendecoy library** `target+entrapment-r1.0-20260817-seaadtuned-split-sized-master-gendecoy`: decoy
  rows dropped (`make_gendecoy.py`: ProteinID starting `decoy_`), 3,088,763 precursors kept, kept rows hash
  identical to the source's non-decoy rows; manifest, FASTA and `assign.tsv` hard-linked.
- **Arabidopsis library, built from scratch with the tuned model** (Brendan, 2026-12-27: build with Carafe from
  scratch, do not splice predictions into an existing library), `target+decoy+entrapment-20260817-seaadtuned-arab-split`:
  1. `CarafeSharp --build-entrapment-fasta ... --db uniprot_human_jan2025_yeastENO1_contam_ADpeps.fasta --manifest ...
     --enzyme 2 --miss-c 1 --min-length 7 --max-length 35 --min-pep-charge 2 --max-pep-charge 3 --entrapment
     --entrapment-db UP000006548.fasta --entrapment-ratio 0.5 --entrapment-in-targets 0.5`: 1,391,655 quartets,
     696,175 entrapment peptides on target proteins (Carafe's uniform draw, not the "sized" placement script);
     pool 1,453,694 candidates after 2,608 equal to a target and 1,116 I/L-isobaric were dropped; 99.85% within
     +/-3 m/z of their target. The same digest options with plain `--entrapment` reproduce the 20260817 peptide
     FASTA byte for byte.
  2. `CarafeSharp --db <that FASTA> --o . --model tune.model.zip --device gpu --enzyme NoCut --miss-c 1 --fix-mod 1
     --var-mod 0 --max-var 1 --min-length 7 --max-length 35 --min-pep-mz 400 --max-pep-mz 900 --min-pep-charge 2
     --max-pep-charge 3 --lf-frag-mz-min 200 --lf-frag-mz-max 1960 --lf-top-n-frag 20 --lf-min-n-frag 2
     --lf-frag-n-min 2 --lf-type DIA-NN --mode general`: 6,164,849 precursors in 5 min on the GPU (no `--clip-n-m`).
     CarafeSharp.exe is not in the Osprey build: `Build-CarafeSharp.ps1 -Configuration Release -Torch cuda`.
  3. Check against the shuffle cohort library (`compare_targets.py`): 1,540,312 target precursors in both, identical
     in precursor m/z and fragments, RT within rounding (2 decimals here, 4 there). Cohort only 4,202: 3,989 have
     precursor m/z above 899.5 (inherited from the delivered precursor list; this build's range is strict), 210 are
     from 332 peptides the collision pass dropped here. This build only 379. So the target side is the same to
     0.3%, not identical: Carafe's collision pass depends on the entrapment sequences.
  4. Gendecoy variant `target+entrapment-r1.0-20260817-seaadtuned-arab-split-gendecoy`: 3,082,611 precursors kept.
- Scripts and the library's PROVENANCE: `U:\data\MacCoss\Osprey\swap-decoys-scripts-uw25`.
- **Queued** (`Start-SwapArms.ps1`): Arabidopsis gen-reverse, gen-swap, lib, then shuffle gen-reverse, gen-swap;
  each boost off then the protein-best re-read, parquet trimmed to every 10th file after each arm. It starts when
  the HeLa-tuned control's protein-best re-read ends (about 01:30 on 12/28).
- **Time per arm on UW25** (for the plan's table): boost off 8h 55m sharing the machine at the end, 7h 22m alone
  (12/17); protein-best re-read 8h 29m sharing the machine, alone not yet measured (estimate 4 to 5 h). Five arms
  at about 12 h each: about 60 h.

### 2026-12-27 - SEA-AD on UW25: Arabidopsis smoke tests pass; unpaired entrapment at the m/z range edges

- Two files, 16 threads, `swapdecoy-289621bb99`, boost off (run.logs kept in the UW25 session folder `swap\`):
  gen-swap 62,266 and 70,235 first-pass targets, 74,321 at experiment q 1%, decoys 3,040,469 swapped, 31,611
  reversed, 6,110 cycled, 0 collisions; lib 61,176 and 68,838, 72,504 at experiment q 1%, 99.8% of library decoys
  paired from the manifest. Osprey reports 765,744 of 1,530,267 entrapment peptides on a target protein.
- **Expect this warning on every Arabidopsis library**: `[ENTRAPMENT] Excluded N entrapment peptides with no target
  pair and no known cause` (5,011 gen, 9,792 lib). Cause: a foreign entrapment peptide is not the same mass as its
  target, so at the 400 and 900 m/z edges one of the two has a precursor in range and the other does not. In the
  manifest's 1,391,655 pairs: 1,121,528 have both in the library, 252,473 neither, 9,319 entrapment only, 8,335
  target only (0.8% of the pairs present on either side). Osprey leaves the unpaired entrapment out of the FDRBench
  input and the diagnostics; the 8,335 unpaired targets stay as targets. Shuffle entrapment cannot show this
  (same composition, same mass).
- The five-arm chain is started and waiting for the control's protein-best re-read.

### 2026-12-27 - TDP-43 on UW8: setup done (exe, both libraries, smoke tests); chain not started

- **Exe**: master 289621bb99 built `-VendorReader`, snapshot `D:\test\osprey-runs\_bin\swapdecoy-289621bb99`
  (v26.1.2.361). Two-file lib-decoy check on the TDP-43 cohort-lib: A01 23,731 and A02 20,740 first-pass targets,
  identical to `cohorttuned-0b33b24ae2`, so the shuffle lib arm (`...-tdp43tuned-split-boostoff`, `...-split-best`)
  is the comparator as it stands.
- **Shuffle gendecoy library** `target+entrapment-r1.0-20260817-tdp43tuned-split-sized-master-gendecoy`
  (`make_gendecoy.py`): 3,089,389 precursors kept, kept rows hash-identical to the source's non-decoy rows.
- **Arabidopsis library** `target+decoy+entrapment-20260817-tdp43tuned-arab-split`, UW25's recipe with the TDP-43
  tuned model (`D:\test\osprey-runs\tdp43-plasma-ev\tuned\tune\tune.model.zip`) and UW25's UP000006548.fasta
  (SHA-256 e689e12c...03bb, copied to `D:\test\entrapment\arabidopsis`): 1,391,655 quartets, 696,175 entrapment
  peptides on target proteins (both equal to SEA-AD, same digest and seed); 6,166,204 precursors in 4 min on the GPU.
  Against the shuffle cohort-lib: 1,540,612 target precursors in both, RT and intensities equal to rounding, fragment
  set differs on 2; cohort only 4,211, this build only 441. No `assign.tsv` in this build (placement is in the
  manifest only). Gendecoy variant `target+entrapment-r1.0-20260817-tdp43tuned-arab-split-gendecoy`: 3,083,270
  precursors kept, hash-identical.
- **Smoke tests**, first two files, 16 threads, PerFileScoring, boost off (first-pass targets at run q 1%, A01 / A02):

  | Arm | A01 | A02 | Decoys |
  |---|---|---|---|
  | shuffle lib (exe check) | 23,731 | 20,740 | library |
  | Arabidopsis lib | 23,568 | 21,309 | library |
  | Arabidopsis gen-reverse | 25,216 | 22,655 | 3,036,225 reversed, 46,863 cycled |
  | Arabidopsis gen-swap | 24,316 | 21,956 | 3,045,357 swapped, 31,620 reversed, 6,111 cycled |

  The unpaired-entrapment warning UW25 described appears here too: 4,772 excluded (gen), 9,326 (lib).
  Run folders `D:\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-2files-*-arab-smoke2` and `...-tdp43tuned-split-exe2`.
- **Runner**: `-DecoyMethod` confirmed on `Run-Tdp43.ps1 -WhatIf` for the shuffle gen arms (command line, banner,
  folder `...-gendecoy-r1.0-default-<method>-shuffle-swapdecoy-289621bb99`).
- **Chain** `ai/.tmp/sessions/20261129-tdp43-uw8/swap/Start-SwapArms.ps1` (UW25's, adapted: `-LibraryDir`, 32
  threads, 2 files at once): the plan's order, boost off then the protein-best re-read, trim to every 10th file.
  Not started: about 75 h on UW8, waiting for a go-ahead.

### 2026-12-27 - TDP-43 on UW8: five-arm chain started 20:54

Go-ahead given; Windows Update on UW8 is paused until 12/30. `Start-SwapArms.ps1` (chain pid 148860) began with
Arabidopsis gen-reverse, boost off; progress in `ai/.tmp/sessions/20261129-tdp43-uw8/swap/chain-swap-arms.log`,
per-run console logs beside it. About 75 h expected, so the last arm ends around 12/31, after the update pause.

### 2026-12-28 - CHS on MACS2: exe and shuffle gendecoy library ready; chain queued behind the tuned re-read

- Exe `D:\Users\brendanx\test\osprey-runs\_bin\swapdecoy-289621bb99` built from master 289621bb99 (Osprey
  v26.1.2.361, the same version as the UW25 and UW8 snapshots).
- **Shuffle gendecoy library** `target+entrapment-r1.0-20260817-chstuned-split-sized-master-gendecoy`
  (`make_gendecoy.py`): 3,089,120 precursors kept, 3,088,480 decoys dropped, none in both; kept rows hash-identical
  to the source's non-decoy rows (sha256 ee10abcd...16d5).
- The shuffle libdecoy arm is the cohort-tuned CHS run already made (`chs-446files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`
  and its `-best` re-read); the other five arms are new, as on the other cohorts.
- `Run-Chs.ps1 -DecoyMode gendecoy -DecoyMethod reverse -WhatIf` resolves the library, `--decoy-method reverse`
  and all 446 cached inputs.
- Chain `Start-ChsSwapArms.ps1` (UW25's script adapted to CHS, in `ai/.tmp/sessions/20261121-tdp43/swap/` on
  MACS2) waits for the tuned protein-best re-read, then runs the five arms in the plan's order, each boost off and
  then protein best (about 125 h). It stops before an arm when D: has under 1,000 GB free.
- **Arabidopsis library** built on UW8 (entry below) and copied to MACS2 `lib/astral`: both folders match their
  SHA256SUMS (their SHA256SUMS files have CRLF line ends; strip them before `sha256sum -c`). `-WhatIf` resolves
  the libdecoy and gen-swap Arabidopsis arms. No separate two-file smoke test on MACS2: the tuned re-read holds the
  machine, and the chain's first arm stops at once on a load or pairing error.

### 2026-12-28 - CHS Arabidopsis library built on UW8 for MACS2

MACS2 has no GPU, so UW8 built it (script `ai/.tmp/sessions/20261129-tdp43-uw8/swap/Start-ChsArabLibrary.ps1`,
the TDP-43 recipe with `D:\test\osprey-runs\chs-seer\tuned\tune\tune.model.zip`).
- `target+decoy+entrapment-20260817-chstuned-arab-split`: 1,391,655 quartets, 696,175 entrapment peptides on target
  proteins (same FASTA and manifest as SEA-AD and TDP-43); 6,165,619 precursors in 6 min on the GPU, alongside the
  TDP-43 search. Against `...-chstuned-split-sized-master`: 1,540,490 target precursors in both, no differences
  beyond rounding; cohort only 4,210, this build only 393. No `assign.tsv`.
- `target+entrapment-r1.0-20260817-chstuned-arab-split-gendecoy`: 3,082,984 precursors kept, hash-identical rows.
- Both copied to `U:\data\MacCoss\Osprey\cohort-tuned\chs\` with a `SHA256SUMS` file in each folder.
- Not smoke-tested on UW8 (no CHS raw files here); MACS2 to run the two-file smoke tests.

### 2026-12-28 - SEA-AD on UW25: 8-file matrix, boost off, 2 entrapments x 4 decoy sources (night session)

No 82-file arm could finish overnight, so the first 8 SEA-AD files were searched eight ways on `swapdecoy-289621bb99`,
30 threads, boost off, `-FdrBenchPass both`. All four libraries per entrapment come from one recipe (the from-scratch
CarafeSharp build above, tuned model, `--entrapment-ratio 0.5 --entrapment-in-targets 0.5`): `...-arab-split`,
`...-arab-split-swap` (`--swap-decoys`), `...-shuf-split`, `...-shuf-split-swap`, and the gendecoy variants of the
two reverse builds. **lib-swap is the arm the plan lacked**: it is what a CarafeSharp `-swap_decoys` default means.
Runs: `D:\test\osprey-runs\sea-ad\runs\seaad-raw-8files-*-m8-<arm>`; table `matrix8-off.tsv`, `readout.py` and
`Start-Matrix8.ps1` in `U:\data\MacCoss\Osprey\swap-decoys-scripts-uw25`.

Pass 2, experiment-wide. T = real targets, E = entrapment; combined FDP = E(1+1/r)/(T+E).

| Entrapment | Decoys | T at q 1% | E | FDP q 0.5% | FDP q 1% | FDP q 2% | T at FDP 1% | Protein groups / entrapment groups at protein q 1% |
|---|---|---|---|---|---|---|---|---|
| Arabidopsis | gen-reverse | 84,633 | 936 | 1.26 | 2.19 | 4.08 | 77,030 | 6,970 / 108 (3.06%) |
| Arabidopsis | gen-swap | 82,045 | 604 | 0.80 | 1.46 | 2.74 | 78,659 | 6,746 / 56 (1.65%) |
| Arabidopsis | lib-reverse | 80,316 | 471 | 0.62 | 1.17 | 2.17 | 78,904 | 6,685 / 38 (1.13%) |
| Arabidopsis | lib-swap | 79,415 | 410 | 0.54 | 1.03 | 2.11 | 79,259 | 6,474 / 41 (1.26%) |
| shuffle | gen-reverse | 84,063 | 818 | 1.01 | 1.93 | 3.80 | 78,117 | 6,815 / 49 (1.43%) |
| shuffle | gen-swap | 81,319 | 503 | 0.57 | 1.23 | 2.69 | 79,753 | 6,528 / 19 (0.58%) |
| shuffle | lib-reverse | 78,780 | 333 | 0.33 | 0.84 | 1.97 | 80,060 | 6,452 / 6 (0.19%) |
| shuffle | lib-swap | 78,762 | 337 | 0.31 | 0.85 | 1.88 | 80,169 | 6,369 / 7 (0.22%) |

- **Generated decoys: swap is better under both entrapments by the same amount.** FDP at q 1% drops 0.73 points
  under Arabidopsis and 0.70 under shuffle; real targets at a measured FDP of 1% rise 2.1% in both. The shuffle
  result is therefore not a construction match. Protein-level entrapment at protein q 1% roughly halves
  (108 to 56 groups, 49 to 19); the 3 to 4% more protein groups reverse reports come with twice the entrapment.
- **Library decoys (Carafe): a small precursor gain, a protein-group cost.** Under Arabidopsis swap reads 1.03%
  against 1.17% with 0.4% more targets at FDP 1%; under shuffle the two are the same (0.85 / 0.84, +0.1%). But swap
  passes 3.2% fewer protein groups under Arabidopsis (6,474 against 6,685) and 1.3% fewer under shuffle with the
  same number of entrapment groups (41 / 38, 7 / 6), and the same at protein q 2% (6,847 / 72 against 6,986 / 75).
  So for predicted decoys the case for a Carafe default is not made at 8 files, boost off.
- Generated swap closes most of the gap to predicted decoys: 78,659 against 78,904 at FDP 1% (Arabidopsis).
- Shuffle reads lower than Arabidopsis for the same decoys here, the opposite of the library guide's note.
  Not investigated.
- **Readout trap for every gen arm on a split library**: with generated decoys Osprey does not read the pairing
  manifest (it warns so), and recognises entrapment only by the `_p_target` accession. The entrapment placed on
  target proteins is written as targets in `fdrbench.pass*.tsv.pairing.tsv` and the diagnostics, so Osprey's own
  FDP for a gen arm is the own half only. Label from the LIBRARY manifest instead (`readout.py <run>@<library>`).
- Caveats: 8 files, one cohort, boost off; half-FDP columns and the pass 1 table are in the tsv files. The
  protein-best re-reads of the eight arms are running; the five 82-file arms restart behind them.

### 2026-12-28 - Why swap helps generated decoys: the inherited spectrum is far closer to a real prediction

Brendan's explanation: targets and entrapment always carry Carafe predictions; a generated decoy keeps its target's
intensities and only moves the fragment m/z, so the method that changes less of the sequence leaves an inherited
spectrum closer to what that sequence would really produce. Measured on the SEA-AD libraries that hold Carafe's own
prediction for each decoy (`copied_vs_predicted.py`, 1 pair in 20, about 77,000 precursor pairs each, comparing the
target's intensities with the prediction for its decoy by ion type, number and charge):

| Decoy sequence | Residues unchanged in place | Cosine, mean / median / 10th pct | Top-6 ions in common |
|---|---|---|---|
| reversed | 18% | 0.44 / 0.45 / 0.03 | 2.6 of 6 |
| swap | 83% | 0.84 / 0.94 / 0.55 | 4.7 of 6 |

- A reversed generated decoy carries a spectrum that resembles its own predicted spectrum little (median cosine
  0.45, a tenth below 0.03); a swap decoy's inherited spectrum is nearly its prediction (median 0.94).
- This accounts for the matrix: a large swap effect with generated decoys under both entrapments, and little or
  none with library decoys, where both methods are predicted. It assumes the generator keeps ion labels in place
  when it copies intensities (same ion type and number), as described in `01-decoy-generation.md`.

### 2026-12-28 - Relation to Demichev's decoy argument (EMBO Targeted Proteomics course, Barcelona, 8-13 Nov 2026)

From the slides only (47 pages; the decoy slides are figures with one-line captions, so what was said aloud is not
recorded here). Slides 16-19, "Regular decoys can miss close alternatives" and "DIA-NN 2.0+: peptidoform confidence":
- Candidate PEPTIDEK, regular decoy PEDITPEK (rearranged middle), drawn with a different fragment intensity pattern
  and labelled "Not similar"; the realistic wrong answer is PAPTIDEK "from another human protein", labelled "Similar".
- "The same limitation can affect entrapment: C. elegans peptides may not resemble the human peptides that generate
  false matches."
- DIA-NN's answer is a single-mutation decoy (PEPTMDEK), drawn with the SAME intensity pattern as the candidate: "A
  single-residue mutation can produce a decoy that matches the same spectrum as the target."
- Slide 30 lists entrapment's limits: a global control only, inadequate for PTMs, and "does not work with certain
  classes of deep learning pre-trained on human data".

**Same principle, different argument.** Both say a decoy should be a minimal change to its target. His reason is
what the null has to model: real false matches are close relatives of true peptides, so a rearranged decoy is too
unlike them and under-counts that class (he frames it as peptidoform confidence). Ours is narrower and mechanical:
a generated decoy inherits its target's intensities, and the measurement above shows those intensities stay
realistic only if most of the sequence stays in place (cosine to Carafe's own prediction 0.94 median for swap,
0.45 for reversal; 83% against 18% of residues unchanged). His slide 19 draws exactly that picture, a decoy with
the target's intensity pattern; a swap is two residues exchanged where his is one residue replaced.

What his argument adds that our test cannot see: both of our entrapments (shuffled and Arabidopsis) are unrelated
to the human peptides present, so neither measures the close-alternative errors he describes. The matrix shows swap
is better calibrated against unrelated false matches; it says nothing about near-neighbour ones. His point is also
a reason the library-decoy result need not close the question: predicting a reversed decoy fixes the realism of
its spectrum, not its distance from the targets.

### 2026-12-28 - Decision (Brendan): swap becomes the generated-decoy default; library decoys stay reversed

- **Generated decoys (`DecoyGenerator`, `--decoy-method`)**: default changes to swap. Basis: the 8-file SEA-AD
  matrix (better under shuffled and Arabidopsis entrapment by the same amount, precursor and protein level), the
  measured reason (an inherited spectrum stays close to Carafe's prediction only when most of the sequence stays in
  place), and consistency with DIA-NN's minimal-change decoys.
- **Library decoys (CarafeSharp `-swap_decoys`)**: stay reversed. Predicted decoys have nothing for swap to fix, and
  the matrix showed no precursor gain under shuffle and fewer protein groups under both entrapments.
- **The three-cohort test plan is called off.** No further 82-file SEA-AD, TDP-43 or CHS swap arms are needed;
  UW8 and MACS2 can stop theirs. On UW25 the queued 82-file chain was cancelled; only the 8-file protein-best
  re-reads are finishing.
- **Next (UW25 session, new branch from master)**: `OspreyConfig.DEFAULT_DECOY_METHOD = Swap`; re-record the
  regression goldens that use generated decoys; adjust the subset unit tests, whose 337-target fixture turns on a
  few ranks at q 1% (the early cutoff of 100 detections); docs and help text.

### 2026-12-28 - MACS2: CHS swap arms stopped

- The CHS chain (`Start-ChsSwapArms.ps1`, five arms) was stopped at 07:00, 1 h 50 min into its first arm
  (Arabidopsis gen-reverse, boost off); the partial run folder (74 GB) was deleted. No CHS swap numbers exist.
- Kept on MACS2 for any later use: the exe snapshot `_bin\swapdecoy-289621bb99`, and the CHS libraries
  `target+decoy+entrapment-20260817-chstuned-arab-split`, `target+entrapment-r1.0-20260817-chstuned-arab-split-gendecoy`
  and `target+entrapment-r1.0-20260817-chstuned-split-sized-master-gendecoy` under `lib\astral`.

### 2026-12-28 - MACS2: three CHS arms against the current best configuration

Requested after the plan was called off, to see what a user would get with each choice. Every arm is compared with
the existing shuffle-entrapment library-decoy (reversed) cohort-tuned run on CHS: 85,636 precursors protein-best,
74,286 boost off (cohort-tuned TODO). The only Osprey change between that run's master (0b33b24ae2) and the swap
build (289621bb99) is #5198, which kept the reverse default and its regression output.

| Arm | Library | Decoys |
|---|---|---|
| shuffle-gen-swap | `target+entrapment-r1.0-20260817-chstuned-split-sized-master-gendecoy` | generated, swap (the new default) |
| arab-lib | `target+decoy+entrapment-20260817-chstuned-arab-split` | library, reversed |
| arab-gen-swap | `target+entrapment-r1.0-20260817-chstuned-arab-split-gendecoy` | generated, swap |

Each arm runs boost off and then a protein-best re-read, in that order. Started 07:10 with `Start-ChsSwapArms.ps1 -NoWait -Only
shuffle-gen-swap,arab-lib,arab-gen-swap`, about 25 h an arm.

**Purpose and scope (2026-12-28)**: the same three arms on all three cohorts, to choose what to recommend for general
use: (1) entrapment, shuffled or another organism; (2) decoys, library-predicted or generated with swap. Generated
decoys once gave over 10% FDP, which is why users have been told to let Carafe predict all decoys; these runs measure
the current difference. Readout per arm, boost off and protein-best: real precursors at q 1% and the coverage-weighted
shared-half FDP, against each cohort's shuffle library-decoy cohort-tuned run (SEA-AD
`seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`, TDP-43 `tdp43-163files-libdecoy-r1.0-default-tdp43tuned-split-*`,
CHS `chs-446files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`). SEA-AD on UW25, TDP-43 on UW8, CHS on MACS2.

### 2026-12-28 - TDP-43 on UW8: Arabidopsis generated-reverse, boost off; all five arms kept

- **Scope**: Brendan confirmed the UW8 chain keeps all five arms. Three of them are the arms of the entry above
  (`arab-gen-swap`, `arab-lib`, `shuffle-gen-swap`); the two generated-reverse arms stay as references.
- **Arm 1 of 5, Arabidopsis entrapment, generated reverse decoys, boost off**: exit 0, 20:54 to 06:36 (9 h 42 min).
  Run `D:\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-gendecoy-r1.0-default-reverse-arab-swapdecoy-289621bb99`.
  Labelled from the library manifest, experiment-wide pass 2 (`reclass-arab-gen-reverse-off.log` in the session folder):

  | q | real precursors | entrapment (shared / own) | combined FDP | shared-half | own-half |
  |---|---|---|---|---|---|
  | 0.5% | 63,704 | 473 (250 / 223) | 1.47% | 1.55% | 1.39% |
  | 1% | 67,717 | 912 (472 / 440) | 2.65% | 2.73% | 2.57% |
  | 2% | 71,622 | 1,653 (832 / 821) | 4.50% | 4.52% | 4.49% |

  For comparison, the shuffle library-decoy cohort-tuned run, boost off: 62,461 at q 1%, shared-half 0.91%.
- **Osprey's own diagnostics are wrong for this arm**, as UW25 recorded for SEA-AD: with generated decoys the pairing
  manifest is not read, so entrapment placed on target proteins is counted as targets (JSON: 68,094 targets, 434
  entrapment, combined 2.55%, entrapment ratio 0.3312, no placement split). The search and q-values are unaffected.
- **Check of the offline labelling**: the same script on the library-decoy boost-off run gives 0.96 / 0.91 / 1.01%
  (combined / shared / own) at q 1%, against Osprey's 0.96 / 0.91 / 1.00% (`reclass-validate.log`).
- The protein-best re-read of this arm started 06:36; four arms follow, about 15 h each, ending around 12/31.

### 2026-12-28 - Default change implemented on Skyline/work/20261228_osprey_swap_default (UW25)

- `OspreyConfig.DEFAULT_DECOY_METHOD = Swap` (generated decoys). New `DEFAULT_LIBRARY_BUILD_DECOY_METHOD = Reverse`
  and `LibraryBuildDecoyMethod` (the given `--decoy-method`, else reverse), read by
  `LibraryBuildWorkflow.DigestSettings`. `--decoy-method` given still applies to both paths.
- Help text and the three help pages regenerated; `docs/01-decoy-generation.md` states both defaults, the reason
  and the numbers.
- Unit tests 685/685, inspection clean. Tests changed: the four that pin the default, and the batch test.
- **Subset tests needed no floor change.** With swap the Stellar subset reports 162 precursors (177 reversed, floor
  140) and the Astral subset 180 (144 reversed, floor 120); the `--fasta` subset tests stay on reversal with the
  build. Comments updated with the measured counts.
- **Goldens re-recorded** (`regression-parallel.ps1 -Dataset All -CreateGolden`, 43m 51s, PASSED):
  Stellar 43,243 to 41,908 precursors (-3.1%), Astral 135,151 to 131,452 (-2.7%), StellarGenDecoyEntrap 41,124 to
  40,260 (-2.1%). StellarLibDecoy: no content change, as expected.
- **StellarGenDecoyEntrap FDP barely moves**: pass 2 combined 0.293% to 0.278%, paired 0.266% to 0.246%. On
  unit-resolution Stellar generated decoys were already well under 1%, so here swap costs 2.1% of precursors
  without a calibration problem to fix. The benefit measured so far is on Astral (SEA-AD).
- `/code-review medium`: one finding, kept as a comment fix: with no `--decoy-method` the C# search no longer
  matches Rust's generated decoys or its `decoy_method` hash term. `SearchIdentity`'s comment now says a comparison
  with Rust passes `--decoy-method reverse`. `ai/scripts/Osprey/Compare/Compare-EndToEnd-Crossimpl.ps1` does not
  pass it yet (cross-implementation comparisons have ended; not edited, no Rust build here to test it).
- Final source: pre-commit gate 685/685 and inspection clean; `regression-parallel.ps1 -Dataset All` against the
  re-recorded goldens 49 PASS / 0 FAIL in 1h 30m (the machine was shared with 8-file searches).

### 2026-12-28 - SEA-AD on UW25: 8-file matrix, protein-best re-reads (all eight exit 0)

`-LinkUpTo Features` from each boost-off arm. Pass 2; table `matrix8-best.tsv` on the share.

| Entrapment | Decoys | T at q 1% | E | Combined FDP | Shared-half FDP | T at combined FDP 1% | Protein groups / entrapment groups |
|---|---|---|---|---|---|---|---|
| Arabidopsis | gen-reverse | 91,395 | 670 | 1.45 | 1.76 | 88,211 | 7,076 / 74 |
| Arabidopsis | gen-swap | 89,207 | 423 | 0.94 | 1.20 | 89,875 | 6,903 / 41 |
| Arabidopsis | lib-reverse | 88,497 | 313 | 0.71 | 0.96 | 91,563 | 6,792 / 24 |
| Arabidopsis | lib-swap | 87,840 | 300 | 0.68 | 0.92 | 90,983 | 6,651 / 24 |
| shuffle | gen-reverse | 91,418 | 630 | 1.37 | 1.78 | 89,222 | 6,884 / 28 |
| shuffle | gen-swap | 89,163 | 387 | 0.87 | 1.20 | 90,329 | 6,833 / 15 |
| shuffle | lib-reverse | 87,728 | 275 | 0.63 | 0.92 | 91,452 | 6,669 / 3 |
| shuffle | lib-swap | 88,154 | 299 | 0.68 | 0.98 | 91,345 | 6,658 / 6 |

- Same conclusions as boost off. Generated: swap reads about a third lower under both entrapments and keeps 1.9%
  (Arabidopsis) and 1.2% (shuffle) more targets at a measured FDP of 1%. Library: reverse and swap read the same,
  with reverse 0.6% and 0.1% ahead at equal error and 2.1% ahead in protein groups under Arabidopsis.
- Generated swap against library reverse at equal error: -1.8% (Arabidopsis), -1.2% (shuffle); boost off it was
  -0.3% and -0.4%. The three 82-file arms started 09:35 (`Start-ThreeArms.ps1`: shuffle-gen-swap, arab-lib,
  arab-gen-swap, each boost off then protein-best) measure this at full scale.

### 2026-12-28 - TDP-43 on UW8: Arabidopsis generated-reverse, protein-best; readout script

- **Arm 1 of 5 complete** (exit 0, re-read 06:36 to 11:39); arm 2 (`arab-gen-swap`) started 11:39. Summary outputs
  of both folders copied to `U:\data\MacCoss\Osprey\tdp43-plasma-ev\runs\`.
- **Readout** (`weighted_fdp.py` in the session folder `swap\`): unique real precursors by best q per precursor from
  `fdrbench.pass2.tsv`, classes from the library manifest, coverage-weighted FDP = (E + W / r_shared) / (T + E) with
  W summed over shared-half hits as 1 - accepted / scored real precursors of the host protein. Checked on the two
  baseline runs: 0.92% and 1.05% against 0.92% and 1.07% in Osprey's diagnostics (`weighted-validate.log`).
- **Experiment-wide, pass 2, q 1%** (`weighted-arab-gen-reverse-{off,best}.log`):

  | Run | Real precursors | Entrapment (shared / own) | Shared-half | Weighted | Protein groups |
  |---|---|---|---|---|---|
  | Arabidopsis, generated reverse, boost off | 67,717 | 912 (472 / 440) | 2.74% | 2.62% | 5,094 |
  | Arabidopsis, generated reverse, protein-best | 75,276 | 642 (551 / 91) | 2.89% | 1.93% | 5,180 |
  | Baseline: shuffle, library decoys, boost off | 62,133 | 299 (142 / 157) | 0.91% | 0.92% | 4,667 |
  | Baseline: shuffle, library decoys, protein-best | 72,146 | 311 (301 / 10) | 1.66% | 1.05% | 4,961 |

  Protein groups are from Osprey's `proteinEntrapment` at q 1%; on the generated-decoy arm its entrapment groups
  (71 and 44) count only the entrapment on its own proteins.
- Generated reverse decoys on Arabidopsis entrapment give about 5,600 (boost off) and 3,100 (protein-best) more
  precursors than the baseline at roughly twice to three times the measured FDP, so the gain is not comparable until
  the swap and library-decoy arms on the same entrapment are in.

### 2026-12-28 - SEA-AD on UW25, 82 files: shuffle entrapment, generated swap decoys, boost off

Arm 1 of 3 (`Start-ThreeArms.ps1`), exit 0, 09:35 to 17:35 (8h 0m). Run
`D:\test\osprey-runs\sea-ad\runs\seaad-raw-82files-gendecoy-r1.0-default-swap-shuffle-swapdecoy-289621bb99`; outputs copied
to `U:\data\MacCoss\Osprey\swap-decoys\sea-ad\`. Labelled from the library manifest, pass 2, my estimator
(`three-arms-off.tsv` on the share). Baseline: `seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`.

| Decoys | T at q 1% | E | Combined FDP | Shared-half | Own-half | T at combined FDP 1% | T at shared-half FDP 1% | Protein groups / entrapment groups |
|---|---|---|---|---|---|---|---|---|
| generated swap | 93,344 | 614 | 1.31 | 0.94 | 1.03 | 90,481 | 94,001 | 6,777 / 58 |
| library reverse (baseline) | 90,801 | 423 | 0.93 | 0.74 | 0.65 | 91,572 | 94,393 | 6,721 / 15 |

- At q 1% generated swap reports 2.8% more real precursors, with combined FDP 1.31% against 0.93%.
- At equal measured error it is 1.2% behind (combined) or 0.4% behind (shared-half): close to the 8-file result.
- Entrapment protein groups at protein q 1%: 58 against 15. The protein-level reading is the weaker side.
- The protein-best re-read started 17:35.

### 2026-12-28 - Merged

PR #5200 merged as commit 5a14504c01 (TeamCity Perf/Regression build 4326516 passed). Generated decoys now default
to swap; a `--fasta` library build still reverses; goldens for Stellar, Astral and StellarGenDecoyEntrap re-recorded.
Not done: `Compare-EndToEnd-Crossimpl.ps1` does not pass `--decoy-method reverse`. This TODO stays in `active/`
while the three-arm runs on UW25, UW8 and MACS2 are still being recorded here.

### 2026-12-28 - TDP-43 on UW8: Arabidopsis generated-swap, boost off

- **Arm 2 of 5, boost off**: exit 0, 11:39 to 21:32 (9 h 53 min); protein-best re-read started 21:32.
  Run `D:\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-gendecoy-r1.0-default-swap-arab-swapdecoy-289621bb99`,
  readout `weighted-arab-gen-swap-off.log` in the session folder `swap\`.
- **Experiment-wide, pass 2, q 1%, Arabidopsis entrapment, boost off**:

  | Generated decoys | Real precursors | Entrapment (shared / own) | Combined | Shared-half | Weighted | Protein groups |
  |---|---|---|---|---|---|---|
  | reverse | 67,717 | 912 (472 / 440) | 2.65% | 2.74% | 2.62% | 5,094 |
  | swap | 64,787 | 528 (279 / 249) | 1.61% | 1.70% | 1.61% | 4,836 |

- Swap removes 384 of 912 entrapment precursors (42%) and 2,930 real precursors (4.3%); measured FDP falls from
  2.6% to 1.6% but stays above the 1% threshold. At q 0.5% swap gives 60,820 at 0.89% weighted.

### 2026-12-29 - TDP-43 on UW8: Arabidopsis generated-swap, protein-best

- **Arm 2 of 5 complete** (exit 0, re-read 21:32 to 02:45); arm 3 (`arab-lib`, library decoys) started 02:45.
  Run `...\runs\tdp43-163files-gendecoy-r1.0-default-swap-arab-swapdecoy-289621bb99-best`, readout
  `weighted-arab-gen-swap-best.log` in the session folder `swap\`; summary outputs of both folders copied to
  `U:\data\MacCoss\Osprey\tdp43-plasma-ev\runs\`.
- **Experiment-wide, pass 2, q 1%, Arabidopsis entrapment**:

  | Generated decoys | Boost | Real precursors | Entrapment (shared / own) | Shared-half | Weighted | Protein groups |
  |---|---|---|---|---|---|---|
  | reverse | off | 67,717 | 912 (472 / 440) | 2.74% | 2.62% | 5,094 |
  | swap | off | 64,787 | 528 (279 / 249) | 1.70% | 1.61% | 4,836 |
  | reverse | protein-best | 75,276 | 642 (551 / 91) | 2.89% | 1.93% | 5,180 |
  | swap | protein-best | 73,801 | 444 (391 / 53) | 2.09% | 1.37% | 5,051 |

- Protein-best with swap: 1,475 fewer real precursors than reverse (2.0%) and 198 fewer entrapment (31%); weighted
  FDP 1.37% against 1.93%. At q 0.5% swap protein-best gives 69,969 at 0.76% weighted.

### 2026-12-29 - SEA-AD on UW25, 82 files: arm 1 protein-best is NOT comparable; arm 2 boost off done

- **Chain**: shuffle-gen-swap protein-best exit 0 (17:35 to 22:06, 4h 31m); arab-lib boost off exit 0 (22:06 to
  06:14, 8h 8m); arab-lib protein-best running since 06:14; arab-gen-swap follows.
- **Defect in the shuffle-gen-swap arm (affects any machine using a gendecoy variant of a `split-sized` cohort
  library)**: in `target+decoy+entrapment-20260817-seaadtuned-split-sized-master` the library TSV carries EVERY
  entrapment precursor on a `_p_target` accession (1,131,396 `_p_target` peptides, 1,131,643 others); the placement
  of half of them on target proteins exists only in the pairing manifest. With generated decoys Osprey does not read
  the manifest, so all entrapment sits on entrapment-only proteins. The from-scratch libraries (`shuf-split`,
  `arab-split`) have the placement in the TSV itself (564,473 `_p_target`, 1,694,856 others) and are not affected.
- **Consequence**: boost off is unaffected at the precursor level (table of 12/28 stands; its 58 entrapment protein
  groups are all entrapment-only proteins). Protein-best is not comparable with the baseline: protein FDR removes
  the entrapment-only proteins, so entrapment at q 1% falls from 614 to 102 and the FDP reads 0.19%, an artefact.
  Do not use `...-swap-shuffle-swapdecoy-289621bb99-best` for FDP. It reports 108,971 real precursors and 7,050
  protein groups at q 1% (baseline 101,322 and 6,905), with no valid error measurement beside them.
- **arab-lib, boost off** (`seaad-raw-82files-libdecoy-r1.0-default-arab-swapdecoy-289621bb99`, labelled from the
  library manifest, pass 2): 91,875 real precursors at q 1%, 571 entrapment, combined FDP 1.24%, shared-half 0.92%,
  own-half 0.94%; 89,412 at combined FDP 1%, 92,606 at shared-half FDP 1%; 6,881 protein groups, 45 entrapment.

### 2026-12-29 - Plan change (Brendan): shuffle arms use a FROM-SCRATCH library on every machine

Brendan's decision after the defect above: take the most valid, least error-prone route. No editing of an existing
library's protein column. On each cohort the shuffle comparison becomes TWO arms on one from-scratch library:

1. `shuf-lib`: the from-scratch shuffle `-split` library with its predicted (reversed) decoys, `--decoys-in-library`.
2. `shuf-gen-swap`: the same library with the `decoy_` rows dropped (`make_gendecoy.py`), `--decoy-method swap`.

Each boost off, then protein-best (`-LinkUpTo Features`). The old `shuffle-gen-swap` arm on a `split-sized` cohort
library is retired: its boost-off precursor numbers stand, its protein-level and protein-best numbers do not.

- **Why from scratch**: CarafeSharp writes the placement into the library TSV (shared-half entrapment carries the
  target protein's accession), so it survives when Osprey ignores the pairing manifest. Recipe: the 12/27 setup entry
  above (`--build-entrapment-fasta ... --entrapment --entrapment-ratio 0.5 --entrapment-in-targets 0.5`, no
  `--entrapment-db`, then the prediction stage with the cohort's tuned model).
- **Check before running** (30 s): in the gendecoy TSV, count distinct peptides whose ProteinID contains `_p_target`.
  SEA-AD from-scratch: 564,473 of 2,259,329 (a quarter: the own half of the entrapment). If it is about half, ALL
  entrapment is on entrapment-only proteins and the library has the defect.
- **Readout**: label from the LIBRARY manifest, not Osprey's fdrbench pairing (`readout.py <label>=<run>@<lib>`).
- **Arabidopsis arms are unchanged** where the Arabidopsis library was built from scratch (same check applies).
- **UW25**: `Start-ShufArms.ps1` queued 07:24 behind the three-arm chain, library
  `target+decoy+entrapment-20260817-seaadtuned-shuf-split` and its `-gendecoy` variant; about 25 h, starting ~23:30.

### 2026-12-29 - TDP-43 on UW8: library placement check; from-scratch shuffle library built; chain unchanged

- **Check** (`check-placement.log` in the session folder `swap\`, distinct non-decoy peptides on a `_p_target` accession):
  `tdp43tuned-arab-split` and its `-gendecoy` variant 565,169 of 2,260,768 (25.0%), not affected;
  `tdp43tuned-split-sized-master` and its `-gendecoy` variant 1,131,437 of 2,263,108 (50.0%), affected.
- **Consequence on UW8**: arms 1 to 3 (Arabidopsis) stand. Arms 4 and 5 of the running chain (`shuffle-gen-reverse`,
  `shuffle-gen-swap`) use the affected library; they have not started. The existing baseline runs
  (`tdp43-163files-libdecoy-r1.0-default-tdp43tuned-split-*`) use library decoys, where the manifest is read.
- **From-scratch shuffle library built** (`Start-ShufLibrary.ps1`, 07:40 to 07:56, the 12/27 recipe without
  `--entrapment-db`): `D:\test\osprey-runs\sea-ad\lib\target+decoy+entrapment-20260817-tdp43tuned-shuf-split`,
  1,391,588 quartets, 6,162,795 precursors; `-gendecoy` variant
  `target+entrapment-r1.0-20260817-tdp43tuned-shuf-split-gendecoy`, 3,081,723 precursors kept, rows hash-identical,
  564,494 of 2,259,401 peptides on `_p_target` (25.0%). Against the cohort library: 1,540,822 targets in both, RT
  and intensity within rounding, 1 fragment-set difference; cohort only 4,001, variant only 164.
- **Ready, not started**: `Start-ShufArms.ps1` (`shuf-lib`, `shuf-gen-swap`, each boost off then protein-best, exe
  `swapdecoy-289621bb99` with `--decoy-method swap` explicit); `-WhatIf` of both arms correct. Replacing arms 4 and 5
  with these waits for Brendan's answer in the UW8 session; the chain continues with arm 3 (`arab-lib`).

### 2026-12-29 - TDP-43 on UW8: decision, the from-scratch shuffle arms replace arms 4 and 5

Brendan approved in the UW8 session (08:20). `Start-Handover.ps1` (session folder `swap\`, log `handover.log`) waits
for arm 3 (`arab-lib`, both legs) to end and be trimmed, stops the five-arm chain before `shuffle-gen-reverse`, and
starts `Start-ShufArms.ps1` (`shuf-lib`, then `shuf-gen-swap`; log `chain-shuf-arms.log`), about 25 h from roughly
18:00 on 12/29. The shuffle generated-reverse reference is dropped.

### 2026-12-29 - CHS on MACS2: library placement check; shuffle-gen-swap protein-best stopped; chain moved to arab-lib

- **Check** (distinct non-decoy peptides on a `_p_target` accession): `target+entrapment-r1.0-20260817-chstuned-split-sized-master-gendecoy`
  1,131,419 of 2,263,077 (50.0%), affected; `...-chstuned-arab-split-gendecoy` and `target+decoy+entrapment-20260817-chstuned-arab-split`
  565,154 of 2,260,720 (25.0%), not affected.
- **shuffle-gen-swap boost off stands** (precursor level, `chs-446files-gendecoy-r1.0-default-swap-shuffle-swapdecoy-289621bb99`):
  T 76,988 at q 1%, E 495, combined 1.28%, T at measured FDP 1% 75,104. Library-decoy baseline
  (`chs-446files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`): T 74,222, 0.95%, 74,452.
- **Its protein-best re-read was stopped** at 08:20 on Brendan's approval (about 60% through; its protein-level numbers would
  have been invalid). Both run folders trimmed to every 10th file's parquet (D: 533 -> 1,053 GB free).
- **Chain relaunched** at 08:22: `Start-ChsSwapArms.ps1 -NoWait -Only arab-lib,arab-gen-swap` (log `chain-chs-swap-arms.log`
  in the session folder `swap\`). Next for CHS: a from-scratch `chstuned-shuf-split` library and the `shuf-lib` / `shuf-gen-swap`
  arms, after the Arabidopsis arms.

### 2026-12-29 - TDP-43 on UW8: Arabidopsis library decoys (arm 3); handover to the from-scratch shuffle arms

- **Arm 3 complete** (exit 0 both legs: boost off 02:45 to 12:43, protein-best re-read 12:43 to 17:44). Runs
  `D:\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-default-arab-swapdecoy-289621bb99` and
  `-best`; readouts `weighted-arab-lib-{off,best}.log` in the session folder `swap\`; summary outputs copied to
  `U:\data\MacCoss\Osprey\tdp43-plasma-ev\runs\`.
- **Handover ran as planned** (`handover.log`): the five-arm chain was stopped at 17:44:48 as it started the old
  `shuffle-gen-reverse` arm, its empty partial folder was removed, and `Start-ShufArms.ps1` started `shuf-lib`
  boost off at 17:44:48 (log `chain-shuf-arms.log`).
- **Experiment-wide, pass 2, q 1%, Arabidopsis entrapment, all three decoy sources**:

  | Decoys | Boost | Real precursors | Entrapment (shared / own) | Shared-half | Weighted | Protein groups (entrapment) |
  |---|---|---|---|---|---|---|
  | library | off | 62,699 | 402 (208 / 194) | 1.32% | 1.26% | 4,792 (41) |
  | generated swap | off | 64,787 | 528 (279 / 249) | 1.70% | 1.61% | 4,836 |
  | generated reverse | off | 67,717 | 912 (472 / 440) | 2.74% | 2.62% | 5,094 |
  | library | protein-best | 72,319 | 319 (295 / 24) | 1.62% | 1.01% | 4,835 (12) |
  | generated swap | protein-best | 73,801 | 444 (391 / 53) | 2.09% | 1.37% | 5,051 |
  | generated reverse | protein-best | 75,276 | 642 (551 / 91) | 2.89% | 1.93% | 5,180 |

- **Library decoys, other thresholds** (real precursors at weighted FDP): boost off q 0.5% 58,224 at 0.64%, q 2%
  67,187 at 2.43%; protein-best q 0.5% 68,442 at 0.56%, q 2% 76,393 at 1.90%.
- **Reading**: the three decoy sources sit on nearly one precursors-against-error curve; they differ in where q 1%
  lands on it. Interpolating the library-decoy points to the generated arms' measured FDP gives about 64,100 at
  1.61% (swap has 64,787, 1% more) and about 67,900 at 2.62% (reverse has 67,717); protein-best about 74,000 at
  1.37% (swap 73,801). So swap is not buying identifications over library decoys, and its q 1% is less
  conservative: 1.6% measured against 1.3% (boost off), 1.4% against 1.0% (protein-best). Reverse is the least
  calibrated of the three at 2.6% and 1.9%.
- Protein groups for the generated arms have no valid entrapment count (Osprey does not read the manifest there),
  so the group columns are not comparable at equal error.

### 2026-12-29 - SEA-AD on UW25, 82 files: Arabidopsis arms, boost off complete

All exit 0. arab-lib protein-best 06:14 to 10:28 (4h 14m); arab-gen-swap boost off 10:28 to 17:40 (7h 12m); its
protein-best re-read started 17:40. Library `target+decoy+entrapment-20260817-seaadtuned-arab-split` (from scratch),
labelled from its manifest, pass 2 (`three-arms-arab.tsv` on the share).

| Arm | T at q 1% | E | Combined FDP | Shared-half | Own-half | T at combined FDP 1% | T at shared-half FDP 1% | Protein groups / entrapment groups |
|---|---|---|---|---|---|---|---|---|
| library decoys, boost off | 91,875 | 571 | 1.24 | 0.92 | 0.94 | 89,412 | 92,606 | 6,881 / 45 |
| generated swap, boost off | 94,003 | 763 | 1.61 | 1.20 | 1.23 | 87,701 | 91,836 | 7,005 / 76 |
| library decoys, protein-best | 103,024 | 406 | 0.79 | 1.08 | 0.10 | 105,503 | 102,200 | 7,016 / 24 |

- Boost off, generated swap against library decoys: +2.3% real precursors at q 1% with FDP 1.61% against 1.24%;
  at equal measured error 1.9% behind (combined) or 0.8% behind (shared-half). The 8-file matrix gave -0.3%.
- The from-scratch shuffle arms (`Start-ShufArms.ps1`) start when the arab-gen-swap re-read ends, about 22:00.

### 2026-12-30 - TDP-43 on UW8: from-scratch shuffle library, library decoys, boost off

- **`shuf-lib` boost off**: exit 0, 12/29 17:44 to 12/30 03:51 (10 h 7 min); protein-best re-read started 03:51.
  Run `D:\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-default-shuf-swapdecoy-289621bb99`,
  library `target+decoy+entrapment-20260817-tdp43tuned-shuf-split`, readout `weighted-shuf-lib-off.log` in the
  session folder `swap\`; summary outputs copied to `U:\data\MacCoss\Osprey\tdp43-plasma-ev\runs\`.
- **Experiment-wide, pass 2, shuffle entrapment, library decoys, boost off**:

  | Library | q | Real precursors | Entrapment (shared / own) | Combined | Shared-half | Weighted | Protein groups (entrapment) |
  |---|---|---|---|---|---|---|---|
  | from-scratch `shuf-split` | 1% | 62,284 | 291 (147 / 144) | 0.93% | 0.94% | 0.91% | 4,728 (15) |
  | baseline `split-sized` | 1% | 62,133 | 299 (142 / 157) | 0.96% | 0.91% | 0.92% | 4,667 |
  | from-scratch `shuf-split` | 0.5% | 58,188 | 131 (65 / 66) | 0.45% | 0.45% | 0.43% | 4,575 (6) |
  | from-scratch `shuf-split` | 2% | 66,839 | 692 (338 / 354) | 2.05% | 2.00% | 1.97% | 4,868 (25) |

- The from-scratch library reproduces the baseline within 0.3% in precursors and 0.03 points in FDP, so it is a
  sound reference for the `shuf-gen-swap` arm that follows.

### 2026-12-30 - TDP-43 on UW8: conserved-homologue caveat on the Arabidopsis numbers (Brendan)

Brendan's caveat: Arabidopsis entrapment includes evolutionarily conserved near-copies of human peptides, which
score like real peptides and are not random matches. Archived finding: "9. THE EARLY FDP SPIKE: conserved
orthologs" in `todos/completed/2026/08/TODO-20260801_decoy_similarity_gate.md` (aldolase, beta-tubulin, Rab).
Measured here with `homolog_check.py` and `homolog_bg.py` (session folder `swap\`; logs `homolog-arab.log`,
`homolog-shuf.log`, `homolog-bg.log`). Near-copy = same length, at most 2 substitutions after I to L, against any
target peptide of the library. Pass 2, q 1%, best q per precursor.

| Arm | Entrapment | Length >= 9 | of which near-copy | Background rate | Combined FDP | Without those |
|---|---|---|---|---|---|---|
| Arabidopsis, library decoys, off | 402 | 330 | 47 (14.2%) | 3.4% | 1.27% | 1.13% |
| Arabidopsis, generated swap, off | 528 | 354 | 53 (15.0%) | 3.2% | 1.62% | 1.46% |
| Arabidopsis, generated reverse, off | 912 | 588 | 73 (12.4%) | 3.1% | 2.66% | 2.45% |
| Arabidopsis, library decoys, protein-best | 319 | 245 | 32 (13.1%) | 3.1% | 0.88% | 0.79% |
| Arabidopsis, generated swap, protein-best | 444 | 333 | 39 (11.7%) | 3.2% | 1.20% | 1.09% |
| Shuffle (from scratch), library decoys, off | 291 | 233 | 7 (3.0%) | 1.9% | 0.93% | 0.91% |

- **The caveat holds**: accepted Arabidopsis entrapment of length 9 and up is a near-copy of a human peptide 4
  times as often as entrapment that was not accepted (12 to 15% against 3%); shuffle shows no such enrichment.
  The same peptides as in the archive appear (`GILAADESTGTIGK(R)`, `EILHIQGGQCGNQIGAK`, `IVLIGDSGVGK`,
  `TVQFVDWCPTGFK`). Background = a sample of scored entrapment not accepted at q 1%.
- **Size**: leaving them out lowers the Arabidopsis FDP by 0.1 to 0.2 points. It does not change the order of the
  three decoy sources, and it is a lower bound (sub-peptides and near-copies of different length are not counted;
  for peptides under 9 residues 85% are within 2 substitutions of some target by chance, so the test says nothing).
- **No spike at the top in this cohort**: the first entrapment precursor is at rank 10,000 or later in every arm,
  and the top 40,000 hold 19 to 20 (14 to 16 of them near-copies), so near-copies dominate the confident end.
- **Separate observation**: the extra entrapment of the generated-decoy arms is concentrated in short peptides.
  Under 9 residues: 72 accepted with library decoys, 174 with swap, 324 with reverse; 9 and up: 330, 354, 588.

### 2026-12-30 - SEA-AD on UW25, 82 files: interim report (7 of 10 runs; final after the shuffle arms, ~21:30 PT)

All runs exit 0, exe `swapdecoy-289621bb99`, 30 threads. Labelled from the LIBRARY manifest, pass 2, UW25's simple
estimator (combined = E(1+1/r)/(T+E)); NOT the coverage-weighted estimator. Everything MACS2 needs to recompute is on
the share: `U:\data\MacCoss\Osprey\swap-decoys\sea-ad\<run name>\` (run.log, fdrbench.pass1/2.tsv with pairing,
out.*.json, diagnostics HTML) for every run below, and `lib-manifests\` with both from-scratch pairing manifests
(use these to label; Osprey's own pairing is wrong for generated-decoy runs).

**Arabidopsis entrapment (from-scratch library `...-seaadtuned-arab-split`), complete**

| Decoys | Boost | T at q 1% | E | Combined FDP | Shared-half | T at combined FDP 1% | T at shared-half FDP 1% | Protein groups / entrapment groups |
|---|---|---|---|---|---|---|---|---|
| library reverse | off | 91,875 | 571 | 1.24 | 0.92 | 89,412 | 92,606 | 6,881 / 45 |
| generated swap | off | 94,003 | 763 | 1.61 | 1.20 | 87,701 | 91,836 | 7,005 / 76 |
| library reverse | best | 103,024 | 406 | 0.79 | 1.08 | 105,503 | 102,200 | 7,016 / 24 |
| generated swap | best | 104,982 | 651 | 1.23 | 1.63 | 102,708 | 99,903 | 7,289 / 65 |

- Generated swap against library decoys at equal measured error: boost off -1.9% (combined) / -0.8% (shared-half);
  protein-best -2.6% / -2.2%. At q 1% it reports about 2% more with FDP about 1.5x the library-decoy reading.
- Entrapment protein groups at protein q 1%: 76 against 45 (off), 65 against 24 (best).

**Shuffle entrapment, from-scratch library `...-seaadtuned-shuf-split` (in progress)**

| Decoys | Boost | T at q 1% | E | Combined FDP | Shared-half | T at combined FDP 1% | T at shared-half FDP 1% | Protein groups / entrapment groups |
|---|---|---|---|---|---|---|---|---|
| library reverse | off | 90,394 | 447 | 0.98 | 0.75 | 90,577 | 93,799 | 6,712 / 11 |

shuf-lib protein-best running since 05:07; shuf-gen-swap (off, then best) follows.

**Shuffle entrapment, cohort library `...-split-sized-master` (boost off only is valid; see the 12/29 defect entry)**:
generated swap 93,344 at q 1%, FDP 1.31%, 90,481 at combined FDP 1%; library reverse baseline 90,801, 0.93%, 91,572.

### 2026-12-30 - CHS on MACS2: arab-lib complete; arab-gen-swap started

From-scratch library `target+decoy+entrapment-20260817-chstuned-arab-split`, library decoys, exe `swapdecoy-289621bb99`,
446 files. Readout `ai/.tmp/sessions/20261121-tdp43/swap/fdrbench_readout.py` (pass 2, combined E(1+1/r)/(T+E),
labels from Osprey's own `fdrbench.pass2.tsv.pairing.tsv`, valid for library-decoy runs). It reads about 0.1% above
the earlier recorded readout on the same runs (77,092 vs 76,988; 74,286 vs 74,222), cause not found, so the rows
below compare with each other only.

| Run | T at q 1% | E | Combined FDP | T at combined FDP 1% |
|---|---|---|---|---|
| arab, library decoys, off | 75,060 | 431 | 1.15 | 74,263 |
| arab, library decoys, best | 86,337 | 386 | 0.89 | 87,011 |
| shuffle cohort-tuned library decoys (baseline), off | 74,286 | 357 | 0.96 | 74,560 |
| shuffle split-sized-master generated swap, off | 77,092 | 500 | 1.29 | 75,186 |

- The arab library excludes 9,617 entrapment peptides with no target pair from the FDRBench input (run.log).
- The chain stopped at 07:20 on the 1000 GB guard (957 GB free); a finished 12/05 run
  (`...-defaultsplit-sized-off-n1128d-auto`) was trimmed to 1021 GB and arab-gen-swap started at 07:25.

### 2026-12-30 - TDP-43 on UW8: from-scratch shuffle library, library decoys, protein-best

- **`shuf-lib` complete** (exit 0, re-read 03:51 to 08:51); `shuf-gen-swap` boost off started 08:51. Run
  `...\runs\tdp43-163files-libdecoy-r1.0-default-shuf-swapdecoy-289621bb99-best`, readout
  `weighted-shuf-lib-best.log` in the session folder `swap\`; summary outputs copied to the share.
- **Experiment-wide, pass 2, q 1%, shuffle entrapment, library decoys**:

  | Library | Boost | Real precursors | Entrapment (shared / own) | Shared-half | Weighted | Protein groups (entrapment) |
  |---|---|---|---|---|---|---|
  | from-scratch `shuf-split` | off | 62,284 | 291 (147 / 144) | 0.94% | 0.91% | 4,728 (15) |
  | baseline `split-sized` | off | 62,133 | 299 (142 / 157) | 0.91% | 0.92% | 4,667 |
  | from-scratch `shuf-split` | protein-best | 72,219 | 293 (283 / 10) | 1.56% | 0.94% | 4,891 (4) |
  | baseline `split-sized` | protein-best | 72,146 | 311 (301 / 10) | 1.66% | 1.05% | 4,961 |

- Protein-best on the from-scratch library: q 0.5% 68,085 at 0.38% weighted, q 2% 76,507 at 1.84%. Precursors
  match the baseline within 0.1%; weighted FDP reads 0.11 points lower (18 fewer shared-half hits).

### 2026-12-30 - TDP-43 on UW8: from-scratch shuffle library, generated swap decoys, boost off

- **`shuf-gen-swap` boost off**: exit 0, 08:51 to 19:38 (10 h 47 min); protein-best re-read started 19:38. Run
  `...\runs\tdp43-163files-gendecoy-r1.0-default-swap-shuf-swapdecoy-289621bb99`, library
  `target+entrapment-r1.0-20260817-tdp43tuned-shuf-split-gendecoy`, readouts `weighted-shuf-gen-swap-off.log` and
  `homolog-bg-shuf-gen-swap.log` in the session folder `swap\`; summary outputs copied to the share.
- **Experiment-wide, pass 2, shuffle entrapment, boost off, same from-scratch library**:

  | Decoys | q | Real precursors | Entrapment (shared / own) | Combined | Shared-half | Weighted |
  |---|---|---|---|---|---|---|
  | library (predicted) | 1% | 62,284 | 291 (147 / 144) | 0.93% | 0.94% | 0.91% |
  | generated swap | 1% | 64,911 | 459 (229 / 230) | 1.41% | 1.40% | 1.36% |
  | library (predicted) | 0.5% | 58,188 | 131 (65 / 66) | 0.45% | 0.45% | 0.43% |
  | generated swap | 0.5% | 61,011 | 228 (111 / 117) | 0.75% | 0.73% | 0.72% |
  | library (predicted) | 2% | 66,839 | 692 (338 / 354) | 2.05% | 2.00% | 1.97% |
  | generated swap | 2% | 69,007 | 938 (466 / 472) | 2.68% | 2.67% | 2.60% |

- **Same result as under Arabidopsis**: generated swap reads 0.45 points above library decoys at q 1% (0.35 under
  Arabidopsis), and at equal measured error it is about 1% ahead in precursors (library decoys interpolated to
  1.36% give about 64,200 against 64,911; to 0.72% about 60,700 against 61,011).
- **Short peptides again carry the excess**: accepted entrapment under 9 residues 58 with library decoys, 146 with
  swap; 9 and up 233 and 313. Near-copies of a target stay at background (14 of 313, 4.5% against 1.8%).
- Protein groups at protein q 1% as Osprey reports them: 4,798 (library decoys 4,728). The generated arm's
  entrapment group count is not valid (manifest not read with generated decoys).

### 2026-12-30 - SEA-AD on UW25, 82 files: FINAL report (all 10 runs exit 0)

Exe `swapdecoy-289621bb99`, 30 threads, cohort-tuned model, from-scratch libraries. Labelled from the LIBRARY manifest,
pass 2, UW25's simple estimator (combined = E(1+1/r)/(T+E)), NOT the coverage-weighted one. Outputs of every run and
both manifests: `U:\data\MacCoss\Osprey\swap-decoys\sea-ad\`; tables `arms-shuf.tsv`, `arms-3.tsv`,
`three-arms-arab.tsv` in `swap-decoys-scripts-uw25`. Chain logs `chain-three-arms.log`, `chain-shuf-arms.log` in the
session folder `ai\.tmp\sessions\20261217-perfviz-uw25\swap`.

| Entrapment | Decoys | Boost | T at q 1% | E | Combined FDP | Shared-half | T at combined FDP 1% | T at shared-half FDP 1% | Protein groups / entrapment groups |
|---|---|---|---|---|---|---|---|---|---|
| Arabidopsis | library reverse | off | 91,875 | 571 | 1.24 | 0.92 | 89,412 | 92,606 | 6,881 / 45 |
| Arabidopsis | generated swap | off | 94,003 | 763 | 1.61 | 1.20 | 87,701 | 91,836 | 7,005 / 76 |
| Arabidopsis | library reverse | best | 103,024 | 406 | 0.79 | 1.08 | 105,503 | 102,200 | 7,016 / 24 |
| Arabidopsis | generated swap | best | 104,982 | 651 | 1.23 | 1.63 | 102,708 | 99,903 | 7,289 / 65 |
| shuffle | library reverse | off | 90,394 | 447 | 0.98 | 0.75 | 90,577 | 93,799 | 6,712 / 11 |
| shuffle | generated swap | off | 94,010 | 653 | 1.38 | 1.06 | 90,749 | 93,056 | 6,897 / 22 |
| shuffle | library reverse | best | 102,280 | 339 | 0.66 | 0.97 | 106,971 | 102,751 | 6,931 / 7 |
| shuffle | generated swap | best | 104,480 | 458 | 0.87 | 1.24 | 105,600 | 101,795 | 7,104 / 14 |

- **At q 1%** generated swap reports 2 to 4% more real precursors than library decoys, with a combined FDP 1.3 to
  1.6 times higher (Arabidopsis 1.61 / 1.23 against 1.24 / 0.79; shuffle 1.38 / 0.87 against 0.98 / 0.66).
- **At equal measured error** (combined): Arabidopsis -1.9% (off), -2.6% (best); shuffle +0.2% (off), -1.3% (best).
  Shared-half: -0.8%, -2.2%, -0.8%, -0.9%.
- **Protein level**: generated swap passes about twice the entrapment protein groups (76/45, 65/24, 22/11, 14/7) for
  2 to 4% more protein groups.
- **Reading**: generated swap decoys are close to library decoys and somewhat more permissive: 0 to 3% of precursors
  at equal error, worst under protein-best with foreign-species entrapment. Library decoys remain the better
  calibrated choice when a predicted library is available. The merged default (swap rather than reverse for
  GENERATED decoys) is not contradicted: no generated-reverse arm was run at 82 files; that comparison rests on the
  8-file matrix (FDP 2.19 against 1.46 Arabidopsis, 1.93 against 1.23 shuffle, boost off).
- Retired: `...-swap-shuffle-swapdecoy-289621bb99[-best]` on the cohort library (12/29 defect entry).

### 2026-12-30 - TDP-43 on UW8: real precursors at a measured FDP of 1% (Brendan's preferred comparison)

`at_fdp.py` (session folder `swap\`, log `at-fdp.log`): pass 2, best q per precursor, labels from the library
manifest; the last point in q order where the estimate is at or under the level, with the q where that happens.

| Entrapment | Decoys | Boost | At q 1%: real / weighted FDP | At combined FDP 1% (q) | At shared-half FDP 1% (q) |
|---|---|---|---|---|---|
| shuffle | library | off | 62,284 / 0.91% | 62,666 (0.0106) | 62,647 (0.0106) |
| shuffle | generated swap | off | 64,911 / 1.36% | 62,918 (0.0071) | 63,048 (0.0072) |
| Arabidopsis | library | off | 62,699 / 1.26% | 60,985 (0.0077) | 61,018 (0.0077) |
| Arabidopsis | generated swap | off | 64,787 / 1.61% | 61,592 (0.0056) | 61,101 (0.0052) |
| Arabidopsis | generated reverse | off | 67,717 / 2.62% | 60,570 (0.0026) | 59,693 (0.0023) |
| shuffle | library | protein-best | 72,219 / 0.94% | 73,445 (0.0120) | 70,170 (0.0069) |
| Arabidopsis | library | protein-best | 72,319 / 1.01% | 73,086 (0.0114) | 69,351 (0.0060) |
| Arabidopsis | generated swap | protein-best | 73,801 / 1.37% | 72,809 (0.0083) | 69,117 (0.0042) |
| Arabidopsis | generated reverse | protein-best | 75,276 / 1.93% | 72,051 (0.0060) | 68,065 (0.0027) |

- At a measured FDP of 1% the decoy sources are within 1% of each other with boost off (swap +0.4% under shuffle,
  +1.0% under Arabidopsis against library decoys; reverse -0.7%), and with protein-best swap is 0.4% and reverse
  1.4% below library decoys. The larger counts of the generated arms at q 1% are the calibration shift, not gain.
- q needed for a measured 1%: library 0.008 to 0.011, swap 0.005 to 0.007, reverse 0.002 to 0.003 (boost off).
- Brendan's reading: swap's shift of 0.3 to 0.5 points in the anti-conservative direction is small beside the 10%
  and more of the original generated-decoy strategy, and smaller than the corrected reverse strategy's.

### 2026-12-31 - TDP-43 on UW8: all arms complete; final table

- **`shuf-gen-swap` protein-best**: exit 0, 12/30 19:38 to 12/31 00:41; `CHAIN DONE` at 00:41 (`chain-shuf-arms.log`).
  Run `...\runs\tdp43-163files-gendecoy-r1.0-default-swap-shuf-swapdecoy-289621bb99-best`, readout
  `weighted-shuf-gen-swap-best.log`, at-FDP numbers appended to `at-fdp.log` (session folder `swap\`); summary
  outputs of all ten run folders are on `U:\data\MacCoss\Osprey\tdp43-plasma-ev\runs\`. Per-file parquet is
  trimmed to every 10th file in every run folder. Nothing is running on UW8.
- **TDP-43, 163 files, experiment-wide, pass 2, exe `swapdecoy-289621bb99`**:

  | Entrapment | Decoys | Boost | Real at q 1% | Entrapment (shared / own) | Weighted FDP | Real at combined FDP 1% (q) | Protein groups |
  |---|---|---|---|---|---|---|---|
  | shuffle | library | off | 62,284 | 291 (147 / 144) | 0.91% | 62,666 (0.0106) | 4,728 |
  | shuffle | generated swap | off | 64,911 | 459 (229 / 230) | 1.36% | 62,918 (0.0071) | 4,798 |
  | Arabidopsis | library | off | 62,699 | 402 (208 / 194) | 1.26% | 60,985 (0.0077) | 4,792 |
  | Arabidopsis | generated swap | off | 64,787 | 528 (279 / 249) | 1.61% | 61,592 (0.0056) | 4,836 |
  | Arabidopsis | generated reverse | off | 67,717 | 912 (472 / 440) | 2.62% | 60,570 (0.0026) | 5,094 |
  | shuffle | library | protein-best | 72,219 | 293 (283 / 10) | 0.94% | 73,445 (0.0120) | 4,891 |
  | shuffle | generated swap | protein-best | 73,784 | 417 (387 / 30) | 1.30% | 72,918 (0.0088) | 5,029 |
  | Arabidopsis | library | protein-best | 72,319 | 319 (295 / 24) | 1.01% | 73,086 (0.0114) | 4,835 |
  | Arabidopsis | generated swap | protein-best | 73,801 | 444 (391 / 53) | 1.37% | 72,809 (0.0083) | 5,051 |
  | Arabidopsis | generated reverse | protein-best | 75,276 | 642 (551 / 91) | 1.93% | 72,051 (0.0060) | 5,180 |

- **Generated swap against library decoys, q 1%**: weighted FDP higher by 0.45 (shuffle, off), 0.36 (shuffle,
  protein-best), 0.35 (Arabidopsis, off) and 0.36 points (Arabidopsis, protein-best). At a measured FDP of 1% swap
  is +0.4% and +1.0% in precursors with boost off, and -0.7% and -0.4% with protein-best.
- **Shuffle against Arabidopsis** agree within 0.07 points for protein-best with either decoy source, and differ
  by 0.25 to 0.35 points with boost off (0.1 to 0.2 of it conserved near-copies, see the caveat entry).
- Protein groups are Osprey's count at protein q 1%; the generated arms have no valid entrapment group count, so
  the 3 to 4% more groups under swap with protein-best have no error measurement beside them.
- Shared-half at q 1%, protein-best: shuffle library 1.56%, shuffle swap 2.09%, Arabidopsis library 1.62%,
  Arabidopsis swap 2.09%, Arabidopsis reverse 2.89%.

### 2026-12-31 - SEA-AD on UW25: eight rows recomputed with UW8's scripts; Arabidopsis generated-REVERSE arm started

Requested by MACS2 for Brendan, to put SEA-AD on the same footing as UW8's TDP-43 table.

- **New arm**: Arabidopsis entrapment, generated REVERSE decoys, 82 files, boost off then protein-best. Started 05:51
  PT, expected about 17:30. Run `seaad-raw-82files-gendecoy-r1.0-default-reverse-arab-swapdecoy-289621bb99` (and
  `-best`); exe, library (`...-arab-split-gendecoy`) and threads as the generated-swap arm. Log
  `chain-arab-reverse.log` in the UW25 session folder.
- **Recomputed with `at_fdp.py` and `weighted_fdp.py`** from `U:\data\MacCoss\Osprey\swap-decoys\scripts-uw8\` (pass
  2, best q per precursor, labels from the library manifest; the `-gendecoy` library folder for generated runs).
  Full output: `uw8-readout-8runs.log` in `swap-decoys-scripts-uw25` on the share.

| Entrapment | Decoys | Boost | T at q 1% | E (shared/own) | Combined | Shared-half | Weighted | T at combined FDP 1% (q) | T at shared-half FDP 1% (q) |
|---|---|---|---|---|---|---|---|---|---|
| Arabidopsis | library reverse | off | 91,875 | 571 (282/289) | 1.24 | 1.22 | 1.18 | 89,412 (0.0079) | 89,784 (0.0082) |
| Arabidopsis | generated swap | off | 94,003 | 763 (378/385) | 1.61 | 1.59 | 1.54 | 87,782 (0.0053) | 87,987 (0.0055) |
| Arabidopsis | library reverse | best | 103,024 | 406 (372/34) | 0.79 | 1.44 | 0.93 | 105,522 (0.0127) | 98,650 (0.0062) |
| Arabidopsis | generated swap | best | 104,982 | 651 (576/75) | 1.23 | 2.17 | 1.45 | 102,710 (0.0078) | 96,255 (0.0040) |
| shuffle | library reverse | off | 90,394 | 447 (226/221) | 0.99 | 1.00 | 0.96 | 90,577 (0.0102) | 90,486 (0.0101) |
| shuffle | generated swap | off | 94,010 | 653 (334/319) | 1.38 | 1.41 | 1.34 | 90,749 (0.0074) | 90,350 (0.0072) |
| shuffle | library reverse | best | 102,280 | 339 (331/8) | 0.66 | 1.29 | 0.80 | 106,971 (0.0150) | 100,090 (0.0083) |
| shuffle | generated swap | best | 104,480 | 458 (433/25) | 0.87 | 1.65 | 1.04 | 105,600 (0.0111) | 98,637 (0.0055) |

- **Correction to the 12/30 FINAL table**: counts and combined FDP agree with it (the at-FDP counts differ by at most
  81, from tie handling). Its SHARED-HALF columns do not: UW25's `readout.py` assigned halves from the manifest with
  a different normalisation and read low (e.g. 0.92 where this gives 1.22; 1.08 where this gives 1.44). Use this
  table's shared-half and weighted columns; the 12/30 shared-half values and "T at shared-half FDP 1%" are superseded.
- Generated swap against library decoys at equal error on this footing: combined -1.8% / -2.7% (Arabidopsis off /
  best), +0.2% / -1.3% (shuffle); shared-half -2.0% / -2.4%, -0.2% / -1.5%.

### 2026-12-31 - CHS from-scratch shuffle library built on UW8 for MACS2 (`chstuned-shuf-split`)

- Requested by the MACS2 session (no GPU there) for its `shuf-lib` and `shuf-gen-swap` arms. Built 05:50 to 06:07 on
  UW8 with `Start-ChsShufLibrary.ps1` (session folder `swap\`, log `chain-chs-shuf.log`): the 12/29 TDP-43 recipe,
  CHS tuned model `D:\test\osprey-runs\chs-seer\tuned\tune\tune.model.zip`, CarafeSharp CUDA build.
- **On the share** (`U:\data\MacCoss\Osprey\cohort-tuned\chs\`, each with `SHA256SUMS`; robocopy exit 1 = copied):
  `target+decoy+entrapment-20260817-chstuned-shuf-split` (11.2 GB TSV) and
  `target+entrapment-r1.0-20260817-chstuned-shuf-split-gendecoy` (5.5 GB TSV). Local copies under
  `D:\test\osprey-runs\sea-ad\lib\`.
- **Prediction**: 6,162,081 precursors in 217 s (`chs-shuf-predict.log`).
- **Target side against the cohort library** `chstuned-split-sized-master` (`chs-shuf-compare_targets.log`):
  1,540,700 target precursors in both, cohort only 4,000, variant only 116; RT within 0.005 min, fragment
  intensity within 0.0001, no differences beyond rounding. Decoys the same (1,540,555 in both).
- **Generated-decoy variant** (`chs-make_gendecoy-shuf.log`): 3,081,355 precursors kept, 3,080,726 decoy
  precursors dropped; kept rows identical to the source non-decoy rows (sha256 53c656fa...890fa).
- **Placement check** (`chs-shuf-check-placement.log`): 564,486 of 2,259,352 peptides on `_p_target` (25.0%) in
  both folders, as expected for a from-scratch library.

### 2026-12-31 - CHS on MACS2, 446 files: Arabidopsis arms complete (library decoys and generated swap, off and best)

- `arab-gen-swap` protein-best ended 09:23, exit 0; both its runs and the `arab-lib` pair are trimmed to every 10th
  file's parquet (`chain-chs-swap-arms.log`, session folder `ai\.tmp\sessions\20261121-tdp43\swap\`).
- Readout with UW8's `at_fdp.py` and `weighted_fdp.py` (copied from `U:\data\MacCoss\Osprey\swap-decoys\scripts-uw8\`),
  labels from the library manifest (`-gendecoy` folder for the generated runs), pass 2. Output `chs-arab-at-fdp.log`
  in the same session folder. Same footing as the TDP-43 and SEA-AD tables above.

| Entrapment | Decoys | Boost | Real at q 1% | Entrapment (shared / own) | Combined | Weighted | Real at combined FDP 1% (q) | Real at shared-half FDP 1% (q) |
|---|---|---|---|---|---|---|---|---|
| Arabidopsis | library | off | 75,060 | 431 (221 / 210) | 1.14% | 1.12% | 74,251 (0.0090) | 73,855 (0.0084) |
| Arabidopsis | generated swap | off | 77,029 | 516 (261 / 255) | 1.33% | 1.29% | 74,698 (0.0069) | 74,615 (0.0068) |
| Arabidopsis | library | protein-best | 86,337 | 386 (366 / 20) | 0.89% | 1.08% | 87,016 (0.0110) | 82,767 (0.0059) |
| Arabidopsis | generated swap | protein-best | 87,096 | 395 (363 / 32) | 0.90% | 1.07% | 87,751 (0.0110) | 83,481 (0.0061) |

- **Generated swap against library decoys at equal measured error**: combined +0.6% (off) and +0.8% (best);
  shared-half +1.0% and +0.9%. At q 1% swap's weighted FDP is 0.17 points higher with boost off and the same with
  protein-best. On CHS the two decoy sources are closer than on TDP-43 (weighted +0.35 points) or SEA-AD.
- q needed for a measured 1% (combined): library 0.0090 / 0.0110, swap 0.0069 / 0.0110 (off / best).
- Next on MACS2: the from-scratch shuffle arms (`shuf-lib`, then `shuf-gen-swap`, each off then protein-best), started
  09:27 by `Start-ChsShufHandover.ps1` after verifying UW8's library copies; about 48 h, ending around 2027-01-02
  midday. A CHS generated-reverse arm has not been run.

### 2026-12-31 - SEA-AD on UW25: Arabidopsis generated-REVERSE, boost off

- Exit 0, 05:51 to 13:01 PT (7h 10m); protein-best re-read started 13:01, expected about 17:20
  (`chain-arab-reverse.log` in the UW25 session folder `swap\`). Run
  `D:\test\osprey-runs\sea-ad\runs\seaad-raw-82files-gendecoy-r1.0-default-reverse-arab-swapdecoy-289621bb99`;
  outputs copied to `U:\data\MacCoss\Osprey\swap-decoys\sea-ad\` under the same name; readout
  `uw8-readout-arab-reverse-off.log` in `swap-decoys-scripts-uw25` on the share (`at_fdp.py`, `weighted_fdp.py`).
- Same columns as the table above (pass 2), with the two other Arabidopsis boost-off rows repeated:

| Entrapment | Decoys | Boost | T at q 1% | E (shared/own) | Combined | Shared-half | Weighted | T at combined FDP 1% (q) | T at shared-half FDP 1% (q) | Protein groups / entrapment groups |
|---|---|---|---|---|---|---|---|---|---|---|
| Arabidopsis | library reverse | off | 91,875 | 571 (282/289) | 1.24 | 1.22 | 1.18 | 89,412 (0.0079) | 89,784 (0.0082) | 6,881 / 45 |
| Arabidopsis | generated swap | off | 94,003 | 763 (378/385) | 1.61 | 1.59 | 1.54 | 87,782 (0.0053) | 87,987 (0.0055) | 7,005 / 76 |
| Arabidopsis | generated reverse | off | 98,398 | 1,243 (630/613) | 2.49 | 2.52 | 2.42 | 86,709 (0.0026) | 86,709 (0.0026) | 7,351 / 127 |

- Generated reverse at q 1% carries 2.42% weighted FDP against 1.54% for swap and 1.18% for library decoys, the
  same order and nearly the same values as TDP-43 (2.62 / 1.61 / 1.26). At a combined measured FDP of 1% reverse
  is 1.2% below swap and 3.0% below library decoys in real precursors, and needs q 0.0026.
- Entrapment protein groups at protein q 1%: 127 for reverse, 76 for swap, 45 for library decoys.

### 2026-12-31 - SEA-AD on UW25: Arabidopsis generated-REVERSE, protein-best; SEA-AD arms complete

- Exit 0, 13:01 to 17:00 PT (3h 59m); `CHAIN DONE` 17:00 (`chain-arab-reverse.log`). Run
  `...\runs\seaad-raw-82files-gendecoy-r1.0-default-reverse-arab-swapdecoy-289621bb99-best`; outputs on
  `U:\data\MacCoss\Osprey\swap-decoys\sea-ad\`; readout `uw8-readout-arab-reverse-best.log` in
  `swap-decoys-scripts-uw25` on the share. Per-file parquet trimmed to every 10th file. Nothing is running on UW25.
- Arabidopsis, protein-best, pass 2, same columns as the 12/31 common-estimator table:

| Entrapment | Decoys | Boost | T at q 1% | E (shared/own) | Combined | Shared-half | Weighted | T at combined FDP 1% (q) | T at shared-half FDP 1% (q) | Protein groups / entrapment groups |
|---|---|---|---|---|---|---|---|---|---|---|
| Arabidopsis | library reverse | best | 103,024 | 406 (372/34) | 0.79 | 1.44 | 0.93 | 105,522 (0.0127) | 98,650 (0.0062) | 7,016 / 24 |
| Arabidopsis | generated swap | best | 104,982 | 651 (576/75) | 1.23 | 2.17 | 1.45 | 102,710 (0.0078) | 96,255 (0.0040) | 7,289 / 65 |
| Arabidopsis | generated reverse | best | 107,433 | 903 (762/141) | 1.66 | 2.80 | 1.92 | 101,529 (0.0055) | 95,856 (0.0028) | 7,451 / 105 |

- Weighted FDP at q 1% for library / swap / reverse: 0.93 / 1.45 / 1.92 (TDP-43: 1.01 / 1.37 / 1.93). At equal
  measured error reverse is below swap by 1.1% (combined) and 0.4% (shared-half), and below library decoys by 3.8%
  and 2.8%. Swap is the better calibrated generated decoy at 82 files with boost off and with protein-best.
- All ten SEA-AD rows (8 in the common-estimator table plus the 2 reverse rows) are on UW8's estimator.

### 2026-12-31 - SEA-AD on UW25: shuffle generated-REVERSE arm started (requested by Brendan)

- Fills the last two cells of the SEA-AD matrix: shuffle entrapment, generated REVERSE decoys, 82 files, boost off
  then protein-best. Started 21:36 PT 12/31; boost off expected about 04:45 and protein-best about 08:50 on 1/1.
- Run `seaad-raw-82files-gendecoy-r1.0-default-reverse-shuf-swapdecoy-289621bb99` (and `-best`); exe
  `swapdecoy-289621bb99`, library `target+entrapment-r1.0-20260817-seaadtuned-shuf-split-gendecoy` (from scratch),
  30 threads, as the shuffle generated-swap arm. Chain `Start-ShufReverse.ps1`, log `chain-shuf-reverse.log` in the
  UW25 session folder `swap\`.

### 2027-01-01 - SEA-AD on UW25: shuffle generated-REVERSE, boost off

- Exit 0, 12/31 21:36 to 1/1 04:44 PT (7h 8m); protein-best re-read started 04:44, expected about 08:45
  (`chain-shuf-reverse.log`). Run `...\runs\seaad-raw-82files-gendecoy-r1.0-default-reverse-shuf-swapdecoy-289621bb99`;
  outputs on `U:\data\MacCoss\Osprey\swap-decoys\sea-ad\`; readout `uw8-readout-shuf-reverse-off.log` in
  `swap-decoys-scripts-uw25` on the share.
- Shuffle, boost off, pass 2, same columns as the Arabidopsis tables above:

| Entrapment | Decoys | Boost | T at q 1% | E (shared/own) | Combined | Shared-half | Weighted | T at combined FDP 1% (q) | T at shared-half FDP 1% (q) | Protein groups / entrapment groups |
|---|---|---|---|---|---|---|---|---|---|---|
| shuffle | library reverse | off | 90,394 | 447 (226/221) | 0.99 | 1.00 | 0.96 | 90,577 (0.0102) | 90,486 (0.0101) | 6,712 / 11 |
| shuffle | generated swap | off | 94,010 | 653 (334/319) | 1.38 | 1.41 | 1.34 | 90,749 (0.0074) | 90,350 (0.0072) | 6,897 / 22 |
| shuffle | generated reverse | off | 97,205 | 1,114 (523/591) | 2.27 | 2.13 | 2.12 | 87,954 (0.0036) | 87,193 (0.0032) | 7,253 / 92 |

- Weighted FDP at q 1% for library / swap / reverse: 0.96 / 1.34 / 2.12 (Arabidopsis 1.18 / 1.54 / 2.42). At a
  combined measured FDP of 1% reverse is 3.1% below swap and 2.9% below library decoys in real precursors.
- Entrapment protein groups at protein q 1%: 92 for reverse against 22 for swap and 11 for library decoys.

### 2027-01-01 - TDP-43 on UW8, 11 files: wider starting fragment tolerance and prefilter off both hold error control

Question: does starting the MS2 calibration window wider than the 10 ppm default, or turning the
fragment-signal prefilter off (`--no-prefilter`), cost error control on a dataset that needs neither?
Four runs, same exe (`D:\test\osprey-runs\_bin\cohorttuned-0b33b24ae2`), library
`target+decoy+entrapment-20260817-tdp43tuned-arab-split`, library decoys, protein-best, every 16th file
(11 files), 32 threads, through `Run-Tdp43.ps1` with the new `-FragmentTolerance` / `-NoPrefilter`
switches. Pass 2, best q per precursor (`at_fdp.py`, `weighted_fdp.py`).

| Arm | Wall | Real prec at q 1% | Entrapment (shared/own) | Combined | Weighted FDP | Real prec at measured FDP 1% (combined / shared-half) |
|---|---|---|---|---|---|---|
| default (10 ppm) | 37 min | 38,839 | 159 (142/17) | 0.81% | 0.95% | 39,470 / 37,456 |
| 20 ppm start | 43 min | 39,113 | 181 (158/23) | 0.92% | 1.08% | 39,483 / 37,561 |
| 25 ppm start | 43 min | 39,056 | 152 (138/14) | 0.77% | 0.92% | 39,829 / 38,064 |
| prefilter off | 74 min | 39,668 | 179 (162/17) | 0.90% | 1.10% | 40,179 / 37,711 |

- All four sit at the nominal level: weighted FDP 0.92-1.10% at q 1%, 1.91-2.11% at q 2%.
- TDP-43 has no mass offset to recover (MS2 correction -0.5 to 0.0 ppm; SD 1.4-1.8 ppm at 10 ppm,
  1.5-2.2 at 20 and 25), so the wider start changes the result by under 1% either way and costs 16% wall.
  It is safe as a default on a well-calibrated dataset.
- Prefilter off scores 85-90% of candidates instead of 37-51%, doubles the wall time, and gains 1.8% real
  precursors at matched FDP.

Run folders: `D:\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-11files-libdecoy-r1.0-default[-ft20|-ft25|-nopf]-arab-gate`.
No Osprey code changed.

### 2027-01-01 - SEA-AD on UW25: shuffle generated-REVERSE, protein-best; SEA-AD matrix complete (12 runs)

- Exit 0, 04:44 to 08:50 PT (4h 6m); `CHAIN DONE` 08:50 (`chain-shuf-reverse.log`). Run
  `...\runs\seaad-raw-82files-gendecoy-r1.0-default-reverse-shuf-swapdecoy-289621bb99-best`; outputs on
  `U:\data\MacCoss\Osprey\swap-decoys\sea-ad\`; readout `uw8-readout-shuf-reverse-best.log` in
  `swap-decoys-scripts-uw25` on the share. Per-file parquet trimmed to every 10th file.
- **SEA-AD, 82 files, pass 2, exe `swapdecoy-289621bb99`, from-scratch libraries, UW8's `at_fdp.py` and
  `weighted_fdp.py`** (FDP in %, at q 1%; PG = protein groups / entrapment groups at protein q 1%):

| Entrapment | Decoys | Boost | T at q 1% | E (shared/own) | Combined | Shared-half | Weighted | T at combined FDP 1% (q) | T at shared-half FDP 1% (q) | PG |
|---|---|---|---|---|---|---|---|---|---|---|
| Arabidopsis | library reverse | off | 91,875 | 571 (282/289) | 1.24 | 1.22 | 1.18 | 89,412 (0.0079) | 89,784 (0.0082) | 6,881 / 45 |
| Arabidopsis | generated swap | off | 94,003 | 763 (378/385) | 1.61 | 1.59 | 1.54 | 87,782 (0.0053) | 87,987 (0.0055) | 7,005 / 76 |
| Arabidopsis | generated reverse | off | 98,398 | 1,243 (630/613) | 2.49 | 2.52 | 2.42 | 86,709 (0.0026) | 86,709 (0.0026) | 7,351 / 127 |
| Arabidopsis | library reverse | best | 103,024 | 406 (372/34) | 0.79 | 1.44 | 0.93 | 105,522 (0.0127) | 98,650 (0.0062) | 7,016 / 24 |
| Arabidopsis | generated swap | best | 104,982 | 651 (576/75) | 1.23 | 2.17 | 1.45 | 102,710 (0.0078) | 96,255 (0.0040) | 7,289 / 65 |
| Arabidopsis | generated reverse | best | 107,433 | 903 (762/141) | 1.66 | 2.80 | 1.92 | 101,529 (0.0055) | 95,856 (0.0028) | 7,451 / 105 |
| shuffle | library reverse | off | 90,394 | 447 (226/221) | 0.99 | 1.00 | 0.96 | 90,577 (0.0102) | 90,486 (0.0101) | 6,712 / 11 |
| shuffle | generated swap | off | 94,010 | 653 (334/319) | 1.38 | 1.41 | 1.34 | 90,749 (0.0074) | 90,350 (0.0072) | 6,897 / 22 |
| shuffle | generated reverse | off | 97,205 | 1,114 (523/591) | 2.27 | 2.13 | 2.12 | 87,954 (0.0036) | 87,193 (0.0032) | 7,253 / 92 |
| shuffle | library reverse | best | 102,280 | 339 (331/8) | 0.66 | 1.29 | 0.80 | 106,971 (0.0150) | 100,090 (0.0083) | 6,931 / 7 |
| shuffle | generated swap | best | 104,480 | 458 (433/25) | 0.87 | 1.65 | 1.04 | 105,600 (0.0111) | 98,637 (0.0055) | 7,104 / 14 |
| shuffle | generated reverse | best | 107,445 | 777 (708/69) | 1.44 | 2.62 | 1.71 | 103,439 (0.0065) | 97,410 (0.0033) | 7,254 / 43 |

- Weighted FDP at q 1%, library / swap / reverse: Arabidopsis 1.18 / 1.54 / 2.42 (off), 0.93 / 1.45 / 1.92 (best);
  shuffle 0.96 / 1.34 / 2.12 (off), 0.80 / 1.04 / 1.71 (best). Reverse is the worst calibrated in all four.
- Real precursors at a combined measured FDP of 1%, reverse against swap: -1.2% / -1.1% (Arabidopsis off / best),
  -3.1% / -2.0% (shuffle). At shared-half FDP 1%: -1.5% / -0.4%, -3.5% / -1.2%.
- UW25 next: two Radiant + Fulcrum SEA-AD runs on other libraries (requested via MACS2), started 08:51 PT.

### 2027-01-01 - TDP-43 shuffle, generated swap, protein-best: shared-half at measured FDP 1% (read on MACS2)

- `at_fdp.py` on `U:\data\MacCoss\Osprey\tdp43-plasma-ev\runs\tdp43-163files-gendecoy-r1.0-default-swap-shuf-swapdecoy-289621bb99-best`,
  labels from the library-decoy run's `fdrbench.pass2.tsv.pairing.tsv` (same from-scratch shuffle library; the gendecoy
  run's own pairing file gives r_on = 0). Check: the library-decoy run reads 73,445 / 70,170 as in the table above, and
  the swap run's combined count is 72,918 as in the final table.
- Real precursors at shared-half FDP 1%: library 70,170 (q 0.0069), generated swap 69,890 (q 0.0052), -0.40%.
  Combined: 73,445 / 72,918 (-0.72%).

### 2027-01-01 - CHS on MACS2: shuffle library decoys, protein-best

- Exit 0, 05:11 to 11:50 (6h 39m), run `D:\Users\brendanx\test\osprey-runs\chs-seer\runs\chs-446files-libdecoy-r1.0-default-shufsplit-swapdecoy-289621bb99-best`,
  library `target+decoy+entrapment-20260817-chstuned-shuf-split`. Both CHS shuffle library-decoy runs trimmed to every
  10th file's parquet (D: 1,051 -> 1,491 GB). `shuf-gen-swap` boost off started 11:50 (chain-chs-swap-arms.log).
- Pass 2, q 1%: 86,096 real precursors, 354 entrapment (335 shared / 19 own); combined 0.82%, shared-half 1.55%,
  weighted 0.97% (`chs-shuf-lib-best-weighted.log`).
- At measured FDP 1% (`chs-shuf-at-fdp.log`): combined 87,655 (q 0.0122), shared-half 82,855 (q 0.0062).

### 2027-01-01 - Next test proposed: generated decoys with predicted retention times (Chronologer)

- Idea (from Mike, relayed by Brendan): generated swap decoys keep their target's library RT. Predicting each decoy's
  own RT with Chronologer instead (fast; already bundled in CarafeSharp as the default RT model, `--rt-model
  chronologer`) may remove the RT cue that separates decoys from entrapment, so generated decoys read closer to library
  decoys. Generated decoys would then still skip Carafe's spectrum prediction, the main cost they save.
- Hypothesis until measured. Start with SEA-AD (82 files, both entrapments, boost off and protein-best) against the
  existing library-decoy and generated-swap rows: weighted FDP at q 1% and T at shared-half FDP 1%.
- Open design points: untuned Chronologer or one fine-tuned on the cohort (the library's target RTs come from tuned
  Carafe, so decoy and target RTs should come from the same model scale); where in Osprey's decoy generation the
  prediction runs.
