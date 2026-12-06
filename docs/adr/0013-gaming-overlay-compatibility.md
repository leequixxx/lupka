# ADR-0013: Gaming overlay compatibility

- Status: Accepted
- Date: 2026-11-25

## Context

The popup is an overlay above another application. Display mode affects whether the operating system allows that overlay.

## Decision

On macOS, present the popup as a non-activating panel at the screen-saver window level, joining all Spaces and acting as an auxiliary fullscreen window. It must remain above a supported fullscreen application on the same Space without switching Spaces or making Lupka active.

Require games to use borderless or windowed fullscreen. Do not support exclusive fullscreen because it prevents overlays on both macOS and Windows. For CrossOver, prefer borderless or windowed mode when the game offers it; Windows exclusive fullscreen remains unsupported even when Wine presents the game through a macOS window.

## Consequences

- Users may need to change a game’s display mode before lookup can work.
- Exclusive fullscreen is an explicit compatibility limitation rather than an application bug.
- Dismissing the popup leaves keyboard input with the source application unless the user deliberately interacted with another window. Escape is consumed while the popup is visible instead of also reaching the source application.

## Validation

- 2026-12-06, macOS 27.2.1 on arm64: in native fullscreen Terminal, lookup kept the active Space unchanged and Terminal frontmost, with the popup visible at window level 1000. After popup dismissal, Terminal received keyboard input. Escape closed the popup without reaching another application, and a cursor hidden before lookup became visible over the popup.
- On the same system, CrossOver 26.3 presented GTA IV as a 2560-by-1080 full-display window at window level 27. Interactive lookup confirmed popup visibility above the game.
