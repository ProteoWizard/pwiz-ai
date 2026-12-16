# TODO-20261210_ztscan_combined_spectra.md

## Branch Information
- **Branch**: `Skyline/work/20261211_wiff2_precursor_info` (worktree `C:\dev\pwiz-wiff2precursor`)
- **Base**: `master`
- **Created**: 2026-12-10
- **Status**: PR open. Combined spectra shelved (no Skyline speed-up); SONAR-style bin spectra shipped.
- **Module**: `pwiz`
- **Related**: `TODO-20261105_pwiz_demux_port.md` (PR 5, ZT Scan scanning demux, consumes this);
  ZT Scan structure analysis in `completed/2026/06/TODO-20260612_net8_port.md` ("ZT Scan is a
  scanning quadrupole").

## Objective

Read Sciex ZT Scan (Zeno trap scanning quadrupole) data in bulk: every Q1 bin of one cycle combined
into one spectrum, the way combined ion mobility and Waters SONAR spectra work.

## Decisions (Matt, 2026-12-10)

- **mzML output**: SONAR-style per-point `scanning quadrupole position lower/upper bound m/z`
  arrays (MS:1003157/1003158), one combined spectrum per cycle under `--combineIonMobilitySpectra`.
- **Direct callers (Skyline, Osprey)**: an index mode where the per-point array holds the bin
  number, plus a file/run-level lookup from bin to quadrupole settings, as Waters SONAR does today
  (`ReportSonarBins`, `IWatersSonarSpectrumList`). Make that interface vendor-neutral rather than
  reusing the Waters names.
- **SDK access**: the bulk reader lives in our Wiff2 plugin and calls the SDK's internal
  scan-reader types directly, granted with `IgnoresAccessChecksTo` (no IL patching of SDK logic).

## Facts established

- Corpus file `D:\test\ABI\ZTscan\250814_ZTScan_100spd_A_3_G1.wiff2` (ZenoTOF 8600, 8.6 GB
  `.wiff.scan`): 430 experiments x 699 cycles. Experiment 0 = TOF MS; 1..429 = one Q1 bin each,
  tiling 392.76-899.78 in 1.1819 Da steps, the same map every cycle. Measured transmission FWHM
  ~11.8 Da (~10 bins), so `mzToBinRange` must widen by transmission, not bin width.
- Internally the SDK treats `GroupName == "ZTScan"` exactly like SWATH
  (`MassSpectrumProvider.IsSwathExperiment`).
- Public `GetSpectra` = per cycle a `ProductSpectrumRequest` that resolves the experiment, opens an
  `IScanReader` (`RawSampleMs.CreateScanReader()`), finds the cycle, decodes
  (`GetSingleCycleSpectrum` with the averaged TOF calibration) and centroids if asked. Scan records
  are (offset, length) per experiment per cycle in `.wiff.scan`; `IScanReader` can decode from an
  in-memory buffer (`GetMemorySteam`).
- Baseline, Windows msconvert on this branch: **index ~115 s** (one TIC per experiment, 430 of
  them), then **~2 ms per bin spectrum** (4,300 spectra in ~8 s). Profile spectra, ~4,100 points
  each, so a combined cycle is ~1.7 M points (~55 MB uncompressed with both bound arrays).

## Plan

1. Prototype `ZtScanBulkReader` (internals, shared scan reader): bulk-vs-per-bin byte equality on
   sampled cycles of the corpus file; measure per-cycle time vs 429 x per-bin. Profile where the
   ~2 ms per bin goes before deciding on a one-read-per-cycle buffer.
2. Build plumbing: compile against the SDK's internal types (bundle assemblies for reference,
   `IgnoresAccessChecksTo`), decide where the reference copies come from (vendor_api_ABI.7z).
3. Vendor-neutral scanning-quadrupole spectrum-list interface (bin count, bin -> window,
   mz -> bin range by transmission width); Waters SONAR implements it too.
4. `SpectrumList_Sciex`: combined mode (index from the cycle list only, so seconds not ~115 s),
   bound arrays for mzML, index mode for direct callers.
