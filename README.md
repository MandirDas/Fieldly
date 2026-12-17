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

The first save requests persistent storage where supported. Browsers may decline. A quota estimate helps detect insufficient space before writing. If saving fails, the form stays open for retry. Browser storage is scoped to a site and browser profile. Preview URLs have separate databases. Clearing site data or browser storage eviction can remove visits. Use a regular browser profile.

## GitHub → Vercel

Import the GitHub repository into Vercel with the repository root as the project directory and Other as the framework. The root [vercel.json](vercel.json) runs the [build script](Fieldly/tool/build.sh) and serves Fieldly/build/web over HTTPS. Use main for production. No secrets or environment variables are required by the app.

## Try an outage

1. Tap the cloud at the top right and enable **Simulate offline**.
2. Log a shop and outcome. Add a note or a photo if you like. On a simulator use the photo library.
3. Close and reopen the app. The pending visit and offline setting survive. Tap the visit to inspect the note and photo.
4. Turn off **Simulate offline** with a connection available. Watch the ring fill as uploads finish.
5. Enable **Fail next upload** and log another visit. The first attempt fails. The app automatically retries after one to five seconds. Pull down to retry immediately.

6. Enable **Lose next response** to simulate a server commit followed by a dropped acknowledgement. The retry must match the stored receipt.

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
- [SyncEngine](Fieldly/lib/sync.dart) serializes upload attempts and coalesces competing triggers. A null acknowledgement means outstanding, including during upload. Each upload claims its row atomically for 30 seconds. Only the current token can finish the claim. Tabs sharing the SQLite database can process different visits. BroadcastChannel signals other tabs to refresh without transmitting shop details. A crashed worker’s claim expires without manual intervention.
- Transient failures retry with randomized delays starting at one second. The upper bound doubles from five seconds to five minutes. A server retry delay can extend that window. Permanent rejections and conflicting acknowledgements pause automatic retries for the affected visit. Tap it to see the reason. Manual retry rechecks outstanding visits.
- [Today](Fieldly/lib/main.dart) reloads local data after writes and when the date changes. The day is the local date at capture. App startup, resume, connectivity events, saves, manual retries and a foreground timer wake the worker.
- Demo receipts store the immutable fields, photo hash, SHA-256 payload digest and acceptance time. The worker checks both ID and digest before marking a visit synced. Version 1 receipts only have an ID and acquire a digest on first replay. A lost response can cause another request, but only one receipt. **Synced means accepted by a local stub.** It stores the receipt on the same device. There is no remote backup, and deleting app data removes visits.

## Check

From Fieldly run

```sh
flutter analyze
flutter test
flutter test integration_test/visit_test.dart
```

The integration test uses an online mobile emulator and creates a sample visit. Use a disposable simulator. The database tests use temporary files and an injectable clock. They cover upgrades, expired claims, stale acknowledgements, conflicting payloads and 100 visits with seeded failures.

## What I would change next

Replace the stub with an authenticated idempotent upload service that acknowledges both visit and photo. Keep the same local queue, and schedule background work through the OS. Today retries resume when the app runs again.
