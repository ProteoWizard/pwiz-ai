"""Prepare the Skyline build of one dataset's OLD Osprey result, the way the panorama-dia-pipeline skill
does for an Osprey search (osprey_tools.py skyline-prep -> skyline-diann-import prepare_import.py),
with the result .blib as the document library.

usage: python -I sky_prep.py <Stellar|Astral>

osprey_tools.py's re.sub reads backslashes in the Windows path of its replacement as escapes, so its
module-level re is swapped for one whose sub() takes the replacement literally.

Needs the MacCoss lab Claude plugins panorama-dia-pipeline and skyline-diann-import: the newest
installed version under ~/.claude/plugins/cache, or the scripts folders named by
PANORAMA_DIA_PIPELINE_SCRIPTS and SKYLINE_DIANN_IMPORT_SCRIPTS.
"""
import json
import math
import os
import re
import sqlite3
import sys
import types
from pathlib import Path

# The A/B work folder (README.md): $OSPREY_AB_ROOT, else the current directory.
ROOT = Path(os.environ.get("OSPREY_AB_ROOT") or Path.cwd())
PLUGINS = Path.home() / ".claude" / "plugins" / "cache"


def plugin_scripts(env, plugin, skill):
    """The scripts folder of the newest installed version of a MacCoss lab Claude plugin skill, or the
    folder named by the environment variable <env>."""
    if os.environ.get(env):
        return Path(os.environ[env])
    found = sorted((PLUGINS / f"claude-plugin-{plugin}" / plugin).glob(f"*/skills/{skill}/scripts"),
                   key=lambda p: [int(x) if x.isdigit() else x for x in p.parts[-4].split(".")])
    if not found:
        sys.exit(f"{plugin} plugin not found under {PLUGINS}; install it or set {env}")
    return found[-1]


PIPE = plugin_scripts("PANORAMA_DIA_PIPELINE_SCRIPTS", "panorama-dia-pipeline", "panorama-dia-pipeline")
SKY = plugin_scripts("SKYLINE_DIANN_IMPORT_SCRIPTS", "skyline-diann-import", "skyline-diann-import")
FRAGMENT_MZ = {"Stellar": [200, 1500], "Astral": [200, 1960]}  # MS2 scan window of the mzML
UNIT_RESOLUTION = {"Stellar"}  # ion trap: QIT extraction in m/z; the others centroided in ppm


def full_scan_args(ds):
    """Skyline full-scan settings for MS2-only quantification, with the product extraction window taken
    from Osprey's own MS2 mass calibration of these runs (<run>.calibration.json, old search).

    Skyline centres its window on the theoretical m/z and cannot shift it, so the window has to reach
    |mean error| + 3 SD on both sides (Osprey's own tolerance is 3 SD around the calibrated mean).
    Skyline's window is a FULL width: QIT resolution = 2 x half-width in m/z; centroided ppm = half-width.
    MS1 is not extracted: quantification uses MS2 fragments only."""
    halves = []
    for f in sorted((ROOT / "runs" / ds / "old").glob("*.calibration.json")):
        m = json.loads(f.read_text())["ms2_calibration"]
        halves.append((abs(m["mean"]) + 3 * m["sd"], m["unit"]))
        print(f"  {f.name}: MS2 mean {m['mean']:+.4f} sd {m['sd']:.4f} {m['unit']}")
    half = max(h for h, _ in halves)
    unit = halves[0][1]
    args = "--full-scan-precursor-isotopes=None "
    if ds in UNIT_RESOLUTION:
        assert unit == "Th", unit
        args += f"--full-scan-product-analyzer=qit --full-scan-product-res={math.ceil(200 * half) / 100:.2f}"
    else:
        assert unit == "ppm", unit
        args += f"--full-scan-product-analyzer=centroided --full-scan-product-res={math.ceil(10 * half) / 10:.1f}"
    return args


def main():
    ds = sys.argv[1]
    spec = json.loads((ROOT / "datasets.json").read_text())[ds]
    blib = ROOT / "runs" / ds / "old" / "output.blib"
    con = sqlite3.connect(f"file:{blib}?mode=ro", uri=True)
    zmin, zmax = con.execute("SELECT MIN(precursorCharge), MAX(precursorCharge) FROM RefSpectra").fetchone()
    lmin, lmax = con.execute("SELECT MIN(LENGTH(peptideSeq)), MAX(LENGTH(peptideSeq)) FROM RefSpectra").fetchone()
    con.close()
    work = ROOT / "skyline" / ds / "work"
    work.mkdir(parents=True, exist_ok=True)
    out_sky = ROOT / "skyline" / ds / f"{ds}-old.sky"
    plan = {
        "settings": {"cut": "K*,R*", "missed_cleavages": 2, "min_len": lmin, "max_len": lmax,
                     "charges": [zmin, zmax], "max_var_mods": 1, "fasta": spec["Fasta"],
                     "unimod4": True, "met_excision": True},
        "ranges": {"fragment_mz": FRAGMENT_MZ[ds], "precursor_mz": [400, 900]},
        "outputs": {"result_blib": str(blib)},
    }
    plan_path = work / "plan.json"
    plan_path.write_text(json.dumps(plan, indent=1))
    print(f"{ds}: charges {zmin}-{zmax}, lengths {lmin}-{lmax}")

    sys.path.insert(0, str(PIPE))
    import osprey_tools as ot
    shim = types.SimpleNamespace(**{k: getattr(re, k) for k in dir(re) if not k.startswith("__")})
    shim.sub = lambda p, repl, s, *a, **k: re.sub(p, (lambda m: repl) if isinstance(repl, str) else repl, s, *a, **k)
    ot.re = shim
    args = types.SimpleNamespace(plan=str(plan_path), skyline_scripts=str(SKY), rest=[
        "--data-dir", str(Path(spec["Mzmls"][0]).parent), "--fasta", spec["Fasta"],
        "--out-sky", str(out_sky), "--work-dir", str(work), "--standard", ".*"])
    ot.cmd_skyline_prep(args)
    # Set before any results are imported: first line of stage 2.
    fs = full_scan_args(ds)
    cmds = work / "skyline_commands.txt"
    lines = cmds.read_text(encoding="utf-8").splitlines()
    lines[0] += " " + fs
    cmds.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"full-scan settings: {fs}")


if __name__ == "__main__":
    main()
