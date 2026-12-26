# Large Osprey test datasets - candidate catalog

> **Every run in this catalog is long enough to be reaped.** Before launching one,
> read [long-running-jobs-guide.md](long-running-jobs-guide.md): how to detach it so
> it survives, how to keep its log readable, and why not to wrap it in `cmd.exe /c`.

> **Launch with `--timestamp --memstamp`, and judge the run with `perfviz`.** The flags cost
> nothing and **cannot be added afterwards**: a six-hour run without them leaves no memory
> series to read, and the only remedy is to run it again. The sanctioned runners in
> `ai/scripts/Osprey/<DATASET>/` pass both already (`OspreyDatasetRun.psm1`), which is one more
> reason to use them rather than a hand-rolled command line.
>
> Then read the result with **`ai/scripts/perfviz.py <log> --png <out>.png`** (a terminal, or an
> agent that cannot open a browser - it prints peak, floor drift, sustained level and every
> reporting gap) or **`ai/scripts/perfviz.html`** (a human eye, the same two panes,
> interactive). Details in [memory-band-guide.md](memory-band-guide.md).

**Do not judge a long run by tailing its `[MEM ...]` lines.** They look like progress and
answer none of the questions that matter: they cannot show floor DRIFT across a phase, and by
construction they cannot show a REPORTING GAP - a gap is the absence of lines, so the thing you
are watching for is the thing that stops appearing. Worked example, 2026-09-09: a 446-run CHS
job was watched through `[MEM]` probes for six hours and read as healthy the whole time;
`perfviz.py` over the same log named the problem in one line - a single **618-second unreported
window** entering first-pass FDR, where the Stage-5 projection pass walks all 446 parquets
silently. The probes could not have shown it. Run the tool, look at the PNG.

Datasets bigger than the 82-file SEA-AD Pilot set, for scaling and cross-sample validation
work. SEA-AD is the current standard >3-file set (see
`ai/scripts/Osprey/SEA-AD/README.md`); this is the shortlist for what comes after it.

**Before starting a run at any of these sizes**, read the operational guidance - at 164+ files
a mistake costs a day, not a coffee break:

* `ai/docs/osprey-development-guide.md` -> "Long runs lock Osprey.exe" - snapshot the binary to
  `D:\test\osprey-runs\_bin\<tag>` and run from the copy (otherwise the build tree is locked for
  the whole run), plus the `OSPREY_VERSION_OVERRIDE` trap that makes a `-LinkFrom` resume
  silently re-run Stage 1-4.
* `ai/docs/memory-band-guide.md` - how to READ what the callout above told you to capture.
  `perfviz.py` reports peak, floor drift, the sustained level and every reporting gap; its
  per-phase table is the one to look at, because averaging the phases hides the one that hurts.
  Judge floor drift WITHIN a per-file phase; across phase boundaries a rising floor is expected,
  not an O(files) leak. Two numbers that are easy to misread: a managed PEAK is often mostly
  reclaimable garbage, and a high PRIVATE level is often Server-GC committed-but-free rather
  than live - the post-GC probe is what separates them, so quote the SUSTAINED level, not the
  peak.
* Which paths are O(files): none should be. The resident routes and their
  `OSPREY_ALLOW_UNFIXED_RESIDENT` allowance were removed on 2026-10-12; a run that cannot go
  per-run is refused rather than loaded whole.

**Every count and size below was MEASURED with a WebDAV PROPFIND**, not estimated from a
portal page. Verified 2026-07-28 from BRENDANX-UW8.

## Dataset location variables are OSPREYDEV_*

The runners find each dataset through per-machine environment variables, usually set once with
`setx`: `OSPREYDEV_SEAAD_DIR` / `OSPREYDEV_SEAAD_LIB` / `OSPREYDEV_SEAAD_ROOT`,
`OSPREYDEV_TDP43_DIR` / `OSPREYDEV_TDP43_LIB`, `OSPREYDEV_CHS_DIR` / `OSPREYDEV_CHS_LIB`,
`OSPREYDEV_ASTRAL3_DIR`, plus the shared `OSPREYDEV_TEST_BASE_DIR`, `OSPREYDEV_EXE`,
`OSPREYDEV_PROJECT_ROOT`, `OSPREYDEV_ROOT` and `OSPREYDEV_MM_ROOT`. Each dataset README
(`ai/scripts/Osprey/<DATASET>/README.md`) lists its own.

They are `OSPREYDEV_*`, not `OSPREY_*`, because **Osprey refuses to start when an `OSPREY_*`
variable it does not read is set**, as it refuses an unknown argument. A machine that still has
the old `OSPREY_*` names in its User environment fails every run until they are renamed -
for each one, copy the value to the new name and remove the old (then open a new shell):

```powershell
[Environment]::SetEnvironmentVariable('OSPREYDEV_SEAAD_DIR', [Environment]::GetEnvironmentVariable('OSPREY_SEAAD_DIR','User'), 'User'); [Environment]::SetEnvironmentVariable('OSPREY_SEAAD_DIR', $null, 'User')
```

