#!/usr/bin/env python3
"""Summarize (and plot) an Osprey --timestamp --memstamp run log.

The console companion to perfviz.html. That page is for a human eye; this is for
answering the questions a gate actually asks, as NUMBERS:

  * what was the largest gap between log lines, and where
  * did the memory band DRIFT across the run, or return to the same floor
  * what was the peak
  * what level did the run SUSTAIN - the floor a GC could not reclaim - and when
  * how each [TASK] phase behaved, since averaging them hides the one that hurts

The last two exist because the first three were not enough, and the gap produced a
confidently wrong reading. On an 82-file Astral run this tool reported
"peak 49.4 GB, floor 16.3 -> 3.3 GB, drift -12.95 GB FALLING" - which reads as a run
with room to spare - while the managed heap held above 29 GB for ten straight minutes
during reconciliation planning. Every number was correct; none of them described a
LEVEL THAT PERSISTED, so the summary disagreed with the plot and the plot was right.
A peak can be one sample of garbage; an endpoint floor says only where the run ended.

perfviz.html renders the same two panes interactively - memory (and disk) above,
log gaps below. Use it to look; use this to decide, to diff two runs, or to check a
run from a terminal / an agent that cannot open a browser.

Disk use comes from the log when the run was given --diskstamp: its [DISK] lines
carry the change in used space on the output directory's drive since the run started
(and the drive's free space). For a build without --diskstamp, --disk takes it from a
CSV sampled alongside the run (ai/scripts/Sample-RunDisk.ps1: time first, then a
dir_gb column - the run directory's size). When the log has [DISK] lines they win over
--disk, and the summary says so. Either series joins the summary and draws on the
memory pane's second axis.

Zero dependencies - stdlib only, like every other tool in this repo, so it runs on
a fresh machine with nothing installed. The numeric summary is stdlib-only, so it runs
anywhere; only --png needs matplotlib (pip install matplotlib).

REFUSES TO REPORT on a failed run unless --force. A log that died early still
produces a beautiful "0 gaps, flat memory" summary, which is worse than no summary
at all - that exact false pass happened during this tool's own development.

Log format (one line per emitted message):
    [yyyy/MM/dd HH:mm:ss]<TAB>managedMB<TAB>totalMB<TAB>message
and, with --diskstamp, messages of the form
    [DISK] used: +12.34 GB since start, 812.50 GB free on D:

Usage:
    python perfviz.py run.log
    python perfviz.py run.log --png run.png --gap-threshold 30
    python perfviz.py search.perf.log --gap-ignore "\\[DISK\\]|\\[FILES\\]"   # a sampler's own lines
    python perfviz.py run.log --png run.png                 # disk from [DISK] lines, if any
    python perfviz.py run.log --png run.png --disk disk.csv  # a build without --diskstamp
    python perfviz.py run.log --html run.html --disk disk.csv   # interactive, one file
    python perfviz.py a.log b.log          # compare two runs
"""

import argparse
import datetime
import os
import re
import sys

LINE_RE = re.compile(
    r'^\[(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2})\]\t(\d+)\t(\d+)\t(.*)$')
# A --diskstamp line (Osprey's DiskStamper.FormatLine), after the stamp columns. The used
# change is signed GB since the run started; the free space is the drive's, in GB.
DISK_RE = re.compile(
    r'^\[(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2})\].*?\[DISK\] used: ([+-]\d+\.\d+) GB since start, '
    r'(\d+\.\d+) GB free on (.+?)\s*$')   # the volume is last: a mount point may hold spaces
# A run failed if it wrote an "Error:" line - in any language Osprey and Skyline ship, at the
# start of the message or after the stamp columns (CommandStatusWriter.IsErrorLine) - or a
# crash trace. "[ERROR]" is Osprey's prefix before 2026-09-24, kept so older logs still read.
FAIL_RE = re.compile(r'(^|\t)(Error:|\u30a8\u30e9\u30fc\uff1a|\u9519\u8bef\uff1a)'
                     r'|\[ERROR\]|Unhandled exception|Pipeline failed')


class Sample:
    __slots__ = ('t', 'managed', 'total', 'msg')

    def __init__(self, t, managed, total, msg):
        self.t = t
        self.managed = managed
        self.total = total
        self.msg = msg


