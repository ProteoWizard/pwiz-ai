# TODO-20261105_pwiz_demux_port.md

## Branch Information
- **Branch**: none yet (one `Skyline/work/...` branch per port PR, from master)
- **Base**: `master`
- **Created**: 2026-11-05
- **Status**: Planning. Data inventory first (Phase 0), then the port PRs.
- **Module**: `pwiz` (the Osprey and Skyline wiring PRs late in the plan are `osprey` / `skyline`)
- **Reference**: PR [#4710](https://github.com/ProteoWizard/pwiz/pull/4710), branch
  `Skyline/work/20260923_osprey_demux` (Mike). **#4710 stays unmerged.** Mike keeps working there,
  and everything it can do is ported into ProteoWizard (`pwiz/analysis`), so msconvert, Skyline import
  (`MsDataFileImpl`) and Osprey on master all get it. Brendan to Mike: he keeps working, we port.
- **Reviewer**: Matt (`chambm`) on every pwiz PR.
- **Predecessor**: `TODO-20261008_osprey_pwiz_demux.md` (the first port, through #4818 and #4827)

## Objective

Port everything #4710 can do into `pwiz/analysis`, each step as a focused PR to master,
and gate each one on #4710's own output or measured benefit. Mike's work logs:
`TODO-20261021_osprey_stellar_demux.md` (Stellar, Centrix, Astral, ZT Scan since 2026-10-21)
and `TODO-20260923_osprey_demux.md` (the original engines, ZT Scan).

## Rules

- Every port PR records the #4710 commit it was ported from, in the ledger below.
- Gate: reproduce #4710's output on its fixtures (byte-identical where the algorithm is the same),
  or show the difference is a bug fix or a measured gain. Nothing ports without a test in
  `pwiz/analysis` (subset tests at the ProteoWizard layer, not only in Osprey).
- Settings that change output go in the demux descriptor, including whether fill-time ions were
  actually used. Fill time and analyzer come from the source spectrum (pwiz reads
  `MS_ion_injection_time` and the analyzer), so there is no `.acquisition.bin` sidecar.
- Every filter that changes spectra records its step and settings in the mzML (see "mzML provenance" below).
- Streaming with bounded memory. msconvert and Skyline hosts cannot take #4710's 21-42 GB per file.
- Every session starts by syncing the ledger:
  `git log --first-parent <last-ledger-commit>..origin/Skyline/work/20260923_osprey_demux -- pwiz_tools/Osprey/Osprey.Demux pwiz_tools/Osprey/Osprey.Centroid pwiz_tools/Osprey/Osprey.DemuxTool`

## Phase 0: data (before any implementation)

Catalog: `ai/docs/osprey-large-datasets.md` sections 5-9 (added 2026-11-05). Goal: any machine can
reproduce every gate. Local scripts first; expand Osprey Perf/Regression where practical.

- [x] Agents group read grants (Brendan, 2026-11-05): Stellar (section 6) and Astral (section 7)
- [x] Measured by PROPFIND: Stellar 24 raw, 44.9 GB; Astral 42 raw, 252.2 GB (reps 1-3: 21, 128.8 GB)
- [ ] Check whether the Astral staggered `.mzML` beside the raw are msconvert demux output (`dataProcessing`)
- [ ] Ask Mike to upload to `Shared_w_lab/@files/RawFiles/`: Stellar fine-tuned library
  (`carafe-finetune\osprey_new_library\carafe_spectral_library.blib` + pairing), Astral fine-tuned
  mouse library, and the FASTAs (`hela-filtered.fasta`, `uniprot_arabidopsis_feb2023.fasta`,
  `uniprot_mouse_may2025_contam_yeastENO1.fasta`). Otherwise rebuild them with `Run-CarafeSharpWorkflow.ps1`.
- [ ] Choose the machine and drive for the port's gates. BRENDANX-UW6 has no D:; E: has 3.8 TB free
  and no Osprey setup.
- [ ] Download: Eclipse (section 5), ZT Scan without `.wiff.dia*` (26 GB + 12.6 GB library),
  Stellar (all 24), Astral reps 1-3 of all seven conditions
- [ ] Runner scripts: one per set in `ai/scripts/Osprey/Demux` (msconvert path and Osprey path),
  reading `DEMUX_DATA_ROOT` / `DEMUX_RUN_ROOT`
- [ ] Baseline: master's pwiz engine on Astral ME reps 1-3 vs Mike's `search-ME` (105,352 with
  fill-time ions; never measured, planned in Mike's TODO line 629). Partly done 2026-12-23: Rep1 and Rep2 with
  another library (125,120 precursors), so not comparable with 105,352
- [ ] Subset tests: #4710's real-data slices (Osprey.Test/Data/Demux, Data/Centrix; 0.05-4.8 MB each)
  are the first candidates for `pwiz/analysis` tests; decide in-repo vs Panorama-hosted for pwiz.

## Port plan (each a PR to master)

| # | Module | Content | Gate |
|---|---|---|---|
| 1 | pwiz | Ion scale (per-analyzer response x fill time; Poisson weights and floor in ions; interpolation in rates); `MinChannelIons` option | Astral ME slice golden; Astral ME IDs |
| 2 | pwiz | Centrix as `peakPicking centrix` (calibration, `GridCentroider`), restricted to evenly spaced profile data | Rust golden, Stellar slices |
| 3 | pwiz | Scheme detection: variable widths, passes; one output per input, empties in place | unit tests |
| 4 | pwiz | Stellar joint profile solve (`LinearGrid`, `JointApportioner`), `PortableMath` | Stellar slice golden (Windows + Linux), remultiplexed 2 Th truth, bounded memory |
| 5 | pwiz | ZT Scan scanning demux, kernel calibration in C# | ZT slice golden, ZT IDs vs DIA-NN on `.wiff` |
| 6 | osprey | master's `--demux auto` / `--centroid centrix` through the new options | Osprey regression, Mike's search arms |
| 7 | pwiz / skyline | msconvert and `MsDataFileImpl` defaults (incl. Poisson + makima on), Skyline import | Matt's call on msconvert defaults |
| 8 | pwiz | mzML provenance and source files (details below); independent of 1-7, so it can go first | unit tests on the written mzML; `DemuxToolMzmlTest` is the model |

Not ported (documented negative results on #4710): the elution fit (-11% on Stellar), and the
overlap "msconvert engine" (superseded by master). The weighted centroid engine's measured value
is in steps 1 and 3.

Review of #4710 on 2026-11-02 (Osprey wiring, not ported; lessons are in the rules above): the
`--demux off` refusal throws `InvalidOperationException` (prints a stack); the descriptor says
`ions_from_fill_time=True` after falling back to the constant; a stale `.acquisition.bin` can be
accepted; whole-run residency on a cache hit; the Centrix cache tag is a process-global static;
MSX is not detected by the default engine.

## mzML provenance (added 2026-12-20, from #4710 `f423e841a8`)

Asked for by a Skyline developer through Mike: a program that writes an mzML records itself, its version and what it
did to the data, and the file follows mzML convention. #4710 does this in DemuxTool (`MzmlProvenance`,
`SpectrumSummary`, `PickedSummarySpectrumList`; `docs/23-demultiplexing.md`, "The mzML and its provenance").
Most of that code exists because DemuxTool builds its filters directly. msconvert does not need it: master already
writes the software entry, the command line and the SHA-1, and `SpectrumListFactory.Wrap` puts a filter's
`DataProcessing` into the document. Port the behavior, not the classes.

Gaps on master (read from the code at origin/master, 2026-12-20):

- [ ] **Demux settings.** `SpectrumListDemux` records only `PRISM Demultiplexing`, with no settings. Record the scheme,
      solve and options that change output. #4710 writes them as userParams (`acquisition scheme`, `solve`; for ZT Scan
      also `output layout`, `quadrupole transmission`, `counts per ion`).
- [ ] **Centroider settings.** `SpectrumList_PeakPicker` records only its mode. Centrix (step 2) should add the MS level
      and the peak sigma used, which is measured from the run when not given.
- [ ] **Joint solves (steps 4 and 5)** also centroid, so their method carries `peak picking` (MS:1000035) as well.
- [ ] **Stale summary terms.** A demultiplexed spectrum keeps the acquired spectrum's TIC, base peak and observed m/z
      range. Recompute them from the peaks written. Check what the C++ demultiplexer does first, for parity.
- [ ] **`.wiff2` source files.** `Reader_Sciex` looks for `<name>.wiff2.scan`, but the spectra are in `<name>.wiff.scan`,
      so that file is not listed and gets no SHA-1.
- [ ] **mzML input.** `MSDataFile.FillInCommonMetadata` adds the input file with no file format or nativeID format term,
      which a strict validator may flag.
- [ ] **Schema validation.** No mzML `.xsd` is in the tree, so no output has been validated against it.

Vendor-file tests of #4710's output (Astral `.raw`, ZT Scan `.wiff2`, Stellar profile `.raw`) are still to run:
[transfer-2026-12-20.md](TODO-20260923_osprey_demux/transfer-2026-12-20.md).

## Ledger (#4710 commits)

Last synced: `f423e841a8` (2026-12-20).

| #4710 commits | What | Status |
|---|---|---|
| to `936b79994f` (Oct 8) | weighted engine, detection, Osprey `--demux` | ported (#4805-#4827, #4818) or superseded |
| `bf1933d1a8`, `2a781c91ee`, `f7f7d937b6`, `256ee8f199`, `6a48ae29dd`, `74c4a0ee34` | ion scale, fill-time ions, no output floor | pending (PR 1) |
| `ad6f14adca` .. `19ce5cdf42`, `033c8c2e5a` | Centrix, calibration, GridCentroider | pending (PR 2) |
| `90a692b196`, `0834d6fc03`, `ffb9065228`, `a86c4b7ad5`, `e5e1c8d71c`, `eab28e8141`, `94f729c75f`, `35bf44a0cd`, `926d5cbcae` | Stellar joint solve, speed and memory | pending (PR 4) |
| `e1b2446b83` | PortableMath | pending (PR 4) |
| `f3beac1fcd`, `2d8b20835e`, `618a65c96e` | ZT Scan joint memory/speed | pending (PR 5) |
| `4b972cbaad` | real-data fixtures for every path | pending (Phase 0, subset tests) |
| `bc76e155e9`, `d31553c8ff`, `2e26144263` | DemuxTool remultiplex, thinning, writer | tooling; port remultiplex as a test filter |
| `057028daba`, `1e3bf0804a`, `645e0cc8ae`, `dff91a4b69` | Centrix MS2 sigma of three point spacings, with docs and tests | pending (PR 2) |
| `f424415452`, `875203422a` | ZT Scan joint: MS1 survey crash fix, peak fitted at 1.3 times the measured width | pending (PR 5) |
| `74db746e9d` | one scan number per demultiplexed spectrum | nothing to port: follows msconvert's ids |
| `f423e841a8` | mzML provenance, summary terms | pending (PR 8, and the settings with PRs 2, 4, 5) |
| `74df92bbba`, `bea8a1e2cb`, `cc6cb198ea`, `5ad993e159` | elution fit | not ported (negative) |

## Progress log

- 2026-11-05: TODO created. Reviewed #4710 through 9b58026d77. Data inventory in
  osprey-large-datasets.md sections 6-9; Stellar and Astral containers need grants.
- 2026-12-20: Added the mzML provenance work (#4710 `f423e841a8`) as step 8, with the gaps found on master, and synced
  the ledger to it.
- 2026-12-23: Mike's Eclipse and Astral comparison (`TODO-20260923_osprey_demux.md`, 2026-12-23) bears on step 1:
  #4710's channel thresholds (`MinChannelIons`, 8 ions / 3 cells) left weak channels unsolved, and its block-wide channels
  distorted isotope ratios. pwiz already solves every peak around its own m/z, so porting `MinChannelIons` looks
  unnecessary. The code changes are uncommitted, so there is no ledger entry yet.