## What each cohort measures

The three cohorts in active use are all human, all Orbitrap Astral DIA, all searched against
the same human Carafe library (`target+decoy+entrapment-20260817`, named for the SEA-AD FASTA; its
models were fine-tuned on the regression set's HeLa run, not on any of these cohorts - see the SEA-AD
README), and very different as samples. Sources: the Panorama folder
pages, wikis, plate layouts and metadata tables, read 2026-12-01. Only design-level facts are
recorded here (this repository is public); donor and sample metadata stays on Panorama.

| | SEA-AD Pilot-MTG | TDP-43 Plasma EV-Quant | CHS-SeerData |
|---|---|---|---|
| Material | brain tissue: middle temporal gyrus (MTG) | plasma extracellular vesicles | plasma, nanoparticle protein corona |
| Enrichment | none (tissue digest) | Mag-Net bead EV capture | Seer Proteograph XT, two nanoparticles (NP A, NP B) |
| Subjects | 75 donors + 7 pooled QC injections = 82 runs | ~130 plasma samples + batch QC / reference wells = 164 runs (163 usable) | 200 subjects x 2 nanoparticles + direct digests + assay controls = 446 runs |
| Question the study asks | Alzheimer's disease neuropathology | TDP-43 proteinopathy | cardiovascular health / aging cohort |
| Complexity per run | highest (tissue) | middle (EV-enriched plasma) | lowest (bead subset of plasma, short gradient) |
| Acquired | UW, May 2026 | UW, July 2025 (plate 2 re-acquired later, see below) | at Seer, March 2025 |

**SEA-AD** (`MacCoss/Collaborations/SEA-AD_2.0/Pilot-MTG-Tissue-May2026/DIA_Data`) is the
proteomics pilot of the Seattle Alzheimer's Disease Brain Cell Atlas (Allen Institute for Brain
Science with the UW ADRC). Rapid-frozen precision slices of MTG, blocks A6/A7, from donors of
the ACT (Adult Changes in Thought) study and the ADRC Clinical Core. The donors span the whole
AD neuropathologic change range, from "Not AD" to "High", with and without dementia, so protein
content varies with disease stage as well as with the drift described in the SEA-AD README. The
7 pools are one pooled sample injected across the series. The folder also holds a
phosphoproteomics Skyline document (`2026-05-SEA-AD-Pilot-MTG-phos`) next to the main one, and
the metadata tables (`Metadata/`). The earlier `Pilot-MTG-Tissue` folder has an empty
`RawFiles`.

**TDP-43** (`MacCoss/Collaborations/UW-Latimer/2025-TDP43-CSF-Plasma`): ante-mortem plasma and
CSF from the VA, mostly paired, from donors with post-mortem neuropathological confirmation of
TDP-43 aggregates. Only the plasma was processed here, by Mag-Net EV enrichment; the v3
metadata assigns the samples to five groups (the wiki attaches the neuropathology
dichotomization that defines them). **The folder this benchmark uses (`TDP-43 Plasma
EV-Quant`, acquired 2025-07-24: plate 1 78 runs, plate 2 86) is the acquisition whose plate 2
had a significant RT artifact.** The same samples were re-acquired in November 2025 to limit
the batch effect: `TDP-43 Plasma EV-Quant-v3` (167 files, 160 plate runs, `Metadata/metadata_for_nextflow.csv`);
`-v2` is empty. Benchmarks here were all measured on the July acquisition; keep it that way
for comparability, and use v3 if the plate-2 artifact ever matters.

**CHS** (`MacCoss/Collaborations/UW-Floyd Lab/CHS-SeerData`): about 200 plasma samples from
the Cardiovascular Health Study (an NHLBI cohort study of older adults), sent to SomaLogic,
Olink, Seer and other immunoassays for a platform comparison. The Seer arm was processed on a
Proteograph SP100 with the XT kit across six plates (P1-P6 = `2025us0059`-`0064`, one plate per
working day), and acquired at Seer on an Orbitrap Astral with a short (~20 min) gradient. Each
subject appears twice, once per nanoparticle, and the two runs see different protein subsets.
From the plate layouts (`PlateLayouts/`): 212 NP A runs, 212 NP B runs, 22 "Naked" runs (direct
digests without nanoparticles, plus some controls) and 30 assay control wells (process,
digestion, peptide cleanup and mass spec controls, five per plate). The nanoparticle is
recorded only in the layout, not in the file name beyond its `a`/`b` letter
(`2025us0059aX10` = plate 0059, letter a). Seer's own DIA-NN library-free results and a
service report are in the folder (`ProcessedResultsFromSeer/`, `ResultsTables_DIANN_LibraryFree/`).

Why the composition differs most in CHS: the two nanoparticles enrich different proteins from
the same plasma, and direct digests and controls sit beside them, so a protein can be strongly
present in half the runs and absent from the other half. That is the condition that stresses
cross-run reconciliation and protein-level inference (section 1).

