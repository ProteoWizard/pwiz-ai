# Match library modifications as objects, not bracket text

**Status**: Active since 2026-12-16 (AEROWORK, Matt). Design agreed with Nick; implementation starting.
**Branch**: `Skyline/work/20261216_library_modification_objects`, checkout `C:\dev\pwiz-retire`
**Module**: `skyline`
**Related**: `Skyline/work/20261214_blib_unimod_ids` (commit `ac736378bd`, stacked on PR #5075) added the
`Modifications.UnimodId` column this work consumes. The deferred long-form-name parsing is parked at
`scratchpad/namework/long-form-mod-names.patch` and should be **subsumed by this work, not re-applied**.

## Why

A modification in a `.blib` is richer than the string we match on. Combining the `peptideModSeq` bracket
with the `Modifications` row for that position potentially gives a name, a mass, and a Unimod id.
`LibKeyIndex` and `AbstractModificationMatcher` both reduce that to bracket text, so everything but the
mass is thrown away.

Nick, 2026-12-16:

> I think we should make it so LibKeyIndex and AbstractModificationMatcher are operating on objects that
> are more complicated than what you can easily represent in a string. In a library, when you combine
> what's in the peptideModSeq column with what's in the Modifications table, you potentially know the
> name, mass, and/or unimod id of each of those modifications. Then, when we are trying to match those to
> what are in the Skyline document, the name in the library might be different from what Skyline thinks
> the name should be, and the mass might only match to some number of decimal places.

Two concrete defects this fixes:

- **Glycan isomers.** Isomeric glycans share a composition, so they share a mass *and* a Unimod id. Only a
  name separates them. A library can spell the name in `peptideModSeq`, but a document precursor's key is
  built from a formatted modified sequence and `SequenceModFormatType` has no long-form-name option, so
  `LibKeyIndex.ModificationsMatch` compares `Man5` against `+1216.4228` and fails. The modification lands
  on the peptide and the library then cannot serve it - no spectrum, no iRT, no peak boundaries.
- **Ids lost on minimize.** `BlibDb.ModsFromModifiedSequence` rebuilds `Modifications` rows by parsing
  brackets, so a minimized library drops every Unimod id and SILAC disambiguation reverts to mTRAQ.

Both are the same asymmetry: the library holds more than a modified-sequence string can express, and every
round trip through such a string loses it.

## The cheap part nobody noticed

The document side already has the data and discards it:

```csharp
public LibKey GetLibKey(SrmSettings settings, PeptideDocNode nodePep)
{
    return new LibKey(settings.GetModifiedSequence(nodePep.Peptide.Target, LabelType, nodePep.ExplicitMods),
        PrecursorAdduct.AdductCharge);
}
```

`nodePep.ExplicitMods` is in hand, and each `ExplicitMod` holds a `StaticMod` with `Name` and `UnimodId`.
We format that to text and re-parse it. So **no new `SequenceModFormatType` is needed** - the work is to
stop round-tripping through text. That makes stage 3 below a simplification rather than an addition.

## Design

A modification value carrying optional `Name`, optional `MassModification` (mass + precision, already
exists), optional `UnimodId`. Library side builds it from `peptideModSeq` plus the `Modifications` row;
document side from `ExplicitMods`.

Matching, most specific first:

| Both sides have | Rule |
|---|---|
| Unimod id | ids decide |
| name (no ids) | equal names match; **a mismatch falls through**, since library and Skyline names legitimately differ |
| otherwise | mass at the lesser precision, exactly as `MassModification.Matches` does today |

**This relation is not transitive.** A has an id only, B a mass only, C a different id with the same mass:
A~B and B~C but not A~C. It is a candidate-verification predicate and must never be a dictionary key or a
hash input. Any design that makes these objects `Equals`/`GetHashCode` participants is subtly wrong.

### RESOLVED 2026-12-18 - rank candidates, do not answer yes or no

`/code-review xhigh` on stage 1 found that a Unimod id names a **composition, not a structure** (196
unimod.obo records are glycan compositions, so Man5 and a hybrid isomer both carry `Hex(5)HexNAc(2)`).
Consulting ids first therefore merged the very isomers this work exists to separate, while letting a name
conflict override an agreeing id would have broken a library and Skyline merely spelling one modification
differently. Both options were wrong because the question was posed as a pairwise boolean.

Nick's answer reshapes it. Rank every candidate Skyline knows, take the highest, break ties with the
existing residue-specificity and mass rules:

| Rank | Mass | Name | Unimod id |
|---|---|---|---|
| 1 `NameAndId` | agrees | agrees | agrees |
| 2 `Id` | agrees | differs | agrees |
| 3 `Name` | agrees | agrees | cannot be compared |
| 4 `Mass` | agrees | differs | cannot be compared |

A mass that disagrees is no match, and so are two ids that disagree - which is why neither appears as a
row. A name that disagrees only lowers the rank. The contested case dissolves: the isomer sharing an id
is rank 2, still a match, simply beaten by the candidate at rank 1 whose name also agrees; and
`Phospho` against `Phospho (ST)` matches at rank 2 when nothing better exists.

Implemented in stage 1 as `ModificationMatchQuality` and `KeyModification.Match` returning a nullable
rank. `LibKeyIndex` asks only whether the rank is non-null, since it returns a candidate set; the
ranking is for `AbstractModificationMatcher` to choose among them in stage 3.

**Lookup speed is largely already solved.** `LibKeyIndex` buckets by unmodified sequence, binary-searches
on modification positions (`CompareModIndexes`), then compares values over a handful of candidates. Only
that last comparison changes. The risk is memory, not time: the index interns strings and reuses
`ImmutableList` position lists in `PeptideEntry.NewInstance`, and richer objects need equivalent
deduplication or a million-spectrum library will regress.

## Plan - one PR, four commits

Deliberately **not** four PRs. Stages 1 and 2 are behaviour-neutral and cannot be judged on their own: the
abstraction's shape is only validated by its second consumer, which is stage 3. Shipping 1-2 alone also
leaves the library holding data nothing reads - the exact failure already hit on the `UnimodId` branch,
where `BlibFilter` silently dropped the new column and no test caught it because nothing consumed it end
to end. The team squash-merges, so staging costs nothing as commits.

1. Introduce the value type; build it by parsing brackets as now; reimplement `ModificationsMatch` over
   it. Behaviour-identical, covered by the existing suite.
2. Feed the `Modifications` table (mass + `UnimodId`) into library-side keys. This is what
   `BiblioSpecLite.MakePrecisePeptideLibraryKey` was written for - it exists and **has no callers**.
3. Build document-side keys from `ExplicitMods` instead of formatted text. The only stage with real risk.
4. Name matching and glycan isomers fall out; `BlibDb` carries ids through minimize.

## What this makes obsolete

The `20261214_blib_unimod_ids` work keeps its `.blib` column - that data is what this design wants. But
the Skyline-side mechanism there is scaffolding for not having per-position ids at match time, and this
removes it: `LibraryUnimodIds`, `LibraryNamedMod`'s hidden/visible rank ordering, `NamedModOfLibrary`,
`DefinedEquivalent`, and the `CleanUpMatches` interaction they created. Roughly 150 lines of
`LibKeyModificationMatcher` plus `UniMod.IsHiddenModification`. Known and accepted rework.

## What persists a key off the formatted string - ANSWERED 2026-12-16

Two places, and the first is the one that matters.

**The chromatogram cache.** `ChromatogramCache.TextIdEqual` matches a cached chromatogram group to a
document peptide, and for a proteomic peptide it does:

```csharp
var key1 = new PeptideLibraryKey(nodePep.ModifiedSequence, 0);
var key2 = new PeptideLibraryKey(chromatogramGroupId.Target.Sequence, 0);
return LibKeyIndex.KeysMatch(key1, key2);
```

The `.skyd` stores the formatted modified sequence, rebuilds a key from it on load, and compares through
`KeysMatch` -> `ModificationsMatch`. So this work sits on the path that re-associates results with
peptides when a document is reopened, not only on library lookup. A behaviour change there loses
chromatograms silently.

**Invariant for stage 3**: a key built from a formatted string must keep matching a key built from
`ExplicitMods` for the same peptide. The design satisfies it - both sides carry a mass, names and ids
only ever add matches, and `MassModification.Matches` compares at the lesser precision so an exact
document mass still matches a rounded cached one - but it needs a test, not an assumption.

**Library caches.** `LibraryKey.Write`/`Read` round-trip a peptide key as `proto.ModifiedSequence` for
the NIST, X!Hunter and ChromLib caches. Those formats have no `Modifications` table, so they stay
mass-only and keep matching by the fall-through. No cache version bump needed.

## Open questions

- Is the index comparison hot in any real profile, or is the memory concern the only one?
- What do real glycan libraries actually write in `peptideModSeq`? The whole name path assumes a producer
  that writes names; worth matching what exists rather than inventing a convention. Asked Nick.

## Test plan

- Existing suite green after stage 1 with no golden movement (it is a pure refactor).
- A library with two same-composition glycans resolving to distinct precursors end to end (stage 4).
- A library with no ids and no names matching exactly as today - the regression that matters most.
- Minimize a library with ids and assert they survive.
