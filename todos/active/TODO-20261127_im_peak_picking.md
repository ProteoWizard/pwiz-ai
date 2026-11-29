# Use the ion mobility dimension in peak picking when no IM filter value is set

## Branch Information
- **Branch**: `Skyline/work/20261127_im_peak_picking`
- **Base**: `master`
- **Created**: 2026-11-27
- **Status**: In Progress
- **GitHub Issue**: [#5083](https://github.com/ProteoWizard/pwiz/issues/5083)
- **Module**: `skyline`
- **PR**: (pending)
- **Requester/Reporter**: John (Agilent, 2018 report with mouse liver digest data) - `Requested by John.`

## Objective

When IM data is present and a precursor has no IM filter value, chromatograms are
extracted by summing across the whole IM dimension, peak picking runs on those summed
traces, and the IM library editor's *Use Results* takes the IM value from whichever RT
peak was picked. Interference can pick the wrong peak, and re-importing with the learned
IM value then locks the error in. Treat IM as a search dimension during peak picking
instead of collapsing it.

## Tasks

- [ ] Map the current path: summed-IM extraction, peak picking, IM library *Use Results*
      (including the 24.1 isotope-distribution matching)
- [ ] Find IM candidates per RT peak (cheapest first: IM profile at candidate RT apex from
      raw spectra; then IM-band extraction; then 2D RT x IM apex detection)
- [ ] Add peak scoring features for IM agreement (isotope IM apex consistency; fragment IM
      offset from precursor IM) usable by default and mProphet models
- [ ] Record the IM value that goes with the chosen peak so *Use Results* can store it directly
- [ ] Support MS1-only IM data (isotope agreement only) as well as fragmentation data
- [ ] Measure import time and memory against summed-IM extraction; opt-in setting acceptable at first
- [x] Locate John's 2018 data - \\BSPRATT-UW3\data\JohnF (84 GB), copied to D:\data\JohnF
- [x] Extract 5ug_MouseLiverDigest_IM-MS.d (MS1-only run, 9.8 GB) from IM\Protein Digest Data.zip
      into D:\data\JohnF\IM\ (where the 2018 .sky files expect it)
- [x] Find the 48.8 min case: John's email "The Summum Bonum on Drift Time / CCS Annotation"
      (2018-09-29). K.IMFVGGPNTR.K 2+ (546.2870; M, M+1, y6 601.3052+) in
      5ug_MouseLiverDigest_AltFrame_IM-MS.d, after CCS Predictor on M/M+1 then adding one
      fragment. Skyline picked ~50.1 min; M+1 has a large interference apex at 50.7, M peaks at
      52.0; John expected the small co-eluting 48.8 min peak. His drift spectrum at 48.8 showed no
      IM ambiguity. Peptide is in the full MouseLiverDigest_by_AutoMSMS*.sky docs, not the
      3-precursor subset. He asked to search for a common drift apex over the RT window with the
      high-energy offset off or small - i.e. bands must carry the fragment offset or tolerate it.
- [x] Second fixture: trim IMFVGGPNTR (546.287 / 547.2884 / 601.3052) from the AltFrame .d -
      one mzWindow must span 545.5-602, so even at 47.5-53 min it is 176 MB
      (D:\bench\im-peak-picking\trim\IMFVGGPNTR_trim2.mzML); perf-test data, not repo.
      Doc: D:\bench\im-peak-picking\trim\IMFVGGPNTR_only.sky (no IM, no library, RT filter none).

## Prototype status (2026-11-27, uncommitted in C:\Dev\PeakPickWithIM)

* Setting: TransitionIonMobilityFiltering.SearchIonMobilityWhenUnknown (XML
  search_ion_mobility_when_unknown, both 26.11/Current xsd, audit-log name); CanSearchIonMobility
  requires a window width mode other than none.
* Bands: SpectrumFilter.GetIonMobilitySearchBands - 10%..100% of the file's max IM, WidthAt()
  wide, half overlap (117 bands at RP50 on John's 59.5 ms range); not FAIMS/SONAR. Needed
  SpectraChromDataProvider.NeedMaxIonMobilityValue to fetch the max when searching.
* Competition: ChromCacheBuilder.GetChromDataSets splits a precursor's chromatograms by band IM;
  PeptideChromDataSets keeps extra bands aside (_ionMobilityBandSets), scores each band by
  picking peaks on clones, keeps the winner before the normal pick. Ranking = best legacy
  CombinedScore (placeholder). TEMPORARY Console.WriteLine diagnostics still in.
* Test TestIonMobilitySearch (TestData, IonMobilitySearchTest.zip 2.9 MB): summed picks 17.53;
  searched picks 19.30 (band 23.33 ms) - red.
* FINDING: in MS1-only M/M+1 data with no RT constraint, the 22.4-23.8 ms bands hold three clean
  features: 17.53/17.67 (idotp 0.98-0.99), 19.30 @ ~23.5 ms (idotp 0.97, shape 0.97) and
  20.52 @ ~22.6 ms (idotp 0.97-0.997, shape 0.93-0.99). The 19.5 interferer drops to idotp
  0.61 in the 22.4 band, so bands do remove the summed-IM interference, but nothing in M/M+1
  alone says which clean feature is VLSSIEQK. The test doc stripped John's library (ID RT
  20.1 from the AutoMSMS run) and ms2_ids +/-5 min filter; even with them, 19.30 is in range.
  Fragments (AltFrame run) or an ID/predicted RT are what can decide. Needs Brian's call on
  the test's premise and on band ranking.
* Brian 2026-11-27: use AltFrame data, both peptides. Perf test PerfIonMobilitySearchTest
  (TestPerf), data PerfIonMobilitySearch.zip (167 MB; local copy in c:\Skyline T&est ^Data\
  Perftests until uploaded to panoramaweb perftests): VLSSIEQK_AltFrame (17-21.5 min, m/z
  451.5-692, -z --32) and IMFVGGPNTR_AltFrame (47.5-53 min, 545.5-602), hand-written expanded
  XML docs (John's compact AltFrame doc embeds results in transition_data and can't be stripped
  without the original raw path). Shared helper TestUtil/IonMobilitySearchTestUtil.cs.
  TestData TestIonMobilitySearch now checks only: IM recorded and isotope dot product >= 0.95.
* Band ranking changed from CombinedScore to idotp x shape (precursor-product cross shape,
  else isotope shape) + 0.001 x CombinedScore tie-break. Results: IMFVGGPNTR summed 48.82 (summed
  is NOT wrong in this run - John's miss came from re-import with the drift time learned from the
  summed pick), searched 48.82 @ 25.6 ms (correct; with CombinedScore ranking it was 49.25 @ 27.7);
  VLSSIEQK summed 17.92, searched 19.25 @ 23.47 ms (idotp 0.974, cross shape 0.859) vs 20.39 @ 23.0
  (0.997, 0.788). No ground truth for VLSSIEQK in the AltFrame run (20.52 is the MS1-only run;
  John's AltFrame doc recorded 19.45, itself a summed pick). Asked Brian.
* Follow-up: the final pick inside the winning band is the normal CombinedScore pick, which can
  differ from the peak that won the band - consider seeding it with the winning peak.

## Test Data (John, Agilent DTIMS, 2018)

* Case 1 (IM\Occasional Miss-Annotation of Drift Time (2).pptx, slides 1-3):
  R.VLSSIEQK.S 2+ (452.2609), 1433S_MOUSE, doc MouseLiverDigest_by_AutoMSMS-IM-Only.sky on
  5ug_MouseLiverDigest_IM-MS.d. Interferer at 19.5 min dominates M+1 (452.76) at a different
  drift time; correct peak 20.5 min with M and M+1 co-aligned near 23 ms. Doc's 3 targets:
  AVTEQGHELSNEER 3+, NVTELNEPLSNEER 2+, VLSSIEQK 2+.
* AltFrame All-Ions run: IM\5ug_MouseLiverDigest_AltFrame_IM-MS.d (23 GB),
  doc IM\MouseLiverDigest_by_AutoMSMS\MouseLiverDigest_by_AutoMSMS.sky.
* Slide images extracted to ai/.tmp/sessions/20261127-impeak/johnf_pptx/.
* 3-precursor doc: IM\MouseLiverDigest_by_AutoMSMS-IM-Only-SubsetBSP.sky (+ .blib/.slc document
  library). ai/.tmp/sessions/20261127-impeak/Make-NoImDoc.ps1 strips results (and IM unless
  -KeepIonMobility). Runs live in D:\bench\im-peak-picking (doc library copied beside each doc).

### Baseline on master (2026-11-27, Debug build, ~30 s import)

* No IM (JohnF_Subset_NoIM_master.sky): VLSSIEQK 2+ picks 19.502 min, isotope_dotp 0.810,
  original_score 14.12 - WRONG, reproduces John's report.
* With 2018-learned IM 22.598 ms, RP 50, window 0.904 ms (JohnF_Subset_WithIM_master.sky):
  VLSSIEQK picks 20.521 min, isotope_dotp 0.992, original_score 14.82 - RIGHT. So a single
  RP50-wide band at the right drift time is enough for the existing picker to separate the
  interferer. AVTEQGHELSNEER (18.42) and NVTELNEPLSNEER (44.97) pick the same peak either way.

### Test data trimming (2026-11-27)

* CCS conversion exists only in vendor readers (pwiz/data/msdata/IIonMobilityCcsConversion.cs:
  Agilent, Bruker, Waters, Mobilion), never mzML. So band range = CCS trendline when the file
  converts, else the file's observed IM range (fallback makes mzML test data possible).
* msconvert --combineIonMobilitySpectra + scanTime [1020,1440] + mzWindow [450,455] gives a
  15.9 MB mzML (D:\bench\im-peak-picking\trim\VLSSIEQK_trim.mzML) - BUT it is corrupt:
  m/z and intensity arrays 13,618 long, raw ion mobility array 2,031,351 long.
* Root cause: pwiz C# port regression. pwiz/analysis/SpectrumListMzWindow.cs trims only m/z and
  intensity. The retired C++ SpectrumList_MZWindow (git show 6dd40d8c93^:pwiz/analysis/
  spectrum_processing/SpectrumList_MZWindow.cpp) sort_together'ed and trimmed every array of
  m/z length. Needs a pwiz-module fix (separate PR) before the trimmed test data is usable.
* Unverified side note: every combined spectrum also carries a scan-level "ion mobility drift
  time" (29.9298, constant). Stripping it did not change the result (array mismatch dominates);
  check whether C++ msconvert wrote it too.
* With the corrupt file: no-IM import picks 17.53 min (isotope dotp 0.99) because RT filter and
  library were removed for the test doc; with IM 22.598 no peak at all.

## Acceptance

- John's 2018 cases pick the right peak with the right IM value (20.5 min rather than
  19.5 min; the 48.8 min peak where M, M+1 and top fragment align in RT and IM)
- IM library filled by *Use Results* after one import matches one built from a clean,
  simple-mixture run, within tolerance
- No regressions when IM filtering is on

## Regression Test

- **Test name**: (filled in once written)
- **Test project**: TestFunctional or TestPerf (depends on data size)
- **Fails on master**: (pending)
- **Passes on fix**: (pending)

## Progress Log

### 2026-11-27 - Session Start

Starting work on this issue. Branch created in C:\Dev\PeakPickWithIM.

Design constraint from Brian: do NOT seed candidates from RT peaks found in the summed-IM
chromatogram - interference in the sum is the very problem, so the true peak may never be
a candidate. Candidates must come from IM-resolved data (sliding IM window / IM bands /
2D RT x IM), which is the expensive option; cost must be bounded and measured.

Code map (paths under pwiz_tools/Skyline):
* IM window per precursor: SpectrumFilter ctor (Model/Results/SpectrumFilter.cs:230) via
  SrmSettings.GetIonMobilityFilter (SrmSettings.cs:1037); EMPTY when nothing known, and
  SpectrumFilterPair.FilterSpectrumList then sums every IM bin (SpectrumFilterPair.cs:204-428).
* Extraction key PrecursorTextId includes the IonMobilityFilter (SpectrumFilter.cs:302), so K
  band filters per precursor are cheap to create at extraction.
* BUT downstream grouping ignores IM: ChromKey.ComparePrecursors (ChromHeaderInfo.cs:2030) and
  PeptideChromDataSets.FindAndMerge (PeptideChromData.cs:943) would fold all K bands into one
  ChromDataSet as duplicate transitions. Band competition has to happen explicitly before
  peak picking / storage.
* Scoring calculators (Scoring/IPeakScoringModel.cs:699 CALCULATORS) see no IM at all; ChromPeak
  has no IM field. Only extraction filter IM is stored (ChromTransition.IonMobilityValue ->
  TransitionChromInfo.IonMobility).
* Use Results: IonMobilityFinder (Model/Results/IonMobilityFinder.cs); GetApexRTs :392 uses ALL
  stored candidate peaks of M0, isotope iDotP matching in EvaluateBestIonMobilityValue :511.
* Must work for ALL IM flavors (Brian): DTIMS (Agilent, ms), TWIMS (Waters, ms, MSe), TIMS
  (Bruker 1/K0, PASEF/diaPASEF/All-Ions), SLIM (MOBILion), FAIMS (Thermo/SCIEX compensation_V,
  discrete CV per scan). Waters SONAR (waters_sonar units) is not IM - excluded. Keep the band
  generator per-flavor and everything downstream flavor-agnostic (bands are just IonMobilityFilters).
  Flavor differences to handle: continuous vs discrete (FAIMS: one band per observed CV, no
  sliding); combined 3-array vs per-scan IM spectra (SpectrumFilter.IsOutsideIonMobilityRange
  rejects per-scan IM outside known windows); diaPASEF MS2 already restricted to the window
  group's IM span; high-energy fragment IM offset (Waters/Agilent all-ions) vs none (TIMS);
  WidthAt() returns 0 for WindowWidthMode.none so a default band width per unit is needed;
  CCS-trendline narrowing only where CCS conversion exists (not FAIMS).
* Brian 2026-11-27: we may ASSUME CCS conversion is available, and may REQUIRE a functional
  FilterWindowWidthCalculator.WidthAt (non-none window mode) for the opt-in feature. So: band
  search range per precursor = per-charge CCS-vs-m/z trendline +/- tolerance, converted to the
  file's IM units via the file's CCS calibration; band width from WidthAt. FAIMS (no CCS) keeps
  the discrete one-band-per-CV path, which is cheap anyway.
* Brian 2026-11-28: the CCS-trendline narrowing is NOT viable - dropped. Bands keep covering the
  file's IM range; search cost has to come down by other means.
* Candidate tests: TestPerf MeasuredDriftValuesPerfTest (PerfMeasuredDriftTimes.cs, Agilent .d,
  no IM library then Use Results), AgilentIMSImportTest; TestData WatersImsMseNoDriftTimesChromatogramTest.

### 2026-11-29 - Search cost: extraction, not picking; candidate IMs by apex detection

* Bruker PASEF Mascot, Release, wall clock (D:\bench\im-mining\bandcount.csv): summed 55 s, full
  search 242 s, search with band picking skipped 220 s. So extraction is the bottleneck (picking
  adds only 22 s; dotTrace CPU totals overstated it because picking runs on several threads).
  Picking skipped, n wide bands: 1 -> 51 s, 4 -> 59, 12 -> 83, 24 -> 116, 48 -> 190. A pass costs
  ~48 s to read plus ~2-3 s per band, so coarse-to-fine over several passes loses (halving from
  4 bands ~350 s); best is two passes at ~150-165 s. Not worth the import-pipeline change.
* Direction instead: keep matched (IM, intensity) points in one pass, find candidate IMs by 2D
  RT x IM apex detection, build exact band chromatograms only at those IMs, score as today.
* Simulated on the existing 94 bands (TEMP IMSEARCH_CANDIDATES=K: union of the top-K apex bands
  of the M0, M+1 and two strongest fragment maps; scoring unchanged). IM within half a window
  of same-file MS/MS ID IMs in the redundant blibs (compare_id_im.py):
  Bruker (12,437): full 11,468; K=1 10,662; K=2 11,381; K=3 11,483; K=5 11,496.
  Agilent (120): full 90; K=1 89; K=2 91; K=3 90; K=5 91. Waters (6): all 6.
  So K=3-5 candidates match or beat the full search. Next: the IM-resolved point collector in
  extraction, which is what actually saves time.

### 2026-11-29 - Binned extraction replaces the 94 bands (uncommitted in C:\Dev\PeakPickWithIM)

* Sparsity check first (D:\bench\im-mining\sparsity.log): per precursor per Bruker frame the band
  sets wrote ~534 dense values, ~69 non-zero; the points fall in ~61 quarter-window bins.
* Design: a searched precursor gets ONE filter pair over the search range carrying an
  IonMobilityBinLayout (quarter-window bins); FilterSpectrumList also accumulates sparse
  per-target bins (IonMobilityBinAccumulator), ChromCollector spills them (IonMobilityBinCollector),
  ChromExtra carries IonMobilityBinnedChromatogram to PeptideChromData. There, candidates are the
  top 5 2D apexes (4-bin windows, smoothed over time) of M0, M+1 and the 2 strongest fragments;
  exact window chromatograms are built from bins at each; scoring/selection as before; the winner's
  recorded IM moves to the M0 apex over the winning peak (chromatograms stay as built, like the old
  Gaussian refine). New file Model/Results/IonMobilityBins.cs. Removed IonMobilityBandSet,
  VERIFY_BAND_SETS, band splitting in ChromCacheBuilder (back to master), competing band sets.
* Fixes found on the way: 4-bin windows centered on bins were biased 1/8 window -> windows centered
  on bin edges; area floor now applied before the identified-only filter (identified noise of area
  8 beat 176,705) with a lower floor (0.1%) for identified peaks (1% cost Bruker 28 real weak IDs);
  re-centering the window itself and rescoring hurt (VLSSIEQK idotp 0.912, test red), so only the
  recorded IM moves.
* Release, Searched_bins7 vs Searched_v6 (94 bands): Bruker 106 s vs 242 s (summed 55 s);
  IM within half a window of IDs 11,597 vs 11,468 (median err 0.098 vs 0.077 window); peak holds
  ID time 12,435 vs 12,435. Agilent 90 vs 90 IM, 117 vs 117 RT. Waters 6/6. MobilIon 18/30 same
  as before (no yardstick). TestIonMobilitySearch passes.

### 2026-11-29 - Isotope agreement squared, review fixes, format 26.12 (uncommitted)

* PerfIonMobilitySearchTest failed with bins: VLSSIEQK interferer at 19.25 scored 0.793 at its own
  apex window (23.10 ms) vs 0.756 for 20.66 @ 22.80. The M-1 lowers its idotp (~0.80 vs 0.89) but its
  precursor-fragment shape is ~0.97 (y1 147.113 is generic in all-ions data). Old 94-band grid never
  sampled it at its apex. Fix (Brian chose option 1): agreement = idotp^2 x shape, with a comment.
  Searched_bins8: Bruker IM 11,764 (v6 11,468), ID-time peaks 12,436; Agilent IM 91 (v6 90); Waters 6/6.
* /code-review high (9 findings), all fixed: TEMP diagnostics removed (plus early return when search
  is off); spill sizing counts bins only for binned chromatograms; too many bins -> no search instead
  of a truncated range; M-1: a distribution M-1 with proportion 0 (every unlabeled peptide here) is
  still the search M-1, one with a real proportion (incompletely labeled heavy) is not; non-searched
  sets drop any search M-1; recentering works in bin coordinates (MS2-only with HE offset);
  error-message count; GetInterpolatedIntensities no longer copies per element (same fix left
  uncommitted in C:\Dev\PerformanceTweaks for that session).
* Format: new attribute was in shipped 26.11 xsd -> added DocumentFormat.VERSION_26_12 (CURRENT),
  restored Skyline_26.11.xsd, attribute only in Skyline_Current.xsd; SrmSettingsTest
  SerializeIonMobilityTest round-trips search_ion_mobility_when_unknown.
* Removed mining copy hooks from 4 perf tests (back to master) and KeepDocumentForMining.
* Green: 33-test sweep incl. 17 IM import tests, IonMobilitySearchTest, PerfIonMobilitySearchTest,
  TimeIntensitiesTest, PeakShapeStatisticsTest, CodeInspection (D:\bench\regress_im_sweep_bins3.log);
  SrmSettingsTest, SchemaDocumentsTest, SrmDocumentTest (42 tests). Note: Build-Skyline default does
  not rebuild TestPerf - use -Target TestPerf after changing TestPerf/TestUtil.
* Still to do: re-time Bruker (last clean timing 103-106 s vs 242 s; bins8 timing 121 s was taken
  during the code review), commit, PR after the perf PR merges.
