"""Write every precursor x run peak boundary in an Osprey result .blib as one Skyline peak-boundary CSV.
usage: python -I sky_boundaries.py <output.blib> <out.csv>"""
import csv
import sqlite3
import sys
from pathlib import Path


def main():
    blib, out = Path(sys.argv[1]), Path(sys.argv[2])
    con = sqlite3.connect(f"file:{blib}?mode=ro", uri=True)
    files = {i: Path(n.replace("\\", "/")).name for i, n in con.execute("SELECT id, fileName FROM SpectrumSourceFiles")}
    n = 0
    with open(out, "w", newline="", encoding="utf-8") as h:
        w = csv.writer(h)
        w.writerow(["File Name", "Peptide Modified Sequence", "Precursor Charge", "Min Start Time", "Max End Time", "Is Decoy"])
        for seq, z, src, start, end in con.execute(
                "SELECT r.peptideModSeq, r.precursorCharge, t.SpectrumSourceID, t.startTime, t.endTime "
                "FROM RetentionTimes t JOIN RefSpectra r ON r.id = t.RefSpectraID"):
            w.writerow([files[src], seq, z, f"{start:.4f}", f"{end:.4f}", "False"])
            n += 1
    print(f"{n:,} boundaries -> {out}")


if __name__ == "__main__":
    main()
