# Prefetch raw data files ahead of the spectrum reader during import

## Branch Information
- **Branch**: `Skyline/work/20261129_raw_file_prefetch_only`
- **Checkout**: `C:\Dev\cmdline`
- **Base**: `master` (`63087163d1`)
- **Created**: 2026-11-29
- **Status**: Completed
- **Module**: `skyline`
- **PR**: [#5092](https://github.com/ProteoWizard/pwiz/pull/5092) (merged 2026-12-02)
- **Related**: came out of TODO-20261128_peak_picking_perf.md (`C:\Dev\PerformanceTweaks`), where seek
  tests showed hard drive imports waiting on scattered reads. This branch carries the prefetch alone,
  off master, so its effect is measured by itself.

## Objective

Make importing from a hard drive (and likely a network share) faster without changing any result.
Vendor readers touch a raw file in an order that makes a hard drive seek for nearly every spectrum.
A low-priority thread reads the data files sequentially, a window ahead of the spectrum reader, so the
pages the reader asks for are already in the OS file cache. Bytes are discarded; only the cache warms.

## Design (`Model/Results/RawFilePrefetcher.cs`)

- Reader position estimated as (spectrum index / spectrum count) x file length; reads 1 MB chunks up
  to 256 MB ahead of it, with `FileOptions.SequentialScan`, `FileShare.ReadWrite | Delete`.
- Skips ahead when the reader is far past it (e.g. a retention time range), but keeps the larger of
  256 MB and a quarter of the file behind the estimate, since the estimate runs ahead of the reader
  when early spectra are small.
- Files chosen by vendor layout, by name only (never by size alone, never a name prefix, never
  recursively): the file itself; plus `.wiff.scan` for a `.wiff`; Waters `.raw` `_FUNC*.CDT` (ion
  mobility; the reader uses these instead of the `.DAT`), else `_FUNC*.DAT`; Bruker `analysis.baf`,
  `.tdf_bin`, `.tsf_bin`; Agilent `AcqData\MSProfile.bin` and/or `MSPeak.bin` by the reader's rule
  (profile for an MS level read without vendor centroiding, peaks for one read centroided; a level
  Skyline does not read, e.g. MS/MS when only MS1 is extracted, needs neither). The provider passes
  `bool?` per MS level: null = not read (same rule as the skips in `ReadSpectrum`). Of those files, the
  largest and any at least 1/4 its size, at most 4. Any other directory: no prefetch.
- Only for a source holding a single sample (`MsDataFilePath.GetSampleIndex() < 0`); multi-sample
  `.wiff` / `.wiff2` get none.
- Created last in the `Spectra` constructor; disposed in `Detach`, joining the thread for up to 1 s so
  no handle outlives the import. Any failure stops the prefetch silently.

## Results (cold cache, SkylineCmd import, 2 reps, seconds; reports identical in every run)

Hard drive D:, final code (`D:\bench\nonim-ab\prefetch-master-D-v2\results.csv`):

| Data set | Off | On (256 MB) | Change |
|---|---|---|---|
| thermo-mikeb | 159.2 / 151.0 | 76.5 / 76.4 | -51% |
| thermo-labelfree | 161.7 / 181.5 | 126.9 / 127.5 | -26% |
| waters-mse | 79.3 / 79.0 | 58.3 / 58.5 | -26% |
| sciex-stoyan | 91.8 / 91.2 | 71.7 / 73.8 | -20% |

NVMe C:, final non-Agilent code vs a master build (`D:\bench\nonim-ab\prefetch-master-C-v2\results.csv`,
noisy run): thermo-mikeb about -30%, waters-mse about -13%, others no measurable change. The pre-review
NVMe run (`...\prefetch-master-C\results.csv`) agreed: mikeb -19%, waters -8%, others none.

Agilent (master build vs branch, 3 reps, seconds):

| Data set | D: master | D: branch | C: master | C: branch |
|---|---|---|---|---|
| agilent-dia profile (perf test doc; pre-review run, same file read) | 108 | 107 | 109 | 109 |
| agilent-dia centroided 20 ppm | 5.1 | 5.1 | 5.6 | 5.5 |
| mouse liver DDA, MS1 centroided (371 MB peaks) | 25.9 | 25.1 | 26.3 | 25.2 |

Before the Agilent file choice, the prefetch read MSProfile.bin for centroided imports: BSA DIA
+10% (D:), mouse +39% (D:) (`prefetch-agilent-centroided-*`, `prefetch-agilent-mouse-*`). Fixed
results: `prefetch-agilent-levels-D\results.csv`, `...-C\results.csv`. Profile Agilent imports are CPU
bound in MHDAC; centroided ones (as the DIA tutorials recommend: Centroided, 20 ppm) are already
fast - zzzNativeVsMz5_AgilentDiaChromatogramPerformanceTest: 5.6 s centroided vs 104 s profile.
The perf test's profile document (BSA_Agilent_DIA_profile.sky) is deliberate: that test compares
profile and centroided reads.

Network share `\\BSPRATT-UW3\data` (`D:\bench\nonim-ab\prefetch-network\results.csv`,
`...\prefetch-network-2\results.csv`). The local cache cannot be purged without admin rights and an
unbuffered open does not evict over SMB, but it is kept per server name: each run read through a name
not used before (`BSPRATT-UW3.`, the FQDN, the IP, the FQDN with a trailing dot), after a warm-up read of
the server through `BSPRATT-UW3`. Share reads ran at 53-78 MB/s.

| Data set | Master | Branch | Change |
|---|---|---|---|
| thermo-mikeb | 243.3 / 192.4 | 122.8 / 142.7 | -39% |
| sciex-stoyan | 171.2 / 174.4 | 122.3 / 119.8 | -30% |
| agilent mouse, MS1 centroided | 30.2 / 30.0 | 26.9 / 26.0 | -12% |
| thermo-labelfree | 112.1 / 124.3 | 109.7 / 107.3 | -8% |
| agilent-dia profile | 136.6 / 120.5 | 118.7 / 118.0 | none to -8% (one slow master run) |
| waters-mse | 138.3 / 125.7 | 128.8 / 127.6 | none (bound by the share's bandwidth) |
| agilent-dia centroided | 7.1 / 7.3 | 7.0 / 7.0 | none |

Mobilion `.mbi` (HDF5): excluded (`b60061bdd5`). 4 runs from `\\BSPRATT-UW3\data\MobilIon\ParallelTest`
(440 MB; copied to `D:\data\MobilIon`, document with its missing .imsdb reference removed), master vs branch:
D: 71.5/72.1/71.5 vs 69.3/70.4/69.8; NVMe 20.4/20.6/20.8 vs 20.3/20.4/20.7; network 40.0/42.5 vs 41.2/43.7
(`D:\bench\nonim-ab\prefetch-mobilion-*`). The reader uses the cache (warm import 18.7 s vs 76 s cold on
D:) but reads ~the whole file at open in ~2.5 KB reads (41,533 reads for 107 MB); open 9.7 s vs 9.6 s for
all spectra. The prefetch starts after the reader opens the file (so a reader that does not share its
files just gets no prefetch), which is too late for .mbi; it read every file twice for nothing.

TeamCity (bt209, MacCoss TeamCity Agent 1; `tc-compare-5092.txt` in the session folder): PR build #22904
(`1061ba83d7`) vs master #22895 and #22873 on the same agent: all 1,865 common tests 48.8 min vs 48.6/49.7
(-0.6%; the two masters differ by 2.4%), import-related tests +0.7%. No measurable change; the agent's test
data are small and on a local SSD. The largest per-test increases were search tests (TestDdaSearchTide
+3.4 s, TestDiaSearch, TestDdaSearchMsgfPlus, TestEncyclopeDiaSearch +1.6-1.8 s), single runs, within noise.

## Measurements behind the design

- Estimate error (stored data points as the proxy for bytes;
  `C:\Dev\ai\.tmp\sessions\20261128-82a4d0e8\prefetch-estimate-error*.csv`): estimate ahead of the
  reader by up to 17% (Thermo 440 MB: 75 MB), 28% (Sciex 219 MB: 61 MB), 292 MB (Waters MSe 4.6 GB
  function), 276 MB (Waters IMS 1.9 GB `.cdt`); reader ahead of the estimate by at most 145 MB.
- Files held open by the readers (`Probe-ReaderFiles.ps1` in the same folder): `.wiff2` holds only
  itself (not a `.wiff.scan` beside it); `.wiff` holds `.wiff` + `.wiff.scan`; Waters IMS holds the
  `.cdt` files and none of the `.DAT`.
- Agilent profile (dotTrace, `perf-agilent-dia-master.dtp`): reader thread 86 s of ~100 s in
  MHDAC `GetSpectrum` - `AverageSpectra` / `ConvertRawDataToMassUnits` 34 s, `ReadRawData` 27 s,
  `CreateXArrayForSteppedData` 18 s. Bundled MHDAC is 10.0 (`MassSpecDataReader` 10.0.1.10305).

## Tasks

- [x] RawFilePrefetcher + hook in SpectraChromDataProvider
- [x] /code-review medium and fixes (constructor-failure leak, seek, multi-sample guard, join on
      Dispose, enumeration off the import thread, background thread from the start)
- [x] Trailing margin from the measured estimate error
- [x] Per-vendor file list; Waters `.cdt`
- [x] Removed the `SKYLINE_RAW_PREFETCH_MB` experiment switch
- [x] Agilent: read the profile or peak file by the MS levels read and their centroiding (`1997316b74`)
- [x] Network share measurements; Mobilion measured and excluded (`b60061bdd5`)
- [x] tcinspect clean on `b60061bdd5`
- [x] /code-review high on the branch (second round, `1061ba83d7`): fixed Agilent mixed levels dropped by
      the size filter (Agilent/Bruker now skip it), excluded .mz5/.mzMLb/.uimf with .mbi (unmeasured), per-file
      open failure skips only that file, dispose outside `_dataFileLock`, SRM spectra count as MS/MS read,
      removed the 4-file cap. Dropped: a later exclusive open by a vendor library (no managed reader opens
      data files; no failure in any run; noted in the PR), and `_FUNC*.DAT` matching `.DATbak` (false on .NET
      10, checked). tcinspect clean.
- [x] /code-review high on PR #5092 (third round, `37fb4b43f8`): MS1 not counted as read with SRM spectra,
      test asserts the prefetcher was created, corrected Dispose and thread priority comments. Dropped: the
      late exclusive open again (decided), and Agilent MS/MS stored peak-only beside profile MS1 (no data to
      verify; the fix would read MSPeak.bin for every profile import). tcinspect clean.
- [x] TestRawFilePrefetchFiles (in Test/DataSourceUtilTest.cs)
- [x] Build, CodeInspection, tcinspect clean; full SkylineTester run (fr-FR, perf tests on)
- [x] Push branch, open PR (with the Agilent note and the multi-sample limitation)

## Test results

- SkylineTester full run 2026-11-29/30 (review-fix build): 1278 tests, 4 failures, none from this
  change - TestDiaQe/TtofDiaUmpireTutorialFullFileset coefficients (#5065, machine-dependent; within
  its 0.15 tolerance), TestOspreySearch (access denied on staged tool dir), TestDiannGlobalQValueFilter
  (leftover `.ses` temp file). The nightly DIA-Umpire tests passed in the same run.

## Not done here

- Multi-sample `.wiff` / `.wiff2`: would need each sample's byte range in the file. First check
  whether samples are stored contiguously (file read offsets for one sample, e.g. with `wpr`, on
  `D:\data\Jiny\20260205 Pitera SHS.wiff`, 9 samples); if not, a single shared prefetcher per drive
  is the alternative. Left out by decision on 2026-11-30.
- Shimadzu: not measured. No full-scan .lcd on hand (only 12 MB SRM files in `D:\data\Wesley`); the one
  support thread with LCMS-9030 DIA data (62768, 2023) never shared the file. Left out on 2026-11-30.
- One shared prefetch queue per drive for parallel imports (thermo-mikeb: 67 s in-process vs 48 s
  with a single external sequential stream).

## Progress Log

### 2026-12-02 - Merged

PR #5092 merged as commit 1ec8b04. Shipped RawFilePrefetcher: a low-priority thread that reads a
single-sample source's vendor data files sequentially, up to 256 MB ahead of the reader position
estimated from the fraction of spectra read, so the OS file cache already holds the pages the vendor
reader asks for. Cold-cache imports up to 51% faster on a hard drive and 39% on a network share, no
case slower; TeamCity showed no change either way (test data already cached). Formats read through
their own index (.mbi, .mz5, .mzMLb, .uimf) and multi-sample .wiff/.wiff2 get no prefetch. Deferred
(see "Not done here"): multi-sample .wiff/.wiff2, Shimadzu measurement, a shared per-drive prefetch
queue for parallel imports. The fleet-wide before/after check comes from the Nightly runs.
