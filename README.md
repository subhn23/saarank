# Saarank (सारांक)

*Your data's essence, offline.*

An open-source Android app that will turn CSV and Excel files into dashboards on the
phone, with questions in English, Hindi and mixed Hindi-English. No server, no network.

**Platforms:** Android and macOS are tried out; Linux and Windows are built by CI
but not yet tried on a real machine. There is no web version.

**Status:** early development. CSV and Excel (.xlsx) import, an automatic starter
dashboard you can edit, five chart types with filters, and typed questions in English,
Hindi and mixed Hindi-English. Questions are read by word lists, not a model, so only
set kinds of question work. See [PLAN.md](PLAN.md).

**Look:** built on [`sutra_ui`](https://github.com/subhn23/sutra_ui), like
[Kavach](https://github.com/subhn23/kavach). Fonts are IBM Plex (SIL OFL), icons Lucide (ISC).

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
