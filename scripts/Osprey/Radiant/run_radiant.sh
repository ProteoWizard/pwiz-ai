#!/bin/bash
# Radiant DIA + Fulcrum (seerbio/radiant-fulcrum) over every .raw in a folder, as Seer ships it:
# the image's example Radiant config, all threads, library-free (no MBR). Run in Linux / WSL2 with Docker.
#
# usage: bash run_radiant.sh <raw dir> <converted lib dir> <out dir> [fdr-thresh, default 0.05]
#   <converted lib dir> holds library.tsv + database.fasta from convert_library.py.
#   fdr-thresh only filters what Fulcrum writes; 0.05 keeps enough rows for an FDP curve.
# Timing: START/EXIT stamps go to <out dir>/run.log; per-file times and peak RSS are in
# <out dir>/results/radiant-results/*.log ("PSMing done in N mSec", "Peak:Current RSS").
# Memory plot: <out dir>/run.perf.log is in the format ai/scripts/perfviz.py reads, as
# Benchmark/Run-DiannCohort.ps1 writes for DIA-NN:
#   python ai/scripts/perfviz.py <out dir>/run.perf.log --gap-ignore "\[DISK\]|\[FILES\]|\[TASK\]" --png x.png
# Each line carries the container's anonymous memory (MB, both columns), sampled every 5 s. It holds
# the pipeline's own lines (Spark progress bars split at their carriage returns), each RadiantDIA
# per-file log line as it is written, [TASK] lines for the Search and Fulcrum phases, and every
# minute [DISK] (output size) and [FILES] (files searched).
set -uo pipefail
RAW=$(realpath "$1"); LIB=$(realpath "$2"); OUT=$(realpath -m "$3"); FDR=${4:-0.05}
mkdir -p "$OUT"
LOG="$OUT/run.log"
PERF="$OUT/run.perf.log"
IMAGE=seerbio/radiant-fulcrum:latest
NAME=radiant-$$
{
  echo "$(date -Is) START raw=$RAW lib=$LIB fdr=$FDR"
  echo "image $(docker image inspect $IMAGE --format '{{index .RepoDigests 0}}')"
  echo "host $(hostname) cpus $(nproc) mem $(free -g | awk '/Mem:/{print $2}') GB"
} > "$LOG"
# RADIANT_EXCLUDE: a grep -E pattern of raw file names to leave out (e.g. '-bad\.raw$').
files=$(cd "$RAW" && ls *.raw | grep -Ev -- "${RADIANT_EXCLUDE:-^$}" | sed 's|^|/raw/|' | tr '\n' ' ')
echo "files $(echo $files | wc -w)" >> "$LOG"

MBFILE=$(mktemp); echo 0 > "$MBFILE"
: > "$PERF"
emit() { printf '%s\t%s\t%s\t%s\n' "$(date '+[%Y/%m/%d %H:%M:%S]')" "$(cat "$MBFILE")" "$(cat "$MBFILE")" "$1" >> "$PERF"; }

# Samples the container's memory, follows the per-file RadiantDIA logs, and writes the minute lines.
sampler() {
  local stat="" cur="" seen=0 tick=0 nfiles=-1 id f n
  while true; do
    sleep 5
    if [ -z "$stat" ]; then
      id=$(docker inspect -f '{{.Id}}' "$NAME" 2>/dev/null) || continue
      stat=$(find /sys/fs/cgroup -type d -name "*$id*" 2>/dev/null | head -1)/memory.stat
    fi
    [ -r "$stat" ] && awk '/^anon /{printf "%d\n", $2/1048576}' "$stat" > "$MBFILE.tmp" && mv "$MBFILE.tmp" "$MBFILE"
    f=$(ls -t "$OUT"/results/radiant-results/*.log 2>/dev/null | head -1)
    if [ -n "$f" ]; then
      if [ "$f" != "$cur" ]; then cur=$f; seen=0; fi
      n=$(wc -l < "$f")
      if [ "$n" -gt "$seen" ]; then
        sed -n "$((seen + 1)),${n}p" "$f" | while IFS= read -r line; do emit "$line"; done
        seen=$n
      fi
    fi
    tick=$((tick + 1))
    if [ $((tick % 12)) -eq 0 ]; then
      emit "[DISK] used: +$(du -sm "$OUT" | awk '{printf "%.2f", $1/1024}') GB since start, $(df -BM --output=avail "$OUT" | tail -1 | awk '{printf "%.2f", $1/1024}') GB free on $OUT"
      n=$(ls "$OUT"/results/radiant-results/*.radiantDIA 2>/dev/null | wc -l)
      if [ "$n" -ne "$nfiles" ]; then nfiles=$n; emit "[FILES] $n .radiantDIA written"; fi
    fi
  done
}
sampler &
SAMPLER=$!

emit "[TASK] Search:starting"
# The library is mounted at /library, not /lib: /lib is the image's own shared libraries.
docker run --rm --name "$NAME" \
  -v "$RAW":/raw:ro -v "$LIB":/library:ro -v "$OUT":/out \
  $IMAGE sh -c "radiant_fulcrum -v --libfree --fdr-thresh $FDR \
    --library /library/library.tsv --fasta /library/database.fasta \
    --config /examples/example_radiant_config.radiantConfig --results-dir /out/results $files" 2>&1 |
  stdbuf -oL tr '\r' '\n' |
  while IFS= read -r line; do
    echo "$line" >> "$LOG"
    case "$line" in
      *"Searched "*" files in "*) emit "[TASK] Fulcrum:starting" ;;
    esac
    [ -n "${line// /}" ] && emit "$line"
  done
rc=${PIPESTATUS[0]}
emit "[TASK] Exit:starting"
emit "radiant_fulcrum exit code $rc"
kill $SAMPLER 2>/dev/null
rm -f "$MBFILE" "$MBFILE.tmp"
echo "$(date -Is) EXIT $rc" >> "$LOG"
exit $rc
