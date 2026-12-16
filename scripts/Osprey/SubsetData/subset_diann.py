"""Write the DIA-NN results of the Stellar subset: DIA-NN's parquet files on the full runs, cut to the subset.

DIA-NN cannot search the subset mzML itself. Its mzML reader wants an index and stops at the first
gap in the scan numbers, and with both of those fixed one 4 m/z window over 7 minutes gives it too
few precursors for its FDR statistics (0-2 per run at 1%). So it searches the three full runs, for
the library precursors around the subset's window, and this script keeps the part of its results
the subset mzML holds:

  diann-output.parquet      rows with a precursor m/z in the isolation window and an RT in the slice
  diann-output-lib.parquet  rows of the precursors left in the report

Columns, types and compression (zstd) are DIA-NN's. Runs are named by file stem, and DIA-NN is
run from the data root with relative paths, so no path of this machine is in the results.

The zip is what Skyline's OspreyCommandLineTest.TestDiannCommandLine imports with
SkylineCmd --import-search-file, beside the mzML of TestFunctional\\OspreySearchTest.zip, to test
the BlibBuild library build without DIA-NN installed.

Needs pyarrow and DIA-NN (2.7.0 made the committed zip: 130 precursors, the same on each of three
runs on one machine; not compared across machines or DIA-NN versions).

Usage:
  python subset_diann.py --data-root D:/Users/<you>/Downloads/Perftests/osprey-testfiles-mzML-v2 \\
      --diann C:/DIA-NN/2.7.0/diann.exe --work D:/test/osprey-runs/subset-diann \\
      --out-zip C:/proj/pwiz/pwiz_tools/Skyline/TestData/OspreyCommandLineTestDiann.zip
  Add --skip-search to cut again from a search already in --work.
"""
import argparse
import os
import subprocess
import zipfile

REPORT_NAME = 'diann-output.parquet'
LIBRARY_NAME = 'diann-output-lib.parquet'
RUNS = ['Ste-2024-12-02_HeLa_4mz_sDIA_400-900_20', 'Ste-2024-12-02_HeLa_4mz_sDIA_400-900_21',
        'Ste-2024-12-02_HeLa_4mz_sDIA_400-900_22']
FOLDER = 'stellar'
FASTA = 'hela-filtered.fasta'


def common_args(a):
    # The digest of the Osprey Search test (no missed cleavages, 8-25 residues, charges 2-3,
    # carbamidomethyl C), for the library precursors a few m/z either side of the window: enough
    # of them for DIA-NN's statistics, with nothing predicted that the subset could never hold.
    return ['--threads', str(a.threads), '--min-pep-len', '8', '--max-pep-len', '25', '--min-pr-charge', '2',
            '--max-pr-charge', '3', '--min-pr-mz', str(a.library_mz_min), '--max-pr-mz', str(a.library_mz_max),
            '--cut', 'K*,R*', '--missed-cleavages', '0', '--unimod4', '--var-mods', '1', '--verbose', '1']


def run_diann(a, name, args):
    log = os.path.join(a.work, name + '.log')
    print(' '.join([a.diann] + args))
    with open(log, 'w', encoding='utf-8') as out:
        subprocess.call([a.diann] + args, cwd=a.data_root, stdout=out, stderr=subprocess.STDOUT)
    # DIA-NN's exit code is not a verdict (a good run can return nonzero): the callers check its files


def search(a):
    fasta = '%s/%s' % (FOLDER, FASTA)
    predicted = os.path.join(a.work, 'diann-predicted.speclib')
    run_diann(a, 'libgen', ['--fasta', fasta, '--fasta-search', '--out-lib', predicted, '--predictor'] + common_args(a))
    # DIA-NN names what it predicted <stem>.predicted.speclib
    predicted = os.path.join(a.work, 'diann-predicted.predicted.speclib')
    if not os.path.exists(predicted):
        raise SystemExit('DIA-NN predicted no library: see %s' % os.path.join(a.work, 'libgen.log'))
    args = []
    for run in RUNS:
        args += ['--f', '%s/%s.mzML' % (FOLDER, run)]
    # Unit resolution: fixed wide tolerances in place of the ppm optimization meant for HRAM data
    args += ['--fasta', fasta, '--lib', predicted, '--out', os.path.join(a.work, REPORT_NAME),
             '--out-lib', os.path.join(a.work, LIBRARY_NAME), '--gen-spec-lib', '--reanalyse', '--no-prot-inf',
             '--qvalue', '0.01', '--mass-acc', '300', '--mass-acc-ms1', '300', '--window', '6', '--temp', a.work]
    run_diann(a, 'search', args + common_args(a))
    for name in (REPORT_NAME, LIBRARY_NAME):
        if not os.path.exists(os.path.join(a.work, name)):
            raise SystemExit('DIA-NN wrote no %s: see %s' % (name, os.path.join(a.work, 'search.log')))


