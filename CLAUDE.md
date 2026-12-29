# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

顺手记 is an offline-first Flutter ledger for Android and iOS. It uses Simplified Chinese (`zh_CN`), RMB and the device’s local calendar. The [Stitch archive](docs/stitch/README.md) is a design reference. The app bundles numeric fonts and category SVGs and needs no backend or Stitch credentials. WebDAV uploads are optional and scoped to the book the user configured.

## Development commands

Run from the repository root. [README.md](README.md) records Flutter 3.47.8 stable, Dart 3.13.7 and Android SDK 36. Resolve dependencies before using `--no-pub`.

```powershell
flutter pub get
```

```powershell
flutter run --no-pub
```

Check formatting without rewriting files.

```powershell
dart format --output=none --set-exit-if-changed lib test
```

Repository-wide analysis includes Dart acceptance scripts under `docs/用户体验验收/`.

```powershell
flutter analyze --no-pub
```

To isolate the application and its default test suite, scope analysis to those directories.

```powershell
flutter analyze --no-pub lib test
```

If a proxy intercepts the Flutter test runner’s WebSocket, bypass loopback in the current PowerShell session before testing.

```powershell
$env:NO_PROXY = "$env:NO_PROXY,127.0.0.1,localhost,::1"
```

Run the default suite under `test/`, one file, or one named test. `--plain-name` matches a substring.

```powershell
flutter test --no-pub -r expanded
```

```powershell
flutter test --no-pub test/ledger_test.dart
```

```powershell
flutter test --no-pub test/ledger_test.dart --plain-name '精确分、格式和非法输入'
```

Build the Android APK and optionally verify its contents and signature. The checker uses `ANDROID_HOME` or accepts `--sdk` with the SDK path. Use `--log` to keep the result separate from the archived verification logs.

```powershell
flutter build apk --release --no-pub
```

```powershell
python -I -X utf8 tool/check_apk.py --log build/release-apk.log
```

`build/app/outputs/flutter-apk/app-release.apk` uses the debug signing key for local verification. Store distribution requires separate signing. Kotlin incremental compilation is disabled in [android/gradle.properties](android/gradle.properties) because the Windows checkout and Pub cache can be on different drives. iOS builds require macOS and Xcode.

## State and navigation

- Keep [the dependency checks](test/layers_test.dart) green: `domain` is pure Dart. `data` handles I/O and native adapters, `application` coordinates these operations, `presentation` uses application and domain only, and `app` wires up the shell. Keep standalone tools independent of Flutter.

- [Startup](lib/app/ledger_app.dart) loads `Catalog` from `assets/categories.json` before `LedgerStore.open` can create or validate a `Book`. A fresh install creates an empty 家庭账本. Each book owns its transactions, two-level categories and monthly budget. Zero budget means unset.
- [LedgerStore](lib/application/ledger_store.dart) is the shared `ChangeNotifier` injected into `LedgerApp`. Mutations produce validated `Book` copies. `_commit` serializes writes through [LedgerFile](lib/data/local/ledger_file.dart), which flushes `ledger.json.new` and renames it before publishing state and notifying listeners. Pass the captured `bookId` on delayed saves and deletes so a book switch cannot redirect them.
- [AppShell](lib/app/app_shell.dart) keys the page subtree by book ID to reset filters on switch. 记一笔 pushes a route. Overview and analytics open 明细 by passing a [BillsQuery](lib/domain/filter.dart) to the shell, which keeps the source page `Offstage` so Back restores the selected period, view and scroll position. All four analytics views share [AnalyticsReport](lib/domain/report.dart); keep colors and widgets out of those calculations.
- [EntryPage](lib/presentation/entry/entry_page.dart) shares one [Keypad](lib/presentation/entry/keypad.dart) controller between the amount field and on-screen keys. The field uses `TextInputType.none`, so Android hardware input also relies on `MainActivity.onCreate` focusing the Flutter view. The entry queue shows transactions already saved during this visit. Editing preserves the ID, while 再记一笔 creates a new one.

## Data and compatibility

- [lib/domain/ledger.dart](lib/domain/ledger.dart) validates every `Book`. `Tx.cents` stores a positive integer amount in fen. `income` determines direction and must match the leaf category. Use `parseCents` and `decimal` for text conversion.
- `wallStamp` and `parseWall` preserve local clock readings across time zones. `DateSpan` includes the start and end days. Overview sets `BillsQuery.currentMonth` so [BillsPage](lib/presentation/bills/bills_page.dart) recalculates month-to-date when the shell refreshes at midnight or on resume.
- `Catalog.load` derives IDs such as `group0.1` from array positions in [assets/categories.json](assets/categories.json). Preserve existing positions when changing the asset. Saved rows, icon lookups, meal defaults, overview groups and analytics depend on those IDs. Users can reorder or rename categories within a book without changing IDs.
- The private plaintext `ledger.json` stores **all books and the active ID in v2**. Only opening the local ledger through `LedgerStore.open` migrates local v1 data. It snapshots the original demo book before removing exact matches for legacy samples. Explicit imports and restores skip this cleanup.
- [Backup.preview](lib/domain/backup.dart) validates the whole file and prepares both outcomes. Merge preserves local rows and records conflicts via `Tx.conflictOf`. Replacement keeps the target book ID but replaces **all rows**, even for a single-year export. Single-book JSON v1 also restores budget, categories and icons. CSV preserves those settings and adds missing categories by name.
- [Settings](lib/presentation/settings/settings_page.dart) requests a second confirmation. [BackupActions](lib/application/backup_actions.dart) takes a full snapshot before replacement. Both modes call `store.replace` with the original `Book` as `expected` to reject stale previews.
- Private snapshots disappear on uninstall. To save an external copy, Android calls `saveCopy` over `shunshou/backup`. [MainActivity.kt](android/app/src/main/kotlin/com/shunshou/shunshou_ledger/MainActivity.kt) uses MediaStore on Android 10+ and the document picker on older devices. iOS uses `file_picker`.
- Start [daily checks](lib/application/backup_controller.dart) only from the foreground lifecycle in `AppShell`, never from a timer or an edit. Retain seven local automatic snapshots per book; never prune manual, migration, pre-restore or remote files. Keep credentials in secure storage. Sharing a file to a client does not prove an upload.

## Test and design references

Load `Catalog` in `setUpAll` before constructing books. [test/journey_test.dart](test/journey_test.dart) shows widget tests with `LedgerStore.memory()` and `LedgerApp`. For migration, persistence and restart tests, open a temporary directory as in [test/first_launch_test.dart](test/first_launch_test.dart). Legacy sample data lives in [test/legacy_fixture.dart](test/legacy_fixture.dart).

For UI or reporting changes, consult [设计与交互](docs/设计与交互.md) for interaction rules and calculation definitions and [lib/presentation/shared/ui.dart](lib/presentation/shared/ui.dart) for shared styles, dialogs and sheets.

For [user acceptance](docs/用户体验验收/01-用户使用路径/验收计划.md), [accept.py](docs/用户体验验收/04-自动化验收脚本/accept.py) runs `test/` plus the Dart scripts beside it and writes a report under `05-验收执行记录/`. Use synthetic data with [android_walk.py](docs/用户体验验收/04-自动化验收脚本/android_walk.py) for the isolated `.uat…` package. The [MuMu script](tool/mumu_check.py) targets the regular `com.shunshou.shunshou_ledger` installation.
