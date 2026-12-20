# Radiant DIA + Fulcrum: entrapment and performance runs

Runs Seer's Radiant DIA search and its Fulcrum cross-run FDR pipeline on a cohort, with an
Osprey/Carafe entrapment library, and reads the result with the same estimators as Osprey and DIA-NN.
Used for the protein-boost study (`ai/todos/active/TODO-20261215_osprey_protein_boost_fdr_diagnostics.md`).

Licence: Apache 2.0 with the Commons Clause and a grant-back. Benchmarking is fine; do not copy
Radiant code into Osprey.

## 1. One-time setup on a Windows machine

1. WSL2 with Ubuntu (`wsl --install -d Ubuntu`). Docker Desktop with Windows containers cannot run
   the image; use Docker's Linux engine inside WSL: `sudo apt-get install -y docker.io`, then add
   the user to the `docker` group (`sudo usermod -aG docker $USER`, restart WSL).
2. `docker pull seerbio/radiant-fulcrum:latest`. Runs so far used digest
   `sha256:249f0e9b72b161ea6fd252c88bdfe4ea5d6aff55a7873f312bf0d2e9d6973589` (Radiant 3.0.0 plus
   Fulcrum). `run_radiant.sh` writes the digest it used to `run.log`; a comparison across machines
   needs the same one.
3. **Give WSL enough memory.** WSL takes half of the machine's RAM by default. One file peaks at up
   to 35 GB and Fulcrum at about 22 GB, so on a 64 GB machine the default (32 GB) is too small. Set it
   in `%USERPROFILE%\.wslconfig` and run `wsl --shutdown`:
   ```
   [wsl2]
   memory=56GB
   ```
   UW8 (128 GB) ran with `memory=112GB`.
4. Windows drives appear as `/mnt/c`, `/mnt/d`. A network drive needs mounting once per WSL start:
   `sudo mkdir -p /mnt/u && sudo mount -t drvfs U: /mnt/u`.
5. Python on Windows with `pandas` and `pyarrow` for the converters and readers.

The `.sh` files must keep LF line endings (`.gitattributes` here does that). Call them from
PowerShell as `wsl -d Ubuntu -- bash /mnt/c/proj/ai/scripts/Osprey/Radiant/run_radiant.sh ...`, as a
detached or background job: a cohort takes hours.

## 2. Library (once per library, about 10 minutes)

```
python convert_library.py <osprey library dir> <converted lib dir>
```

Input is an Osprey/Carafe library folder with `carafe_spectral_library.tsv`,
`osprey_library_db_pairing.tsv` and `osprey_library_db_peptides.fasta`; the study uses
`target+decoy+entrapment-20260817-split-sized`. Output is `library.tsv` (6 GB) and `database.fasta`.
Library decoys are dropped because Radiant generates its own. The same converted library serves
every cohort: SEA-AD and TDP-43 were both searched with it.

## 3. Search

```
bash run_radiant.sh <raw dir> <converted lib dir> <out dir> [fdr-thresh, default 0.05]
```

* Searches every `.raw` in the folder (read directly, mounted read-only) with the image's example
  config, all threads, library search without MBR. `RADIANT_EXCLUDE='-bad\.raw$'` (a `grep -E`
  pattern, exported before the call) leaves files out; TDP-43 needs that one.
* Writes `<out>/run.log` (START, image digest, host, file count, EXIT code),
  `<out>/run.perf.log` (for `perfviz.py`), per-file `results/radiant-results/*.radiantDIA` and
  `*.log`, and `results/fulcrum-results/part-*.parquet` (the report).
* **For a performance record run at the default threshold, `0.01`**, which is what a user gets.
  `0.05` was used on UW8 only to keep rows above 1% for an FDP curve; the threshold changes the
  protein q-values, so read a threshold from a run made at that threshold.
* Check the run: `run.log` ends `EXIT 0` and the `.radiantDIA` count equals the file count.

Measured on UW8 (32 threads, 128 GB, raw read from the lab share):

| Cohort | Files | Wall | Per file (median) | Peak memory per file | Fulcrum | Results |
|---|---|---|---|---|---|---|
| SEA-AD | 82 | 8 h 31 m | 355 s | median 29.3 GB, max 34.7 GB | 10.6 min, 22.4 GB | 3.5 GB |
| TDP-43 | 163 | 14 h 25 m | 307 s | median 23.2 GB, max 29.7 GB | 8.9 min, 21.7 GB | 3.5 GB |

About 145 s of each file is re-reading the library (42-47% of the search). Raw read from a local
disk should be faster than these figures.

## 4. Protein assignments without searching again

The Carafe library and its FASTA give every peptide its own protein, and Fulcrum takes proteins
from the FASTA only (it ignores the library's protein column). So the search as launched groups
nothing. Build a protein FASTA and rerun Fulcrum alone, 6-8 minutes per rerun:

```
python make_protein_fasta.py <converted lib dir> <out.fasta> standard
python make_protein_fasta.py <converted lib dir> <out.fasta> split  <osprey library dir>
python make_protein_fasta.py <converted lib dir> <out.fasta> random <osprey library dir>
bash run_fulcrum_only.sh <searched out dir> <fasta> <new out dir> 0.01
```

* `standard`: real accessions, entrapment on its own entrapment proteins.
* `split`: entrapment placed as the library's `assign.tsv` says (half on target proteins).
* `random`: the split accessions shuffled over peptides (seed 1), which removes real protein evidence.
* One protein per peptide: pass the converted library's own `database.fasta`.

`run_fulcrum_only.sh` hard-links the `.radiantDIA` files into the new folder, so it costs no disk.

## 5. Readouts

```
python read_radiant_placement.py <results dir | DIA-NN report.parquet> <osprey library dir> <converted lib dir>
python compare_radiant_q.py <results dir A> <results dir B>
python read_radiantdia_perfile.py <results dir> <osprey library dir> [--tsv out.tsv]
python radiant_perf.py <out dir> [--tsv perfile.tsv]
python ../../perfviz.py <out dir>/run.perf.log --gap-ignore "\[DISK\]|\[FILES\]|\[TASK\]" --files N --png <out>.png
```

* `read_radiant_placement.py`: targets and entrapment hits (on entrapment proteins / on target
  proteins) with combined, own-half, target-half and coverage-weighted FDP, experiment-wide, per
  run, and with a protein-group q cut. It also reads a DIA-NN `report.parquet` on the same placement.
* `compare_radiant_q.py`: whether scores and q-values differ between two protein assignments.
* `read_radiantdia_perfile.py`: FDP per file at Radiant's own per-file q, before any protein step.
  `ClassifierScore` in `.radiantDIA` is lower-is-better.
* `radiant_perf.py`: per-file phase times (library, raw, calibrate, score, classify) and peak RSS.
* `read_radiant.py`: the first, sequence-only readout; superseded by `read_radiant_placement.py`.

Results so far are in the TODO: "Radiant, 82 SEA-AD files on UW8: results" and "Radiant, 163 TDP-43
files on UW8: results".