5. Tests: no ZT fixture exists (8.6 GB). Cut a small slice, or make the slice test opt-in on the
   corpus path; parity bulk vs per-bin is the core gate.

## Progress log

- 2026-12-10: Investigated SDK internals (decompiled bundle), current reader behaviour, combined
  IMS / SONAR representation in pwiz. Baseline measured. Design decided (above).
  Local working material (not committed, licensed vendor code): the extracted bundle and its
  decompiled sources are in `ai/.tmp/sessions/20261210-ztscan/sdk/` (`bundle/`, `dec/`); the
  pipeline entry points are `dec/Clearcore2.RFLight.SampleDataProvider/.../Processing/MassSpectrumProvider.cs`
  (`GetProductSpectrum`, `GetSingleCycleSpectrum`) and `.../Contracts/IScanReader.cs`.
- 2026-12-10 (prototype, uncommitted on `Skyline/work/20261210_linux_agilent_sciex_readers`):
  - Build plumbing: Wiff2Patcher's optional 3rd argument writes the unchanged vendor bundle
    assemblies to `vendor_api/ABI/wiff2-ref/` (23 DLLs, 1.1 MB; archive now 7.5 MB); Sciex.csproj
    extracts it; VendorSdkLoader's cache skips it; `Sciex.Wiff2.csproj` compiles against wiff2 +
    wiff2-ref with Krafs.Publicizer 2.3.2 (`Publicize` RFLight).
  - `AbstractWiffFile.CreateCycleReader` / `AbstractWiffCycleReader` / `WiffCycleSpectrum`;
    `Wiff2CycleReader` reproduces `GetProductSpectrum` + the API layer's framing zeros with one
    shared scan reader, services from the OFX locator singletons.
  - `ReaderSciexZtScanTests` (opt-in, PWIZ_ZTSCAN_WIFF2 or the D:\test path): bulk == per-bin
    exactly for cycles first/middle/last x (none, zeros, centroid) x 430 experiments. PASSES.
  - **Decode is not where the time goes.** Warm bulk vs per-bin per cycle: 10-40% faster profile,
    ~equal centroid (centroider dominates: ~2.3 s for the middle cycle). Middle cycles are 7.9 M
    profile points (15.4 M with framing zeros), far more than the earlier 1.7 M estimate.
  - **The real cost was scan-record loading, and it is an SDK bug.** `ExperimentInformation.ScanInfoItems`
    is lazy, one query per experiment (~240 ms each on this file, 104 s for 430).
    `RawSampleMs.PreloadExperiments(list, ...)` passes the not-yet-loaded *subset* to its bulk
    scan loader, so after open (all metadata loaded) it loads nothing; the whole-sample overload
    works: 1.4 s for everything. `Wiff2CycleReader.PreloadScanRecords`, called lazily by every
    `Wiff2Experiment` before its first TIC / cycles / spectrum / XIC request (best effort).
  - **Standalone win for the existing reader:** msconvert on the ZT file, index 115 s -> 9 s,
    index + 4,300 spectra 123 s -> 13 s, output identical (only index offsets differ, from the
    output folder name's length). Sciex.Tests 13/13.
  - Next: vendor-neutral scanning-quadrupole interface (plan 3), combined/index modes in
    SpectrumList_Sciex (plan 4). Consider shipping the preload fix on its own first.
- 2026-12-11 (uncommitted, same branch):
  - Preload holds under Skyline's options too (it is per-request, not per-config): simAsSpectra
    + srmAsSpectra + combineIonMobilitySpectra + vendor centroiding, 4,300 spectra 110 s -> 12 s,
    output identical.
  - **Skyline's `acceptZeroLengthSpectra = true` (MsDataFileImpl default) made opening this file
    take 38 min (2,277 s) even with the preload**: SpectrumList_Sciex's index build read one
    spectrum per Product cycle to test for precursor info (cpp does the same,
    SpectrumList_ABI.cpp:303-305), ~300k reads here.
  - Fix: `AbstractWiffExperiment.GetHasPrecursorInfoByCycle()` (virtual, null = per-cycle reads);
    `Wiff2Experiment` answers it with one public `GetSpectraInfo` request over the experiment's
    RT range, which the SDK fills from scan records with the same precursor rules as
    `GetSpectra` (MassSpectrumProvider.GetProductSpectrumInfo). Only theoretical gap: MS3 target
    taken from the first precursor rather than the second.
  - Verified with a throwaway diagnostic: all 51 readable corpus wiff2 files, ~620k Product
    cycles compared one by one (every cycle; none hit the stride cap), 0 mismatches. ZT file
    429 experiments: flags 0.55 s vs per-cycle reads 29 min; SSL2 SWATH (80 windows): 0.16 s
    vs 4.3 min.
  - Skyline options on the ZT file now: index-only open 10 s (was 2,277 s), output identical;
    index + 4,300 centroided spectra 13 s. Sciex.Tests 13/13.
  - Combined mode would avoid the per-cycle check anyway (index from cycle lists, bin windows
    from the method), but this fix is still needed for SWATH and uncombined ZT opens.
- 2026-12-14: perf-test data, cutters, combined mode (all uncommitted).
  - **WiffCut** (now `scripts/vendorcut/WiffCut` in pwiz, with RawCut beside it and a README): decrypt with
    Sciex's own SEE SQLite + the SDK's run-time password, delete/renumber `scanItems` outside a cycle
    range, rebase offsets, cut `.wiff.scan` (44-byte header: file length @4, payload length @32),
    recompute `header.scan_size` + CRC32C `scan_hash` regions, re-encrypt. Loads the SDK from the
    vendor cache at run time; no key in the tool.
  - Cuts of 250814_ZTScan_100spd_A_3_G1: cycles 0-2 (7.7 MB) and 432-457 (520 MB,
    `artifacts/wiffcut/ZTScan-500MB`) - spectra identical to the original's same cycles (profile and
    vendor-centroided; ids/indexes renumbered).
  - **Combined mode** in SpectrumList_Sciex (`--combineIonMobilitySpectra`, Skyline's default): one MS2
    spectrum per cycle = all bins concatenated in sweep order + `scanning quadrupole position
    lower/upper bound m/z` arrays (bin window bounds, or bin number with reportSonarBins); id
    `merged=429 sample=.. cycle=.. experiment=2`; precursor = whole sweep. Implements
    IIonMobilitySpectrumList + IWatersSonarSpectrumList (SonarMzToBinRange = bins within 5 bins'
    width of the m/z, from the measured ~10-bin transmission FWHM), so Skyline's SONAR extraction
    works with no Skyline change. Verified arrays == concatenated bin spectra exactly.
  - Skyline import of the 520 MB cut, 10,908-peptide human DIA doc (TOF 30k, Results-only):
    master 48-52 s; precursor fix 35 s; + preload 36 s; combined 30 s. Transition results identical
    across the uncombined configs. Reader alone: uncombined 28.3 s, combined 14.6 s - Skyline's SONAR
    extraction is now the bigger cost. Combined areas ~9.2x (sums ~10 bins vs one 1.18 Da bin).
  - TEMP switches still in the code for these timings: TEMP_PWIZ_WIFF2_NO_PRELOAD (Wiff2File),
    TEMP_PWIZ_SCIEX_NO_PRECURSOR_FLAGS + TEMP_PWIZ_SCIEX_NO_COMBINE (SpectrumList_Sciex). Remove.
- 2026-12-14/15: profiling, option 3, and the public-only decision (all uncommitted, Linux branch tree).
  - Combined mode profile (500 MB cut): Skyline sorted each multi-million-point combined spectrum
    (15.5 s CPU) and filtered every transition across all 429 bins (9.3 s) - ZT bins are dense
    profile (~12,300 points per bin on average, measured over 14 cycles; 1,500 early, 21,000 mid).
    Reader-side m/z merge + Skyline skip-if-sorted (SpectraChromDataProvider.IsSortedByMz) kept.
  - **Option 3 (chosen for Skyline):** with combine + reportSonarBins, each bin is its own spectrum
    at its cycle's first-bin time, whole-sweep precursor (no CE, so the bins group), bin number in a
    `scanning quadrupole bin` scan userParam; MsDataFileImpl.GetIonMobility reads it for SONAR units,
    so Skyline's IonMobilityRangeHelper binary-searches bins. msconvert (no reportSonarBins) keeps
    the m/z-merged combined spectra. Results identical to combined mode.
  - **Decision (Matt, 2026-12-15): public SDK path only for now.** Removed Wiff2CycleReader, the
    scan-record preload (needs RFLight-internal IStorageLocationPool/IStorageLocation/IRawSample/
    IRawSampleMs), Krafs.Publicizer and wiff2-ref (archive + Sciex.csproj + VendorSdkLoader +
    Wiff2Patcher reverted to the branch commits). Backup of the internal version:
    `ai/.tmp/sessions/20261210-ztscan/zt-internal-reader-state.patch` (+ Wiff2CycleReader.cs,
    vendor_api_ABI-with-wiff2-ref.7z).
  - Public replacements: a cycle's bins read with up to 8 concurrent public GetSpectra requests;
    wiff2 index build fetches each experiment's TIC + precursor flags in parallel (verified: serial
    vs parallel index ids identical on all 52 corpus wiff2, both acceptZeroLengthSpectra settings,
    1,485,416 ids); parallel bin reads == internal reader output (3 runs x 2 modes).
  - Full 8.6 GB file, Skyline import: master 621.5 s; uncombined+preload 339 s; combined 183 s;
    option 3 internal 152-162 s; **option 3 public-only 188 s**. Index-only open with Skyline
    options: serial no-preload 160 s, parallel 38 s, preload 12 s.
  - Bruker diaPASEF 0.95 GB 17-min run, same doc: 85-89 s (~92 s/GB) vs ZT option 3 ~18-25 s/GB.
  - Next: tests on the 3-cycle cut (bin spectra + combined + parallel index), decide the branch
    (public-only no longer needs the Linux branch's archive), tcinspect, Linux check.
- 2026-12-16: branch `Skyline/work/20261211_wiff2_precursor_info` (C:\dev\pwiz-wiff2precursor, local only):
  ee3ada66f5 precursor fix; b7b91edb24 ZT Scan bin spectra (+ combined); f20bc9ef59 code-review fixes
  (/code-review high: MS1 before its bins, cycle times from the longest bin TIC, precursor flags fall
  back unless every cycle answered - 0 fallbacks over 2,255 corpus Product experiments);
  2fec2a624e combined mode shelved per Matt (no Skyline speed-up; patch kept in the session folder as
  zt-with-combined-mode.patch); a63be1c81d fixture + tests. tcinspect clean on all of it.
  - Fixture ZTScan_3cycles.wiff2 + .wiff.scan = 977,222 bytes: WiffCut cut 0 3 --min-intensity 1200
    --strip-method --strip-scan-data. Verified: all 1,290 spectra present, each exactly the unfiltered
    points >= 1200 plus its base peak; stripping changes no msconvert output (profile, centroided).
  - WiffCut: --min-intensity (own TOF codec re-encoder; keeps each scan's base
    peak so no bin drops out), --strip-method (3 kept parameters: ScanGroupName, CERampStart/Stop;
    device_method emptied), --strip-scan-data (scanItem_Data NULL).
  - Tests: Sciex.Tests SpectrumListSciexZtScanTests (3); Skyline SmallWiffTest.Wiff2ZtScanCycleTest -
    every in-sweep precursor's chromatograms have exactly 3 raw points at the 3 cycle times. Note:
    ChromatogramInfo.Times is the interpolated grid; RawTimes is what extraction produced.
  - VendorCut (WiffCut + RawCut + README) moved from pwiz-ai into the branch as `scripts/vendorcut/`
    (uncommitted). Both opt out of the repo's Directory.Build files; a `scripts/vendorcut/.*` rule
    in vcs_ and nightly_trigger_and_paths_config.py starts no CI. Rebuilt there and rerun: the
    fixture command reproduces ZTScan_3cycles (.wiff.scan byte-identical, .wiff2 identical SQL dump).
