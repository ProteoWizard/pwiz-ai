# TODO-20261217_msparser32.md

## Branch Information
- **Branch**: `Skyline/work/20261217_msparser32`
- **Base**: `master` (a6e1388ec6)
- **Created**: 2026-12-17
- **Status**: In Review
- **GitHub Issue**: (none - requested by email)
- **Module**: `pwiz`
- **PR**: [#5163](https://github.com/ProteoWizard/pwiz/pull/5163)
- **Checkout**: `C:\dev\pwiz-msparser32` (git worktree of `C:\dev\pwiz`; remove once the PR merges)

## Objective

Make BiblioSpec's Mascot (.dat) reader build and run on Linux, and move both platforms to
Mascot Parser (msparser) 3.2.

## Findings

- MascotShim's Linux cmake branch never defined `__LINUX64__`, which `msparser_lim.hpp` needs
  to typedef INT64/UINT64, so it did not compile.
- With that fixed it still could not link: Matrix Science's static Linux `libmsparser.a` is
  built without -fPIC (~105k R_X86_64_32/32S relocations), so it can only go into a non-PIE
  executable (what the retired bjam build did, Jamroot.jam:1065), never into libMascotShim.so.
  Relinking cannot make non-PIC code PIC.
- msparser 3.2 ships `gnu/lib/libmsparser.so.1`: no SONAME, bundles its own libstdc++, needs
  glibc >= 2.14, and has DT_NEEDED libcurl.so.4 for its HTTP client (16 unversioned curl_*
  imports). The shim never uses the HTTP client.
- Windows 3.2 moved from `vs2015/` to `vs2019/` and adds 0.5-1.3 GB static `msparserS.lib` /
  `msparserDS.lib` and a `.chm`, which are not kept.
- `ExecuteBlib` hard-coded `BlibBuild.exe`, so every BlibBuild golden-file test was
  Inconclusive on Linux.

## What was done

- [x] Trimmed 3.2 archives the same way as 3.1 (Windows 191 files, Linux 185 with
      `libmsparser.so.1` replacing `libmsparser.a`), same 7z settings (AES, encrypted headers)
- [x] CMake: `__LINUX64__`; link `-l:libmsparser.so.1` (no SONAME, so not by full path);
      `$ORIGIN` rpath built with the install rpath (no build path leaks)
- [x] `curl_stub.c`: stand-in libcurl.so.4 for the 16 imports; shim linked with
      `--disable-new-dtags` so its DT_RPATH covers msparser's libcurl lookup
- [x] csproj ships libmsparser.so.1, libcurl.so.4 and the msparser XSDs on Linux
- [x] `ExecuteBlib` uses the extensionless apphost off Windows
- [x] Tests: Mascot 15/15 on Windows, on the pwiz-linux v10 AMI, and in a dotnet/sdk:10.0
      container with all system libcurl deleted

## Known, not addressed here

- Full BiblioSpec.Tests on Linux is 154/157; the 3 failures predate this branch and became
  visible with the ExecuteBlib fix: Diann2_Parquet and
  Diann_ParquetReport_WritesProteinGroupQValues (".d" dropped from Bruker run names on Linux),
  Reader_AndWriter_AcceptLongPathPrefix (Windows-only `\\?\` prefix).
- msparser's bundled libstdc++ coexists with the system one in-process (/code-review high).
  Accepted: the end-to-end golden tests pass on Linux.