## Quick comparison

All four MEASURED 2026-07-28 (Agents group granted read on the three collaboration
containers that day).

| dataset | runs | raw size | avg/run | fits D:? | why it is interesting |
|---|---|---|---|---|---|
| SEA-AD Pilot (current) | 82 | 484 GB | 5.9 GB | staged | today's standard large set |
| **CHS-SeerData (Floyd)** | **446** | **1,774 GB** | 4.0 GB | tight | **different composition across samples** - directly exercises reconciliation + consensus RT |
| TDP-43 Plasma EV-Quant | **164** | **784 GB** | 4.8 GB | yes | human plasma EVs; exactly 2x SEA-AD in both runs and bytes |
| AHA Plasma Stroke EV | **200** | **1,167 GB** | 5.8 GB | yes | 2 plates x (96 quant + 4 ChromLib); aortic arch replacement |
| TEIREX Experiment 2 | 936 | 8,296 GB | 8.9 GB | **no** | 10 x 96-well mouse plates; one plate fits, the set does not |
| Eclipse staggered (Webinar 27) | 6 | 19.9 GB (6 raw + 6 demuxed mzML) | 1.2 GB raw | yes | **staggered-window DIA**: the demultiplexing test set, with C++ msconvert's demultiplexed mzML beside each run |
| Stellar overlapping windows (Lauren) | 24 | 44.9 GB | 1.9 GB (0.8 centroid, 2.9 profile) | yes | ion trap staggered DIA at 2- and 4-fold, profile and centroid, acquired 2/4 Th references (section 6) |
| Astral Normal vs Staggered | 42 | 252.2 GB raw (128.8 GB reps 1-3) | 6.0 GB | yes | Astral staggered vs normal at 2-8 Th (section 7) |
| ZenoTOF 8600 ZT Scan | 3 | 26.0 GB needed (56.1 GB in folder) | 8.7 GB | yes | scanning-quadrupole DIA (section 8) |

## 1. CHS-SeerData (UW-Floyd Lab) - RECOMMENDED NEXT

* Portal: https://panoramaweb.org/MacCoss/Collaborations/UW-Floyd%20Lab/CHS-SeerData/project-begin.view
* WebDAV raw: `https://panoramaweb.org/_webdav/MacCoss/Collaborations/UW-Floyd%20Lab/CHS-SeerData/%40files/RAW%20data%20files/`
* **Access: OK (207).** MEASURED: **446 files, 1,774.4 GB, avg 3.98 GB** - a FLAT directory,
  no per-plate subfolders, so the plate/bead split (plates 59-64) has to come from the file
  names, not the layout. Sibling dirs: `PlateLayouts`, `ProcessedResultsFromSeer`,
  `ResultsTables_DIANN_LibraryFree`, plus 4 x ~9 GB `.sky.zip` at the root.

Seer dataset. ~200 Cardiovascular Health Study plasma samples, each run twice with a different
nanoparticle (Proteograph XT NP A and NP B), plus direct digests and assay controls: **446
runs** (see "What each cohort measures" above). Plates annotated 59 through 64; the Skyline
convention is one document per plate, and here also divided by bead. Acquired at Seer with a
short gradient, but the samples themselves are valuable.

**Why this one for Osprey:** samples differ in composition, which is exactly the condition
that stresses **reconciliation and cross-run consensus RT** - the Stage 6 code path. SEA-AD
is 82 runs of comparatively similar material; it cannot fail that way. This is a
correctness question, not just a scale question, which is what makes it the better next
step than "SEA-AD but bigger".

Library note (Mike): for fine-tuning the library he used a file collected around the middle
of the experiment, not the start.

## 2. TDP-43 Plasma EV-Quant (UW-Latimer)

* Portal: https://panoramaweb.org/MacCoss/Collaborations/UW-Latimer/2025-TDP43-CSF-Plasma/TDP-43%20Plasma%20EV-Quant/project-begin.view
* WebDAV raw: `https://panoramaweb.org/_webdav/MacCoss/Collaborations/UW-Latimer/2025-TDP43-CSF-Plasma/TDP-43%20Plasma%20EV-Quant/%40files/RawFiles/`
* **Access: OK (207).** MEASURED: **164 files, 784.2 GB, avg 4.78 GB**, flat directory.

Human plasma extracellular vesicles (Mag-Net), from donors with neuropathologically confirmed
TDP-43 status; this is the July 2025 acquisition, whose plate 2 was later re-acquired as
`TDP-43 Plasma EV-Quant-v3` (see "What each cohort measures"). Mike's "2x SEA-AD" is exact
in both dimensions:
82 -> 164 runs, 484 -> 784 GB. The natural "one step up in scale" option, and the cheapest
of the three to stage.

## 3. AHA Plasma Stroke EV (UW-Levitt Lab)

