# ADR-0004: Word hit testing and context extraction

- Status: Accepted
- Date: 2026-11-25

## Context

OCR produces words and bounding boxes, but lookup needs a specific target word and enough surrounding text for a contextual translation. The normal pointer is not always available in games, and automatic capture can include unrelated UI or multiple text columns. Coordinate conversion between platform APIs is particularly error-prone.

## Decision

### Lookup modes

Configure target and context selection per window through `lookupMode`:

| Mode | Target word | OCR context |
|---|---|---|
| `hover` | Current pointer position when the hotkey is pressed | Pointer-centered region on the pointer display |
| `point` | A word clicked on a dimmed captured display frame | Automatic extraction around the clicked word |
| `region` | A word clicked inside a user-selected region | Restricted to the selected region |

`hover` is the default and preserves the fastest flow.

`point` captures and dims the selected display frames, then lets the user click a word. It is useful when the application has no visible system cursor or the pointer cannot remain over the word.

`region` adds a drag step before the click: the user selects the text area and then chooses the target word inside it. This excludes unrelated UI and other columns. The additional interaction is justified only for windows that need it.

Manual modes use the same multi-display frame set throughout selection. `pauseOnLookup` remains an independent setting; stop-frame behavior for games is defined in ADR-0014.

### Multiline context

Allow `contextLinesBefore` and `contextLinesAfter` to be configured independently for each application through its window/profile settings. Both default to `0`, preserving single-line behavior until the user opts in. Values count visual OCR lines above and below the target line, not logical sentences; join accepted lines with newline characters in reading order.

These values are maximums rather than guarantees. Context expansion must stop at large vertical gaps, unrelated windows or columns, and display boundaries rather than including text solely to reach the configured line count. The macOS vertical slice currently uses the `0 / 0` behavior and does not yet expose or implement multiline context.

### Hit testing and context

Use the same point-in-box hit test for every mode: select the bounding box containing the target point with a 3 px tolerance. On a miss, use the nearest box within approximately 14 px; otherwise, return “no word under the cursor.”

Treat words as belonging to the target line when their vertical overlap is at least half the smaller box height; do not use a broad vertical band that admits adjacent lines. Join accepted words left to right, but stop at a same-display horizontal gap greater than 24 CG points or twice the target height, whichever is larger, so unrelated windows and columns do not become context. Do not apply that horizontal cutoff across display boundaries. In `hover`, use only words recognized in the pointer-centered region. In `point`, use all recognized words. In `region` mode, use only words inside the selected region.

### Coordinate conversion

Treat coordinate conversion as a dedicated, tested boundary:

- AppKit: Y from the bottom, relative to the main display;
- CG/ScreenCaptureKit: Y from the top;
- Vision: normalized 0–1 coordinates, Y from the bottom;
- Captured display image: pixel coordinates, Y from the top; its `displayFrame` locates it in global CG coordinates.

The shell passes one full image per selected display plus each display's global frame. No synthetic stitched screenshot is required. OCR boxes remain in local full-display image pixels for hit testing and cropping, including when Vision processes a region of interest; convert region-relative normalized boxes back into full-image normalized coordinates before denormalizing them. To join context across adjacent displays in modes that OCR multiple displays, convert those boxes into shared global CG coordinates before line joining.

Each conversion must be explicit, commented, and covered by tests. Pointer, click, and drag coordinates must be converted into the corresponding display's image coordinates before hit testing or cropping. Cross-display context uses global CG coordinates rather than mixing local image origins or pixel scales.

## Consequences

- The default lookup remains a single hotkey, while manual selection is available where automatic targeting is unreliable.
- Hover context is limited to the pointer-centered OCR region and does not join lines across displays; the original full-display frames remain available for image cropping and manual modes.
- `point` adds one click and `region` adds a drag plus a click, so these modes are per-window choices rather than global defaults.
- Manual lookup and image selection do not require a second screenshot.
- Per-window `contextLinesBefore` and `contextLinesAfter` settings allow applications such as books and subtitled video to opt into multiline context without imposing its latency and contamination risks on every window. The current macOS implementation remains single-line with both values effectively at `0`.
- Languages without spaces (ja/zh/th) are not supported because a box is not necessarily a word and morphological segmentation is required.
- RTL languages such as Arabic and Hebrew require line joining order that is not currently handled.
