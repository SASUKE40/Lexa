# Lexa development

You must have macOS 26 (or a newer version) and Xcode 26 (or a newer version). Lexa has no third-party dependencies.

## Commands

| Command | Result |
|---|---|
| `make signing` | Makes a self-signed "Lexa Local Signing" certificate. Do this one time. |
| `make run` | Builds the Release version and starts it. |
| `make build` | Builds only. Use `CONFIG=Debug` for a Debug build. |
| `make test` | Does the unit tests. |
| `make dist` | Builds a universal Release version and makes `build/dist/Lexa-x.y.z.zip`. |
| `make version` | Shows the version and the build number. |
| `make bump V=x.y.z` | Sets the version and increases the build number. |
| `make release NOTES=notes.md` | Publishes the GitHub release and updates the Homebrew cask. |

You can also open `Lexa.xcodeproj` in Xcode and press ⌘R. Debug builds accept `--demo ["some text"]`. This option opens the popup window with sample text. Debug builds also accept `--setup`, which opens the setup window.

## First launch

At the first launch, `AppState.start()` opens the setup window (`Lexa/UI/SetupView.swift`). To show it again, click **Set Up Lexa…** in the menu, start a Debug build with `--setup`, or delete the `hasCompletedSetup` value:

```sh
defaults delete com.sasuke40.lexa hasCompletedSetup
```

- A new user gets Apple Intelligence when `SystemLanguageModel` is available, and OpenRouter if not. Lexa does not save this default until the user selects a provider.
- The "Try Lexa" step sends the sample text through `AppState.trySample`. Replace then gives the result to the setup window, and Lexa does not paste into another app. This step does not use Accessibility.

## Signing and Accessibility

macOS keeps the Accessibility access for one app signature only. An ad-hoc build ("Sign to Run Locally") gets a new signature after each build. Then the access stops, but System Settings continues to show Lexa as enabled.

`make signing` makes a certificate in your login keychain. Then `make build` signs the app with this certificate, and the access stays after each build. If Lexa continues to tell you to give access, remove its entry. Then give access again:

```sh
tccutil reset Accessibility com.sasuke40.lexa
```

## Release procedure

Lexa uses semantic versions (`MAJOR.MINOR.PATCH`) and Git tags (`vX.Y.Z`).

1. Set the new version: `make bump V=1.0.5`.
2. Commit the changes.
3. Write the release notes in a Markdown file.
4. Publish: `make release NOTES=notes.md`.

The release command builds the zip, makes the GitHub release, and updates the cask in [SASUKE40/homebrew-tap](https://github.com/SASUKE40/homebrew-tap).

The in-app update downloads `Lexa-x.y.z.zip` and compares it with `Lexa-x.y.z.zip.sha256`. Then it makes sure that the new app has the same code signature as the installed app. Sign all releases with the same certificate. If the signature changes, the in-app update does not install the release.

## Sign-in

- **OpenRouter**: Lexa uses the official OAuth PKCE procedure with a callback to `localhost`. OpenRouter makes a new API key for Lexa.
- **Nous Portal**: Lexa uses the device authorization grant (RFC 8628). Lexa refreshes the token automatically.
- **GitHub**: Lexa uses the device authorization grant with the Lexa OAuth App, or the token from `gh auth token`.

## Shared catalog

The provider list and the prompts are in `catalog/providers.json` and `catalog/prompts.json`. The Mac app and the Windows and Linux app read the same files.

- To add an OpenAI-compatible provider, add an entry to `catalog/providers.json`. If Swift code refers to the provider, also add a `static let` in `Provider.swift`.
- `Lexa/Catalog` has symbolic links to the files. Xcode copies them into the app bundle. Do not replace the links with copies.
- The Go package `catalog` embeds the files (`go test ./...`). CI does the Swift tests and the Go tests.
- Placeholders in prompts: `{tone}`, `{language}`, and `{text}`.

## Subscription providers

Lexa starts the signed-in `codex exec`, `claude -p`, or `gemini` (headless, `--approval-mode plan`) CLI on your Mac. Lexa sends the text through stdin. The CLI operates in an empty temporary folder, and its tools are disabled.

- **ChatGPT**: Lexa uses the first model in the Codex model list (`~/.codex/models_cache.json`).
- **Claude**: Lexa uses the `opus` alias, which always points to the newest Claude Opus model.
- **Gemini**: Lexa uses the `flash` alias. The CLI reads the prompt from stdin and sends `stream-json` lines.

## Performance

Most of the time from the shortcut to the result is the model. Lexa controls the time before and after the model, and the work on the main thread while the text streams.

- **Streamed text**: the popup updates one time in each frame (33 ms), not for each chunk. `ResponseCleaner.stripThinking` and `ResponseCleaner.trimmed` look at the text one time, without a regex. Do not put a regex or a full-text Foundation call in a path that operates for each streamed update.
- **Subscription CLIs**: `CLILocator` keeps the path that it found, so the login shell starts only one time. The stream stops at the `result` line (Claude Code) or the `turn.completed` line (Codex). Then the CLI exits by itself; Lexa does not wait for it.
- **Connection**: when you press the shortcut, Lexa sends a HEAD request (no API key, no text) to the provider. Then DNS, TCP, and TLS are complete before the chat request starts. Local providers do not get this request.
- **Selection**: `TextBridge` keeps the Copy menu item of the last app and searches the Edit menu first. It looks at the clipboard immediately after the menu press, and then each 5 ms.
- **First popup**: Lexa lays out the popup one time after launch.
- **Diff**: `TextDiff` joins unchanged text in place, so a long selection with few changes is fast.

## Website

The website is in `site/`. It is static HTML, CSS, and JavaScript, and it has no build step. To see it on your Mac, type `python3 -m http.server -d site`. Then open http://localhost:8000.

When you push a change in `site/` to `main`, a GitHub Action deploys the website to https://edward40.com/Lexa/.
