# Saarank (सारांक)

*Your data's essence, offline.*

An open-source Android app that will turn CSV and Excel files into dashboards on the
phone, with questions in English, Hindi and mixed Hindi-English. No server, no network.

**Status:** CSV import and column detection work. Charts are not built yet. Excel files are
not supported yet. See [PLAN.md](PLAN.md).

## Build

Needs Flutter (stable) and the Android SDK. Android 10 or later.

```sh
flutter pub get
flutter test
flutter build apk --release
tool/check_offline.sh
```

For smaller downloads, build one APK per processor type with `--split-per-abi`.

The release build is currently signed with the debug key and is not for distribution.

## Licence

Apache-2.0. See [LICENSE](LICENSE).
