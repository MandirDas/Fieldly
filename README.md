# Fieldly

Log shop visits without signal. Each visit stays on the device and shows whether the demo endpoint has acknowledged it.

[Watch the offline demo](docs/fieldly.mp4)

<img src="docs/today.png" width="260" alt="Today’s visits"> <img src="docs/form.png" width="260" alt="Log a visit">

## Run

Install Flutter with Dart 3.14 or later and start an iOS simulator or Android emulator. From the repository root run

```sh
cd Fieldly && flutter run
```

Select a mobile target if prompted. No API keys or backend setup are needed. The mobile app uses native SQLite.

## Web and PWA

Use Flutter 3.50.0, Node.js 22.14+ and Python 3. From the repository root run

```sh
bash Fieldly/tool/build.sh
python3 -m http.server 8154 --directory Fieldly/build/web
```

Open http://localhost:8154 online first. In Chrome, use Install Fieldly in the browser menu. On iOS use Safari → Share → Add to Home Screen. Open the installed app online once before going offline.

The web build uses SQLite WebAssembly with IndexedDB. A service worker caches the release files, including the renderer, fonts and database runtime. Updates activate after all old tabs close. The development server from Flutter does not generate this offline cache.

To verify offline startup in Chrome, wait until the service worker is active under DevTools → Application. Set Network to Offline, reload, save a visit and reload again. The visit should remain pending. Restore the network and check that it syncs.

<img src="docs/offline.png" width="260" alt="Garden Store pending after offline reload"> <img src="docs/synced.png" width="260" alt="Garden Store synced after reconnecting">

Browser storage is scoped to a site and browser profile. Preview URLs have separate databases. Clearing site data or browser storage eviction can remove visits. Use a regular browser profile.

## GitHub → Vercel

Import the GitHub repository into Vercel with the repository root as the project directory and Other as the framework. The root [vercel.json](vercel.json) runs the [build script](Fieldly/tool/build.sh) and serves Fieldly/build/web over HTTPS. Use main for production. No secrets or environment variables are required by the app.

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
- Demo receipts are unique by visit UUID. A lost response can cause another request, but only one receipt. **Synced means accepted by a local stub.** It stores the receipt on the same device. There is no remote backup, and deleting app data removes visits.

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
