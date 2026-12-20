# FieldTrack – Field Visit Logger

FieldTrack lets field agents record shop visits on Android and iOS with intermittent or unavailable connectivity. A visit is saved in SQLite before the app returns to the dashboard. Synchronization runs independently and can pick up visits recorded on earlier days.

## Features

- Today's Visits shows the local date, connection status, total/synced/unsynced counts, and the newest visits first.
- Log Visit validates the shop name and outcome, accepts optional notes, and saves offline.
- Each visit shows its sync status. Automatic retries use persisted backoff, and **Sync now** can retry immediately while connected.

## Demo video

[Watch the FieldTrack demo (MP4)](demo/fieldtrack_demo.mp4) · [View the thumbnail](demo/thumbnail.png)

Recorded on a Samsung SM-X115 Android tablet. The demo shows visits saved online and offline, SQLite persistence after a force-stop, automatic sync after reconnection, and a simulated failure followed by a successful retry. It ends with all three visits marked **Synced**.

Open the MP4 directly or download it and play it locally if GitHub displays a file page.

## Getting started

Use Flutter 3.47 with Dart 3.13, the Android SDK, and an Android emulator or device. Android Studio's bundled JDK works for this project. For iOS, use macOS with Xcode and an iOS 15 or newer simulator or device. Run `flutter doctor` to check your toolchain and `flutter devices` to check your target.

From the repository root:

```sh
flutter pub get
flutter run
```

If Flutter lists multiple targets, use `flutter run -d <device-id>`.

## Architecture

GetX handles routing, controller lifecycle and reactive screen state. Constructor injection wires the controllers to one repository, one network monitor and one sync worker. The worker depends on a small queue interface and an injectable API. Material 3 supplies the UI, sqflite persists visits, connectivity_plus reports network interfaces, uuid generates visit IDs, and path joins the platform database directory with the filename.

```text
lib/
  main.dart                 Service lifetimes and GetX bindings
  app/                      Route names and Material 3 theme
  data/                     Visit model, SQLite, repository and sync services
  presentation/
    controllers/            Dashboard and form ViewModels
    screens/                Today's Visits and Log Visit
    widgets/                Shared status badge
test/
  sync_service_test.dart    Deterministic sync and retry tests
```

## Offline storage

SQLite is the source of truth. The repository emits change notifications after committed writes, and the dashboard queries SQLite again. Dashboard counts and ordering apply to today's visits. The date filter uses the device's local midnight and the following local midnight, including days with daylight-saving changes.

| Column | SQLite type | Purpose |
| --- | --- | --- |
| `id` | `TEXT PRIMARY KEY` | UUID and submission idempotency key |
| `shop_name`, `outcome`, `note` | `TEXT NOT NULL` | Visit details. An omitted note is stored as an empty string. |
| `created_at` | `INTEGER NOT NULL` | Creation time in epoch milliseconds |
| `sync_status` | `TEXT NOT NULL` | `pending`, `syncing`, `synced`, or `failed` |
| `retry_count` | `INTEGER NOT NULL` | Failed attempts, retained after success |
| `last_attempt_at`, `next_retry_at` | Nullable `INTEGER` | Attempt and retry timestamps in epoch milliseconds |

The database is versioned. It indexes the creation timestamp and the sync queue. Synchronization updates only the sync columns and retains the visit if a request fails.

## Synchronization and retries

1. The form prevents concurrent saves and uses one UUID per draft. Repeating a save after an uncertain local error leaves the first committed row intact. A successful local save immediately returns the agent to the dashboard.
2. Startup, a new visit, reconnection, app resume, manual sync, and a retry deadline can wake the same worker. Overlapping triggers share a worker. The worker processes eligible rows sequentially, oldest first.
3. The worker commits `syncing` and `last_attempt_at` before submission. If the device goes offline during that write, the worker restores the row's previous sync state. A successful response commits `synced`. An API exception or a timeout commits `failed` with the next retry time. The request deadline is 10 seconds. The retry delay starts at 5 seconds, doubles on each failure, and caps at 5 minutes.
4. Startup recovery returns interrupted `syncing` rows to `pending`. Stored failed rows become eligible when their deadlines pass. A failed row missing its deadline is eligible immediately. While online, a single timer wakes the worker at the earliest deadline. **Sync now** can bypass the delay for failed rows. A known offline state pauses new API attempts until the device reconnects.
5. Every attempt uses the same UUID. The fake API enforces the deadline before processing a timed-out request and deduplicates accepted keys for the lifetime of that API instance.

The online badge reports that the device has a network interface. Requests can still fail on a captive portal or during an outage. [Connectivity plugin behavior](https://pub.dev/packages/connectivity_plus/versions/6.1.5)

## Demonstrate failure and retry

Run the app with one simulated failure per visit:

```sh
flutter run --dart-define=FAKE_API_FAILURES=1
```

1. Enable airplane mode and turn off Wi-Fi if it remains enabled. Log a visit and confirm it appears as **Pending**.
2. Stop the app process and reopen it while offline. The saved visit should still be present.
3. Restore connectivity. The visit enters **Syncing**, then **Failed** after its first simulated request.
4. Wait about five seconds for automatic retry, or select **Sync now** as soon as the failure is visible. The next attempt should mark the visit **Synced**.

Omit the flag for successful requests by default. Use a higher count to see several retries. The fake API starts a fresh failure budget per visit when the app process restarts, including for visits still queued from an earlier run.

## Tests

```sh
dart format .
flutter analyze
flutter test
```

The test suite uses an in-memory queue, deterministic API responses and a controllable clock and scheduler. It covers successful submission, automatic and manual retry, persisted deadlines across worker restarts, interrupted attempts, a disconnect just before submission, a missing retry deadline, overlapping triggers, and timeouts without late acceptance. It also checks that a failed local acknowledgement retries the same accepted UUID. The tests run without a network, device, or SQLite plugin instance. The Android emulator smoke check uses the real sqflite plugin to confirm that an offline visit survives a force-stop and syncs after reconnection.

## Decisions and limitations

- The SQLite row is both the visit record and the sync queue entry. This keeps the local write atomic and the assessment small.
- The fake API runs locally and stores accepted IDs in memory. A production API adapter would need to enforce request deadlines and a server would need to persist idempotency keys.
- Automatic sync needs a running app process. Mobile OS suspension can delay timer callbacks, and a terminated app resumes synchronization on its next launch.
- Runtime verification covers Android. The iOS scaffold requires verification on macOS. The Android release build uses development signing for assessment runs.
- One improvement would be a backend endpoint that stores visits and their idempotency keys in a single transaction. A retry after an ambiguous timeout or app restart could then confirm the original result across devices and processes.

## How Codex was used

Codex turned the assessment brief into the app structure, implemented the two screens and offline sync workflow, wrote the deterministic tests, and ran the local verification commands.