def cut(a, out_dir):
    import pyarrow.compute as pc
    import pyarrow.parquet as pq

    mz_lo, mz_hi = a.target - a.half_width, a.target + a.half_width
    report = pq.read_table(os.path.join(a.work, REPORT_NAME))
    mz, rt = report['Precursor.Mz'], report['RT']
    keep = pc.and_(pc.and_(pc.greater_equal(mz, mz_lo), pc.less_equal(mz, mz_hi)),
                   pc.and_(pc.greater_equal(rt, a.rt_min), pc.less_equal(rt, a.rt_max)))
    report_cut = report.filter(keep)
    ids = pc.unique(report_cut['Precursor.Id'])
    library = pq.read_table(os.path.join(a.work, LIBRARY_NAME))
    library_cut = library.filter(pc.is_in(library['Precursor.Id'], value_set=ids))
    for name, full, part in ((REPORT_NAME, report, report_cut), (LIBRARY_NAME, library, library_cut)):
        path = os.path.join(out_dir, name)
        pq.write_table(part, path, compression='zstd')
        print('%s: %d -> %d rows, %d bytes' % (name, full.num_rows, part.num_rows, os.path.getsize(path)))
    per_run = {d['values']: d['counts'] for d in pc.value_counts(report_cut['Run']).to_pylist()}
    if sorted(per_run) != RUNS:
        raise SystemExit('the cut report does not name the three runs: %s' % sorted(per_run))
    print('precursors: %d (%s per run)' % (len(ids), ', '.join(str(per_run[r]) for r in RUNS)))
    return dict(report_rows=report_cut.num_rows, library_rows=library_cut.num_rows, precursors=len(ids),
                full_precursors=len(pc.unique(report['Precursor.Id'])), mz_lo=mz_lo, mz_hi=mz_hi,
                per_run='/'.join(str(per_run[r]) for r in RUNS))


def write_readme(a, out_dir, counts):
    template = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'DiannSubset-README.txt')
    with open(template, 'r', encoding='utf-8') as f:
        text = f.read()
    values = dict(counts, target=a.target, rt_min=a.rt_min, rt_max=a.rt_max, library_mz_min=a.library_mz_min,
                  library_mz_max=a.library_mz_max, diann_version=a.diann_version)
    with open(os.path.join(out_dir, 'README.txt'), 'w', encoding='utf-8', newline='\n') as f:
        f.write(text.format(**values))


def write_zip(path, work, names):
    # Fixed timestamps and sorted names, as build_subset.py writes the other subset zips
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in sorted(names):
            zi = zipfile.ZipInfo(f, date_time=(2026, 9, 27, 0, 0, 0))
            zi.compress_type = zipfile.ZIP_DEFLATED
            with open(os.path.join(work, f), 'rb') as fh:
                z.writestr(zi, fh.read(), compresslevel=9)
    print('wrote %s (%d bytes)' % (path, os.path.getsize(path)))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--data-root', required=True, help='the extracted osprey-testfiles-mzML-v2 folder')
    ap.add_argument('--diann', default=None, help='diann.exe; not needed with --skip-search')
    ap.add_argument('--diann-version', default='2.7.0', help='the DIA-NN version, for the README')
    ap.add_argument('--work', required=True, help="folder for DIA-NN's full results and logs")
    ap.add_argument('--out-zip', required=True)
    ap.add_argument('--skip-search', action='store_true', help='cut from the search already in --work')
    ap.add_argument('--threads', type=int, default=os.cpu_count())
    # The geometry of build_subset.py's stellar preset: one window, rt_min/rt_max with rt_pad either side
    ap.add_argument('--target', type=float, default=594.5201)
    ap.add_argument('--half-width', type=float, default=2.0)
    ap.add_argument('--rt-min', type=float, default=6.5)
    ap.add_argument('--rt-max', type=float, default=13.5)
    ap.add_argument('--library-mz-min', type=float, default=590.0)
    ap.add_argument('--library-mz-max', type=float, default=599.0)
    a = ap.parse_args()
    a.work = os.path.abspath(a.work)
    os.makedirs(a.work, exist_ok=True)
    if not a.skip_search:
        if not a.diann:
            ap.error('--diann is required without --skip-search')
        search(a)
    out_dir = os.path.join(a.work, 'subset')
    os.makedirs(out_dir, exist_ok=True)
    counts = cut(a, out_dir)
    write_readme(a, out_dir, counts)
    write_zip(a.out_zip, out_dir, [REPORT_NAME, LIBRARY_NAME, 'README.txt'])


if __name__ == '__main__':
    main()
