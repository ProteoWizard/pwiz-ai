#!/bin/bash
# Radiant DIA + Fulcrum (seerbio/radiant-fulcrum) over every .raw in a folder, as Seer ships it:
# the image's example Radiant config, all threads, library-free (no MBR). Run in Linux / WSL2 with Docker.
#
# usage: bash run_radiant.sh <raw dir> <converted lib dir> <out dir> [fdr-thresh, default 0.05]
#   <converted lib dir> holds library.tsv + database.fasta from convert_library.py.
#   fdr-thresh only filters what Fulcrum writes; 0.05 keeps enough rows for an FDP curve.
# Timing: START/EXIT stamps go to <out dir>/run.log; per-file times and peak RSS are in
# <out dir>/results/radiant-results/*.log ("PSMing done in N mSec", "Peak:Current RSS").
set -uo pipefail
RAW=$(realpath "$1"); LIB=$(realpath "$2"); OUT=$(realpath -m "$3"); FDR=${4:-0.05}
mkdir -p "$OUT"
LOG="$OUT/run.log"
IMAGE=seerbio/radiant-fulcrum:latest
{
  echo "$(date -Is) START raw=$RAW lib=$LIB fdr=$FDR"
  echo "image $(docker image inspect $IMAGE --format '{{index .RepoDigests 0}}')"
  echo "host $(hostname) cpus $(nproc) mem $(free -g | awk '/Mem:/{print $2}') GB"
} > "$LOG"
files=$(cd "$RAW" && ls *.raw | sed 's|^|/raw/|' | tr '\n' ' ')
echo "files $(echo $files | wc -w)" >> "$LOG"
docker run --rm \
  -v "$RAW":/raw:ro -v "$LIB":/lib:ro -v "$OUT":/out \
  $IMAGE sh -c "radiant_fulcrum -v --libfree --fdr-thresh $FDR \
    --library /lib/library.tsv --fasta /lib/database.fasta \
    --config /examples/example_radiant_config.radiantConfig --results-dir /out/results $files" >> "$LOG" 2>&1
rc=$?
echo "$(date -Is) EXIT $rc" >> "$LOG"
exit $rc