* Portal: https://panoramaweb.org/MacCoss/Collaborations/UW-Levitt%20Lab/AHA%20Plasma%20Stroke%20EV/Plasma%20Stroke%20EV-Exp1%20Repeat/Plasma%20EV-Exp%201%20Quant/project-begin.view
* WebDAV raw: `https://panoramaweb.org/_webdav/MacCoss/Collaborations/UW-Levitt%20Lab/AHA%20Plasma%20Stroke%20EV/Plasma%20Stroke%20EV-Exp1%20Repeat/Plasma%20EV-Exp%201%20Quant/%40files/RawFiles/`
* **Access: OK (207).** MEASURED: **200 files, 1,166.7 GB**, split by plate:

| subfolder | files | raw GB | avg GB |
|---|---|---|---|
| Plate 1-ChromLib | 4 | 13.4 | 3.35 |
| Plate 1-QuantFiles | 96 | 604.2 | 6.29 |
| Plate 2-ChromLib | 4 | 11.3 | 2.83 |
| Plate 2-QuantFiles | 96 | 537.7 | 5.60 |

EVs in patients undergoing aortic arch replacement. The only one of the three that ships a
**chromatogram library** (ChromLib) alongside the quant runs, and the only one already
split by plate on disk - so a single 96-run plate is a self-contained unit to stage.

## 4. TEIREX Experiment 2 (Panorama Public) - MEASURED

* Portal: https://panoramaweb.org/Panorama%20Public/2026/TEIREX%20-%20A%20quantitative%20proteomics%20dataset%20for%20assessment%20and%20prediction%20of%20low%20dose%20X-ray%20radiation%20exposure%20in%20mice/Experiment%202/project-begin.view
* WebDAV root: `https://panoramaweb.org/_webdav/Panorama%20Public/2026/TEIREX%20-%20A%20quantitative%20proteomics%20dataset%20for%20assessment%20and%20prediction%20of%20low%20dose%20X-ray%20radiation%20exposure%20in%20mice/Experiment%202/%40files/`
* **Access: public, no credentials needed.**

Mouse samples, 10 x 96-well plates. Radiation dose response.

```
RawFiles/raw_files/Plate<N>_quant/       .raw, 96 per plate (Plate10 has 72)
RawFiles/mzML_for_carafe/                1 x 8.2 GB mzML (the library-tuning file)
RawFiles/DIANN/                          DIA-NN output
LevelData/, TnE_2a_rerun_..._annotated/  per-plate Skyline documents
<root>                                   10 x .sky.zip, 553.8 GB total
```

| plate | files | raw GB | avg GB |
|---|---|---|---|
| 1 | 96 | 942.1 | 9.81 |
| 2 | 96 | 843.3 | 8.78 |
| 3 | 96 | 908.5 | 9.46 |
| 4 | 96 | 946.7 | 9.86 |
| 5 | 96 | 931.8 | 9.71 |
| 6 | 96 | 817.3 | 8.51 |
| 7 | 96 | 773.0 | 8.05 |
| 8 | 96 | 740.0 | 7.71 |
| 9 | 96 | 817.0 | 8.51 |
| 10 | 72 | 576.6 | 8.01 |
| **total** | **936** | **8,296.2** | 8.86 |

**The whole set does not fit on this machine** (5,883 GB free on D:). ONE plate does: ~950 GB
raw, plus mzML and caches (see budgeting below). Note the per-file average is ~8.9 GB versus
SEA-AD's 5.9 GB, so a TEIREX plate is heavier per run as well as more numerous.

Mike's note: this set needs ~500 GB RAM for the DIA-NN neural-net step. That is a DIA-NN
constraint, not an Osprey one, but it indicates the scale.

## 5. Eclipse staggered DIA (Webinar 27) - the demultiplexing set

* Portal: https://panoramaweb.org/MacCoss/maccoss/2025-Webinar-DIA-BoundaryImputation/project-begin.view
* WebDAV raw: `https://panoramaweb.org/_webdav/MacCoss/maccoss/2025-Webinar-DIA-BoundaryImputation/%40files/RawFiles/`
* **Access: OK (207)** for the Agents group, granted 2026-10-11 (Site:Users had read already).
  MEASURED: **12 files, 19.9 GB**, flat directory: 6 `.raw` (1.0-1.3 GB) and, beside each, the
  same run as C++ msconvert's demultiplexed `.mzML` (2.2-2.5 GB). A fresh pull with
  `Get-PanoramaFiles.ps1 -Parallel 1` took 3:21 (101 MB/s) on BRENDANX-i9.

Orbitrap Eclipse, extracellular-vesicle bead runs (sequence 2022-07-05; acquired July 2022), staggered DIA:
12 Th windows at 2-fold overlap, demultiplexed into 6 Th bins over about 394-1006 m/z. The data
behind Skyline Webinar 27, "Peak Boundary Imputation for DIA Data" (Mike and Nick, Dec 2025),
which backs a Skyline tutorial. That tutorial's own zip
(`https://skyline.ms/tutorials/PeakBoundaryImputation-DIA.zip`) holds only the Skyline document
(`ExtracellularVesicalMagNet.sky/.skyd/.blib`), not these files.

