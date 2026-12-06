# Invariants

This file lists the rules that the code depends on but did not state. Each rule has a status:

- **Proved**: an argument from the code, plus a test.
- **Broken, repaired**: a counterexample was found. The commit that has this file repairs it and adds a test that does not pass on the earlier code.
- **By design**: a counterexample exists, but the behavior is intentional.

The tests are in `LexaTests/InvariantTests.swift`, `LexaTests/TextBridgeTests.swift`, and `LexaTests/BugFixPropertyTests.swift`. The random tests use `forAll` from `LexaTests/PropertyTesting.swift`.

## Streams and text

| # | Invariant | Status |
|---|-----------|--------|
| 1 | A JSONL event (Claude Code, Codex) or an SSE `data:` line is parsed as one line. | Broken, repaired. `bytes.lines` also splits at U+2028, U+2029, and U+0085. JSON permits these characters unescaped in strings, and Node and Rust write them raw. The line was cut in two, both halves were not valid JSON, and that part of the text was lost. Replace then deleted that text from the document. `CLIRunner` and `JSONLines` (for SSE) now split at LF only. |
| 2 | After a run is cancelled, it does not change the output of the next run. | Broken, repaired. `AsyncThrowingStream` gives its buffered elements after a cancel. A retry or a different action during a stream received the last text of the cancelled stream. `forEachUpdate` stops at the cancel. |
| 3 | The diff view shows the exact new text: `newText(diff(a, b)) == b`. | Proved (`TextDiff` walks the edit script; the property test covers emoji, combining marks, CJK, and CRLF). |
| 4 | Each change to a non-whitespace character is highlighted. | Proved. A change to whitespace only shows as unchanged text. This is by design. |
| 5 | `clean(original, original) == original`. If the model changes nothing, Lexa shows "no changes", and Replace does not change the text. | Broken, repaired. Text that contains `<think>`, `<reasoning>`, or `<text>` lost these tags and, for an unclosed tag, all the text after it. Now Lexa removes only the leading reasoning blocks when the original contains such a tag. |
| 6 | The whitespace around the selection stays after Replace. | Proved (property test in `BugFixPropertyTests`). |

## Processes

| # | Invariant | Status |
|---|-----------|--------|
| 7 | Lexa does not start a CLI for a run that is already cancelled. | Broken, repaired. A cancel before `Process.run()` was lost, and the CLI started and used the quota of the user. `start()` now reads the stop flag before and after `run()`. Proof: `terminate()` sets the flag before it reads `isRunning`. Thus, `start()` sees the flag, or `terminate()` sees a running process. |
| 8 | A continuation is resumed one time only (`ProcessHandle.waitForExit`, `LoopbackServer`). | Proved. All changes to the state occur under one lock, and the state goes from "no result" to "result" one time. |
| 9 | A write to a CLI that stopped does not stop Lexa. | Proved. `AppDelegate` ignores SIGPIPE. Lexa reads stdout on a dispatch queue while it writes stdin, so a large text does not cause a deadlock. |

## Sign-in and secrets

| # | Invariant | Status |
|---|-----------|--------|
| 10 | Only one Nous refresh request is in flight. Nous refresh tokens are single-use. | Proved (actor; callers wait for the same task; test with 8 callers). |
| 11 | After "Sign Out", Lexa stays signed out. | Broken, repaired. A sign-out during a token refresh was undone when the refresh completed. A sign-in during a refresh was replaced by the tokens of the old session. `NousSession` now has a generation number, and a refresh from an earlier generation does not save its tokens. |
| 12 | A late sign-in result does not go to a different provider. | Broken, repaired. After Cancel, or after a change of provider, the last OpenRouter or GitHub result could go into the API key field of the new provider. |
| 13 | The device-flow form body contains only unreserved ASCII and `%XX`. | Broken, repaired. `CharacterSet.alphanumerics` contains non-ASCII letters, so "é" was sent raw. |
| 14 | The OpenRouter `state` value is not predictable. | Proved. `SecRandomCopyBytes` gives 32 bytes, and the callback must have the same `state`. |

## Clipboard and Accessibility

| # | Invariant | Status |
|---|-----------|--------|
| 15 | A capture puts the clipboard of the user back. | Broken, repaired. If Copy put non-text data on the clipboard (an image or a file), Lexa did not restore the clipboard. Also, two captures at the same time (two fast presses of the shortcut) could save each other's copied text as the clipboard of the user. |
| 16 | A range from another app does not stop Lexa. | Broken, repaired. `location + length` in `sliceUTF16` trapped on overflow with a large range from an Accessibility client. |

## Usage and updates

| # | Invariant | Status |
|---|-----------|--------|
| 17 | Token counts from a server do not stop Lexa. | Broken, repaired. Large counts trapped on `Int` overflow in `totalTokens` and in the totals. Counts now have a limit of 2^40 for each request, and the totals saturate. |
| 18 | The usage totals can always be saved. | Broken, repaired. An infinite cost estimate went into the totals. `JSONEncoder` cannot write infinity, so the totals were not saved again. |
| 19 | Version order is a strict weak order. | Proved (property test of irreflexivity, asymmetry, transitivity, and totality). |
| 20 | Only one update search runs, and a search does not change the "installing" status. | Broken, repaired. Two searches at the same time (the daily search and a click on "Find Updates") could set "available" again during an install. A second click on "Install" then started a second install in the same folder. |

## Test notes

- Each new test was given the earlier code (a mutation of the repaired line). Each test then did not pass.
- The tests that use `Process` (rule 7 and the CLI tests) operate only on macOS. On Linux, a child that Foundation starts from a dispatch thread gets a blocked SIGTERM, and Foundation does not call `readabilityHandler` at EOF.