def parse(path):
    """Return (samples, failed, nlines). Non-matching lines are ignored except
    for failure detection, so a stack trace still marks the run failed."""
    samples = []
    failed = False
    nlines = 0
    with open(path, 'r', encoding='utf-8', errors='replace') as fh:
        for line in fh:
            nlines += 1
            if FAIL_RE.search(line):
                failed = True
            m = LINE_RE.match(line.rstrip('\n'))
            if not m:
                continue
            t = datetime.datetime.strptime(m.group(1), '%Y/%m/%d %H:%M:%S')
            samples.append(Sample(t, int(m.group(2)), int(m.group(3)), m.group(4)))
    return samples, failed, nlines


def gap_samples(samples, ignore=None):
    """The samples that count as the program reporting: all of them, or, with an
    --gap-ignore pattern, those whose message does not match it. A wrapper that samples
    a process from outside (memory, [DISK]) writes a line every minute whatever the
    program is doing, which caps every gap at the sampling interval and hides the
    program's own silences. Those lines still feed the memory and disk series."""
    if ignore is None:
        return samples
    kept = [s for s in samples if not ignore.search(s.msg)]
    return kept if len(kept) >= 2 else samples


def gaps(samples, threshold, ignore=None):
    """Gaps >= threshold seconds, each with the line that PRECEDED the silence -
    that is the operation that was running, and the thing to add progress to."""
    samples = gap_samples(samples, ignore)
    out = []
    for i in range(1, len(samples)):
        d = (samples[i].t - samples[i - 1].t).total_seconds()
        if d >= threshold:
            out.append((d, samples[i - 1].t, samples[i - 1].msg))
    return out


