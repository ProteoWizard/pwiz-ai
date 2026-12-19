#!/bin/bash
# Fulcrum alone on the per-file results of a finished Radiant search, with a different FASTA.
# Fulcrum's protein inference maps peptides to proteins from the FASTA, so this changes the protein
# grouping without searching again: the precursor q-values come from the same .radiantDIA files.
#
# usage: bash run_fulcrum_only.sh <searched out dir> <fasta> <new out dir> [fdr-thresh, default 0.05] [cpus, default all]
#   <searched out dir> holds results/radiant-results/*.radiantDIA from run_radiant.sh.
#   <new out dir> gets hard links (or copies) of those files, results/fulcrum-results, run.log and run.perf.log.
# The workflow's [overrides.search] reuse_existing = true returns each existing .radiantDIA in place of a
# search; the mzml entries are used for their names only, and the library is not opened.
set -uo pipefail
SRC=$(realpath "$1"); FASTA=$(realpath "$2"); OUT=$(realpath -m "$3"); FDR=${4:-0.05}; CPUS=${5:-$(nproc)}
IMAGE=seerbio/radiant-fulcrum:latest
NAME=fulcrum-$$
mkdir -p "$OUT/results/radiant-results"
for f in "$SRC"/results/radiant-results/*.radiantDIA; do
  ln "$f" "$OUT/results/radiant-results/" 2>/dev/null || cp -n "$f" "$OUT/results/radiant-results/"
done
n=$(ls "$OUT"/results/radiant-results/*.radiantDIA | wc -l)
TOML="$OUT/fulcrum-only.toml"
{
  echo 'workflow = "radiant"'
  echo 'library = "/fasta/library-not-read.tsv"'
  echo "fasta = \"/fasta/$(basename "$FASTA")\""
  echo 'config = "/examples/example_radiant_config.radiantConfig"'
  echo 'mzml = ['
  for f in "$OUT"/results/radiant-results/*.radiantDIA; do echo "  \"/raw/$(basename "${f%.radiantDIA}")\","; done
  echo ']'
  echo 'mbr = false'
  echo "fdr_thresh = $FDR"
  echo 'threads = 0'
  echo 'results_dir = "/out/results"'
  echo '[spark_config]'
  echo "\"spark.master\" = \"local[$CPUS]\""
  echo '"spark.driver.memory" = "8g"'
  echo '[overrides.search]'
  echo 'reuse_existing = true'
} > "$TOML"
LOG="$OUT/run.log"; PERF="$OUT/run.perf.log"
{
  echo "$(date -Is) START fulcrum-only src=$SRC fasta=$FASTA fdr=$FDR cpus=$CPUS files=$n"
  echo "image $(docker image inspect $IMAGE --format '{{index .RepoDigests 0}}')"
} > "$LOG"

MBFILE=$(mktemp); echo 0 > "$MBFILE"
: > "$PERF"
emit() { printf '%s\t%s\t%s\t%s\n' "$(date '+[%Y/%m/%d %H:%M:%S]')" "$(cat "$MBFILE")" "$(cat "$MBFILE")" "$1" >> "$PERF"; }
sampler() {
  local stat="" tick=0 id
  while true; do
    sleep 5
    if [ -z "$stat" ]; then
      id=$(docker inspect -f '{{.Id}}' "$NAME" 2>/dev/null) || continue
      stat=$(find /sys/fs/cgroup -type d -name "*$id*" 2>/dev/null | head -1)/memory.stat
    fi
    [ -r "$stat" ] && awk '/^anon /{printf "%d\n", $2/1048576}' "$stat" > "$MBFILE.tmp" && mv "$MBFILE.tmp" "$MBFILE"
    tick=$((tick + 1))
    if [ $((tick % 12)) -eq 0 ]; then
      emit "[DISK] used: +$(du -sm "$OUT/results/fulcrum-results" 2>/dev/null | awk '{printf "%.2f", $1/1024}') GB since start, $(df -BM --output=avail "$OUT" | tail -1 | awk '{printf "%.2f", $1/1024}') GB free on $OUT"
    fi
  done
}
sampler &
SAMPLER=$!
emit "[TASK] Fulcrum:starting"
docker run --rm --name "$NAME" --cpus "$CPUS" \
  -v "$(dirname "$FASTA")":/fasta:ro -v "$OUT":/out \
  $IMAGE fulcrum -v --toml-file /out/fulcrum-only.toml 2>&1 |
  stdbuf -oL tr '\r' '\n' |
  while IFS= read -r line; do
    echo "$line" >> "$LOG"
    [ -n "${line// /}" ] && emit "$line"
  done
rc=${PIPESTATUS[0]}
emit "[TASK] Exit:starting"
emit "fulcrum exit code $rc"
kill $SAMPLER 2>/dev/null
rm -f "$MBFILE" "$MBFILE.tmp"
echo "$(date -Is) EXIT $rc" >> "$LOG"
exit $rc