| run | raw | demultiplexed mzML |
|---|---|---|
| `Ecl_2022_0705_Beads_EV13_SAXN_12mz_10` | 1.24 GB | 2.47 GB |
| `Ecl_2022_0705_Beads_EV14_SAXN_12mz_17` | 1.26 GB | 2.50 GB |
| `Ecl_2022_0705_Beads_EV15_SAXN_12mz_31` | 1.23 GB | 2.45 GB |
| `Ecl_2022_0705_Beads_Total04_HydN_12mz_42` | 1.11 GB | 2.30 GB |
| `Ecl_2022_0705_Beads_Total05_HydN_12mz_38` | 1.13 GB | 2.32 GB |
| `Ecl_2022_0705_Beads_Total06_HydN_12mz_40` | 1.08 GB | 2.26 GB |

**The demultiplexed mzML** were written by ProteoWizard 3.0.22112 (C++ msconvert, 2022): its
`dataProcessing` lists peak picking ("local maximum peak picker") then "PRISM Demultiplexing",
6 Th output windows. That C++ demultiplexer has the half-width peak-search defect fixed in the C#
port by pwiz #4814, so these files are a reference for what the 2017-2025 msconvert wrote, and
for showing the defect's effect on real mzML. Apart from that, the C# port with #4805 matched
C++ msconvert peak for peak on an EV13 slice.

**Library**: Mike's Carafe library for this set,
`carafe_spectral_library+decoy+entrapment.tsv` (12.7 GB, decoys and 1:1 entrapment), is in his
share, not in this folder:
`https://panoramaweb.org/_webdav/MacCoss/maccoss/Shared_w_lab/%40files/RawFiles/Eclipse-staggered/`.
That share's EV13 and EV14 (`.raw` and `.mzML`) are byte-identical to this folder's (sampled
SHA-256 at start, middle and end of each file), so #4710's Eclipse results came from this set.

**Not in this folder:** `Ecl_2022_0705_Beads_Total01/02/03_SAXN_12mz_41/39/37.raw`, the
three "Total" runs the 2026-10 pwiz-vs-#4710 comparisons searched (with EV13-15) from
`D:\test\osprey-runs\remes-ev` on BRENDANX-i9. Same acquisition series (injections 37-42
alternate SAXN and HydN), but a different suffix from Total04-06; their Panorama source
is not recorded. Searches of "the six Eclipse runs" before 2026-10-11 mean EV13-15 + Total01-03.
Workflow, runners and comparison scripts: `ai/scripts/Osprey/Demux/README.md`.

MEASURED 2026-11-05 (PROPFIND): Mike's share `Shared_w_lab/@files/RawFiles/Eclipse-staggered/` holds
EV13 and EV14 `.raw` (1.241 / 1.265 GB) and `.mzML` (2.469 / 2.501 GB) and the library (13.634 GB,
the 12.7 GB above in GiB); 21.11 GB in all.

## Demultiplexing and Centrix data from PR #4710 (sections 6-9)

The data behind Mike's #4710 work (Stellar profile demux, Centrix, Astral staggered, ZT Scan),
which `TODO-20261105_pwiz_demux_port.md` ports into ProteoWizard. Mike's results are recorded
in `todos/active/TODO-20261021_osprey_stellar_demux.md` and `TODO-20260923_osprey_demux.md`; on
his machine the data is under `D:\test\osprey-runs\<set>\raw`. The scripts read data and run
roots from `DEMUX_DATA_ROOT` / `DEMUX_RUN_ROOT` (`ai/scripts/Osprey/Demux/README.md`).

**Small real-data slices of every set are already in the repo on #4710's branch** and are the
subset tests to port first. They are listed in `pwiz_tools/Osprey/Osprey.Test/Data/Demux/README.md`
and `Data/Centrix/README.md`, which also give the commands that cut them. All are 0.05-4.8 MB:
the Eclipse EV13 slice with msconvert's demux, the Astral ME slice, the Stellar SuperOverlap profile
slice, the ZT Scan A1 profile slice with its kernel, and two Stellar profile slices with a Rust
Centrix golden. Each slice has a per-spectrum golden.

## 6. Stellar overlapping-window DIA (Lauren, for Mike)

* Portal: https://panoramaweb.org/MacCoss/Lauren/20261009_Stellar-Centroiding-for-Mike/project-begin.view
* WebDAV raw: `https://panoramaweb.org/_webdav/MacCoss/Lauren/20261009_Stellar-Centroiding-for-Mike/%40files/RawFiles/`
* **Access: OK (207)**, Agents group granted 2026-11-05. MEASURED: **24 `.raw`, 44.92 GB**, flat
  `RawFiles/`, nothing else in the folder. Centroid-mode runs 0.73-0.82 GB, profile runs
  2.90-3.05 GB. Names: `20261009_Stellar_WWopt_<method>_400-900mz_24min[_profile]_TR0{1,2,3}.raw`.