def troughs(samples, key, buckets=12):
    """Per-bucket minima of a series - the floor the band returns to between
    cycles. Drift between the first and last bucket is the O(files) signal:
    a sawtooth whose FLOOR rises is accumulating; one that returns to the same
    floor is bounded, however tall its peaks.

    STARTUP IS EXCLUDED. Every run begins at ~0 and climbs while the process
    warms up (for Osprey, loading a multi-GB library). Including that makes the
    first floor ~0, so the drift is always about equal to the floor itself and
    EVERY run reports DRIFTING - which is worse than no metric, because it is a
    confident wrong answer. Steady state is taken to begin once the series first
    reaches half its peak."""
    vals = [key(s) for s in samples]
    peak = max(vals) or 1
    start = 0
    for i, v in enumerate(vals):
        if v >= 0.5 * peak:
            start = i
            break
    steady = samples[start:]
    if len(steady) < 4:
        steady = samples
    if len(steady) < buckets * 2:
        buckets = max(2, len(steady) // 2)
    t0 = steady[0].t
    span = (steady[-1].t - t0).total_seconds() or 1.0
    mins = [None] * buckets
    for s in steady:
        b = min(buckets - 1, int((s.t - t0).total_seconds() / span * buckets))
        v = key(s)
        if mins[b] is None or v < mins[b]:
            mins[b] = v
    return [m for m in mins if m is not None]


def sustained(samples, key, window_s):
    """The highest level the series never dropped BELOW for `window_s` continuous
    seconds, with the window's start time.

    This is the number the peak and the endpoint drift both miss, and missing it is
    not academic: on an 82-file Astral run the summary read
    "peak 49.4 GB, floor 16.3 -> 3.3 GB, drift -12.95 GB FALLING" - which sounds
    like a run with memory to spare - while the managed heap sat at 29 GB or above
    for ten straight minutes through reconciliation planning. A reader who saw only
    the plot spotted it immediately; a reader who saw only this summary could not,
    because no number here described a LEVEL that persisted.

    Why it is the right proxy for "live". A peak is one sample and may be pure
    garbage awaiting collection. An endpoint floor says where the run finished. But
    a level the process never dropped below across many GC cycles is a level the
    collector could not reclaim - i.e. genuinely reachable data - and that is what
    decides whether a bigger run fits in RAM. Server GC will not run a full blocking
    collection until memory pressure forces it, so this is what the OS actually has
    to supply.

    Returns (value, window_start_time) or (0, None) when the run is shorter than one
    window."""
    n = len(samples)
    best, best_t = 0, None
    j = 0
    for i in range(n):
        if j < i:
            j = i
        while j < n and (samples[j].t - samples[i].t).total_seconds() < window_s:
            j += 1
        if j >= n:
            break
        lo = min(key(s) for s in samples[i:j + 1])
        if lo > best:
            best, best_t = lo, samples[i].t
    return best, best_t


# A phase boundary in an Osprey log. Progress / indented detail lines are noise
# here; the task markers are what segment the run into things a person names.
TASK_RE = re.compile(r'\[TASK\] (\w+):(starting|done|skipping)')


def phases(samples):
    """Split the run on [TASK] markers into (name, first_index, last_index).

    Reporting one set of statistics for a whole pipeline run averages phases with
    completely different memory shapes into a single meaningless band - Stage 5's
    planning plateau and Stage 6's per-file sawtooth are not the same population.
    Returns [] when the log carries no task markers, in which case the caller just
    omits the table."""
    if PHASE_SPEC:
        marks = phase_marks(samples)
    else:
        marks = [(i, m.group(1)) for i, s in enumerate(samples)
                 for m in [TASK_RE.search(s.msg)] if m and m.group(2) == 'starting']
    if not marks:
        return []
    out = []
    for k, (i, name) in enumerate(marks):
        end = marks[k + 1][0] - 1 if k + 1 < len(marks) else len(samples) - 1
        if end > i:
            out.append((name, i, end))
    return out


def phase_marks(samples):
    """Phase starts from --phase NAME=REGEX, for a log with no [TASK] markers (a tool sampled
    from outside, such as Spectronaut). The phases are matched in the order given, each from
    the previous phase's start on, so a line repeated later in the run (a per-file message)
    does not move an earlier phase. A phase whose pattern never matches is left out."""
    marks, start = [], 0
    for name, rx in PHASE_SPEC:
        i = next((k for k in range(start, len(samples)) if rx.search(samples[k].msg)), None)
        if i is not None:
            marks.append((i, name))
            start = i
    return marks


def pct(vals, q):
    s = sorted(vals)
    return s[int((len(s) - 1) * q)]


def summarize(path, threshold, force, files=0, ignore=None):
    samples, failed, nlines = parse(path)
    name = os.path.basename(path)
    print('=' * 72)
    print('%s  (%d lines, %d memstamp samples)' % (name, nlines, len(samples)))
    print('=' * 72)

    if failed and not force:
        print('RUN FAILED - an Error: line or an exception is present in this log.')
        print('Refusing to report memory or gap statistics: a run that died early')
        print('yields a flat, gap-free summary that reads as a pass. Use --force to')
        print('override once you know why it failed.')
        return 1
    if failed:
        print('WARNING: this log contains an error; statistics below are suspect.')
    if len(samples) < 2:
        print('Not enough memstamp samples. Was the run given --timestamp --memstamp?')
        return 1

    dur = (samples[-1].t - samples[0].t).total_seconds()
    print('duration      : %d:%02d:%02d  (%s -> %s)' % (
        dur // 3600, (dur % 3600) // 60, dur % 60,
        samples[0].t.strftime('%H:%M:%S'), samples[-1].t.strftime('%H:%M:%S')))

    counted = gap_samples(samples, ignore)
    if ignore is not None:
        print('gap lines     : %d of %d (%d ignored by --gap-ignore %s)' % (
            len(counted), len(samples), len(samples) - len(counted), ignore.pattern))
    deltas = [(counted[i].t - counted[i - 1].t).total_seconds()
              for i in range(1, len(counted))]
    deltas_sorted = sorted(deltas)
    print('reporting gap : max %.0fs   median %.0fs   p95 %.0fs' % (
        deltas_sorted[-1], deltas_sorted[len(deltas_sorted) // 2],
        deltas_sorted[int(len(deltas_sorted) * 0.95)]))

    over = gaps(samples, threshold, ignore)
    if over:
        print('gaps >= %ds   : %d   <-- OVER THRESHOLD' % (threshold, len(over)))
        for d, t, msg in over[:10]:
            print('    %4.0fs at %s after: %s' % (d, t.strftime('%H:%M:%S'), msg[:78]))
        if len(over) > 10:
            print('    ... and %d more' % (len(over) - 10))
    else:
        print('gaps >= %ds   : 0   OK' % threshold)

    first = 'managed' if FIRST_COLUMN == 'managed memory' else 'work set'
    for label, key in ((first, lambda s: s.managed), ('total', lambda s: s.total)):
        vals = [key(s) for s in samples]
        tr = troughs(samples, key)
        drift = tr[-1] - tr[0]
        # Only a RISING floor is the O(files) signature. A falling one means a
        # start-up spike draining away, which is a different (and benign) shape -
        # reporting both as "drifting" hides which one you are looking at.
        if drift > 0.10 * max(tr[0], 1):
            verdict = 'RISING'
        elif drift < -0.10 * max(tr[0], 1):
            verdict = 'FALLING'
        else:
            verdict = 'LEVEL'
        per_file = ''
        if files:
            # The number the scaling question actually turns on. GB/file times the
            # target file count says whether a bigger run fits in RAM.
            per_file = '   %+.0f MB/file' % (drift / float(files))
        # Window is a fraction of the run, floored at 60s: a 5-minute window means
        # nothing on a 4-minute log, and "sustained" has to mean sustained relative
        # to the run being read.
        win = max(60.0, min(300.0, dur / 12.0))
        sus, sus_t = sustained(samples, key, win)
        print('%-13s : peak %7.1f GB   floor %5.1f -> %5.1f GB   drift %+.2f GB%s   %s' % (
            label + ' MB', max(vals) / 1024.0, tr[0] / 1024.0, tr[-1] / 1024.0,
            drift / 1024.0, per_file, verdict))
        if sus_t is not None:
            # Printed right under the peak so the two are read together: peak alone
            # cannot distinguish a transient spike from a plateau, and the ratio is
            # exactly the "gray vs live" question.
            share = 100.0 * sus / max(max(vals), 1)
            print('%-13s   sustained %5.1f GB for %ds from %s  (%.0f%% of peak - %s)' % (
                '', sus / 1024.0, int(win), sus_t.strftime('%H:%M:%S'), share,
                'mostly LIVE' if share >= 50 else 'peak is mostly reclaimable'))

    ph = phases(samples)
    if ph:
        print('per phase     : %s p10 / p50 / peak, private peak   '
              % ('managed' if FIRST_COLUMN == 'managed memory' else 'work set') +
              '(p10 approximates the floor GC cannot reclaim)')
        for name, i, j in ph:
            seg = samples[i:j + 1]
            mv = [s.managed for s in seg]
            pv = [s.total for s in seg]
            secs = (seg[-1].t - seg[0].t).total_seconds()
            print('  %-18s %5.1f / %5.1f / %5.1f GB   priv %5.1f GB   %2d:%02d  n=%d' % (
                name[:18], pct(mv, 0.10) / 1024.0, pct(mv, 0.50) / 1024.0,
                max(mv) / 1024.0, max(pv) / 1024.0,
                int(secs // 60), int(secs % 60), len(seg)))
    return 0


# --- PNG output (matplotlib; optional dependency) ----------------------------

def parse_disk(path):
    """Read an external disk-use series: a CSV with a header row whose first column is
    the sample time (yyyy-MM-dd HH:mm:ss) and which has a dir_gb column - the run
    directory's size in GB, the form ai/scripts/Osprey sampling writes. Returns
    [(datetime, gb)] in file order.

    For a build without --diskstamp: a log with [DISK] lines supplies its own series
    (parse_log_disk), which wins over this one."""
    out = []
    with open(path, 'r', encoding='utf-8-sig') as fh:
        header = [h.strip() for h in fh.readline().split(',')]
        if 'dir_gb' not in header:
            raise ValueError('%s: no dir_gb column (header: %s)' % (path, ','.join(header)))
        col = header.index('dir_gb')
        for line in fh:
            parts = line.strip().split(',')
            if len(parts) <= col:
                continue
            try:
                t = datetime.datetime.strptime(parts[0], '%Y-%m-%d %H:%M:%S')
                out.append((t, float(parts[col])))
            except ValueError:
                continue
    return out


def parse_log_disk(path):
    """Read the [DISK] lines a --diskstamp run wrote: [(datetime, used_delta_gb, free_gb)]
    in log order, or [] when the run was not given --diskstamp."""
    out = []
    with open(path, 'r', encoding='utf-8', errors='replace') as fh:
        for line in fh:
            m = DISK_RE.match(line)
            if m:
                t = datetime.datetime.strptime(m.group(1), '%Y/%m/%d %H:%M:%S')
                out.append((t, float(m.group(2)), float(m.group(3))))
    return out


def load_disk(log_path, csv_path):
    """The disk series for one log: (series, source, free), where series is [(datetime, gb)],
    source says where it came from, and free is the last free-space reading (log only).

    The log's [DISK] lines win over a --disk CSV: they are the run's own measurement, taken
    on the drive it wrote to. Returns (None, None, None) when there is neither."""
    from_log = parse_log_disk(log_path)
    if from_log:
        source = 'from log [DISK], used since start'
        if csv_path:
            source += '; --disk %s ignored, the log wins' % os.path.basename(csv_path)
        return [(t, gb) for t, gb, _ in from_log], source, from_log[-1][2]
    if csv_path:
        return parse_disk(csv_path), 'from CSV %s, dir_gb' % os.path.basename(csv_path), None
    return None, None, None


def summarize_disk(disk, source='from CSV', free=None):
    """One line for the disk series, printed after the memory summary."""
    if not disk:
        print('disk          : no samples (%s)' % source)
        return
    peak_t, peak = max(disk, key=lambda d: d[1])
    extra = '   %.1f GB free at end' % free if free is not None else ''
    print('disk          : peak %.1f GB at %s   final %.1f GB%s   (%d samples, %s)' % (
        peak, peak_t.strftime('%H:%M:%S'), disk[-1][1], extra, len(disk), source))


def format_elapsed(sec):
    """h:mm:ss with unbounded hours, so a 28 h run reads 28:08:40."""
    sec = int(round(sec))
    return '%d:%02d:%02d' % (sec // 3600, sec % 3600 // 60, sec % 60)


# What the log's first memory column holds: 'managed memory' when the program stamps itself (--memstamp), or
# 'working set' for a log sampled from outside the process (--working-set).
FIRST_COLUMN = 'managed memory'
# (name, compiled regex) from --phase; empty means phases come from [TASK] markers.
PHASE_SPEC = []
# --split-memory: plot the first memory column in its own panel, on its own scale.
SPLIT_MEMORY = False


def plot(path, samples, out, threshold=30.0, disk=None, wall_clock=False, disk_label='Disk (GB)',
         ignore=None):
    """Render the run as two panes sharing one time axis, so a PNG can be handed
    straight to a person instead of asking them to locate the log and paste it
    into the page (perfviz.html draws the same panes):

      * top - resources: managed and private memory (GB), and disk use (GB) on its
        own axis when a disk series is given (disk_label names it: the used change
        from the log's [DISK] lines, or a CSV's run directory size);
      * bottom - the reporting gap between log lines, with the gap threshold drawn.

    The gaps used to share the memory pane on a second axis. At cohort scale - tens
    of thousands of samples - that trace covered the memory lines entirely, and the
    gaps answer a different question anyway (is the run still observable?), so they
    get their own pane. [TASK] boundaries are marked on both, each labelled with
    the stage's duration, and the title carries the run's total.

    The time axis is ELAPSED time from 0:00:00 by default: what a reader wants from
    it is how long things took, and two runs read on the same scale whenever they
    started. wall_clock=True keeps the log's clock time instead.

    matplotlib is imported HERE, not at module scope, so the numeric summary -
    which is what actually decides anything - keeps working on a machine with
    nothing installed. Only --png needs the dependency.
    """
    try:
        import matplotlib
        matplotlib.use('Agg')                     # no display on a build agent
        import matplotlib.pyplot as plt
        import matplotlib.dates as mdates
        import matplotlib.ticker as mticker
    except ImportError:
        print('png           : skipped, matplotlib not installed'
              ' (pip install matplotlib). Text summary above is unaffected.')
        return

    t0 = samples[0].t
    if wall_clock:
        def when(t):
            return t
    else:
        def when(t):
            return (t - t0).total_seconds()
    ts = [when(s.t) for s in samples]
    managed = [s.managed / 1024.0 for s in samples]
    total = [s.total / 1024.0 for s in samples]
    # Time gap belongs to the interval ENDING at each sample; the first has none.
    counted = gap_samples(samples, ignore)
    gapx = [when(s.t) for s in counted[1:]]
    gapy = [(counted[i].t - counted[i - 1].t).total_seconds()
            for i in range(1, len(counted))]
    duration = (samples[-1].t - t0).total_seconds()

    distinct = any(abs(m - t) > 1e-9 for m, t in zip(managed, total))
    split = SPLIT_MEMORY and distinct
    if split:
        fig, (ax, axm, axg) = plt.subplots(3, 1, figsize=(16, 11), sharex=True,
                                           gridspec_kw={'height_ratios': [3, 2, 1]})
    else:
        fig, (ax, axg) = plt.subplots(2, 1, figsize=(16, 8.5), sharex=True,
                                      gridspec_kw={'height_ratios': [3, 1]})
        axm = None
    # Same colours as perfviz.html so the two are read the same way.
    # Private bytes first, as it lies above the other series. A log whose two columns are identical (a tool
    # with no managed heap, sampled from outside with private bytes in both) plots private bytes alone.
    ax.plot(ts, total, color='#2ca02c', lw=0.8, label='Private bytes (GB)')
    first_label = '%s (GB)' % FIRST_COLUMN.capitalize()
    if split:
        # Its own panel and scale, so its shape is not flattened under private bytes.
        axm.plot(ts, managed, color='#ff7f0e', lw=0.8, label=first_label)
        axm.set_ylabel(first_label)
        axm.set_ylim(bottom=0)
        axm.grid(True, alpha=0.25, lw=0.5)
        axm.legend(loc='upper left', fontsize=9)
    elif distinct:
        ax.plot(ts, managed, color='#ff7f0e', lw=0.8, label=first_label)
    ax.set_ylabel('Memory (GB)')
    ax.set_ylim(bottom=0)
    ax.grid(True, alpha=0.25, lw=0.5)
    handles, labels = ax.get_legend_handles_labels()
    if disk:
        axd = ax.twinx()
        axd.plot([when(d[0]) for d in disk], [d[1] for d in disk], color='#d62728', lw=2.0,
                 label=disk_label)
        axd.set_ylabel(disk_label, color='#d62728')
        axd.tick_params(axis='y', colors='#d62728')
        # A used-space change goes below zero when the run deletes more than it writes.
        axd.set_ylim(bottom=min(0.0, min(d[1] for d in disk)))
        h, l = axd.get_legend_handles_labels()
        handles += h
        labels += l
    # Below the phase labels that run along the top of the pane, which take two rows when
    # phases start close together.
    ax.legend(handles, labels, loc='upper left', bbox_to_anchor=(0.005, 0.79 if phases(samples) else 0.88),
              fontsize=9)

    axg.vlines(gapx, 0, gapy, color='#1f77b4', lw=0.8)
    axg.axhline(threshold, color='#d62728', lw=1, ls=':')
    axg.set_ylabel('Log gap (sec)')
    axg.set_ylim(bottom=0, top=max(max(gapy), threshold) * 1.1)
    axg.grid(True, alpha=0.25, lw=0.5)
    if wall_clock:
        axg.xaxis.set_major_formatter(mdates.DateFormatter('%H:%M:%S'))
        fig.autofmt_xdate()
    else:
        # Ticks at a round step - a minute up to hours - so about ten fit the run.
        step = next((s for s in (60, 120, 300, 600, 900, 1800, 3600, 7200, 10800, 14400,
                                 21600, 43200) if duration / s <= 12), 86400)
        axg.xaxis.set_major_locator(mticker.MultipleLocator(step))
        axg.xaxis.set_major_formatter(mticker.FuncFormatter(
            lambda x, _: format_elapsed(x) if x >= 0 else ''))
        axg.set_xlim(0, duration)
        axg.set_xlabel('elapsed (h:mm:ss)')

    top = ax.get_ylim()[1]
    prev, row = None, 0
    for name, i, j in phases(samples):
        start = samples[i].t
        # A stage runs to the next stage's start, or the end of the log.
        end = samples[j + 1].t if j + 1 < len(samples) else samples[j].t
        for a in (ax, axm, axg):
            if a is not None:
                a.axvline(when(start), color='#999999', lw=0.8, ls='--')
        # A stage starting near the end is labelled to the left of its line, or the
        # label runs off the plot.
        near_end = (start - t0).total_seconds() > 0.85 * duration
        # A stage starting close after the previous one drops a row, so the labels do not overlap.
        row = (row + 1) % 2 if prev is not None and (start - prev).total_seconds() < 0.1 * duration else 0
        prev = start
        ax.text(when(start), top * (0.98 - 0.09 * row),
                '%s\n%s' % (name, format_elapsed((end - start).total_seconds())),
                fontsize=9, va='top', color='#555555', ha='right' if near_end else 'left')

    title = '%s   -   total %s, peak %.1f GB, max gap %.0fs, %d samples' % (
        os.path.basename(path), format_elapsed(duration), max(max(managed), max(total)),
        max(gapy), len(samples))
    if disk:
        title += ', disk peak %.0f GB' % max(d[1] for d in disk)
    ax.set_title(title)
    fig.tight_layout()
    fig.savefig(out, dpi=110)
    plt.close(fig)
    print('png           : %s' % out)


def write_html(path, out, disk_path=None, gap_ignore=None):
    """Write perfviz.html with this run's log (and disk CSV) embedded, so the
    interactive view - fly-over tips, zoom, the elapsed/wall-clock toggle - can be
    handed to a person as one file instead of a log they must find and paste.

    The page is the template beside this script with the data injected at its
    PERFVIZ_DATA marker, so there is one renderer, not two that drift. It still loads
    jQuery, d3 and c3 from their CDNs, so it needs a network connection to draw."""
    import json
    template_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'perfviz.html')
    with open(template_path, 'r', encoding='utf-8') as fh:
        template = fh.read()
    marker = '<!--PERFVIZ_DATA-->'
    if marker not in template:
        print('html          : skipped, %s has no %s marker' % (template_path, marker))
        return
    with open(path, 'r', encoding='utf-8', errors='replace') as fh:
        log_text = fh.read()
    disk_text = ''
    if disk_path:
        with open(disk_path, 'r', encoding='utf-8-sig') as fh:
            disk_text = fh.read()
    data = {'name': os.path.basename(os.path.dirname(os.path.abspath(path))) + os.sep +
                    os.path.basename(path),
            'log': log_text, 'disk': disk_text, 'gapIgnore': gap_ignore or ''}
    # '</' would close the script element early if a log line contained '</script>'.
    payload = json.dumps(data).replace('</', '<\\/')
    with open(out, 'w', encoding='utf-8') as fh:
        fh.write(template.replace(marker, '<script>window.PERFVIZ_DATA = %s;</script>' % payload))
    print('html          : %s' % out)


def compare(path_a, path_b, force, every_min=10):
    """Elapsed-matched A/B of two runs.

    Two runs of the same workload start at different wall-clock times, so their
    timestamps cannot be compared directly. This aligns both on seconds-since-
    first-sample and reports the delta at fixed elapsed offsets.

    Why per-sample and not just the summary: memstamp private bytes swing widely
    WITHIN a run (each sample catches the per-file transient at a different
    phase), so any single pair of readings proves nothing. What is diagnostic is
    the SIGN holding across many offsets - GC-timing noise flips sign, a real
    retention difference does not.

    It also works on a run still in progress: the table stops at whatever the
    shorter log has reached, so an A/B verdict is available long before the
    slower run finishes. That is the point - a 2h45m run should not have to
    finish before you learn whether the fix worked.
    """
    a_s, a_failed, _ = parse(path_a)
    b_s, b_failed, _ = parse(path_b)
    if not a_s or not b_s:
        print('COMPARE: need samples in both logs')
        return 1
    if (a_failed or b_failed) and not force:
        print('COMPARE SKIPPED - one of these logs shows a failure. Comparing a')
        print('dead run against a healthy one produces a meaningless delta. Use')
        print('--force once you know why it failed.')
        return 1

    def elapsed(samples):
        t0 = samples[0].t
        return [((s.t - t0).total_seconds(), s.managed, s.total) for s in samples]

    ea, eb = elapsed(a_s), elapsed(b_s)

    def at(rows, sec):
        best = None
        for e, mg, tot in rows:
            if e > sec:
                break
            best = (e, mg, tot)
        return best

    horizon = min(ea[-1][0], eb[-1][0])
    print()
    print('=' * 72)
    # Same basename is the COMMON case, not an edge case: an A/B of one harness
    # is two runs of the same log name in different directories. Disambiguate
    # with the parent directory so the header is not "A=x B=x".
    label_a, label_b = os.path.basename(path_a), os.path.basename(path_b)
    if label_a == label_b:
        label_a = os.path.join(os.path.basename(os.path.dirname(path_a)), label_a)
        label_b = os.path.join(os.path.basename(os.path.dirname(path_b)), label_b)
    print('ELAPSED-MATCHED COMPARE')
    print('  A = %s' % label_a)
    print('  B = %s' % label_b)
    print('=' * 72)
    print('elapsed |    A managed/total MB |    B managed/total MB |   delta total')
    print('-' * 72)
    signs = []
    for mins in range(0, int(horizon // 60) + 1, every_min):
        ra, rb = at(ea, mins * 60), at(eb, mins * 60)
        if not ra or not rb:
            continue
        d = rb[2] - ra[2]
        if mins:
            signs.append(d)
        print('%5d m | %9d / %9d | %9d / %9d | %+9d MB'
              % (mins, ra[1], ra[2], rb[1], rb[2], d))
    print('-' * 72)
    print('peak within the compared window:  A total %d MB   B total %d MB'
          % (max(r[2] for r in ea if r[0] <= horizon),
             max(r[2] for r in eb if r[0] <= horizon)))
    if signs:
        neg = sum(1 for d in signs if d < 0)
        print('B below A at %d of %d offsets%s' % (
            neg, len(signs),
            '  (consistent sign - a real retention difference, not GC noise)'
            if neg == len(signs) or neg == 0 else
            '  (mixed sign - treat as inconclusive; read the floor drift above)'))
    if ea[-1][0] != eb[-1][0]:
        print('NOTE: runs differ in length; compared only the first %.0f min.'
              % (horizon / 60))
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('logs', nargs='+')
    ap.add_argument('--gap-threshold', type=float, default=30.0,
                    help='report gaps at least this many seconds (default 30)')
    ap.add_argument('--gap-ignore', metavar='REGEX',
                    help='lines whose message matches do not count as the program reporting: '
                         'they still feed memory and disk, but gaps are measured between the '
                         'other lines. For a log stamped from outside by a sampler, e.g. the '
                         "DIA-NN launcher's minute lines: --gap-ignore \"\\[DISK\\]|\\[FILES\\]\"")
    ap.add_argument('--png', help='also write a PNG (single log only)')
    ap.add_argument('--html', help='also write perfviz.html with this log (and --disk) '
                                   'embedded: the interactive view as one file (single log only). '
                                   'The page reads [DISK] lines from the log itself')
    ap.add_argument('--wall-clock', action='store_true',
                    help='label the PNG time axis with the log clock instead of elapsed time')
    ap.add_argument('--disk', metavar='CSV',
                    help='disk-use samples to summarize and plot (single log only): a CSV '
                         'with a time column first and a dir_gb column, for a build without '
                         '--diskstamp. A log with [DISK] lines wins over it')
    ap.add_argument('--working-set', action='store_true',
                    help="the log's first memory column is the process working set, not managed memory "
                         '(a log sampled from outside the process, such as the Spectronaut runner perf log)')
    ap.add_argument('--files', type=int, default=0,
                    help='file count, to report floor drift per file (the scaling number)')
    ap.add_argument('--force', action='store_true',
                    help='report statistics even when the log shows a failure')
    ap.add_argument('--every', type=int, default=10, metavar='MIN',
                    help='elapsed-matched compare interval in minutes (default 10); '
                         'only used when exactly two logs are given')
    ap.add_argument('--phase', action='append', default=[], metavar='NAME=REGEX',
                    help='a phase that starts at the first line matching REGEX, for a log with no '
                         '[TASK] markers; repeat in run order (each is searched from the previous '
                         "phase's start). Replaces the [TASK] phases")
    ap.add_argument('--split-memory', action='store_true',
                    help='plot the first memory column (managed memory or working set) in its own '
                         'panel, so its shape is not flattened under private bytes')
    a = ap.parse_args()
    global FIRST_COLUMN, PHASE_SPEC, SPLIT_MEMORY
    if a.working_set:
        FIRST_COLUMN = 'working set'
    SPLIT_MEMORY = a.split_memory
    for spec in a.phase:
        name, sep, rx = spec.partition('=')
        if not sep or not name or not rx:
            ap.error('--phase needs NAME=REGEX, got %r' % spec)
        PHASE_SPEC.append((name, re.compile(rx)))
    ignore = re.compile(a.gap_ignore) if a.gap_ignore else None

    rc = 0
    for p in a.logs:
        if not os.path.exists(p):
            print('missing: %s' % p)
            rc = 1
            continue
        rc |= summarize(p, a.gap_threshold, a.force, a.files, ignore)
        disk, disk_source = None, None
        if len(a.logs) == 1:
            disk, disk_source, free = load_disk(p, a.disk)
            if disk is not None:
                summarize_disk(disk, disk_source, free)
        if (a.png or a.html) and len(a.logs) == 1:
            s, failed, _ = parse(p)
            if len(s) >= 2 and (not failed or a.force):
                if a.png:
                    from_log = disk_source is not None and disk_source.startswith('from log')
                    plot(p, s, a.png, a.gap_threshold, disk, a.wall_clock,
                         'Disk used since start (GB)' if from_log else 'Disk (GB)', ignore)
                if a.html:
                    write_html(p, a.html, a.disk, a.gap_ignore)
    if len(a.logs) == 2 and all(os.path.exists(p) for p in a.logs):
        rc |= compare(a.logs[0], a.logs[1], a.force, a.every)
    return rc


if __name__ == '__main__':
    sys.exit(main())
