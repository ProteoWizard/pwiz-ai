DIA-NN results for the Stellar subset, for Skyline's OspreyCommandLineTest.TestDiannCommandLine
(built by ai/scripts/Osprey/SubsetData/subset_diann.py)

What DIA-NN {diann_version} identified in the rectangle of data the mzML files of
TestFunctional\OspreySearchTest.zip hold: one DIA isolation window (target {target},
{mz_lo:.2f}-{mz_hi:.2f}) between {rt_min} and {rt_max} min of the three Stellar HeLa runs the
Osprey regression uses. SkylineCmd --import-search-file has BlibBuild make them the document
library and then imports those mzML files, with no DIA-NN installed.

DIA-NN did not search the subset mzML. Its mzML reader wants an index and stops at the first gap
in the scan numbers, and a rectangle this small has too few precursors for its FDR statistics. It
searched the three full runs (osprey-testfiles-mzML-v2.zip, stellar folder) with a library it
predicted from hela-filtered.fasta for the precursors from {library_mz_min} to {library_mz_max} m/z
(trypsin, no missed cleavages, 8-25 residues, charges 2-3, carbamidomethyl C), at 1% q-value with
fixed 300 ppm tolerances for unit-resolution data, and found {full_precursors} precursors.

Files
  diann-output.parquet
      DIA-NN's report, cut to the rows with a precursor m/z in the window and an RT in the
      slice: {report_rows} rows, {precursors} precursors ({per_run} in runs 20/21/22).
  diann-output-lib.parquet
      DIA-NN's library of what it identified (--gen-spec-lib), cut to the rows of those
      {precursors} precursors: {library_rows} fragment rows.

Both keep DIA-NN's columns, types and zstd compression (pyarrow filter and write_table), and
name the runs by file stem, with no path.