HeLa, 24 min gradient, precursors 400-900 m/z, HCD 20, fragments 200-1200 m/z. Four methods, three
replicates (TR01-03) each, every one acquired once centroided and once in profile (`_profile`):

| Method | Windows per pass | Passes per cycle | Demux bin | Max fill |
|---|---|---|---|---|
| `2Th` | 251 x 2 Th | 1 | (2 Th, acquired) | 11.5 ms |
| `4Th` | 126 x 4 Th | 1 | (4 Th, acquired) | 23 ms |
| `4Th-50pctOverlap` | 126 x 4 Th, +2 Th per pass | 2 | 2 Th | 23 ms |
| `4Th-SuperOverlap` | 126 x 4 Th, +1 Th per pass | 4 | 1 Th | 23 ms |

The acquired 2Th and 4Th runs are references for demultiplexing. Narrow-window runs summed into
staggered windows (`Osprey.DemuxTool --remultiplex`) give a ground truth for k = 2-4. The profile
runs carry a -0.55 Th MS2 calibration error (instrument), which confounds profile vs centroid.

**Libraries**: the Osprey Stellar test library (same HeLa), `hela-filtered-SkylineAI_spectral_library.tsv`
in the regression set `osprey-testfiles-mzML-v2\stellar`; and Mike's fine-tuned library with
Arabidopsis natural entrapment, `carafe-finetune\osprey_new_library\carafe_spectral_library.blib`
(969,337 precursors) + `osprey_library_db_pairing.tsv`. The fine-tuned library is on Mike's machine
only (ask for an upload) and can be rebuilt with `Run-CarafeSharpWorkflow.ps1 -Dataset Stellar`
from `hela-filtered.fasta` and `uniprot_arabidopsis_feb2023.fasta`, in about 50 min on CPU.
Also in Mike's share, MEASURED: `Shared_w_lab/@files/RawFiles/2026-0701-stellar-testlibrary-and-output/`
(2.75 GB: Carafe library TSV, pairing, peptide FASTA, an Osprey output and its FDRBench input).

## 7. Astral Normal vs Staggered (2024-06)

* Portal: https://panoramaweb.org/MacCoss/maccoss/2024-06%20Astral%20Normal%20vs%20Staggered/project-begin.view
* WebDAV: `https://panoramaweb.org/_webdav/MacCoss/maccoss/2024-06%20Astral%20Normal%20vs%20Staggered/%40files/RawFiles/`
* **Access: OK (207)**, Agents group granted 2026-11-05. MEASURED: the folder is 1,118 GB, but
  most of it is not needed:
  * `RawFiles/` (574.8 GB): **42 `.raw`, 252.2 GB** (7 conditions x Rep1-6, 3.9-8.1 GB, growing
    with window width). Beside each is an `.mzML` (3.8-10.8 GB) and a DIA-NN `.mzML.quant`. The
    staggered mzML are larger than their raw (MG 10.75 vs 7.18 GB), which suggests a 2024
    msconvert demultiplexed output, like the Eclipse set. **Unverified**: check `dataProcessing`
    before using them as a reference.
  * **Reps 1-3 of all seven conditions (what Mike searched): 21 `.raw`, 128.8 GB.** Download
    with `Get-PanoramaFiles.ps1 -Filter '*Rep[123]_*.raw'`.
  * `DIA-NN Output/` (11.8 GB): the 2024 DIA-NN search, with its FASTA
    `uniprot_mouse_may2023_contam_yeastENO1.fasta` and predicted speclib.
  * Three Skyline documents of the DIA-NN results (~94 GB each, plus an 83 GB `.sky.zip` each).
    Not needed.
* Names: `Astral-Neo-18June2024-<M?>-<w>mz-<norm|stag>-DIA-400-900-<fill>maxIT-spleen-Rep<n>_<inj>.raw`.

Orbitrap Astral, mouse spleen, 400-900 m/z. Pairs to compare: MA vs MD/ME, MB vs MF, MC vs MG.

| Condition | Windows | Max fill |
|---|---|---|
| MA | 2 Th normal | 4 ms |
| MB | 3 Th normal | 7 ms |
| MC | 4 Th normal | 10 ms |
| MD | 4 Th staggered | 8 ms |
| ME | 4 Th staggered | 10 ms |
| MF | 6 Th staggered | 14 ms |
| MG | 8 Th staggered | 20 ms |

**Library**: Mike's fine-tuned mouse library (6.17M precursors, CarafeSharp GPU, fine-tuned on MA
Rep1, Chronologer RT) from `uniprot_mouse_may2025_contam_yeastENO1.fasta` with Arabidopsis natural
entrapment. It is on Mike's machine only; ask for an upload or rebuild it with
`Run-CarafeSharpWorkflow.ps1 -Dataset Astral`.

## 8. ZenoTOF 8600 ZT Scan

