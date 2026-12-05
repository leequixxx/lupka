# ADR-0016: First-run setup and screen recording recovery

- Status: Accepted
- Date: 2026-12-06

## Context

macOS screen capture requires explicit Screen Recording consent. Users need an explanation before capture, a direct route to Privacy & Security, and a way to recover after denial or revocation. The first-run experience also needs a stable place for the product's setup areas without implying that unimplemented configuration is already available.

The standalone application owns its screen-capture permission. A separate capture helper could receive permission independently, but would introduce another signed application, interprocess communication, and lifecycle management.

## Decision

Present a Welcome window once on first launch, with a locally persisted presentation flag. Keep it available from the status item for later setup. The window contains four large ordered sections, each with its own icon:

1. **Set Up Screen Recording** — enabled when access is missing; when access is granted, it is disabled and shown in green with a checkmark;
2. **Set Up Models** — disabled; describes connecting one or more LLMs;
3. **Set Up Translators** — disabled; describes a named combination of source and target languages, OCR, and an LLM;
4. **Set Up Applications** — disabled; describes associating an application or game with a translator, window identification, capture, word selection, and context settings.

Disabled sections are marked **Not available yet** and provide no actions. Their presence does not change the existing profile, provider, or window-override decisions in ADR-0007, ADR-0009, and ADR-0008.

Use the capture-access preflight without automatically triggering a system permission prompt. Choosing screen recording setup, or encountering denial or later revocation, immediately opens the relevant Privacy & Security pane. A compact companion panel tracks the System Settings window through public CoreGraphics window geometry, without requesting Accessibility permission. Show the panel only while System Settings is active, its window is on screen, and access is missing; otherwise hide it. The panel contains no lower action buttons. It explains the toggle and Add (+) paths and exposes the installed app as a draggable file URL. The drag image is a square app icon.

Hide the companion panel during a drag so it cannot obstruct subsequent system authentication. Restore it after a cancelled drag; keep it hidden after a completed drop while access is rechecked. After a grant, close the attached panel permanently and present a separate recovery alert. The alert can retry the original lookup using its saved pointer position and source application or relaunch the main application when macOS requires one. Do not introduce a capture helper or IPC for this flow.

## Consequences

- First-run setup exposes the intended product vocabulary without presenting placeholders as working features.
- Settings open directly, while the companion remains visually attached without an additional permission request.
- Drag-and-drop does not leave a floating panel over the authentication flow.
- A resumed lookup targets the original screen location rather than the pointer over the setup panel.
- Granting or revoking access can require a main-application relaunch.
- CoreGraphics window tracking requires a polling timer and hides the companion whenever the Settings window is unavailable or inactive.
- The Welcome presentation flag is local UI state, not proof that setup or consent completed.

## Alternatives considered

- **Separate capture helper application** — avoids attributing capture permission to the main app, but requires a second bundle, IPC, signing, and helper lifecycle management; main-app relaunch is accepted instead.
- **Modal or permanently floating setup dialog** — can obscure or obstruct System Settings and its authentication dialog.
- **Accessibility-based Settings window tracking** — unnecessary because public CoreGraphics metadata provides the required window geometry without Accessibility consent.
