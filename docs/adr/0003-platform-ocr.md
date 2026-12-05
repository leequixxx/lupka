# ADR-0003: Platform on-device OCR

- Status: Accepted
- Date: 2026-11-25

## Context

Lookup must work over games, browser video, virtual machines, and streamed windows regardless of how their content is rendered. OCR should be fast, private, and independent of network access.

## Decision

Use platform on-device OCR as the primary mechanism:

- macOS: Apple Vision with `recognitionLanguages` from the active profile, `.accurate`, and language correction enabled;
- Windows: WinRT OCR with the language pack from Windows settings.

In every lookup mode, capture every display selected by configuration to preserve the original frames for context, manual interactions, and image cropping. Configuration selects either all displays or an explicit set of display IDs; all displays are selected by default. Each display is captured as a separate full-resolution frame, avoiding a single stitched desktop image and preserving explicit per-display coordinates. For `hover`, run Vision OCR only on a 1200-by-160-CG-point region centered on the pointer and clamped to the pointer display; this prevents accuracy loss on small text in large full-screen images and reduces OCR work. Convert region-relative Vision boxes back into full-display image coordinates before hit testing and cropping. `point` and `region` use the same multi-display frame set, with `region` additionally restricting OCR to the user-selected area. All manual interactions reuse the original captured frames.

For languages unsupported by Vision, fall back to Tesseract CLI, using TSV output for bounding boxes.

On macOS, separate the capture-access preflight from the system permission request. A first-run Welcome window leads to screen recording setup; choosing it or encountering denial or later revocation immediately opens the relevant Privacy & Security pane. A compact companion panel tracks the System Settings window through public CoreGraphics window geometry, without Accessibility permission. It explains the toggle and Add (+) paths and exposes the installed app as a draggable file URL. The panel hides during drag so it cannot obstruct subsequent system authentication. It rechecks access when Lupka becomes active, can retry the original lookup after a grant, and offers an app relaunch when macOS requires one. Screen pixels are not captured by the setup preflight or its explanation.

## Consequences

- Vision supports a finite list of languages (~20+); Tesseract broadens coverage to 100+ languages but typically takes ~300–600 ms and has lower quality on game fonts.
- Capturing and processing multiple displays uses more memory and can increase OCR latency. Display selection and separate per-display processing keep this cost controllable.
- Stylized fonts such as Gothic and pixel fonts degrade OCR quality, and user documentation must state the limitation honestly.
- Pixel capture works with native applications, Wine/CrossOver, VMs, and streaming.

## Alternatives considered

- **Cloud OCR such as Google Vision** — adds latency, networking, cost, and privacy exposure where on-device OCR is sufficient.