* WebDAV: `https://panoramaweb.org/_webdav/MacCoss/maccoss/Shared_w_lab/%40files/RawFiles/ZenoTOF8600-ZTScan/`
* **Access: OK (207).** MEASURED 2026-11-05: 23 files, 56.09 GB.

Three runs, `250814_ZTScan_100spd_A_{1_A1,2_D1,3_G1}`, each 300,570 spectra (699 cycles of one
MS1 plus 429 scanning-quadrupole bins). Per run, only three files are needed: `.wiff.scan`
(8.60-8.66 GB), `.wiff2` (0.078 GB, read by Osprey and pwiz) and `.wiff` (0.040 GB, read by
DIA-NN). Skip `.wiff.dia`/`.dia.quant` (5.7 GB each, a collaborator's DIA-NN files) and the
`timeseries.data`/`-journal` sidecars. That leaves **26.0 GB**. The library is in the same
folder: `ZT-Scan-Testdata-CarafeSharp-FineTune_library.blib` (12.55 GB) and
`uniprot_human_march2026_yeastENO1_contam_ADpeps.fasta`. Download with
`Get-PanoramaFiles.ps1 -Filter`. The quadrupole kernels measured from these runs are in
`ai/scripts/Osprey/Demux/kernels`.

## 9. Glu-Fib Centrix (small)

* WebDAV: `https://panoramaweb.org/_webdav/MacCoss/maccoss/Shared_w_lab/%40files/RawFiles/Glu-Fib-Centrix/`
* **Access: OK (207).** MEASURED: 3 files, 0.08 GB: `Crucios_Glufib_LIT_27HCD_{Normal,Rapid,Turbo}_z2_profile.centrix.mzML`,
  Centrix output at three ion trap scan rates. The profile sources are not in the folder.

## Budgeting a download

Ratios measured on SEA-AD (Astral .raw -> mzML -> Osprey cache):

* **mzML ~= 0.73 x raw** (SEA-AD: 484 GB raw -> 324.5 GB mzML)
* **.spectra.bin ~= 1.07 x mzML** (324.5 GB mzML -> 345.9 GB caches)
* So **raw + mzML + caches ~= 2.5 x raw**, and Stage 1-5 artifacts add roughly another
  0.5x (parquets; ~150 GB for 82 SEA-AD files).

Raw can be deleted after conversion, which is the cheapest way to halve the footprint - but
only once the mzML are verified, since re-downloading is the expensive part.

Applied to the candidates (5,880 GB free on D: as of 2026-07-28):

| dataset | raw | + mzML | + caches | + parquets | peak need |
|---|---|---|---|---|---|
| TDP-43 (164) | 784 | 572 | 612 | ~390 | **2,358 GB** - comfortable |
| AHA (200) | 1,167 | 852 | 911 | ~580 | **3,510 GB** - fits |
| AHA one plate (100) | 618 | 451 | 482 | ~310 | **1,861 GB** - easy |
| CHS (446) | 1,774 | 1,295 | 1,386 | ~890 | **5,345 GB** - 91% of free, too tight |
| CHS by plate (~74) | 294 | 215 | 230 | ~150 | **889 GB** - easy |

Deleting raw after a verified conversion drops the CHS whole-set peak to ~3,571 GB, which
fits - but the mzML detour is avoidable entirely, and the staging recipe in the next section
is what these numbers should be budgeted against now.

**A vendor-enabled build reads `.raw` directly.** A default net10.0 build cannot (its vendor
readers compile without the SDKs), but one built with `Build-Osprey.ps1 -VendorReader` can,
as could the older net472 `pwiz_data_cli` snapshot `_bin\26.1.1.233-vendor-20260822`, so a
Thermo dataset needs no msconvert pass and no mzML copy at all - cheaper on disk and on time
than converting. `ai/scripts/Osprey/SEA-AD/Convert-SeaAdRaw.ps1` and `convert-one.cmd` stay the
recipe for the cases that still need mzML (a non-vendor build, or a format the vendor reader
does not cover).

## Staging a cohort: download -> cache -> DELETE the sources -> search

Since pwiz #4616 a search runs with its source files **gone**, provided each `.spectra.bin` is
present. Stage 1 is the only stage that reads a source; everything after it reads the cache. So
the sources become dead weight the moment the cohort is cached - which matters because disk,
not time, is what limits cohort size on a single workstation.

**The consequence for pruning**: `.spectra.bin` is normally a *cache* (rebuildable, lives in
`--work-dir`, safe to delete), but a staged cohort inverts that - once the sources are gone the
cache **is** the data, and deleting one loses the run. See the cache-vs-product distinction in
`pwiz_tools/Osprey/docs/00-pipeline-architecture.md`. Prune spectra caches only where the
source is still on disk.

1. **Download** with `ai/scripts/Osprey/Get-PanoramaFiles.ps1`, **one stream**. Measured on
   BRENDANX-UW8 (single spindle): 375 GB/h at 1 stream against 138 GB/h at 4 - and the 4-stream
   case simultaneously starved caching from ~100 s/file to ~1,900 s/file.
2. **Cache as files land**, gated on a size match against the server manifest rather than on the
   file existing: a `.raw` still being written opens fine and fails with
   `[RawFileImpl::ctor()] Corrupt RAW file`, which reads like a bad acquisition rather than a
   race. `--task SpectraCache` on a vendor build, ~120-150 s per 4 GB file uncontended.
3. **Validate before deleting anything.** `ai/scripts/Osprey/Test-SpectraCaches.ps1 -Path <dir>`
   checks magic, format version, the recorded source fingerprint (size + mtime) and the index
   geometry of every cache, and exits non-zero if one fails or a source has no cache. **That
   comparison is only possible while the sources are still there** - see below.
4. **Delete the sources**, then run the search as usual. Both the dataset runner's banner and
   Osprey's log announce the cache-only inputs ("N of N input(s) are absent but have a spectra
   cache"), and the two counts must agree.

Disk arithmetic, measured on CHS (446 Thermo Astral files):

| | size | ratio to raw |
|---|---|---|
| `.raw` sources | 1,774 GB | 1.00 |
| `.spectra.bin` caches | 1,168 GB | **0.66** |
| run output, all stages | - | **0.615 GB per GB of raw searched** |

A cohort therefore costs ~0.66x its raw size to hold once staged, plus ~0.62x for each search
kept. The 446 CHS files that need 5,345 GB on the download-convert-search budget above need
about 2,260 GB staged this way - the difference between not fitting on this box and fitting
with room for a second search.

**The trade is one-way, and it disables Osprey's own staleness check.** A cache header carries
the source's size and mtime; while the source exists Osprey compares them and re-parses on a
mismatch. Once it is gone there is nothing to compare against, so a stale or mismatched cache is
trusted silently. A cache-format bump has the same shape: old caches are rejected and
"re-populate on first use", which is precisely what a deleted source makes impossible. Hence
step 3 - and hence the caches are **data** from then on, not intermediates. Nothing in the run
directory rebuilds them; recovery means re-downloading (375 GB/h, so ~5 h for CHS).

## Checking for other users on a shared machine

MACS2 is shared, so a cohort run's wall time depends on who else is computing. Before
comparing a run with an earlier one, and whenever a run looks slower than expected, measure it:

```bash
pwsh -File './ai/scripts/Get-CpuByUser.ps1'
```

It lists logical processors busy per logged-in user, services as `(services)`, and the top
processes. No elevation needed. Three common readings are wrong on this machine:

- `Get-Process` and a non-admin Task Manager show no CPU for other users' processes, so the
  box looks idle apart from your own work.
- `\Processor(_Total)` covers one processor group. MACS2 has two groups of 36, and the counter
  read 45% while the machine was at 71.5% (CHS 446 scoring, 2026-11-17). The script uses
  `\Processor Information(_Total)`, which covers both.
- `Win32_Processor` `LoadPercentage` is per socket and read 100% on both at that moment.

Record the result with the run in the TODO, so a slow run can be told apart from a busy machine.

## How to get these numbers for a new dataset

The counts and sizes here are not read off a portal page - they are computed from WebDAV
metadata, which is why they can be broken down by extension and by subfolder.

**1. Turn the portal URL into a WebDAV URL.** Insert `_webdav/` after the host, drop the
`.view` action, append `%40files/` (LabKey's `@files` root):

```
https://panoramaweb.org/<container path>/project-begin.view
->  https://panoramaweb.org/_webdav/<container path>/%40files/
```

Spaces stay `%20`. A wrong path returns 404, so a successful listing IS the verification
that you derived it correctly.

**2. PROPFIND it.** `Depth: 1` returns one `<d:response>` per child with `getcontentlength`
(exact bytes) and `resourcetype` (file vs collection):

```powershell
curl.exe -s --netrc -o out.xml -w "%{http_code}" -X PROPFIND -H "Depth: 1" <webdav-url>
```

Sum the lengths, count the entries. `ai/scripts/Osprey/Get-PanoramaFiles.ps1 -WhatIf` does
exactly this and prints the inventory without downloading.

**3. Descend to find the raw files.** There is no naming convention - the four datasets
here use `RawFiles/`, `RAW data files/`, and `RawFiles/raw_files/Plate<N>_quant/`
respectively. List each level rather than assuming.

## Getting access to a container that returns 403

The account authenticates (a 401 would mean no credentials); 403 means the container is not
shared. Ask for the **Agents group** to be granted read on the specific container - the
grant does not inherit from a parent, which is why SEA-AD needed its own even though
`MacCoss/Collaborations` itself is readable.

Verify with a PROPFIND before planning a download:

```powershell
curl.exe -s --netrc -o out.xml -w "%{http_code}" -X PROPFIND -H "Depth: 1" <webdav-url>
```

`207` = readable, `403` = needs a grant, `401` = credentials missing from netrc.
