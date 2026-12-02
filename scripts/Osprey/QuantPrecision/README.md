# Quantitative precision A/B: two Osprey builds on the standard datasets

These scripts compare two Osprey builds (`old` and `new`) on the four standard regression
datasets. They answer three questions about a change that moves peaks or peak boundaries:

1. **Identifications.** How do precursors, peptides, protein groups and run-level detections
   change at 1% FDR? Which precursors are lost or gained, and what does each task cost in time
   and memory? (`compare_ids.py`)
2. **Error control.** Does the entrapment FDP at reported q = 1% move? Osprey's in-process
   FDRBench curve answers this for both passes (`--model-diagnostics`, `compare_fdp.py`).
3. **Quantitative precision.** Is the peptide and protein CV over replicate injections better
   or worse when Skyline integrates the peaks at each build's boundaries? (Skyline + PRISM:
   `sky_prep.py`, `Run-SkylinePrism.ps1`, `compare_cv.py`)

They were first used for the reconciliation width floor (the `WidenPeak` action, pwiz branch
`Skyline/work/20261201_osprey_reconcile_width_floor`).

## The quantification pipeline

The same one the MacCoss lab uses for an Osprey search of an experiment. The
`panorama-dia-pipeline` and `skyline-diann-import` Claude plugins build the document.

1. **Skyline document from the old result** (`sky_prep.py`, then the first part of
   `Run-SkylinePrism.ps1`).
   - The result `.blib` is the document library. Its peptides are added as a peptide list, then
     associated with proteins from the FASTA.
   - Settings come from the search: Trypsin/P with 2 missed cleavages, the result's lengths and
     charges, Carbamidomethyl (C), and the instrument's fragment m/z range.
   - Results come from the same mzML files Osprey searched. Each precursor is integrated at its
     blib peak boundaries.
2. **MS2 fragments only.** `--full-scan-precursor-isotopes=None`, and PRISM's
   `transition_rollup.use_ms1: false`.
3. **Extraction window from Osprey's own MS2 calibration** of these runs
   (`<run>.calibration.json`, `ms2_calibration`).
   - Skyline centres its window on the theoretical m/z and cannot shift it. So the window is
     |mean error| + 3 SD on each side, the largest over the runs: Osprey's own tolerance is 3 SD
     around the calibrated mean.
   - Unit resolution (Stellar ion trap): QIT, full width 2 x half-width in m/z (0.82 m/z here).
   - HRAM (Astral): centroided, half-width in ppm (5.8 ppm here).
4. **The new document is the old document with every boundary from the new result's blib
   imported** (`sky_boundaries.py`, `--import-peak-boundaries`). The two documents hold the same
   targets, transitions and spectra; only the integration boundaries differ.
5. **PRISM** (`prism-config.yaml`).
   - Transition rollup: sum of MS2 fragment areas per peptide.
   - Normalization: RT-LOWESS.
   - Protein rollup: median polish.
   - All runs of a dataset are replicate injections of one HeLa digest. Each is therefore a
     Standard (PRISM's Reference), and batch correction is off.
   - `compare_cv.py` reads the median peptide and protein CV (raw and corrected) from each
     `qc_report.html`.
   - It also computes raw precursor CVs (sum of MS2 fragment areas) on the precursors both
     documents share, split by how many runs the old search detected each one in.

## Running it

Every script reads and writes one work folder, `<Root>`. The Python scripts take it from
`$env:OSPREY_AB_ROOT`, or from the current directory if that is unset.

```powershell
$Root = 'D:\Osprey-AB'
$env:OSPREY_AB_ROOT = $Root
# 1. stage the data (and the decoy-stripped entrapment library) with the checkout's regression script
pwsh -File D:\Dev\pwiz\pwiz_tools\Osprey\regression.ps1 -Dataset All -StageOnly -NoBuild -DownloadsPath "$Root\Downloads"
.\New-AbDatasets.ps1 -Root $Root -PwizRoot D:\Dev\pwiz
# 2. search: old then new on each dataset, one at a time (about 75 min, 16 threads)
.\Run-OspreyAB.ps1 -Root $Root -OldExe <old build>\Osprey.exe -NewExe <new build>\Osprey.exe
python -I compare_ids.py          # writes compare_ids.json; per-dataset tables to stdout
python -I compare_fdp.py          # StellarLibDecoy, StellarGenDecoyEntrap
# 3. Skyline + PRISM, one document build at a time (Stellar ~6 min, Astral ~25 min)
python -I sky_prep.py Stellar
.\Run-SkylinePrism.ps1 -Root $Root -Dataset Stellar -SkylineCmd <SkylineCmd.exe> -PrismDir <prism-dotnet-vX>
python -I compare_cv.py Stellar
```

Repeat step 3 for Astral. Snapshot each build's output folder before searching
(osprey-development skill, "Starting a long run"). Both builds get the same
`OSPREY_VERSION_OVERRIDE` so they share one spectra cache. Never run two Osprey processes at
once, and don't run a Skyline build during an Osprey search whose time or memory you are
measuring.

## Datasets

| Dataset | Runs | Library | Notes |
|---|---|---|---|
| Stellar | 3 HeLa, unit resolution | SkylineAI predicted | generated decoys |
| StellarLibDecoy | same runs | Carafe, target + decoy + entrapment | library decoys, pairing manifest |
| StellarGenDecoyEntrap | same runs | Carafe, entrapment, decoys stripped | generated decoys, FDRBench files |
| Astral | 3 HeLa, HRAM | SkylineAI predicted | generated decoys |

Skyline + PRISM runs on Stellar and Astral, the two with a FASTA for protein association.
