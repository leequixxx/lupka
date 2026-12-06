# ADR-0016: First-run setup and screen recording recovery

- Status: Accepted
- Date: 2026-12-06

## Context

macOS screen capture requires explicit Screen Recording consent. Users need an explanation before capture, a direct route to Privacy & Security, and a way to recover after denial or revocation. The first-run experience also needs a stable place for the product's setup areas without implying that unimplemented configuration is already available.

The standalone application owns its screen-capture permission. A separate capture helper could receive permission independently, but would introduce another signed application, interprocess communication, and lifecycle management.

## Decision

Present Welcome on each launch when screen recording access is missing. Keep it available from the status item for later setup. The window contains four large ordered sections, each with its own icon:

1. **Set Up Screen Recording** — enabled when access is missing; when access is granted, it is disabled and shown in green with a checkmark;
2. **Set Up Models** — disabled; describes connecting one or more LLMs;
3. **Set Up Translators** — disabled; describes a named combination of source and target languages, OCR, and an LLM;
4. **Set Up Applications** — disabled; describes associating an application or game with a translator, window identification, capture, word selection, and context settings.

The Models, Translators, and Applications placeholders are marked **Not available yet**. They provide no actions.

Use the screen recording preflight to decide whether to show Welcome at launch. Refresh the first section when Welcome is presented, when Lupka becomes active, and after a lookup attempt. A capture denial takes precedence over a stale positive preflight until a successful capture or a new grant is observed.

Use the capture-access preflight without automatically triggering a system permission prompt. If the preflight or ScreenCaptureKit reports that access was denied, show a message and an **Open System Settings** button in the translation popup. A click on that button opens the relevant Privacy & Security pane even if a subsequent preflight reports access. The Screen Recording step in Welcome also opens the pane. A compact companion panel tracks the System Settings window through public CoreGraphics window geometry without requesting Accessibility permission. Show the panel while System Settings is active, its window is on screen, and access is missing, subject to the temporary hiding rules below. The panel explains the toggle and Add (+) paths. In the packaged app, it also exposes the app bundle as a draggable file URL with a square app icon as the drag image.

Align the companion below the Settings content area using the window bounds and an estimated sidebar width. Clamp its position to the display's usable area as the Settings window moves or resizes. If Lupka already has Accessibility access and can identify the recording pane by its window title, hide the companion when the title indicates a different pane.

Let the drag card receive the first mouse-down event so it can start a drag immediately. Keep focus in System Settings during hover. Resolve the WindowServer background-cursor SPI at runtime and use it only while the pointer is over the visible drag card. If the SPI is unavailable, mouse input and drag-and-drop continue through AppKit.

Hide the companion panel during a drag and when onscreen window metadata indicates that an authentication window or sheet is in front of System Settings. Recheck access after a drag ends, when Lupka becomes active, and after a click in Settings while the companion is open. Delay the check after a click or an accepted drop by one second for authentication to appear. Extend that grace period while the companion cannot attach to Settings, which gives macOS time to update the permission after authentication closes. Restore the panel when Settings is available and the access check still reports a denial.

Close the companion when the preflight reports that access is granted, when Welcome shows the granted state, or when screen capture succeeds. The next hotkey press starts a fresh lookup at the current pointer position. If the permission change requires a restart, use the macOS **Quit & Reopen** prompt. Keep capture and permission ownership in the main app.

## Consequences

- First-run setup exposes the intended product vocabulary without presenting placeholders as working features.
- Settings open directly, while the companion remains visually attached without an additional permission request.
- An accepted file drop can leave screen recording access unchanged. The panel remains available for another attempt.
- A new grant can require a relaunch. Revocation can take effect in the running process, so the next lookup may need to show the setup action again.
- The companion polls for Settings window geometry and visibility while setup is active.

## Alternatives considered

- **Separate capture helper application** — avoids attributing capture permission to the main app, but requires a second bundle, IPC, signing, and helper lifecycle management; main-app relaunch is accepted instead.
- **Modal or permanently floating setup dialog** — can obscure or obstruct System Settings and its authentication dialog.
- **Accessibility-based Settings window tracking** — unnecessary because public CoreGraphics metadata provides the required window geometry without Accessibility consent.
