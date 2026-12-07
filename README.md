# Lupka

> Point at a word on your screen. Get a context-aware translation. Save it for learning.

**Lupka** is a work-in-progress desktop popup translator for people learning languages from real content: games, videos, books, and whatever else happens to be on screen.

Hover over a word, press a hotkey, and Lupka uses OCR and an LLM to identify the word, restore its dictionary form, translate it in context, and save it to an open learning backlog. No copy-pasting, no switching apps, no language-specific dictionary databases.

The name comes from the informal Polish **lupka**, the diminutive of *lupa* — a magnifying glass.

[Website](https://lupka.io) · [Specification](docs/spec.md) · [Architecture decisions](docs/spec.md#architecture-decision-records)

## Design highlights

- **Works from pixels.** OCR reads the screen instead of relying on application-specific APIs, so the same mechanism applies to native apps, games, videos, VMs, and streamed content.
- **Context-aware by default.** The LLM receives the surrounding line and returns a lemma, contextual translation, part of speech, and a short note.
- **Fast before clever.** The popup targets OCR results in ≤300 ms and translation in ≤1.5 s. Model selection prioritizes latency over benchmark scores.
- **Local where possible.** OCR is on-device. Local and platform models are supported alongside user-configured cloud providers.
- **Bring your own key.** An OpenAI-compatible provider slot covers hosted and local models, with a separate Anthropic adapter and system credential storage for keys.
- **Open learning data.** Markdown, CSV, JSON, and JSONL sinks keep the backlog independent of any particular notes app or synchronization service.
- **Manual when needed.** Per-window `hover`, `point`, and `region` lookup modes handle unreliable cursors and busy interfaces. Card images can use an automatic word crop, a constrained manual region, or no image at all.
- **Native where it matters.** Native macOS and Windows shells sit on top of a shared Rust core.

## How it works

```text
hotkey
  → screenshot according to the per-window lookup mode
  → on-device OCR
  → target word (hover / point / region) + context line
  → LLM lemma + translation + part of speech + note
  → popup + image crop (word / region / off)
  → Markdown / CSV backlog + optional image
```

The popup appears without stealing focus. OCR results are shown immediately; the translation fills in when it arrives. In the default mode, one action saves the entry, and duplicate lemmas are detected before saving. Manual lookup and image-selection modes are available for windows that need them.

## Architecture

Lupka is designed as a shared **Rust core** with native shells:

- **macOS:** Swift, SwiftUI, AppKit, ScreenCaptureKit, and Apple Vision;
- **Windows:** C#, WinUI 3, Graphics Capture API, and WinRT OCR.

The core owns configuration, profiles, prompt templates, LLM providers, response parsing, window matching, and backlog sinks. Platform shells own hotkeys, capture, OCR, popups, credential storage, and speech. Bindings are generated with uniffi through a deliberately small, flat FFI boundary.

See [ADR-0002: Rust core and native shells](docs/adr/0002-rust-core-and-native-shells.md) for the decision and rejected alternatives.

## Documentation

- [Specification](docs/spec.md) — product overview, design principles, and the ADR index.
- [Architecture decision records](docs/spec.md#architecture-decision-records) — detailed decisions, consequences, and alternatives.
- [ADR template](docs/adr/0000-template.md) — starting point for proposing an architectural change.
- [Naming](docs/naming.md) — name rationale and availability notes.
- [Release process](RELEASING.md) — SemVer, release PRs, tags, packaging, and publication.
- [Repository infrastructure](infra/github/README.md) — OpenTofu configuration for GitHub settings and `main` protection.

## Community

- [Contributing guide](CONTRIBUTING.md) — contribution workflow, ADR rules, and validation expectations.
- [Code of Conduct](CODE_OF_CONDUCT.md) — participation and enforcement expectations.
- [Security policy](SECURITY.md) — private vulnerability reporting and sensitive-data guidance.

## Project status

Early development. On macOS 14 or later, **Control–Option–Space** captures all available displays through ScreenCaptureKit, runs on-device Apple Vision OCR, and selects the word and source line under the pointer. The bootstrap uses `en-US` OCR languages until profile management is implemented. An optional OpenAI-compatible provider translates the selection with a macOS Keychain credential or in explicitly configured unauthenticated mode. A non-activating popup shows the selection, translation, and interaction states. Saving writes a deduplicated Markdown backlog entry and a cropped PNG. `make app` builds a locally signed, Finder-launchable app; there is no stable public release. Expect the design and implementation to change.

## Running the macOS app

Lupka requires macOS 14 or later.

Run `make app`, then open `target/macos/Lupka.app` from Finder or with `open target/macos/Lupka.app`. The bundle identifier is `io.lupka.app`. The Rust core is bundled in `Contents/Frameworks`, so the complete `Lupka.app` can be copied to `/Applications` or another folder and launched without the checkout. Use the magnifying-glass status item to quit Lupka or access hosted-provider setup.

Press **Control–Option–Space** to look up a word. Lupka requests only Screen Recording permission for capture; the Carbon hotkey does not request Accessibility permission. **Welcome to Lupka** opens on each launch while screen recording access is missing. The window is also available from the menu bar and shows four setup steps with icons. Screen Recording is the only step available for setup. Once access is granted, it appears in green with a checkmark. Selecting Screen Recording opens the relevant Privacy & Security pane immediately and attaches a compact instruction panel to the active, on-screen System Settings window. Enable **Lupka**, use **Add (+)**, or drag the installed `Lupka.app` from the panel where the list accepts drops. The panel has no lower action buttons and hides during a drag so it does not obstruct the system authentication dialog.

If a lookup detects missing Screen Recording access, the translation popup offers **Open System Settings**. Selecting it opens the privacy pane with the attached guide. Lupka rechecks access during setup and closes the guide when access is granted. If macOS prompts for a restart, choose **Quit & Reopen**. Press **Control–Option–Space** again to start a new lookup.

Lupka supports English, Russian, Ukrainian, Belarusian, Polish, and Spanish. It follows the macOS app language preference and falls back to English. Open **Lupka Setup…** from the menu bar and choose a language at the bottom right to switch immediately. **System Default** restores the macOS preference. This changes only the interface language.

The privacy pane is **Screen Recording** on macOS 14 and **Screen & System Audio Recording** on current macOS versions. Terminal does not need access for a Finder launch: disable **Terminal** (or another previously used terminal) in the same list and leave it disabled.

`make run` remains available for development. A direct terminal launch attributes Screen Recording to the terminal instead of Lupka and is not a substitute for validating the packaged app.

The current shell captures the multi-display frame set, runs on-device OCR on a pointer-centered region, and performs hover word/context selection against the original display coordinates. Vision is prewarmed at launch using a synthetic text image, never a screen capture; the first lookup waits for that warm-up if it is still running. The popup shows the selected word and source line while translation is loading, then fills in the lemma, part of speech, translation, and note. Esc, ✕, or the same hotkey dismisses it without activating Lupka; errors dismiss automatically. Only the documented backlog entry and cropped image are persisted; original screenshots and recognized text are not logged.

### Backlog storage

The save action writes `lemma :: translation 📷 [image](relative/path.png)` to `~/Library/Application Support/Lupka/Backlog.md` and saves the automatic word crop to `~/Library/Application Support/Lupka/Images/<lemma>-<sha256>.png`. The explicit relative link matches each entry to its image without reconstructing the filename. Case-insensitive lemma-prefix deduplication prevents duplicate entries. Set `LUPKA_BACKLOG_FILE` or `LUPKA_BACKLOG_IMAGES_DIR` to override either location.

The Rust core also exposes CSV, JSON, and JSONL sinks through uniffi. All three preserve the complete `LookupEntry`, including `imagePath`, and deduplicate independently. CSV uses `lemma,translation,pos,note,context,source,date,image` columns with standard escaping; JSON stores an array of camelCase objects, and JSONL stores one compact camelCase object per line. The macOS bootstrap currently writes only Markdown.

### Optional translation provider

Translation requires both `LUPKA_OPENAI_BASE_URL` and `LUPKA_OPENAI_MODEL`. Set `LUPKA_OPENAI_AUTH` to `none` for a provider that accepts unauthenticated requests. Lupka skips Keychain and omits the Authorization header in this mode. The default `keychain` mode reads the configured credential for each translation. The authentication mode is independent of the provider address.

#### Local setup with direnv

The committed `.envrc` can load non-secret provider and signing settings from a local `.env`. Install [direnv](https://direnv.net/) with `brew install direnv`, then add its hook to `~/.zshrc` for zsh or `~/.bashrc` for Bash:

```bash
eval "$(direnv hook zsh)" # zsh
# eval "$(direnv hook bash)" # Bash
```

Restart the shell, create a local configuration, edit its values, and allow direnv to load it:

```bash
cp .env.example .env
direnv allow
```

The example configures Gemini for English to Russian. Set `LUPKA_CODESIGN_IDENTITY` to the exact certificate name from `security find-identity -v -p codesigning` to preserve permissions across rebuilds; its default `-` selects ad-hoc signing. Never put an API key in `.env`.

`make run` inherits these values directly from the current shell. `make open` builds the app, exports the supported runtime values to the GUI login session through `launchctl`, and opens Lupka through LaunchServices. Quit Lupka before running `make open`; after a reboot, enter the checkout and run it again to restore the GUI environment. `make app` and the isolated app smoke-test also inherit `LUPKA_CODESIGN_IDENTITY` through direnv.

#### LM Studio without authentication

Install LM Studio and download and load a chat model that supports your languages. In the Developer tab, start the local server on port 1234 with API token authentication disabled. Run `curl -fsS http://127.0.0.1:1234/v1/models` and copy the loaded model's `id` into `LUPKA_OPENAI_MODEL`. See the [LM Studio OpenAI-compatible API guide](https://lmstudio.ai/docs/developer/openai-compat).

```bash
LUPKA_OPENAI_AUTH=none \
LUPKA_OPENAI_BASE_URL=http://127.0.0.1:1234/v1 \
LUPKA_OPENAI_MODEL="your-loaded-model-id" \
make run
```

For a server on another computer, use its reachable address, such as `http://192.168.1.10:1234/v1`. The server receives the selected word and its context. Use an unauthenticated LAN server on a trusted network.

#### Hosted provider with Keychain

Store your OpenAI API key as a generic Keychain password with service `io.lupka.openai` and account `default`. The following command prompts for the key without putting it in shell arguments or history.

```bash
security add-generic-password -a default -s io.lupka.openai -U -w
```

Run the bootstrap with the provider's base URL and a Chat Completions model available to your API key. This example uses [GPT-4.1 mini](https://developers.openai.com/api/docs/models/gpt-4.1-mini).

```bash
LUPKA_OPENAI_AUTH=keychain \
LUPKA_OPENAI_BASE_URL=https://api.openai.com/v1 \
LUPKA_OPENAI_MODEL=gpt-4.1-mini \
make run
```

The language variables are optional and default to English and Russian. `LUPKA_OPENAI_REASONING_EFFORT` is optional; set it to `low` for reasoning-capable providers such as Gemini to reduce default thinking latency. The bootstrap logs hotkey-to-popup and translation request durations without logging the selected word, context, translation, provider URL, or API key. Safe startup and timing diagnostics also use unified logging under the `io.lupka.app` subsystem. Do not put the API key in an environment variable or a configuration file.

```bash
log stream --style compact --predicate 'subsystem == "io.lupka.app"'
```

A normal lookup reads Keychain without allowing an interactive prompt. During provider setup, choose **Authorize Provider Key…** from Lupka's status item and select **Always Allow** to authorize future reads. If access is revoked later, the next lookup keeps the OCR result visible and offers **Authorize Translation**. Only these explicit actions can open an interactive Keychain prompt. Lupka reads the key again for every translation and does not cache it for the session.

`make run` regenerates and relinks the ad-hoc-signed debug executable, changing its CDHash and invalidating Keychain's **Always Allow** choice. For repeated manual tests after `make build`, run `shells/macos/.build/debug/lupka` directly to keep the same signed binary.

#### Finder launch

Quit any running instance of Lupka. With direnv, build and launch with the configured provider and signing identity:

```bash
make open
```

Without direnv, set the provider variables in the macOS login session before launching from Finder. For unauthenticated LM Studio:

```bash
launchctl setenv LUPKA_OPENAI_AUTH none
launchctl setenv LUPKA_OPENAI_BASE_URL http://127.0.0.1:1234/v1
launchctl setenv LUPKA_OPENAI_MODEL "your-loaded-model-id"
```

For hosted translation, use `keychain`, `https://api.openai.com/v1`, and `gpt-4.1-mini` in those commands and create the Keychain item as described above. Then build and open the app:

```bash
make app
open target/macos/Lupka.app
```

For hosted setup, use the status item's **Authorize Provider Key…** action and choose **Always Allow**. Complete the Screen Recording step under **Lupka Setup…**, then press the hotkey to start a lookup. Relaunch Lupka if macOS requires it. Login-session settings can be removed with `launchctl unsetenv` followed by the variable name.

`make app` uses an ad-hoc signature by default, whose CDHash changes when the binary changes. Screen Recording and Keychain **Always Allow** may therefore need approval again after rebuilding. To preserve permissions across ordinary rebuilds, keep bundle identifier `io.lupka.app` unchanged and select the same persistent signing identity each time:

```bash
LUPKA_CODESIGN_IDENTITY="Apple Development: Your Name (TEAM_ID)" make app
```

Changing the signing identity can require new consent. See [Local macOS app builds](RELEASING.md#local-macos-app-builds) for identity discovery and signature verification.

Feedback, issues, and pull requests are welcome. For architectural changes, start with the [ADR template](docs/adr/0000-template.md) rather than quietly rewriting the world.

## AI slop notice

This project is heavily AI-assisted and may contain genuine AI slop. Expect sharp edges, questionable decisions, and code that needs review. Do not trust it blindly with API keys, personal files, or screen content.

## License

Lupka is available under the [MIT License](LICENSE).
