"""Per-file timing and memory of a Radiant DIA run, from results/radiant-results/*.log.

Each RadiantDIA process logs "[m:ss Peak:Current RSS a:b mB] message". Stages are cut at these messages:
  library   start -> "Finished reading library"   (the library is read again for every file)
  raw       "Reading MsFile" -> "DIA Target Frames Count"
  calibrate -> "Using top: N fragments for main analysis"
  score     -> "Targets resulted"
  classify  -> "PSMing done" (fragment competition, neural net, write)
Prints one row per file and the totals; with a run.log beside results it adds the wall clock and what is
left over for Fulcrum.

usage: python radiant_perf.py <out dir (holds run.log and results)> [--tsv per-file.tsv]
"""
import glob
import os
import re
import sys
from datetime import datetime

LINE = re.compile(r'^\[(\d+):(\d+) Peak:Current RSS (\d+):(\d+) mB\] (.*)$')
MARKS = [('library', 'Finished reading library'), ('raw', 'DIA Target Frames Count'),
         ('calibrate', 'fragments for main analysis'), ('score', 'Targets resulted'), ('classify', 'PSMing done in')]

out = sys.argv[1]
rows = []
for path in sorted(glob.glob(os.path.join(out, 'results', 'radiant-results', '*.log'))):
    t = {}
    peak = 0
    psm_ms = None
    counts = ''
    for line in open(path, encoding='utf-8', errors='replace'):
        m = LINE.match(line.rstrip('\n'))
        if not m:
            continue
        sec, peak = int(m.group(1)) * 60 + int(m.group(2)), max(peak, int(m.group(3)))
        msg = m.group(5)
        for name, mark in MARKS:
            if mark in msg and name not in t:
                t[name] = sec
        if 'PSMing done in' in msg:
            psm_ms = int(re.search(r'(\d+) mSec', msg).group(1))
        if 'Post Neural Net Count PSMs' in msg:
            counts = re.search(r'Post Neural Net Count PSMs (\d+)', msg).group(1)
    if psm_ms is None:
        continue
    cuts = [t.get(n) for n, _ in MARKS]
    stage = [b - a if a is not None and b is not None else None for a, b in zip([0] + cuts[:-1], cuts)]
    rows.append([os.path.basename(path).replace('.raw.log', '')] + stage + [psm_ms / 1000.0, peak / 1024.0, counts])

names = ['file'] + [n for n, _ in MARKS] + ['total_s', 'peak_rss_gb', 'psms_1pct']
if '--tsv' in sys.argv:
    with open(sys.argv[sys.argv.index('--tsv') + 1], 'w', newline='\n') as f:
        f.write('\t'.join(names) + '\n')
        for r in rows:
            f.write('\t'.join('' if v is None else (f'{v:.1f}' if isinstance(v, float) else str(v)) for v in r) + '\n')
n = len(rows)
if not n:
    sys.exit('no finished files')


def col(i):
    return sorted(r[i] for r in rows if r[i] is not None)


def stat(v):
    return f'median {v[len(v) // 2]:7.1f}  min {v[0]:7.1f}  max {v[-1]:7.1f}  sum {sum(v) / 3600:6.2f} h'


print(f'{n} files finished')
for i, name in enumerate(names[1:7], start=1):
    print(f'  {name:<10} s: {stat(col(i))}')
print(f'  peak RSS GB: median {col(7)[n // 2]:.1f}  min {col(7)[0]:.1f}  max {col(7)[-1]:.1f}')
psms = [int(r[8]) for r in rows if r[8]]
if psms:
    print(f'  PSMs at 1% per file (own q): median {sorted(psms)[len(psms) // 2]:,}  min {min(psms):,}  max {max(psms):,}')
log = os.path.join(out, 'run.log')
if os.path.exists(log):
    text = open(log, encoding='utf-8', errors='replace').read()
    stamps = re.findall(r'(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)[-+]\d\d:\d\d (START|EXIT)', text)
    if len(stamps) == 2:
        a, b = (datetime.fromisoformat(s) for s, _ in stamps)
        wall = (b - a).total_seconds()
        m = re.search(r'Searched \d+ files in ([\d.]+) sec', text)
        search = float(m.group(1)) if m else float('nan')
        print(f'  wall {wall / 3600:.2f} h; search stage {search / 3600:.2f} h; after search (Fulcrum) {(wall - search) / 60:.1f} min')
