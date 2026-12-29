# 21 CFR Part 11 support for the Skyline audit log (LabKey-anchored)

## Branch Information
- **Branch**: Skyline `Skyline/work/20261124_cfr21_part11_audit_log` (pushed); targetedms
  `fb_skyline-21cfr-part11` (from `develop`; pushed only to the nickshulman/targetedms fork)
- **Module**: `skyline`
- **Base**: `master` (pwiz), `develop` (targetedms)
- **Created**: 2026-11-24
- **Status**: In Progress (do not push the targetedms branch to LabKey/targetedms yet, by Nick's choice)
- **Draft pull requests on Nick's forks**, for working on the descriptions and screenshots:
  [nickshulman/pwiz#10](https://github.com/nickshulman/pwiz/pull/10) and
  [nickshulman/targetedms#1](https://github.com/nickshulman/targetedms/pull/1). The descriptions are high-level
  overviews of how things will work. Pictures are in nickshulman/pr-assets under `pwiz/` and `targetedms/`
- **Related**: [TODO-20261116_language_independent_audit_logs.md](TODO-20261116_language_independent_audit_logs.md)
  - this branch builds on its `Skyline/work/20261226_audit_log_english_templates` (format 26.12),
  which will probably land first. See "Built on the English text format" below
- **GitHub Issue**: (pending)
- **PR**: [#5207](https://github.com/ProteoWizard/pwiz/pull/5207) (draft, opened 2026-12-29, with the same description
  as nickshulman/pwiz#10)

## Goal

Make the Skyline audit log hold up to a Part 11 review: audit-trail records
that cannot be silently changed or removed, attributed to authenticated users
with trusted timestamps, plus electronic signatures. Software cannot itself be
"Part 11 compliant" - the claim is that Skyline + Panorama/LabKey *support*
compliance inside a customer's validated system.

Decisions made (2026-11-24):
- **Offline**: queue anchors locally and flush when the server is reachable;
  the document shows as "not yet anchored" until then. Saving is not blocked.
- **Servers**: panoramaweb.org *and* on-prem LabKey (everything lives in the
  targetedms module, which on-prem installs already run).
- **Scope v1**: anchoring + verification + electronic signatures.

## Built on the English text format (2026-12-27)

Overrides anything older below about format 26.12 and about keeping SHA-1 entry hashes.

- Skyline `64af32e271` (local) merged `Skyline/work/20261226_audit_log_english_templates`. Messages are
  stored as English text with arguments in place (`<text>`), numbers in full precision.
- **Our format is 26.13, and it adds the Panorama folder link and the files used by changes** (see below) (`<audit_log_settings>`,
  `DocumentFormat.AUDIT_LOG_SETTINGS`). SHA-256 moved to the English text branch as part of 26.12
  (`968d9631dd`), merged here in `467b295230`. The link is not in 26.12 because a Skyline that reads 26.12
  without this work would drop it on the next save, and recording would stop without a trace; as 26.13,
  that Skyline refuses to open the document.
- **Saving in 26.12 or later hashes every entry with SHA-256**, older ones too (Nick, 2026-12-27). The hashes
  of older entries change anyway, since 26.12 hashes `<text>` instead of `en_expanded`. After that, saving
  again changes no hash.
- Consequence: the hashes do not match those of versions of the document uploaded to Panorama in a format
  before 26.12. targetedms now accepts such a document if its first entry has the same time, user and
  Skyline version, and stores the log as a second branch, so each version shows its whole history.
- Saving in a format before 26.12 hashes everything with SHA-1; before 26.13 it drops the Panorama link.
  Message types which an older version lacks are written as English text, which should let released versions
  open the copy. Not tested in a released version.
- `MessageType` is closed to new values: it lists the messages of released versions. The started/stopped
  recording messages are strings in `AuditLogMessages.resx`, given by name.
- `AuditLogFormatVersion` says what each audit log format supports. 26.13 adds `<file>` to entries.
- Sharing to Panorama uses the `audit_log_version` the server reports, or 26.1 if it reports none, so 26.12
  can ship before the Panorama release. Until the server reports 26.12, an upload of a recorded document is
  a 26.1 copy, whose hashes do not match the states recorded in the folder.
- UI text is in `AuditLogStrings.resx`; `AuditLogMessages.resx` holds only message templates.
- `Skyline_26.12.xsd` was added here as a copy of the other branch's `Skyline_Current.xsd`; expect a small
  conflict if it is also added on master.
- 16 audit log, document format, sharing, Panorama recording and CodeInspection tests pass in English. Of
  the tutorials only `TestAuditLogTutorial` was run, and no other languages.

Done on Panorama (`fb_skyline-21cfr-part11`, local, not pushed):
- [x] `Skyl_26.12.xsd` is used for format 26.12 and later. `<text>` is read in messages and `extra_info`, hashed as
      it is, and stored in the database as readable English (`AuditLogMessageText`). Column captions and spectrum
      filters show their invariant text.
- [x] `audit_log_version` 26.12 is reported with `SKYD_version`, so Skyline uploads the new format.
- [x] The hash algorithm is chosen by format version (26.12 and later SHA-256).
- [x] New samples written by Skyline's code replace the mixed chain sample.
- [x] Fixed hash bugs that also affect released versions: small molecule and mixed mode left out, reasons in the
      wrong order or ignored, time zones such as +5:45 rounded, line endings guessed.
- `AuditLogMessage.MessageType` can now be null (script 26.012-26.013).
- 48 tests pass on a dev server: audit log import and parsing, anchors and signatures, container scoping. Not
  tested: uploading a 26.12 or 26.13 document from Skyline.

- [x] Line endings: XML readers turn CR LF into LF, which changed the hash of the text. Since `b4b893b959` in
      `Skyline/work/20261226_audit_log_english_templates` (merged here 2026-12-28), text in 26.12 and later is saved and
      hashed with LF only. targetedms needs no change: `CarriageReturnInputStream` is still there for older files.
      Logs with line breaks which earlier test builds saved in 26.12 or 26.13 may now show as modified.

## Complete audit log: files used by changes (decided by Nick, 2026-12-27)

The hashes show that nobody altered the log, but not that the log says everything. The first step is to
keep the files that changes read.

- **On for every document with audit logging**, not only those recorded on Panorama.
- Skyline copies the file when it is used and reads the copy. The entry (`<file>` in the `.skyl`: original
  path, stored name, size, SHA-256) is covered by the entry's hash. Copies are in an `AuditLogFiles` folder
  beside the document, written only when the document is saved. Formats before 26.13 leave files out.
- **The folder name does not depend on the document** (decided by Nick, 2026-12-28), so renaming a document does
  not lose its files, and documents in the same directory share copies. File > Share includes only the files
  that the document's own log refers to. Skyline never deletes from the folder, because another document may
  need the file. A copy is used only if its SHA-256 matches; otherwise the file is left alone and the right
  contents, if Skyline still has them, are saved under a name with the full hash.
- **The settings are in a new "Audit Log" tab of Document Settings** (decided by Nick, 2026-12-27), not on the
  toolbar of the Audit Log window. From the top: "Enable audit logging", which enables the rest; a "Panorama"
  group with "Verify audit log with Panorama", the folder and "Browse...", and the signature status; an
  "Imported files" group with "Remember file contents" and a maximum file size. The text does not say that files
  are copied; a tooltip explains that Panorama is a witness and gets only a fingerprint. Changes take effect on
  OK. Without a server, Browse offers Register / Continue like Upload to Panorama (shared code,
  `EnsurePanoramaServerWithAccount`). Possible later: a menu item that opens the tab.
- **The settings are in the document, in an `AuditLogSettings` class** (decided by Nick, 2026-12-28), not directly
  on `DataSettings`. `DataSettings.AuditLogging` is whether `AuditLogSettings` is not null, so turning audit
  logging off forgets them. In the `.sky` file they are `<audit_log_settings panorama_uri remember_files
  max_file_mb hash_results_files/>` in `<data_settings>` (100 MB by default, -1 for no limit), left out when all are defaults; the
  `audit_logging` attribute stays for older versions. This replaces the `audit_log_*` attributes and
  `DataSettings.AuditLogPanoramaUri` named in older notes below.
- **Changing the settings is logged.** A file whose contents are not kept is still recorded with its path, size
  and hash but no `stored_name`. A document recorded on Panorama keeps its audit log settings when saved
  settings are chosen.
- **MS data files are opt-in.** To be complete, the log needs the file given to File > Import > Results,
  but raw files can be too large to always copy. An option would copy the `.raw` file or `.d` folder at import.
  The size limit should not apply to it (proposed). A separate check box controls hashing (see "Results files" below).
- Spectral libraries, iRT and other databases: hash only (proposed); Share already includes current ones.

Done: `AuditLogFile`, format 26.13 (`Skyl_26.13.xsd`), saving, Save As, sharing, and these commands in the UI and the
command line: Associate Proteins, Import Peak Boundaries, and transition list and assay library import. An iRT
standards list chosen while importing is a second file in the same entry (the example for the pull request:
`OpenSWATH_SM4_NoError.csv` and `OpenSWATH_SM4_iRT.csv` in `AssayLibraryImportTest.zip`). The command line now
logs these too. Tests: `TestAuditLogFiles`, `TestAssayLibraryImport`, `ConsoleAssayLibraryImportTest`.

`TestAssayLibraryImport` fails on this branch without the file support too: its recorded log expects a blank line
after pasted text, and there is none now. From reading the code, the cause is how the merged
`Skyline/work/20261226_audit_log_english_templates` writes pasted text (`AuditLogTextUtil.DelimitedText`), so the
recorded log should be fixed there. Not run there.

To do:
- [x] **targetedms** reads `<file>` and reports `audit_log_version` 26.13 (2026-12-28, see "Panorama pages" below).
  Skyline shares with a server that does not report it in an older format, without the files.
- Other commands that read files: FASTA import, annotations, Import > Document, the peptide search wizard;
  an existing iRT database (`.irtdb`) chosen while importing; and text sent by external tools.
- **Results files.** Importing results adds two entries, because a document can be saved and closed in between:
  "Imported results from..." when the user asks, and "Finished importing results from..." when the document gets the
  results (`ChromatogramManager`, `finished_importing_result(s)`). Both have a `<file>` with path and size. There can
  be several finish entries for one import, since files are added as they finish.
  - "Hash results files" (off by default, `hash_results_files`) adds the SHA-256 to the finish entry only.
    `RawFilePrefetcher` passes what it reads to `ResultsFileHasher`, and then does not skip ahead; when the import
    is done with the file, `ChromCacheBuilder` hashes the rest. That can be the whole file: SRM, files with many
    samples, formats and network shares that have no prefetch, and small files in a directory.
  - Imported in an earlier session or another process: hashed when the document gets the results, if the
    modified time is still the same; otherwise the entry has no hash.
  - Rescoring adds no finish entry. With `--import-no-join` the import itself logs it, not the later joining (not tested).
  - Opening a finished document must add no finish entry either. Skyline did not read back the `modified_time` in the
    `.sky` file, so every reopened file looked new; it is now kept in `ChromFileInfo.SavedFileWriteTime`, and
    `HasBeenImported` decides. Remote files have a modified time from the start, so they go by import time.
  - A document saved during an import that finished afterwards used to connect to the `.skyd` without getting the
    new peaks. Fixed (`HasUnloggedResults`) only for documents with audit logging; consider it for all.
  - A directory's hash is the hash of `sha256sum`-style lines for every file in it, so a vendor library that
    writes a file into a `.d` folder changes it. The entry also lists each file (decided by Nick, 2026-12-28, see
    "Files in results folders" below). MSConvert uses SHA-1 and hashes only `analysis.tdf`/`.tdf_bin` (or `.baf`,
    `.tsf`) for Bruker.
  - Remote files (UNIFI etc.) have no `<file>`. Keeping the contents is still a later opt-in.
  - Tests do not write finish entries to the recorded logs, since their number depends on timing.
- **Details form.** `AuditLogExtraInfoForm` (magnifying glass in the Audit Log grid) lists the entry's files with
  size, SHA-256 and whether the contents are remembered, and "Show in Explorer" opens the remembered file or
  else the original. The form does not check whether an original has changed. A folder is one row which expands to its
  files. There is a splitter between the text and the files, and a part with nothing in it is hidden (`820f80bcce`).
- The log message for an assay library does not name the iRT standards file; only the entry's `<file>` does.
- No command line argument for the size limit yet, and no Japanese or Chinese text for the new tab.
- Tell the user when a stored file is missing or changed (Skyline skips it when saving and sharing, without a message).
- List the files when sharing, since they may be confidential.
- Copies are never deleted: one stays after its entry is undone and saved, or audit logging is turned off.

Changes that are not logged, or not fully (found by reading the code):
- Command line: FASTA and peptide list import, adding a library, and removing results add
  no entry (`TODO(nicksh): Audit logging` in `CommandLine.cs`), and the new `.sky` hash hides that.
- `SkylineWindow.ModifyDocument` accepts a change without an entry; only functional tests fail
  (`AssumeNonNullModificationAuditLogging`). Proposed: add an entry from a general comparison of the documents.
- No detail for each peak: reintegration, removing peaks in the grid, applying a peak to many targets.
  Picked peaks and grid edits record the new value but not the old one. A table written by Skyline could be
  stored as another file.

## Panorama pages (2026-12-28, targetedms `4166ab4c`, `b9553ad3`)

- Format 26.13 is imported: `<file>` is in the entry hash and stored in `AuditLogEntryFile` (script 26.013-26.014).
- Pages: "Recorded States and Signatures" (every save, what changed, signatures, and whether the document changed
  after it was signed); one recorded state, with its files and fingerprints; and the signing page, which lists the
  changes since the last signature. "Detailed Info" in the audit log lists the files.
- What the entries say comes only from versions uploaded to the same folder. Without one, the pages say so.
- Tried end to end with Skyline and a browser: save, upload, sign, change, save, upload, sign again. That found
  bugs which the tests had missed, all fixed:
  - Signing never worked from a browser: the confirmation form posted to its own address, so each value came twice.
  - Skyline refused a Panorama folder with a space in its name (`99c72708b1`).
  - "Detailed Info" failed for all but the last entry of a version. This is in LabKey's `develop` since #1233,
    so the fix is a commit of its own and could go to LabKey separately.
- 53 server tests pass in the seven audit log and folder scoping test classes.

Known problems, not fixed:
- The Skyline Audit Log grid and its "Detailed Info" show the wrong time unless the server's time zone is UTC, because the
  table holds local time as if it were UTC. Older than this work. The new pages show the right time.
- If an administrator turns off re-authentication for a sign-in method, LabKey accepts signatures from those users
  without it. A Part 11 folder should probably refuse. Signing with single sign-on has not been tried.
- An AI Connector command with `--save` can log "Ran command:" with nothing after it (`JsonToolServer`, the
  save before the command ends passes an empty string). The command line and the connector now keep the saved
  document, so that saving does not add another entry; not checked whether the empty text can still happen.
- There are no Selenium tests of the new pages.

## Recording fixes, opening and saving, files in folders (2026-12-28)

Skyline `5febb4ff9f`, `74ccf11e65`, `820f80bcce`, `36d0bd9bb9`, `415bfb84ba`, `91542893cc`; targetedms `688b07d7`,
`8555607d`. All pushed (targetedms only to the fork).

**Fixes after a code review** (`5febb4ff9f`):
- **The hash of a `<file>` changed**, still in format 26.13: each attribute's name and value, with a null character after
  each one, in UTF-8. Before, text could move from one attribute to another without changing the hash. Documents
  saved in 26.13 before this whose log lists files no longer open.
- **Undo keeps the document's identity**: its GUID and its Panorama folder. Only Document Settings can remove the
  folder. A recorded document that was changed outside of Skyline, or lost its audit log, also keeps its GUID, so the
  folder can show that it was changed.
- **`AuditLogSaveQueue`** sends saves to Panorama in the background, one at a time and in order. Skyline waits for it on
  exit; if the user cancels, the next save sends what is missing.
- Remote (UNIFI etc.) results imported before Skyline kept import times are no longer taken for new ones.

**"Opened document" and "Saved document" entries** (decided by Nick, 2026-12-28), in every document with audit logging,
with the full path. Nothing hides them: reading and writing the XML can change a document, so users should see it.
- Opening does not mark the document as changed. The entry is added at the next save, in the order in which it happened.
- Undo and redo do not remove them (`AuditLogList.KeepOpenAndSaveEntries`).
- **The change is opening the document, not saving it** (decided by Nick, 2026-12-28), because reading the XML can change
  things without the user meaning to. A signed document that is opened and saved shows as changed since it was signed.
  Saving again what was just saved adds no entry, so Panorama sees a repeat of the last save and the document still
  shows as signed. The command line adds an entry for every save.
- **Fixes after a second code review** (`91542893cc`):
  - Redoing "Clear audit log" brought back the cleared open and save entries in the wrong order, and the saved log was
    then rejected as corrupted. Undo and redo now keep only those from after the log was cleared or turned on.
  - Saving again adds an entry if a background loader (such as protein metadata) changed the document since the last
    save, even though the document is not marked as changed.
  - A background change during a save made the document show as changed since it was signed. No test for this one.
  - Remaining gap: open, clear the log, save, undo and redo the clearing. The "Opened document" entry of that session is
    lost; "Saved document" stays.
- `IDocumentOperations.SaveDocument` returns the saved document, for the command line and the AI Connector.
- Recorded tutorial and test logs leave these entries out, since paths differ between computers.

**Files in results folders** (decided by Nick, 2026-12-28), with "Hash results files": `<file>` has a `<contained_file
name size sha256/>` for each file in a `.d` or `.raw` folder, so that a person can see whether a difference is only a
`desktop.ini` or `Thumbs.db`. No file is left out. It costs no more reading. The names, sizes and hashes are covered by the
entry's hash; `name` and not `path`, so that the hash also shows which files are in a folder.
- targetedms stores them in `AuditLogEntryFile` with `FolderFileId` (script 26.014-26.015). The pages list them in a section
  that opens. Not looked at in a browser yet.
- Tried with a Waters folder of 100 files (about 12 KB in the log; the test sample `WatersFolder_26.13.zip`) and a Bruker
  `.d`. After adding a `Thumbs.db`, it was the only difference between two imports.
- Waters lock mass correction can be saved in the `.raw` folder as `lmgt.inf`, so an import might change the folder's
  hash. From reading the code; not tried with data that needs lock mass correction.

**Merged the newer commits of `Skyline/work/20261226_audit_log_english_templates`** (`415bfb84ba`, up to `aa4ae12b91`):
audit log text is `ILocalizableText` instead of strings with tokens. `LogValue` is gone, so `AuditLogSettings` tracks
`MaxFileSize`, which is text, in place of `MaxFileMegabytes`.

Tests: of 319 related Skyline tests on the merge, two fail, the same as before it. After the second review fixes, only
the 32 audit log and save tests were run again; they pass.
- `TestAssayLibraryImport` (see above).
- `ConsoleRefineResultsTest`: the log had "0.71286741374258744" and the test expects "0.7128674137425874". Not a
  problem on master: master parses the number again before showing it, and the language independence work shows the
  digits as they were written. Fixed by removing `RoundTripFormat` (next).

**Removed `RoundTripFormat`** (decided by Nick, 2026-12-28; `e9fc237c9a`, and on master in #5206). It imitated the "R"
format of .NET Framework, and could write a number that is read back as a different one. The audit log now uses the
default format of .NET, the fewest digits that are read back exactly. No audit logs needed to be recorded again; one
number in `ReplicatePivotGridTest.zip` changed.

**Merged master** (`5602788431`, 2026-12-29, up to #5206). 146 report, grid, audit log and AI Connector tests pass,
including `ConsoleRefineResultsTest`. Before the merge, about 320 related tests passed except `TestAssayLibraryImport`.
The whole Skyline suite has not been run.

To do:
- [ ] Fix the recorded log of `TestAssayLibraryImport` on the English templates branch.
- [ ] Code review of targetedms `8555607d` (files in folders); the second review covered only Skyline.
- [ ] Not tested: old UNIFI documents, waiting for saves on a real exit, uploading a document with the new hashes from
  Skyline to a server.

## What exists today

Skyline (`pwiz_tools/Skyline/Model/AuditLog/AuditLogEntry.cs`):
- Per-entry SHA-1 over entry content + parent hash (`GetAuditLogHash`, :1530),
  root hash over all entries, and a hash of the `.sky` stream in the `.skyl`
  (`AuditLogList.WriteToXmlWriter`).
- `VerifyHashValues` throws on an edited entry.
- `SrmDocument.ReadAuditLog` (`SrmDocument.cs:2227`): `.sky` hash mismatch
  -> prompt for a reason (`SkylineFiles.AskForLogEntry`) or append an
  "undocumented change" entry, then continue.
- User = `WindowsIdentity.GetCurrent().Name`; timestamps from the local clock.
- Audit logging can be turned off (`DataSettings.AuditLogging`).
- Panorama access: `Shared/PanoramaClient/PanoramaClient.cs`
  (`WebPanoramaClient`), servers in `Util/PanoramaPublishUtil.cs` (`Server`).

targetedms (`labkeyEnlistment/server/modules/targetedms/.../parser/skyaudit`):
- On full document upload, `SkylineAuditLogParser` stores entries by
  document GUID with entry hash + parent hash as a tree (`AuditLogTree`), so
  versions of one document share history.
- `SkylineAuditLogSecurityManager.INTEGRITY_LEVEL { ANY, HASH, RSA }` is a
  per-folder setting; `RSA` is declared but nothing implements it.

## Gaps against Part 11

| Gap | Part 11 | Fix |
|-----|---------|-----|
| Anyone can recompute the hash chain (open algorithm, no secret) | 11.10(a),(e) | Server witness holds the chain head |
| `.skyl` can be deleted / `.sky` edited and accepted as "undocumented" | 11.10(e) | Regulated docs: hard failure, no prompt |
| Logging can be switched off | 11.10(e) | Locked on for regulated docs |
| User is an unauthenticated Windows name | 11.10(d),(g), 11.100 | LabKey-authenticated user on every anchor |
| Local clock | 11.10(e) | Server timestamp on every anchor |
| Only `.sky` hashed; `.skyd`, libraries not covered | 11.10(a),(c) | Hash `.skyd` (+ libraries) in the anchor |
| SHA-1 | (validation) | SHA-256 in a new `DocumentFormat` |
| No e-signatures | 11.50, 11.70, 11.200 | Server-side signing, recorded in the log |

## Design

### Regulated document
A document becomes regulated when it is bound to a LabKey folder that has
the new "Part 11" integrity level (replaces the unused `RSA` level).
The binding (server URL, container path, document GUID) is stored in the
`.skyl`. Once bound:
- audit logging cannot be turned off;
- the "undocumented change" path is a verification failure, not a prompt;
- `DocumentGuid` changes are not allowed except by an explicit, signed
  "branch/copy" action that the server records as a child of the original.

### Anchoring (server is the witness)
On every save of a regulated document Skyline sends one anchor:
`{documentGuid, newEntryHashes[] (ordered), parentHash, rootHash, skyHash,
skydHash, clientUser, clientTime, skylineVersion}`.

The server:
- authenticates the LabKey user (session or API key) and refuses a user
  without permission in the bound folder;
- rejects an anchor whose `parentHash` is not a known node for that GUID
  (any branch is allowed - undo/redo creates branches - but it must attach);
- stores it add-only (no update/delete permission for anyone, including site
  admins via the UI; DB-level grants documented for on-prem validation);
- returns a **receipt** `{anchorId, entryHashes, serverUser, serverTime}`.

The add-only table is the record. Receipts are not signed: Skyline stores
them in the `.skyl` only to show which entries are anchored and who/when the
server recorded; trust comes from checking against the server on open.

**Why no server signing key (decided 2026-11-24):** Part 11 does not require
cryptographic signatures - its e-signatures are ID + password linked to the
record by the system (11.70, 11.200), and a server table with no update or
delete path satisfies the audit-trail requirement. A key would only add
offline verification (reviewers inspect with server access anyway) and weak
protection against a DB admin (the private key would be decrypted with a
master key on the same server). Dropping it removes key storage, rotation,
compromise handling and an `encryptionKey` requirement for on-prem sites.
Leave an optional `signature` field in the receipt format so a server key or
RFC 3161 timestamping can be added later if a validation team asks.

### Offline queue
- When the server cannot be reached, the anchor goes to a pending queue in
  the `.skyl` (and is retried on the next save, open, or a background timer).
- The status bar / audit log grid shows unanchored entries.
- The server records both `clientTime` and its own receipt time, so a late
  flush is visible in the record.
- Known limit, to document for validation: entries changed *before* their
  first flush cannot be detected. Open question: folder policy for maximum
  unanchored age/count before saving is blocked.
- E-signatures need the server and cannot be queued.

### Verification on open
For a regulated document:
1. Verify the local chain (existing `VerifyHashValues`, now SHA-256).
2. If online, ask the server for the anchored heads for this GUID; the local
   chain must contain the latest anchored head and every anchored entry must
   match the server's hashes. A missing head means rollback or a rebuilt
   chain -> hard failure.
3. `.sky` / `.skyd` hashes must match the last entry's anchor (or a pending
   one) - otherwise hard failure.
4. Offline, only step 1 is possible (same as today); show the document as
   "not verified with server" until the next online open.
Failures open the document read-only with the reason, rather than refusing,
so the user can still inspect it (open question - confirm with users).

### Electronic signatures
- New audit log action "Sign" with a meaning (Reviewed / Approved / Authored,
  folder-configurable list).
- Skyline shows a signing dialog: user name + password re-entry (11.200(a):
  both components on the first signing of a session; password on later ones).
  The credentials go to the server, never stored. API keys alone are not
  accepted for signing.
- Server checks credentials, records `{entryHash being signed, user full
  name, meaning, serverTime}` in an add-only table, returns a receipt.
- Skyline adds a signature entry (11.50: printed name, time, meaning) linked
  to the signed entry hash (11.70: signature bound to the record). The audit
  log grid and reports show signatures.
- Any later change to the document is visibly after the signature; the grid
  shows "changed since signed".
- Open question: SSO/LDAP-only on-prem servers have no password LabKey can
  check - may need the LabKey re-authentication flow in an embedded browser.
- **Done (2026-11-25, Skyline `2e5bbe1d5d`, targetedms `897f39ac`)**: signing
  stays on Panorama. The Audit Log tab of Document Settings shows the signatures on the latest
  signed state ("Approved by X on date"), or "Changed since signed: ..." in
  red once the document has any audit log entry after that state (even
  unsaved). Skyline learns signatures on open, on every save (anchorAuditLog
  now returns them) and when Document Settings opens. Opening a document
  that changed since signing shows a message. Signatures are not written into
  the .skyl and there is no grid/report column yet. Known edge: a save's
  answer arriving after a reopen of the same document can show "changed"
  until the next refresh.

### Identity
Record both the Windows user (existing) and the LabKey user (new, from the
server receipt). The LabKey user is the authoritative one for regulated docs.

## Work phases

1. **Skyline format**: SHA-256 entry/root/document hashes behind a new
   `DocumentFormat`; `.skyd` hash; binding + receipts + pending queue in the
   `.skyl`; read old formats unchanged. Unit tests in `AuditLogListTest`.
2. **targetedms** (branch `fb_skyline-21cfr-part11`): add-only anchor and
   signature tables + API (`anchorAuditLog`, `getAuditLogHeads`,
   `signAuditLogEntry`); folder integrity level "Part 11" (replaces the
   unused `RSA` level); make full-upload verification check uploaded history
   against anchors. Server tests.
3. **Skyline anchoring**: client calls via `WebPanoramaClient`; bind dialog;
   save hook (shared by GUI, CLI and MCP save paths - see `DocumentWriter`
   convergence note in the skill); offline queue + retry; verification on
   open; locked logging; read-only open on failure.
4. **E-signatures**: signing dialog (native-dialog testable), signature
   entries, grid/report columns, "changed since signed".
5. **CLI**: `--audit-log-bind`, `--audit-log-sign` (needs a non-interactive
   credential story - open question), verification report command.
6. **Validation package**: requirements traceability to Part 11 sections,
   IQ/OQ scripts, documented limits (offline window, DB admin access on-prem).

## Progress

- 2026-11-24 targetedms (`fb_skyline-21cfr-part11`, uncommitted): upgrade script
  `targetedms-26.009-26.010.sql` adds `AuditLogAnchor` + `AuditLogAnchorEntry`, add-only via
  `targetedms.prevent_anchor_change()` triggers (UPDATE/DELETE/TRUNCATE refused unless the transaction
  ran `SET LOCAL targetedms.allow_anchor_purge = 'true'`). Schema XML, `TargetedMSSchema` constants,
  `TargetedMSManager` getters. `AuditLogAnchorTest` (integration) passes 3/3 on the dev server.
- Side effect to settle: a folder holding anchors cannot be deleted (FK to core.Containers); today
  that surfaces as a raw DB error. Add a clear refusal in `TargetedMSListener` / delete UI.
- Tables committed locally as `7eebea29`; do not push the targetedms branch until the API is in
  (pushing starts LabKey TeamCity on the `fb_` branch).
- 2026-11-24 `anchorAuditLog` API (`dc8b65d7`, local): `AuditLogAnchorManager` enforces the chain
  rules (unbroken entries; first anchor starts the log; later anchors attach to a recorded entry;
  branching from an earlier entry allowed; full repeat = retry returning the original receipt;
  partial overlap refused; one folder per document GUID; per-document advisory lock).
  `clientTime` is a UTC instant; `serverTime` returned as UTC. 13/13 tests pass. JSON binding in
  the action is not covered by a test yet.
- 2026-11-24 (`859b9598`, local): audit integrity level 2 is now "21 CFR Part 11" (the old
  `RSA` level was never implemented and behaved like level 1); only Part 11 folders accept
  anchors. `getAuditLogAnchor.api?documentGUID=` returns the latest anchor (replaces the planned
  `getAuditLogHeads`: since entry hashes chain, the open-time check only needs the latest head and
  file hashes). Saves that add no entries (undo, undo+redo) record an anchor at a recorded entry
  so the next open does not look like a rollback; a retry is a repeat of the latest save (same
  head + file hashes). 20/20 tests pass.
- Known limit: a stale retry arriving after a newer save looks like an undo-save (new anchor at
  the older head). Skyline's queue must send anchors in order and drop confirmed ones.
- 2026-11-24 e-signatures (`8ce39450`, local). Decided: signing happens on Panorama, not in
  Skyline, using LabKey's platform re-authentication (`AuthenticationManager.getAndClearReauthUser`;
  password, SSO or second factor, whichever the user signed in with), so Skyline never handles
  credentials; fixed meanings Authored/Reviewed/Approved. Add-only `AuditLogAnchorSignature`
  (meaning, printed name snapshot, server time, signer; one per signer+meaning+state). Pages:
  `auditLogAnchors.view?documentGUID=` (history + Sign links) -> `signAuditLogAnchor.view`
  (confirm, choose meaning) -> re-auth -> `completeAuditLogSignature.view` (GET shows confirm,
  POST consumes the single-use token and signs; LabKey forbids DB writes on GET).
  `getAuditLogAnchor` also returns signatures. Signing requires InsertPermission. 24/24 tests;
  end-to-end flow (anchor, sign, re-auth, token replay 403, no-token 403) verified on the dev
  server with `ai/.tmp/sessions/20261124-cfr21/sign-e2e.sh`.
- History link done in targetedms (local, after `fa5e00fa`): Document Summary
  (`runSummaryView.jsp`) shows "Recorded States and Signatures" in Part 11 folders when the
  document GUID has anchors. Compiles; not yet seen rendered (the dev server has no uploaded
  Skyline document) - check it on the first real upload. (Folder-delete refusal done
  in targetedms `fa5e00fa`: `AuditLogAnchorManager.checkFolderCanBeDeleted` from
  `TargetedMSListener.containerDeleted`, BadRequestException before anything is deleted.)
- Unlinking keeps the document GUID (decided 2026-11-25), so relinking continues the same record
  and the server records the saves made while unlinked. The gap is only visible in the audit log.
  **Done (2026-11-25, Skyline `086312918c`, targetedms `4046aeb5`)**: binding/unbinding log
  dedicated `started_recording_on_panorama` / `stopped_recording_on_panorama` entries (MessageType,
  so language-independent in the .skyl); each request tags those entries `"recording":
  "started"|"stopped"`; the server stores it in `AuditLogAnchorEntry.RecordingChange` (schema
  26.012) and the Recorded States page notes a state whose new entries include a stop. The tag is
  client-reported, but the entry it marks is hashed, so the .skyl still shows the truth.
  Compatibility: Skyline before `Skyline/work/20261130_audit_log_forward_compat` (merged into
  this branch 2026-11-30, `44df8bbacf`) reads the type with `Enum.Parse` and cannot open a
  document whose .skyl holds these entries, even after Share in an older format - the same as
  every MessageType added before. Versions with that fix keep an unknown type as written and
  show its stored English text. Releases before that fix: we live with it (Nick, 2026-12-07).
  (Copies in older formats should open since the 2026-12-27 merge, see above.)
  **Done (2026-12-07, Skyline `a8dcf4d4d3`)**: a copy in a format older than 26.12 (now 26.13)
  (`DocumentFormat.AUDIT_LOG_PANORAMA`) drops `audit_log_panorama_uri` in
  `SrmSettings.RemoveUnsupportedFeatures`; its audit log was already rehashed with SHA-1.
  Nothing else in the entries needs rewriting for older formats: hashes are checked against the
  stored `en_expanded` text, not text rebuilt from resources, and a missing resx key (e.g.
  PropertyNames `DataSettings_AuditLogPanoramaUri`) only shows its raw `{n:...}` token.
  Both branches stay local (Nick, 2026-11-24).
- 2026-11-24 targetedms `db7da73a`: `anchorAuditLog` takes the whole chain from the start of
  the log (no `parentEntryHash`); records only the suffix the server lacks. 23/23 tests.
- 2026-11-24 Skyline `03cea1fbce` (local): `DataSettings.AuditLogPanoramaUri`
  (`audit_log_panorama_uri`, `[Track]`, format 26.12, now 26.13, in `Skyline_Current.xsd`);
  `Model/AuditLog/AuditLogPanoramaClient.cs` (Record / GetRecordedState; request built from the
  `.skyl` as written; `clientTimeZoneOffset` in minutes) and `AuditLogPanoramaRecorder.cs`
  (server from `Settings.Default.ServerList` by URI authority). Save hooks:
  `SkylineFiles.RecordSaveOnPanorama` (reads `.skyl` on the UI thread, sends via
  `ActionUtil.RunAsync`, failure -> MessageDlg) and `CommandLine.RecordSaveOnPanorama`
  (synchronous, prints result). Verified live against the dev server with a temporary unit test
  (deleted); CodeInspection, TestAuditLog*, TestDocumentFormat* pass. No committed test yet:
  planned as one functional test with a fake client covering bind -> save -> open.
- 2026-11-24 Skyline `5df9d4aa20` (local): open check. `AuditLogPanoramaRecorder.CheckDocument`
  -> `AuditLogRecordStatus` {verified, newer_than_recorded, not_recorded, older_or_changed,
  document_changed}; `SkylineFiles.CheckRecordedAuditLog` runs it in the background after
  `OpenFile` and shows a MessageDlg for older_or_changed, document_changed, or a failed check.
  Entry hashes exist only on entries read from a saved `.skyl` (in-memory entries after a save
  have none), so the check is only meaningful on a freshly opened document.
  `SkylineWindow.AuditLogRecorderFactory` is the test seam. `TestAuditLogPanorama` (functional,
  reuses `AuditLogSavingTest.zip`, fake `IRequestHelper` server) covers record on save, retry,
  verified, unreachable, older copy, changed file; passes -Loop 3 with CodeInspection.
- Skyline `fc6d6f7ecf` (local): binding UI in the Audit Log window. "Record on Panorama..." opens
  `PanoramaDirectoryPicker` over the saved servers (`AuditLogForm.FolderPickerFactory` is the test
  seam), checks the folder via `getAuditLogAnchor` (refused unless Part 11), binds and turns on
  audit logging (new GUID) if off. "Stop Recording on Panorama..." unbinds after confirmation
  (decided 2026-11-25: unlinking allowed, confirmed, logged). Audit logging cannot be turned off
  while bound. `SrmSettings.MakeSavable` drops the link so stored/saved settings never bind new
  documents. Test binds/unbinds through the window; passes -Loop 3.
- Skyline `f63f03b6a0` (local): choosing saved settings, Reset Default Settings and
  `--settings-name` replaced the whole DataSettings, silently dropping a bound document's link
  and GUID. `SrmSettings.KeepAuditLogPanoramaBinding` keeps folder, GUID and audit logging on all
  three paths; `ResetInitialAuditLogEntry` skips bound documents (it would strip a log Panorama
  already holds).
- **Superseded 2026-12-27 (every entry SHA-256; see above).** Skyline `8c1d0bb840` (local): SHA-256. Format 26.12 (`DocumentFormat.SHA256_LOG_HASH`) hashes new
  entries, the root and the document with SHA-256. Saved entries keep their SHA-1 hashes (told
  apart by length, `AuditLogHashAlgorithm.IsSha256`), because Skyline rehashes the whole chain
  on every save and the server holds the old hashes; SHA-1 history already anchored is safe
  (forging it needs a second preimage, not a collision). Once an entry is SHA-256 every later one
  is (no downgrade). Saving to an older format rehashes all with SHA-1. `HashingStream` computes
  both; `FileHashes.Matching` picks the one the `.skyl` used on open. `TestAuditLogHashUpgrade`.
- **To be reworked, see above.** targetedms `21543536` (local): upload verification picks SHA-1/SHA-256 per entry by hash
  length and for the root hash; rejects a SHA-1 entry after a SHA-256 one. Samples
  `MethodEdit_v1_sha256.zip` (real mixed chain written by Skyline 26.12 from
  `MethodEdit_v1_sequential`, user scrubbed to `SKYLINE-TEST\skyline`) and a tampered copy.
  SkylineAuditLogManager 10/10, AuditLogAnchorTest 23/23, parser 2/2.
- **Release coupling**: until a Panorama release has `21543536`, uploading a 26.12 document to a
  folder with audit integrity level >= 1 fails root/entry hash verification (level 0 only warns).
  The server change must ship before (or with) the Skyline release that writes 26.12. **No longer so
  (2026-12-27)**: Skyline shares as 26.1 with a server that does not report `audit_log_version`.
- Skyline `8fa0b267e6` (local): `.skyd` hash. `AuditLogPanoramaRecorder.RecordSave` hashes the
  `.skyd` (SHA-256, full sharing) in the background; the GUI save now records after
  `OptimizeCache` (CLI already did). Open check adds `results_changed` when the document matches
  but the `.skyd` differs from the recorded hash. Known limit: a `.skyd` rewritten without a save
  (import finishing after the save) looks changed until the next save.

## Skyline-side design (decided 2026-11-24, replaces the queue/receipts plan above)

- **Stateless client.** Skyline keeps no anchor queue or receipts. After each successful save of
  a bound document, a background task sends the local chain to `anchorAuditLog`; the server
  records only the suffix it does not have. Offline saves lose nothing: the next save or open
  sends whatever the server is missing. No `.skyl` format change for anchoring (older Skyline
  rejects any unknown `.skyl` element, `AuditLogEntry.cs` ReadFromXmlTextReader).
- **Open check** against `getAuditLogAnchor`: server head == local head and document hash
  matches -> verified; server head earlier in the local chain -> verified to there, rest pending;
  server head not in the local chain -> "older than the state recorded on <date> by <user>"
  (restored copy, rebuilt log, or an undo saved offline - shown, not hidden); offline -> "not
  verified with the server".
- **Binding** is a new `[Track]` attribute on `DataSettings` in the `.sky` (server + folder), so
  binding/unbinding is itself an audit log entry; older Skyline ignores the attribute.
- **Hooks**: all saves converge on `SrmDocument.SerializeToFile` (`SrmDocument.cs`), which
  returns the `.sky` SHA-1 hash; GUI `SkylineFiles.SaveDocument`, CLI `CommandLine.SaveDocument`,
  MCP via the GUI path. Opens: `SkylineFiles.OpenFile` and `CommandLine.OpenSkyFile`, both into
  `SrmDocument.ReadAuditLog`.
- **HTTP**: saved `Server` list (Basic auth) and `IRequestHelper.Post(uri, json, msg)` in
  `Shared/PanoramaClient`.
- Server change needed: `anchorAuditLog` accepts the chain from its start.
- Order: server full-chain change; DataSettings binding; anchor/read client; anchor after save
  (GUI + CLI); check on open; "Record on Panorama..." in Document Settings. SHA-256 and
  `.skyd` hashing after.

## Open questions
- Folder policy for the offline window (unlimited / max age / max entries).
- Read-only open vs refuse on verification failure.
- SSO-only servers and signing.
- CLI signing credentials.
- DB-admin threat: on-prem DBAs can edit the anchor table. v1 answer is
  documented DB permission restrictions in the validation package; stronger
  answer, if asked for, is periodically publishing the table's chain head to
  an RFC 3161 timestamp authority (outside witness).
- Documents that outlive their server (decommissioned, or sent to another
  organization): export the anchor records with the document?
