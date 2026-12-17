import 'package:flutter/foundation.dart' show kIsWeb;

import 'dart:async';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import 'native_store.dart' if (dart.library.js_interop) 'web_store.dart';

import 'store.dart';
import 'sync.dart';
import 'visit_form.dart';
import 'visuals.dart';

void main() => runApp(const Fieldly());

class Fieldly extends StatelessWidget {
  const Fieldly({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Fieldly',
    builder: !kIsWeb
        ? null
        : (context, child) => ColoredBox(
            color: const Color(0xffe3ece6),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: child,
              ),
            ),
          ),
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: green,
        primary: green,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarThemeData(
        backgroundColor: paper,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 56),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xffdce4df)),
        ),
      ),
    ),
    home: const Today(),
  );
}

class Today extends StatefulWidget {
  const Today({super.key});
  @override
  State<Today> createState() => _TodayState();
}

class _TodayState extends State<Today> {
  VisitStore? store;
  late DemoServer server;
  TabUpdates? tabs;
  late SyncEngine sync;
  StreamSubscription<List<ConnectivityResult>>? subscription;
  late final AppLifecycleListener lifecycle;
  Timer? midnight;
  List<VisitRow> visits = [];
  int pending = 0, revision = 0;
  DateTime date = DateTime.now();
  bool loading = true, error = false, signal = false, simulate = false;
  bool get online => signal && !simulate;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(
      onResume: () {
        if (store != null) {
          refresh();
          checkSignal();
          scheduleDay();
        }
      },
    );
    open();
  }

  Future<void> open() async {
    setState(() {
      loading = true;
      error = false;
    });
    try {
      final db = await openStore();
      if (!mounted) return;
      simulate = (await db.db.query('demo')).isNotEmpty;
      if (!mounted) return;
      store = db;
      server = DemoServer(db.db);
      tabs = TabUpdates(refresh);
      sync = SyncEngine(
        db,
        (row) async {
          if (!online) throw StateError('Offline');
          final ack = await server.send(row);
          if (!online) throw StateError('Interrupted');
          return ack;
        },
        () {
          if (mounted) {
            refresh();
            tabs?.notify();
          }
        },
      );
      scheduleDay();
      await refresh();
      if (!mounted) return;
      subscription = Connectivity().onConnectivityChanged.listen(
        setSignal,
        onError: (_) => checkSignal(),
      );
      await checkSignal();
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = true;
        });
      }
    }
  }

  void scheduleDay() {
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        refresh();
        scheduleDay();
      },
    );
  }

  Future<void> checkSignal() async {
    try {
      setSignal(await Connectivity().checkConnectivity());
    } catch (_) {
      setSignal([ConnectivityResult.none]);
    }
  }

  void setSignal(List<ConnectivityResult> values) {
    if (!mounted) return;
    setState(() => signal = values.any((v) => v != ConnectivityResult.none));
    sync.online = online;
    sync.run();
  }

  Future<void> refresh() async {
    if (!mounted) return;
    final token = ++revision;
    final now = DateTime.now();
    try {
      final rows = await store!.today(now);
      final count = await store!.pending();
      if (!mounted || revision != token) return;
      setState(() {
        visits = rows;
        pending = count;
        date = now;
        loading = error = false;
      });
    } catch (_) {
      if (mounted && revision == token) {
        setState(() {
          loading = false;
          error = true;
        });
      }
    }
  }

  @override
  void dispose() {
    lifecycle.dispose();
    subscription?.cancel();
    midnight?.cancel();
    tabs?.close();
    if (store != null) sync.dispose();
    super.dispose();
  }

  Future<void> add() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => VisitForm(store!)),
    );
    if (saved != true || !mounted) return;
    tabs?.notify();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text('Visit saved on this device'),
          duration: Duration(seconds: 2),
        ),
      );
    await refresh();
    sync.run();
  }

  Future<void> controls() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sync • Local demo',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.sync),
              title: Text(
                pending == 0 ? 'Check connection' : 'Retry all ($pending)',
              ),
              onTap: () => Navigator.pop(context, 1),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.signal_wifi_off),
              title: const Text('Simulate offline'),
              value: simulate,
              onChanged: (_) => Navigator.pop(context, 2),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.timer_outlined),
              title: const Text('Fail next upload'),
              value: server.failNext,
              onChanged: (_) => Navigator.pop(context, 3),
            ),
            SwitchListTile(
              title: const Text('Lose next response'),
              value: server.loseResponse,
              onChanged: (_) => Navigator.pop(context, 4),
            ),
            const Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'Demo sync stays on this device.',
                style: TextStyle(color: muted),
              ),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 2) {
      try {
        await store!.db.execute(
          simulate
              ? 'DELETE FROM demo'
              : 'INSERT OR IGNORE INTO demo VALUES(1)',
        );
        if (!mounted) return;
        setState(() => simulate = !simulate);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not change demo mode. Try again.'),
            ),
          );
        }
        return;
      }
    }
    if (choice == 4) {
      server.loseResponse = !server.loseResponse;
      return;
    }
    if (choice == 3) {
      server.failNext = !server.failNext;
      return;
    }
    await checkSignal();
    if (choice == 1 && mounted) {
      if (online) {
        await sync.run(retry: true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Offline. Visits will sync when connected.'),
          ),
        );
      }
    }
  }

  Future<void> details(VisitRow row) async {
    Uint8List? image;
    if (row['attached'] == 1) {
      try {
        image =
            (await store!.db.query(
                  'visits',
                  columns: ['photo'],
                  where: 'id=?',
                  whereArgs: [row['id']],
                )).single['photo']
                as Uint8List;
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not load photo. Try again.')),
          );
        }
      }
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (row['problem'] != null) Text(row['problem'] as String),
              Text(
                row['shop'] as String,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(outcomes[row['outcome'] as int].label),
              if (row['note'] != '')
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(row['note'] as String),
                ),
              if (image != null)
                Image.memory(
                  image,
                  errorBuilder: (_, _, _) => const Text('Photo unavailable'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final synced = visits.where((v) => v['synced'] != null).length;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.layers_rounded, color: green, size: 31),
            SizedBox(width: 7),
            Text(
              'Fieldly',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
                color: ink,
              ),
            ),
          ],
        ),
        actions: [
          if (store != null)
            TextButton.icon(
              onPressed: controls,
              icon: Icon(
                online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                size: 19,
              ),
              label: Text(
                simulate
                    ? 'Demo offline'
                    : online
                    ? 'Online'
                    : 'Offline',
              ),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Couldn’t read visits on this device.'),
                  TextButton(
                    onPressed: store == null ? open : refresh,
                    child: const Text('Try again'),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: () async {
                await refresh();
                await checkSignal();
                await sync.run(retry: true);
              },
              child: ListView(
                padding: const EdgeInsets.all(20),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SummaryCard(total: visits.length, synced: synced, date: date),
                  if (sync.storageError ||
                      pending > visits.length - synced ||
                      (!online && pending > 0))
                    TextButton.icon(
                      onPressed: controls,
                      icon: const Icon(Icons.info_outline, size: 18),
                      label: Text(
                        sync.storageError
                            ? 'Sync paused • Tap to retry'
                            : '$pending waiting across all days • Saved locally',
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 24, bottom: 14),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Today’s visits',
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                              color: ink,
                              letterSpacing: -.6,
                            ),
                          ),
                        ),
                        if (online && pending > 0)
                          TextButton(
                            onPressed: () => sync.run(retry: true),
                            child: const Text('Sync now'),
                          ),
                      ],
                    ),
                  ),
                  if (visits.isEmpty) const EmptyDay(),
                  for (final row in visits)
                    VisitTile(
                      row: row,
                      active: row['id'] == sync.active,
                      open: () => details(row),
                    ),
                ],
              ),
            ),
      bottomNavigationBar: store == null
          ? null
          : ActionBar(
              label: 'Log a visit',
              icon: Icons.add_rounded,
              action: add,
            ),
    );
  }
}
