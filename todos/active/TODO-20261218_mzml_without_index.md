# pwiz: read an mzML without an index lazily, on several threads

## Branch Information
- **Branch**: `Skyline/work/20261218_mzml_without_index`
- **Base**: `master`
- **Created**: 2026-12-18
- **Status**: In Progress
- **PR**: (none yet)
- **Module**: `pwiz`

## Goal

pwiz-sharp's `MzmlReaderAdapter` read an mzML with no `<indexList>` (or a malformed footer) with
`new MzmlReader().Read(stream)`: every spectrum, peaks included, parsed into a
`SpectrumListSimple` at open and held until close. Measured with SkylineCmd importing the DIA-QE
tutorial's `collinsb_X1803_171-A.mzML` (979 MB) into a DIA document: 325 MB peak with the index,
1,694 MB with the index stripped. The parse-ahead threads added to `SpectrumList_Mzml` never ran for
such a file. (cpp's `Index_mzML` builds offsets with a SAX pass over the whole file instead; that is
deliberate and was left alone.)

Nick's direction: no scan of the whole file before spectra are served, and the multithreading must
work without an index - read `XElement`s with `XNode.ReadFrom` and hand them to worker threads,
rather than cutting byte slices (a slice cannot carry a namespace prefix declared on an ancestor, or
an entity). Chromatograms are out of scope for now.

## Design

`SpectrumList_MzmlUnindexed` (pwiz/data/msdata/Mzml):

- Count from `<spectrumList count>`; `MzmlReader.LazySpectrumCount` is now `int?` (null when
  missing), and the adapter falls back to the eager read without a count or without a list.
- `ElementReader`: one forward `XmlReader` among the list's children, `NextIndex`, records ids as it
  reaches each spectrum; `MoveTo` skips forward, `TryRead` returns an `XElement`.
- `ParseAhead`: the `SpectrumList_Mzml` scheme - a worker takes the read lock, reads the next 16
  elements, releases it, parses them via `XElement.CreateReader()` + `MzmlReader.ReadOneSpectrum`;
  bounded by spectra (2 x threads x 16) and base64 chars (32M). Workers take over the caller's
  reader when it is at the walk, and hand back the reader and unread windows when stopped.
- Metadata reads (Skyline asks for metadata, then peaks, per spectrum) and ids are served from the
  workers' elements (`TryPeek`), so a forward walk reads the file once.
- A ring of recent elements (sized to what the workers may hold) serves short look-backs and a
  resumed walk; anything further back reopens the file from the top.

Measured prototype (scratch, not committed): `XNode.ReadFrom` over the 979 MB file 1.23 s;
`XmlReader.Skip` plus line-tracking byte offsets 2.02 s (exact against the index for 3 files);
plain byte search 0.22 s.

## Tasks

- [x] `SpectrumList_MzmlUnindexed`, adapter routing, `LazySpectrumCount` nullable
- [x] Tests: `MzmlUnindexedReadTests` (7, at 1 and 8 threads): forward walk and metadata-then-peaks
      walk each read the file once; backward/random/Find; comments holding fake `<spectrum>` tags;
      every element under an `mz:` prefix; count larger than the list; corrupt payload;
      dispose mid-walk. Shared fixture helpers moved from `MzmlWindowReadTests` to `MzmlFixture`
- [x] All 133 MsData.Tests pass
- [x] SkylineCmd (Debug) on the 979 MB file: unindexed 443 MB peak / ~5 s / 16.5 s CPU vs indexed
      322 MB / ~4 s / 13.4 s; Transition Results reports identical (712 rows)
- [ ] Chromatograms: an unindexed file now has an empty chromatogram list (the eager read had its
      TIC). Skyline reads TIC/BPC at open (`ChromCacheBuilder` HasChromatogramData,
      `ChromDataProvider` TIC/BPC ids). Idea discussed: search back from the end of the file for
      `<chromatogramList`, verify by parsing through `</run>`
- [ ] Full pwiz-sharp solution build and the analysis test project
- [ ] /code-review medium before the PR

## Progress Log

### 2026-12-18
- Confirmed the eager fallback and measured it in Skyline; prototyped offset discovery and
  `XNode.ReadFrom`; implemented and tested the list as above.
- A reverse walk without an index is correct but reopens the file per spectrum outside the recent
  ring - acceptable since nothing seeks without offsets; Skyline's import walks forward.
