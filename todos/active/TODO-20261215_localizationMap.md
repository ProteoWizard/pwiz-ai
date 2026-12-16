# TODO-20261215_localizationMap.md

## Branch Information
- **Branch**: `Skyline/work/20261215_localizationMap`
- **Base**: `Skyline/work/20260707_modSiteLocalization` at `d38eb8258b` (PR #4391). The pane is
  built on `SiteDeterminingIonAnalyzer`, which is not on master yet. Rebase onto master after
  #4391 squash-merges and BEFORE opening this branch's PR (a rebase is allowed while no PR exists).
- **Created**: 2026-12-15
- **Status**: In Progress (implemented 2026-12-15, pending inspection gate and review)
- **PR**: (none yet; open only after #4391 merges)
- **Checkout**: `pwiz2`
- **Module**: `skyline`
- **Prototype**: https://claude.ai/artifact/GaSan17p5niHV1nkvjipcN (v17), source
  `ai/.tmp/sessions/20261102-modsite/isomer_ion_map.html`; real data from
  `ProteoData/Phospho/IFI16/IsomerPeaks.csv`

## Objective
A dockable "Modification Localization Map" pane (View menu) for planning quantitative
experiments on positional isomers: rows = product ions by mass form, columns = every
enumerable isomer of the selected peptide, cell = produced or not, colored by library rank,
library intensity or measured peak area; row bar = specificity (1 / effective number of
isomers carrying the ion). Full design record below.

## Decisions for implementation (dev, 2026-12-15)
- View menu item and pane title "Modification Localization Map"; dockable form following the
  Targets selection like Library Match; no tree in the pane (isomer-group dropdown later).
- Isomer group derived from the selected peptide, never a Targets node; an isomer is one full
  arrangement of all the peptide's ambiguous mods (the analyzer already merges same-mass-shift
  mods and multiplies groups); columns = all enumerable isomers, falling back to document
  isomers with a note above ~30 columns.
- Precursor charge and label type from the selected precursor; results from the replicate
  selected in the main window; heavy LibKey with light-spectrum fallback; one row per ion with
  the best value over fragment charges; precursor ions not shown.
- Custom-painted grid, not ZedGraph. Toolbar state persisted in user settings. Hidden in
  small-molecule mode.

## Task breakdown
- [x] Analyzer: per-isomer form enumeration (`EnumerateIsomers`, per-isomer `Produces` by
      composition: fragment formula + mods in span - declared losses), replacing the blanket
      `HasAmbiguousLoss` so the two S1 gaps below close; unit tests (phospho -98 vs -H2O mirror,
      L < mod stays localizing, L = mod degenerate).
- [x] Library lookup per isomer (LibKey from the isomer's modified sequence + selected charge),
      ranked with the document transition settings; heavy -> light fallback with header note.
- [x] Results lookup: areas of the isomer's matching precursor in the selected replicate,
      normalized per isomer to its largest area for color, threshold and specificity.
- [x] Specificity = exp(-entropy of the shares); isomers without data left out (dashed bar) or
      counted at the row average (toolbar checkbox); combinatorial 1/k fallback (pale bar).
- [x] Pane: DockableForm, View menu, toolbar (color source x3, ions without data, narrowing
      only, loss ions, count isomers without data, best rank/intensity threshold, sort), header
      with RT/iRT and not-in-document / no-spectrum notes, legend, tooltips, column click selects
      the peptide, resources for every string.
- [x] Tests: unit tests (analyzer composition + enumeration, map model) and a functional test on
      a library built in the test; [ ] CodeInspection gate before push.

## Implementation record (2026-12-15)

### What was built
- `SiteDeterminingIonAnalyzer`: production by composition replaces the blanket `HasAmbiguousLoss`.
  For a span, the isomers are grouped by in-span occupancy vector (count of each mass-shift
  group's sites inside the span; `EnumerateInSpanCounts`, `CountIsomers`); an occupancy produces a
  form when its modification mass minus some total of DECLARED losses (fixed mods in the span plus
  the group's pooled sibling losses, one per instance, up to MaxNeutralLosses;
  `GetDeclaredLossMasses`) equals the form's mass (`IonProduction.declared`), or does so only with
  a generic H2O or NH3 loss on top (`IonProduction.isobaric`, the -98 / water-loss isobar). The
  producing set is the sum of `CountIsomers` over producing occupancies, still analytic, so the
  pick list, tree badges and report column never enumerate isomers. Closes both S1 gaps: L < mod
  (glycation - H2O) localizes like the intact ion; the mirror (declared water loss on the
  unmodified fragment vs the other placement's -98) is caught. `EnumerateIsomers` (lexicographic,
  lazy), `Isomer` (Key, SiteLabels, GetInSpanCounts, GetExplicitMods with the applicable sibling
  entry per site), `CreateIsomer` to adopt another placement's isomer, groups sorted by mass shift
  so keys agree across placements. `TransitionGroup.CalcResidueLosses` split out of
  `CalcPotentialLosses` and shared.
- `Model/Localization/LocalizationMap.cs`: pure model. Columns = enumerated isomers (document
  isomers only above 30, `ColumnsLimited`), each with its document peptide/precursor (same charge
  and label type), library spectrum by LibKey (heavy -> light fallback, `SpectrumIsLight`),
  measurement in the replicate, RT or iRT. Rows = every mass form per cleavage (occupancy x
  declared loss totals), deduplicated by mass, labeled by the representation with the most
  modification mass (`b4+80-98`, never `b4-18`). Cells = production + best rank / intensity /
  area over product charges; ranks are per spectrum over the peaks the declared forms match, an
  isobaric peak ranks where its intensity falls. `GetView(options)` applies the filters
  (narrowing only, loss ions, best rank <= / best intensity >=, ions without data), the sort,
  and the specificity rule (exp(-entropy) of shares; isomers without data left out or row
  average; combinatorial fallback drawn pale; blank when combinatorial and every isomer produces).
- `Controls/Graphs/LocalizationMapControl.cs`: owner-painted, scrolling grid (title, column
  header with site labels / RT / notes, row labels bold when unique, specificity bars dashed or
  pale per rule, cells colored green-yellow-red on the prototype's scale, dashed inner outline for
  isobaric cells, legend with scale), tooltips per cell/row/column, header click selects the
  isomer's peptide. `LocalizationMapForm`: DockableFormEx + IUpdatable, toolbar (color source,
  four toggles, threshold box, sort), options in `Settings.Default.LocalizationMap*`, follows the
  Targets selection and the selected replicate, rebuilds only when document / peptide /
  precursor / replicate identity changes. View menu item "Modification Locali&zation Map"
  (proteomic UI mode), `SkylineWindow.ShowLocalizationMapForm`, layout persistence.
- Strings: `Controls/Graphs/LocalizationMapResources.resx` (+ Designer, generated by
  `ai/.tmp/sessions/20261102-modsite/gen_resources.py` from `strings.txt` there; regenerate rather
  than hand-edit while the branch is open).
- Tests: `Test/SiteDeterminingIonTest.cs` (+ TestLossComposition, TestEnumerateIsomers),
  `Test/LocalizationMapTest.cs` (model on a library-less document),
  `TestFunctional/LocalizationMapFunctionalTest.cs` (two placements, .blib built with `BlibDb`
  from fragment m/z, ranks / intensities / specificity hand-computed, toolbar options, selection
  following, fallback). Form registered in `TestRunnerFormLookup.csv`.

### Decisions made while implementing
- Losses are pooled over a mass-shift group's sibling entries (Phospho (ST) + Phospho (Y) share
  the H3PO4 loss), matching the group-level ambiguity model; exact per-entry losses would need
  real enumeration in the badge paths.
- Generic losses = H2O and NH3 only; the Met CH3SH case is left out (needs residue context).
- Library ranks are computed in the map (strongest matched peak = 1 over the isomer's declared
  forms, filter ion types and product charges <= precursor charge) rather than through
  `SpectrumRanker`, which needs a `TransitionGroupDocNode` per isomer; the numbers agree with the
  document's Library Rank for document precursors in the normal case.
- Peak matching uses the document's library ion match tolerance; with the 0.5 m/z default a peak
  can match a near-isobar of another cleavage (y4+80-98 vs unmodified b5 of SAAAAATAAK, 0.035
  apart), which is the same behavior as the Library Match pane.
- iRT comes from the document's retention time calculator when it is usable, else the measured RT.

### Open items
- [ ] Run the CodeInspection gate and fix findings before push.
- [ ] Try the pane on the IFI16 phospho document (library + results) and compare with the
      prototype's numbers for NDESSSSSIIFAEPTPEK.
- [ ] Rebase onto master after #4391 merges, then open the PR.

## Design record (moved from TODO-20260707_modSiteLocalization.md on 2026-12-15)

### S1 follow-up: the isobar rule is general, the implementation is blanket (2026-12-14)
Dev asked whether -98 is the only loss with an isobaric pair. The rule: a modified fragment
minus loss L is isobaric with the unmodified fragment minus L' exactly when L = mod + L'. Cases:
- L = mod (HPO3 from pY, SO3 from sulfo-Tyr, HexNAc from O-GlcNAc, whole Hex from glycation):
  L' = 0, identical to the plain unmodified fragment. Every isomer produces it.
- L = mod + generic loss: phospho H3PO4 = HPO3 + H2O (the handled case); Oxidation (M)
  CH3SOH (64) = O + CH3SH, so pairs with methanethiol loss (48) from unmodified Met, a real but
  minor loss. Pairs only matter when the generic loss actually occurs / is declared.
- L < mod (glycation Hex -H2O/-2H2O/-3H2O, ADP-ribose adenine/AMP losses, any partial loss):
  no unmodified partner exists; the ion localizes like the intact modified fragment.
Two gaps in `HasAmbiguousLoss`, which discards ANY loss whose PrecursorMod is ambiguous:
1. L < mod ions are wrongly marked non-localizing (harmless for phospho, wrong for glycation /
   ADP-ribosylation).
2. Mirror: an unmodified fragment with a declared water loss (Skyline's "Water Loss (D, E, S, T)")
   is produced at the same m/z by the other isomers as -98, but only losses on the ambiguous
   mod are checked, so y5-H2O reads as localizing. Needs a document with water-loss transitions.
Fix direction: match forms by composition across isomers instead of the blanket rule. For each
isomer enumerate (fragment formula + mods in span - declared losses); an ion's producing set is
every isomer with a form of the same formula (the prototype's `asLoss` per isomer is this model).
Handles all cases above, including the mirror, with no special-casing. Not started; the heat map
pane needs the same per-isomer form enumeration anyway ("produces as declared loss vs isobaric
generic loss"), so do it once in the analyzer.


### Isomer heat map pane - proposed design (2026-12-01, dev chose this over the lattice view)
Dev built a Document Grid pivot (rows = fragment ion, columns = isomer x {Localization
Specificity, Library Rank}) for the HRI peptide and found it useful for planning a quantitative
experiment; the Document Grid cluster heat map is not usable (one color for non-null). Decision:
a dedicated heat map pane, reusing `ClusteredHeatMapItem` (ZedGraph cells: X = column index,
Y = row index, Tag = Color, text axis labels; see `HeatMapGraph.UpdateGraph`) without clustering.
- Rows: product ions of the selected precursor, one row per distinct mass form of a cleavage
  (label "b6", "b6+80"), ordered along the sequence (b ascending, y by cleavage position).
- Columns: the isomers enumerated by the analyzer (needs `EnumerateIsomers` + per-isomer
  `Produces(ion)` on `SiteDeterminingIonAnalyzer`; today it only counts), lexicographic site
  order, the precursor's own isomer highlighted. Works for any number of mods: no sort key needed
  beyond the tuple, and the matrix stays readable when the staircase does not exist.
- Cell: filled iff the isomer produces the ion; color = library intensity from that isomer's
  library spectrum looked up by LibKey (isomers need not be in the document), neutral fill when
  no spectrum. Predicted spectra can fill the same cells later (parked C4).
- Row header: the badge fraction (1 / filled cells); optional sort by it. Tooltip: ion, isomer,
  intensity, rank, isomers sharing the ion.
- Dev decisions 2026-12-07 (mock heatmap_mock.png in ai/.tmp/sessions/20261102-modsite,
  script heatmap_mock.py; rev 2 approved "looks very good"):
  - Left side: an isomer-group tree (protein > isomer group "SEQ [+80] (n)" > isomer
    peptides as modified sequences) listing the groups in the document; selecting an isomer
    drives the matrix, its column keeps the pale tint.
  - Toolbar: Rank / Intensity switch. Intensities are absolute (dev 2026-12-07, after seeing
    the prototype): row normalization is meaningless for a row with one filled cell. Library
    intensity = fraction of the strongest peak in that isomer's spectrum; peak area colored
    against the largest area in the view.
  - Palette: green (best: rank 1 / intensity 1) through yellow to red. Rank mapping is
    non-linear toward the top ranks, t = ln(rank) / ln(maxRank), because rank 1 vs 5 matters
    far more than 15 vs 20. Produced-but-no-peak stays neutral grey, not produced is empty.
  - Column header: isomer site label plus a retention time, since RT separation is part of the
    planning: the library's iRT when it carries one, else the measured RT from the results
    (labelled RT, minutes; the IFI16 isomers elute S4 47.82, S5 47.07, S6 47.08, S7 46.60,
    S8 45.39, T15 46.57, so S5/S6 are the pair RT cannot separate). No RT: line absent.
    Prototype values are invented only on the synthesized groups, never on real data.
  - Toolbar has up to three color sources (dev 2026-12-07): library rank, library
    intensity, and measured peak intensity from the results (peak area of the transition for
    that isomer's precursor). Options
    not available for the selected group are disabled, not hidden.
  - Fallback with no library and no results: the purely combinatorial view, every produced
    cell drawn in one neutral color, so the staircase and the badge bars still show (mock
    heatmap_mock_nolib.png). This is the view for a document built from FASTA only.
  - Interactive prototype (2026-12-07): ai/.tmp/sessions/20261102-modsite/isomer_ion_map.html,
    published at https://claude.ai/artifact/GaSan17p5niHV1nkvjipcN. Adds "All ions" (default
    off: only data-bearing rows), "Narrowing ions only", sort by specificity, hover details,
    library-only isomers marked in the tree. Real ranks for the HRI peptide; its library
    intensities are derived from rank (identical for equal ranks, so not plausible) until real
    values are pulled from the document via the AI Connector or a report with Library Intensity.
  - Dev 2026-12-07 after the prototype: results view stays linear (log parked); green must stay
    rare so the best candidates pop, but a knee at t = 0.3 made the matrix "too red". Final:
    yellow at the midpoint, linear each side, saturated green only in the top 12% of the scale
    (rank 1 / intensity above ~0.88) fading to a light green.
  - Row filter on the row's best value (dev request): "Best rank <= N" in the rank view,
    "Best intensity >= X" (fraction of the scale) in the intensity views, to drop ions with no
    significant library signal in any isomer. Default rank 10 / 0.1. Replaces the plain
    "All ions" switch; "Ions without data" keeps rows with no value in the current source. Real data now in the prototype from
    ProteoData/Phospho/IFI16/IsomerPeaks.csv (ranks, library intensities, one replicate's areas).
  - Missing-isomer rule (dev question, proposed): columns always come from the analyzer. A column
    whose isomer has no library spectrum (library views) or is not in the document (results
    view) draws its produced cells in the combinatorial fill with a note in the header, so the
    staircase still reads; grey stays reserved for "spectrum/measurement exists, ion absent".
    Only when no column has data does the whole view fall back.
  - Loss ions in the heat map (dev 2026-12-07): they resolve nothing by composition (S1: phospho
    loss = unmodified fragment - H2O), but with a library their intensities are informative, since
    water loss from an unmodified fragment is usually minor while phosphate loss is often dominant.
    So: loss ions get rows (label b4+80-98); every isomer gets a cell; isomers producing it as the
    phosphate loss (site in span) draw normally, the others draw with a mark (dashed outline) for
    "isobaric water loss"; color = intensity as usual; bar stays blank (badge/column keep the
    composition rule). The best-value filter drops loss rows nobody produces strongly. In the
    prototype since v10 with the re-exported IsomerPeaks.csv (29 -98 transitions, all on isomers
    with the site in the span); "Loss ions" toolbar switch, default on; loss rows are never
    random-filled. Dev confirmed: badges ignore isobaric losses, the library view does not.
    Data point: y5-98 is the rank 1 peak of the T15 spectrum.
  - Row bar generalized to information (dev 2026-12-14): the combinatorial 1 / producing-isomers
    bar looked out of place in the rank/intensity views. Bar = specificity = exp(-H), H = entropy
    of the ion's shares across isomers = 1 / effective number of isomers carrying the ion, in
    (0, 1]. Shares: library intensity (rank view uses the same spectrum), or peak area as a
    fraction of the isomer's largest area (abundance-invariant); absent peak (grey) = 0; an
    isomer without a spectrum / not in the document is LEFT OUT (dev 2026-12-14: the row-average
    rule capped y7+80-98 of GSSPSSSK at 0.5 from one known peak; the missing spectrum is a caveat,
    not evidence), bar drawn dashed and the tooltip names the isomer; dev then asked for a toolbar
    checkbox "Count isomers without data" (default off) that switches to the row-average rule
    instead; when no isomer with data has the ion the bar falls back to the badge value, drawn
    pale, whichever the setting;
    no data at all = produced ? 1 : 0, which gives exactly the badge 1/k, so the fallback view
    is unchanged (blank when every isomer produces the ion). Bold = one isomer only. Sort by
    specificity uses it; "Narrowing ions only" stays combinatorial. Loss rows get a real bar in
    data views. The report column keeps the combinatorial value. Random presentation fills removed
    altogether (dev 2026-12-14: "too confusing"; y13 read ~0.5 from a filled S5 cell), so the real
    peptide shows only exported values and grey elsewhere. Bar drawn horizontal (48 px) with the
    value printed, since a 16 px vertical bar could not tell 1/4 from 1/6 (dev read b3 as still 1/6;
    it is 0.25: four isomers carry it at similar intensity). Prototype v16. Real data:
    y13 badge 1/2 but specificity 1.00 (S5 has no library peak), b3 badge 1/6 but 0.25
    (two isomers lack it), y5+80-98 1.00. Caveat: the dashed isobaric cells have no exported
    intensity, so loss rows read more specific than they are; the real pane must read the full
    library spectrum at that m/z.
  - Results view colors per isomer (dev 2026-12-14 question: why against the view maximum when
    the library view is per spectrum?): no reason beyond raw areas from the export. Now color and
    the best-intensity threshold use area / the isomer's largest area, cancelling isomer abundance
    in the sample (S8 no longer reads all red next to S4); the cell still prints the area and the
    tooltip adds the percentage. Prototype v17.
  - Precursors (dev question 2026-12-15, proposed): an isomer is a modified sequence, so charge,
    label type and fragment charge are data under a column, never new columns. The pane follows the
    selected precursor (Library Match idiom): each isomer column uses its precursor of the same
    charge and label type for the LibKey spectrum and the peak areas; an isomer lacking one gets
    the not-in-document treatment (combinatorial fill, header "no 3+ precursor", bar per the
    count-unknown rule). Heavy precursors: look up the heavy LibKey, fall back to the light
    spectrum with a header note (same fragmentation), areas from the heavy. Fragment charge:
    one row per ion (same producing set), cell = best over fragment charges (best rank / largest
    intensity), tooltip lists each; optional per-charge row expansion later. Precursor ions stay
    out of the rows (every isomer produces them). Adducts: small-molecule mode only, pane hidden.
  - Decided for implementation (dev 2026-12-15): dockable pane from the View menu, item and
    title "Modification Localization Map"; follows the Targets selection (no tree in the pane;
    an isomer-group dropdown is a nice-to-have for later); isomer group derived from the selected
    peptide, never a Targets node; columns = all enumerable isomers, falling back to document
    isomers with a note above ~30 columns; results = the replicate selected in the main window;
    precursor charge / label type from the selected precursor (see above); custom-painted grid,
    not ZedGraph. Ambiguous mods: NOT one group at a time. The analyzer already treats a
    peptide's ambiguous mods together (S2 merges same-mass-shift mods such as Phospho (ST) +
    Phospho (Y); IsomerCount and GetProducingSetSize are the product over the remaining
    mass-shift groups; LocalizationGroupKey lists them all), so an isomer is one full arrangement
    and the columns are that product. Column header: one line per mass-shift group ("S4" /
    "K10"), row labels carry the total mass shift in the span (b6+80, b6+160, b6+122).
- Note from the pivot: an N/A cell there means "not in the document for that isomer", not "not
  produced" (b3 is produced by all six isomers but N/A in two columns), so the pane must take
  production from the analyzer and only the color from the library.
