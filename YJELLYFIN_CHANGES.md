# YJellyfin Desktop — gesture enhancement source

Based on the supplied YJellyfin Desktop source. Full upstream source tree remains in the repository.

## Implemented in source
- Native settings dialog: Ctrl+Alt+S, Chinese descriptions and independent persistent QSettings preferences.
- Video-only left/right double-click seek (default ±10 s, configurable 1–120 s).
- Centre double-click delegated to Jellyfin web player to preserve playback state.
- Touch horizontal swipe: proportional seeking, one seek on release; bounded to duration.
- Touch right vertical swipe: volume 0–100; left vertical swipe: mpv video brightness (-100 to +100), not global monitor brightness.
- Optional Alt + left-mouse drag uses the same swipe gestures without hijacking library selection or original timeline.
- Feedback HUD shows seek seconds/progress, volume and brightness. Adjustable hide delay (300–3000 ms), default 850 ms.
- Bottom 20% of video excluded from gesture starts; gestures disabled when no video is visible.
- Ctrl+Alt+G toggles gesture handling; Ctrl+Alt+Up/Down adjusts seek step.
- Gesture actions logged through qInfo; no video decode pipeline modifications.

## Important limits / verification
- Windows EXE was not compiled or runtime-tested. Local CMake configuration previously stopped at missing MpvQtConfig.cmake.
- Centre double-click is controlled by the upstream Jellyfin web player; this source does not force pause/play from native C++.
- Mouse drag deliberately requires Alt and an explicit enable toggle to prevent accidental seeking in library pages.
- Brightness is mpv's video brightness adjustment; physical screen backlight is not changed.
- Touchscreen delivery depends on Qt/WebEngine event routing and requires device verification.
- These changes do not constitute all previously discussed Windows installer, localization and player enhancements being fully complete.
