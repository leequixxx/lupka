# Linux compositor integration research

- Status: open-ended research
- Related issue: [#28](https://github.com/leequixxx/lupka/issues/28)

Linux support is not implemented. These notes record APIs and integration approaches to investigate before committing to a Linux shell architecture. Statements about runtime behavior require validation on the corresponding compositor and version.

## Required capabilities

A Linux hover lookup needs four platform capabilities:

1. Trigger a lookup while another application has focus.
2. Capture the selected displays at full resolution.
3. Obtain the pointer position and map it to the captured frames.
4. Present a popup without unexpectedly changing focus or input ownership.

Wayland does not provide one universal API for all four capabilities. XDG Desktop Portals cover hotkeys and capture, while pointer coordinates and popup placement may require compositor-specific integration or an overlay.

## Baseline desktop integration

### Global hotkey

Use the [XDG Global Shortcuts portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.GlobalShortcuts.html) where available. A shortcut session emits `Activated` regardless of which application window has focus.

A desktop-configured shortcut is another supported option. It can invoke `lupka lookup`, which notifies the running Lupka process through IPC. This requires single-instance handling and desktop-specific setup instructions; it does not provide pointer coordinates by itself.

### Screen capture

Use the [XDG ScreenCast portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.ScreenCast.html) and consume frames through PipeWire. Persistent sessions and restore tokens can avoid repeated source-selection prompts when the user permits persistence.

The portal returns stream metadata such as compositor-space position and logical size. These values must not be treated as pixel dimensions. Monitor replacement and stream reconnection also require care because PipeWire node IDs can be reused; current portal versions expose a more stable `pipewire-serial` identifier.

Do not read `/dev/input`, require root, or bypass portal and compositor permissions.

## Pointer-coordinate mechanisms

| Compositor / DE | Mechanism | Pointer source | Setup and fallback |
|---|---|---|---|
| Hyprland | IPC or `hyprctl` | `cursorpos` in global layout coordinates | Query the instance-specific socket. Review the current permission model; layer-shell remains an alternative. |
| KDE Plasma / KWin | KWin script plus D-Bus | Read-only use of `workspace.cursorPos` | Install a small versioned KWin script exposing only the required query. Avoid ad-hoc script evaluation. |
| GNOME / Mutter | GNOME Shell extension plus D-Bus | `global.get_pointer()` inside the shell | Install and enable a small extension. Maintain Shell-version compatibility and avoid `org.gnome.Shell.Eval` as a permanent integration. |
| Sway | Layer-shell overlay | Surface-local `pointer.enter` and `pointer.motion` | The standard Sway IPC surface does not expose pointer coordinates. Use the overlay path. |
| Wayfire | IPC, with layer-shell fallback | `get_cursor_position` on supported versions | The IPC method was added in Wayfire 0.10.0. Detect its availability rather than assuming it on older installations. |
| Other wlroots compositors | Layer-shell overlay | Surface-local pointer events | Confirm protocol support and focus behavior per compositor. |

Primary references:

- [Hyprland `hyprctl`](https://wiki.hypr.land/configuring/using-hyprctl/) and [Hyprland permissions](https://wiki.hypr.land/configuring/core/advanced-configuration/permissions/).
- [KWin Scripting API](https://develop.kde.org/docs/plasma/kwin/api/), including `workspace.cursorPos`.
- [GNOME Shell `global.get_pointer` documentation](https://gjs-docs.gnome.org/shell12~12/shell.global#method-get_pointer).
- [Sway IPC protocol](https://man.archlinux.org/man/sway-ipc.7.en).
- [Wayfire releases](https://github.com/WayfireWM/wayfire/releases), including `get_cursor_position` in 0.10.0.

These mechanisms should produce one shared pointer snapshot containing the compositor-space position and an output identity where available. Direct queries should happen only after an explicit lookup action, not as continuous cursor tracking.

## Overlay fallback

A transparent layer-shell surface can provide both popup presentation and pointer coordinates:

1. Create a transparent overlay on the relevant output after the lookup hotkey.
2. When the pointer enters the overlay, Wayland supplies surface-local coordinates in `pointer.enter`; subsequent motion is delivered through `pointer.motion`.
3. Convert the coordinates through the output and capture-frame mapping.
4. Render the popup inside the overlay and remove the overlay on dismissal.

Layer surfaces receive pointer events normally unless their input region excludes them. See the [layer-shell protocol](https://wayland.app/protocols/wlr-layer-shell-unstable-v1) and the [Wayland pointer specification](https://wayland.freedesktop.org/docs/html/apa.html).

Do not assume that mapping an overlay beneath an already stationary pointer produces an immediate `pointer.enter` with identical timing on every compositor. Verify this behavior and define a timeout or fallback before relying on the overlay for hover lookup.

The overlay must not silently become a persistent input grab. Investigate non-focused keyboard interactivity, a minimal input region, immediate dismissal, and behavior when a lookup fails before the popup appears. A fullscreen window on a compositor without layer-shell is a separate fallback and may change focus, workspace, or fullscreen state; it must not be presented as equivalent without testing.

## Coordinate and display mapping

Compositor coordinates are commonly logical values, while PipeWire frames are pixel buffers. The conversion must explicitly account for:

- output origins and compositor layout coordinates;
- independent output scales and fractional scaling;
- surface-local to compositor-space conversion;
- compositor-space to PipeWire-frame conversion;
- displays above or to the left of the primary output;
- monitor hotplug, scale changes, and stream replacement.

Do not infer pixel coordinates from a pointer coordinate and scale alone. Establish and test the mapping between Wayland outputs, portal stream metadata, and captured frames.

## Technical-spike scenarios

Before implementation, test the current stable versions of GNOME, KDE Plasma, Hyprland, Sway, and Wayfire. Record the exact compositor, portal, and distribution versions for each result.

Each scenario should check:

- hotkey activation while another application has focus;
- initial permission and successful session restoration;
- pointer-coordinate accuracy at integer and fractional scales;
- immediate `pointer.enter` delivery when an overlay appears beneath a stationary pointer;
- multi-monitor origins and output-to-stream mapping;
- popup visibility, focus preservation, and dismissal;
- fullscreen and game behavior;
- behavior when permissions, scripts, extensions, or protocols are unavailable;
- no background cursor tracking, persistent input capture, credential logging, or screenshot persistence.

The spike should identify supported baseline behavior and explicit fallbacks. It should not introduce compositor-specific assumptions into the shared Rust core.
