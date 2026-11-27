# Mobile export notes

## Status
- Godot 4.7.2 stable + official export templates installed.
- Android SDK (platform-tools, build-tools 35.0.0, platform android-35) installed
  at `D:\bomberman clone\tools\android-sdk`.
- **APK built and signed:** `D:\bomberman clone\build\android\gridblast.apk`
  (28 MB, package `com.example.gridblast`, label `GridBlast`). It is a debug
  build; install with `adb install -r <apk>` on a device with USB debugging.
- iOS builds require macOS + Xcode and cannot be produced from this Windows
  laptop. The same Godot project exports to iOS when opened on a Mac.

## Android build (once the SDK is installed)
```bat
D:\bomberman clone\tools\godot\Godot_v4.7.2-stable_win64_console.exe ^
  --headless --path "D:\bomberman clone\game" ^
  --export-debug "Android" "D:\bomberman clone\build\android\gridblast.apk"
```

Required SDK pieces: `platform-tools`, `build-tools`, and `platforms;android-35`.
Godot reads the SDK path from `%APPDATA%\Godot\editor_settings-4.7.tres`:
```
export/android/android_sdk_path = "D:/bomberman clone/tools/android-sdk"
export/android/java_sdk_path = "C:/Program Files/Eclipse Adoptium/jre-17.0.15.6-hotspot/"
```

## Mobile-specific design already in the project
- On-screen D-pad + BOMB + MOUNT buttons (CanvasLayer, always visible).
- `gl_compatibility` renderer for broad mobile GPU support.
- Viewport stretch mode `canvas_items`, aspect `expand`, for varied screens.
- No external assets — all visuals are drawn procedurally and audio is
  synthesized, so the APK stays small and has no asset-licensing baggage.
- Single `_process(delta)` update + redraw, mirroring the original's frame loop.

## Before shipping
- Add a real app icon, splash screen, and your own art/audio.
- Set a unique `android/package_name` in `export_presets.cfg`.
- Use a release keystore (Godot can generate one) instead of the debug keystore.
- Test on a physical device for touch ergonomics and performance.
