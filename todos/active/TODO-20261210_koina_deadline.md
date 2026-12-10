# Koina: deadline on prediction calls, and Koina tests that stop early when Koina is down

## Branch Information
- **Branch**: `Skyline/work/20261210_koina_deadline` (in `C:\Dev\BugFix`)
- **Base**: `master` (`bbbdcb75ed`)
- **Created**: 2026-12-10
- **Status**: In Review
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: [#5130](https://github.com/ProteoWizard/pwiz/pull/5130)

## Objective

When Koina's model server stalls, each prediction call from Skyline waits until the gateway in
front of `koina.wilhelmlab.org` gives up after 300 seconds and answers HTTP 504
(`Status(StatusCode="Unavailable", Detail="Bad gRPC response. HTTP status code: 504")`).
Skyline sets no gRPC deadline, so it always waits the full 300 seconds, then retries
(`KoinaRetryCount` = 10 per batch in `PredictBatches`). A user building a library waits
5 minutes per attempt, up to about 55 minutes per batch; `PredictSingle`, which UI-updating code
calls, can block for 5 minutes.

The same stall cost nightly runs 40-100 minutes each on 2026-12-08/09 (Nightly x64 runs 87256-87274:
TestKoinaBuildLibraryFromCsv passes of 300-2162 s, TestKoinaConnection passes of 301-603 s), with
no failures, so it showed only as low test counts.

## Plan

1. **Deadline on every Koina call (helps users).** `KoinaModel.Predict` passes a gRPC deadline to
   `ModelInfer`. Default from a new application setting `KoinaCallTimeoutSeconds` (beside
   `KoinaRetryCount`), with an optional per-call timeout so a test or health check can pass a short
   one. A missed deadline is an `RpcException` (DeadlineExceeded), already wrapped as
   `KoinaException` and retried by `PredictBatches`.
2. **Koina tests skip when Koina is not answering (helps nightlies).** A test-side check that pings
   Koina with a short deadline; the tests that need a live Koina (KoinaBuildLibraryFromCsv,
   KoinaBuildLibrary, EncyclopeDiaSearch) skip with a console note when it fails.
   TestKoinaConnection stays the test that reports Koina being unreachable.
3. Not planned: fewer retries. With 1 and 2 the retries cost minutes, not hours (developer's call,
   2026-12-10).

## Done

- [x] Setting `KoinaCallTimeoutSeconds` (application scope, 120) in `Settings.settings`,
      `Settings.Designer.cs`, `app.config`; `KoinaModel.DefaultCallTimeout`
- [x] `KoinaModel.Predict` passes `deadline:` to `ModelInfer`; `Predict` and `PredictSingle` take
      an optional `TimeSpan? timeout`
- [x] `KoinaIntensityModel.CreatePingInput()` replaces the copies of the "PING" input in
      `ToolOptionsUI` and `KoinaConnectionTest`
- [x] Test side: `AbstractUnitTestEx.IsKoinaServerResponding()` (30 s ping, `KOINA_PING_TIMEOUT`) and
      `PingKoina()`; KoinaBuildLibraryFromCsv skips when Koina does not answer, EncyclopeDiaSearch
      only with UseOriginalURLs (otherwise it uses its cached blib); TestKoinaBuildLibrary is not
      gated (it runs on FakeKoina); TestKoinaConnection pings with the 30 s timeout
- [x] `TestKoinaCallDeadline` (in `KoinaConnectionTest.cs`): a loopback listener that never
      answers; the ping must fail with DeadlineExceeded in well under 60 s (passes in 2 s)
- [x] `KoinaCallTimeoutSeconds` <= 0 means no deadline
- [x] Build, Koina tests (live Koina), TestKoinaSkylineIntegration (fake client), CodeInspection;
      `/code-review medium`: fixed 2 wrongly gated tests and the <= 0 case; dropped the 30 s
      single-attempt ping concern (Koina keeps models loaded; retries would bring back the outage
      cost) and the catch-only-KoinaException concern (a malformed answer should fail, not skip)
- [x] Batch-deadline question (review finding: a 1000-row batch slower than 120 s would fail after
      retries where it used to finish). Developer's choice, 2026-12-10: before the batches,
      `PredictBatches` pings Koina (`KoinaIntensityModel.Ping`, the PING request FakeKoina already
      answers, so no recorded queries change) on the short deadline with the usual retries; once
      it answers, each batch gets `KoinaBatchCallTimeoutSeconds` (600 s, past the gateway's 300 s,
      so Koina's own cutoff decides as before). Retry loop moved to `CallWithRetries`;
      `PredictSingleUncached` split out of `PredictSingle` so the probe never reads the cache.
- [x] `/code-review high`, three rounds, fixed:
      - each model pings itself (abstract `CreatePingInputRow`, instance `KoinaModel.Ping`), replacing
        a static ping of Prosit_2019_intensity that also ran `GetInstance` off the UI thread
      - cancel: `CallWithRetries` stops on a cancelled token or a cancel from the progress monitor;
        `PredictBatches` throws `OperationCanceledException` instead of returning null (which
        crashed the merge); `KoinaLibraryBuilder.BuildLibrary` reports it as a cancel
      - the iRT-standards `Predict(IList)` pings once, then gets the batch deadline
      - progress: the retry message is cleared after the ping; the status handed back starts from
        the current one with the plain message
      - test ping: skips only on Unavailable/DeadlineExceeded, pings both model types;
        TestKoinaConnection 10 attempts (a 30 s ping, so about 5 min of cover)
      - AI header lines; a ReSharper AccessToModifiedClosure suppression in `ReportRetry`
- [x] Final: 11 Koina and fake-Koina tests, CodeInspection, `tcinspect.ps1` clean

## Decisions

- **120 s default.** A normal call answers in seconds (whole TestKoinaBuildLibraryFromCsv: 3-7 s);
  120 s leaves room for a large batch on a loaded server while ending a stalled call well before
  the gateway's 300 s. Too short would turn a slow-but-working server into a failed build after
  the retries.
- **Ping deadline stays 120 s** (developer, 2026-12-10), though a busy Koina queue could exceed it.
- **Dec 8-9 evidence** (run XMLs 87256-87274, log 87268): every logged failure is a 504 at 300 s,
  and the next attempt usually answered, so the hangs were per-request, not long outages. Some
  TestKoinaBuildLibraryFromCsv passes were also slow without any 504 (248 s on SKYLINE-DEV6), but
  the log has no per-call times, so whether a single call ever took 120-300 s is unknown.
- **Raised in review, not changed:** batch deadline above the gateway's 300 s (by design); one-shot
  health-check ping; HTTP 500 (`Unknown`) failing rather than skipping, as on master; in-flight
  batch not cancellable (as on master); unlocked progress-status read (cosmetic, pre-existing).
- **Nightlies also run TestConnected**; TeamCity has its own config for it
  (`ProteoWizard_SkylineMasterAndPRsTestConnectedTests`). Dropping Koina tests from the nightly list
  is a team decision outside this branch.

## Progress Log

### 2026-12-10 - Started

Found the 300 s wait: Koina's gateway 504 (run log 87268, BSPRATT-UW2), with no client deadline in
`KoinaModel.cs` / `KoinaConfig.cs`. `FakeKoinaPredictionClient` overrides the `CallOptions`
overload of `ModelInfer`, which the deadline overload forwards to, so the fake-backed tests are
unaffected.

### 2026-12-10 - First human review (chambm)

- Test skips hide a long outage: replied that TestKoinaConnection is not gated and fails on a
  persistent outage; offered a follow-up issue for a distinct "3rd party issue" test result.
- Ping details private, KoinaPingRequest uses Ping(): done in `c0525ae9dc` (ToolOptionsUI no longer
  builds a PING peptide; its constructor lost the unused SrmSettings argument).
  KoinaSkylineIntegration, KoinaConnection, KoinaCallDeadline, AccessServer and CodeInspection
  pass; tcinspect clean.
- `/code-review high` on the result: fixed one (`762a7b879d`: `Ping()` now requires exactly one
  prediction, so an empty answer no longer shows "Server online"); dropped 8 as pre-existing or minor.
- Decision (Brendan): Koina tests FAIL on an outage instead of skipping, because a skip counts as a
  pass and skews the statistics. `6c5f504298`: `AssertKoinaServerResponding()` fails within 30 s with
  "Koina server outage (external service, not a Skyline failure)". PR description and Matt's thread
  updated. The outage message has not yet been seen in a real run.
