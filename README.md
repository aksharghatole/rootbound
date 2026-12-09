# Rootbound

A turn-based survival game about being a tree. Choose deeper roots, a taller trunk or more leaves each season, survive hazards, and reach Season 12 to unlock the next seed.

## Play

Android (portrait), built with Godot 4.3 and GDScript.

- [Download the M8 debug APK](https://github.com/aksharghatole/rootbound/releases/tag/m8-debug-1).
- For development, open `project.godot` in Godot 4.3.

## Development

Run the headless import and regression suite on Linux or Codespaces:

```sh
bash scripts/check.sh
```

Set `GODOT_BIN` if the executable is not named `godot`.

To build a debug APK in Codespaces:

```sh
bash scripts/setup_android_sdk.sh
bash scripts/build_android.sh
```

Output: `build/rootbound.apk`. The Android build workflow also produces a downloadable debug APK artifact after successful headless checks and signature verification. See [Actions](https://github.com/aksharghatole/rootbound/actions) and the [device checklist](docs/android_test_checklist.md). CI uses a temporary debug signing key; existing APKs signed with another key cannot be updated in place. Do not uninstall an existing installation without considering its local save data.

### M9 device-test preview
The [Android debug APK workflow](https://github.com/aksharghatole/rootbound/actions/workflows/android-debug.yml) verifies packaged seed/event data, the APK signature and checksum. Maintainers can manually run it on `main` with `publish_preview` enabled to publish the one-time `m9-debug-1` prerelease. Existing releases are never overwritten. This preview is not a production-signed or device-certified build.

## Status

The M8 debug APK remains the latest public release. M9 safe-area integration and automated Android package checks are implemented and passing in CI, but the milestone is **not complete**: physical Android verification of display cutouts, touch behavior and audio is still outstanding. Follow the [M9 device checklist](docs/android_test_checklist.md) and record results in [issue #9](https://github.com/aksharghatole/rootbound/issues/9) before declaring M9 complete or publishing the one-time M9 preview.

## License

MIT — see `LICENSE`.
