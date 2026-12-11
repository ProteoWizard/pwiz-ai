"""Read an Osprey per-run stub (<stem>.scores.parquet) with its peak location decoded.

A stub codes each row's peak against the run's retention time table, held in the file's own
leading rows (the footer key osprey.peak_coding states the rule). This returns the table a
reader expects: scan_number, apex_rt, start_rt and end_rt as plain columns, in place of
apex_index, start_span, end_span, rt_table_rt and rt_table_scan. A file without coded peaks
(a features checkpoint, a reconciled stub, an older stub) is returned as it is.

Usage:
    python read_stub.py <path.parquet> [--head N]

    from read_stub import read_stub
    table = read_stub(path)            # pyarrow.Table
"""
import argparse

import pyarrow as pa
import pyarrow.parquet as pq

CODED = ['apex_index', 'start_span', 'end_span', 'rt_table_rt', 'rt_table_scan']


def read_stub(path, skip=()):
    """skip: column names to leave unread."""
    file = pq.ParquetFile(path)
    table = file.read(columns=[n for n in file.schema_arrow.names if n not in skip])
    if 'apex_index' not in table.column_names:
        return table
    meta = file.metadata.metadata or {}
    rows = int(meta[b'osprey.rt_table_rows'])
    rts = table['rt_table_rt'].to_numpy()[:rows]
    scans = table['rt_table_scan'].to_numpy()[:rows]
    apex = table['apex_index'].to_numpy().astype('int64')
    start = apex - table['start_span'].to_numpy()
    end = apex + table['end_span'].to_numpy()
    at = table.column_names.index('apex_index')
    table = table.drop(CODED)
    for offset, (name, values) in enumerate([
            ('scan_number', scans[apex]), ('apex_rt', rts[apex]),
            ('start_rt', rts[start]), ('end_rt', rts[end])]):
        table = table.add_column(at + offset, name, pa.array(values))
    return table


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('path')
    ap.add_argument('--head', type=int, default=10, help='Rows to print (default 10)')
    args = ap.parse_args()
    table = read_stub(args.path)
    print(table.schema)
    print(f'{table.num_rows:,} rows')
    for row in table.slice(0, args.head).to_pylist():
        print(row)


if __name__ == '__main__':
    main()
