# Saarank (सारांक)

*Your data's essence, offline.* · [हिन्दी](README.hi.md)

An open-source app that turns CSV and Excel files into dashboards on your own
device, with questions in English, Hindi and mixed Hindi-English. No server, no network.

**Platforms:** Android and macOS are tried out; Linux and Windows are built by CI
but not yet tried on a real machine. There is no web version.

**Status:** early development. There is no release yet.

## Screenshots

Using the made-up sales file in [`samples/`](samples/).

**Dashboard**

<img src="docs/screenshots/desktop-dashboard.png" width="800" alt="Dashboard">

**Rows**

<img src="docs/screenshots/desktop-rows.png" width="800" alt="Rows">

<p>
  <img src="docs/screenshots/phone-dashboard.png" width="260" alt="Dashboard on a phone">
</p>

<sub>Dashboard on a phone</sub>

## What works

- **Import:** CSV, TSV and Excel (`.xlsx`, `.xlsm`, `.xls`), every sheet of a
  workbook. Column types can be corrected before importing, and a key column chosen.
- **Search:** all columns or chosen ones, filters on several columns, saved views,
  and another sheet's columns matched on the key.
- **Edit and update:** edit rows, see the history of changes, and update from a
  newer file, choosing what happens where it would overwrite your edits.
- **Dashboards:** an automatic starter dashboard, several named dashboards per
  dataset, bar, line, pie, table and number tiles, split bars and filters.
- **Summaries:** a few sentences under each chart, in English or Hindi (chosen in
  Settings): total, highest, lowest, first-to-last change and unusual values.
- **Export:** a dashboard as PDF or PNG.
- **Questions:** typed in English, Hindi or mixed Hindi-English. They are read by
  word lists, not a model, so only set kinds of question work.

Not built yet: sending data to another device. See [PLAN.md](PLAN.md) and [docs/DATAGHAR_MERGE.md](docs/DATAGHAR_MERGE.md).

**Look:** built on [`sutra_ui`](https://github.com/subhn23/sutra_ui), like
[Kavach](https://github.com/subhn23/kavach). Fonts are IBM Plex (SIL OFL), icons Lucide (ISC).

To try it, import [the sample data](samples/).

## Your data

Imported data is stored encrypted, with a random key that the system holds
(Android keystore, macOS keychain, Windows credential protection, Linux keyring).
**If that key is lost, for example by uninstalling or resetting, the data cannot
be recovered.** That includes edits and dashboards, so keep your original files.
Exported PDF and PNG files are not encrypted.

On Linux a keyring must be unlocked, and building needs `libsecret-1-dev`. On
macOS an unsigned or locally signed build asks for your password after each
rebuild before it can read the key.

## Build

Needs Flutter (stable). For Android, also the Android SDK; the app runs on Android 10
or later. For desktop, use `flutter build macos`, `linux` or `windows`.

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
