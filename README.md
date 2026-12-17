# Fieldly

Log shop visits without signal. Each visit stays on the phone and shows whether the demo endpoint has acknowledged it.

[Watch the offline demo](docs/fieldly.mp4)

<img src="docs/today.png" width="260" alt="Today’s visits"> <img src="docs/form.png" width="260" alt="Log a visit">

## Run

Install Flutter with Dart 3.14 or later and start an iOS simulator or Android emulator. From the repository root run

```sh
cd Fieldly && flutter run
```

Select a mobile target if prompted. No API keys or backend setup are needed. The generated web scaffold is unsupported.

## Try an outage

1. Tap the cloud at the top right and enable **Simulate offline**.
2. Log a shop and outcome. Add a note or a photo if you like. On a simulator use the photo library.
3. Close and reopen the app. The pending visit and offline setting survive. Tap the visit to inspect the note and photo.
4. Turn off **Simulate offline** with a connection available. Watch the ring fill as uploads finish.
5. Enable **Fail next upload** and log another visit. The first attempt fails. The app automatically retries after five seconds. Pull down to retry immediately.

## Design

```mermaid
flowchart LR
    Form -->|Atomic insert| SQL[(SQLite)]
    SQL -->|Local day| Today
    SQL -->|All unsynced days| Worker
    Worker -->|Stable UUID| Stub[Demo endpoint]
    Stub -->|Receipt| Worker
    Worker -->|Acknowledgement or retry time| SQL
```

- [VisitStore](Fieldly/lib/store.dart) saves the visit, optional compressed image and pending state in one insert. The form confirms only after commit. A failed save leaves input in place. The list query skips photo bytes.
- [SyncEngine](Fieldly/lib/sync.dart) serializes upload attempts and coalesces competing triggers. A null acknowledgement means outstanding, including during upload. An interrupted worker leaves no stuck in-progress flag. Backoff doubles from five seconds to five minutes and survives restarts. The demo treats upload errors as transient.
- [Today](Fieldly/lib/main.dart) reloads local data after writes and when the date changes. The day is the local date at capture. App startup, resume, connectivity events, saves, manual retries and a foreground timer wake the worker.
- Demo receipts are unique by visit UUID. A lost response can cause another request, but only one receipt. **Synced means accepted by a local stub.** It stores the receipt on the same phone. There is no remote backup, and deleting app data removes visits.

## Check

From Fieldly run

```sh
flutter analyze
flutter test
flutter test integration_test/visit_test.dart
```

The integration test uses an online mobile emulator and creates a sample visit. Use a disposable simulator. The database tests use temporary files and an injectable clock.

## What I would change next

Replace the stub with an authenticated idempotent upload service that acknowledges both visit and photo. Keep the same local queue, distinguish permanent validation errors from outages, and schedule background work through the OS. Today retries resume when the app runs again.
