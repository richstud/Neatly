import 'package:flutter/material.dart';

import '../services/native.dart';
import '../services/scan_store.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

class HomeScreen extends StatefulWidget {
  final void Function(int tab) onGo;
  const HomeScreen({super.key, required this.onGo});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _total = 0;
  int _free = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final s = await Native.storage();
      if (!mounted) return;
      setState(() {
        _total = s.total;
        _free = s.free;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final used = _total - _free;
    final pct = _total == 0 ? 0.0 : used / _total;
    final full = pct >= 0.85;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Neatly'),
        actions: [
          IconButton(
            tooltip: 'Android storage settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: Native.openStorageSettings,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Card(
              elevation: 0,
              color: cs.surfaceContainerLow,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    SizedBox(
                      width: 190,
                      height: 190,
                      child: Stack(alignment: Alignment.center, children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: pct,
                            strokeWidth: 16,
                            strokeCap: StrokeCap.round,
                            backgroundColor: cs.surfaceContainerHighest,
                            color: full ? cs.error : cs.primary,
                          ),
                        ),
                        Column(mainAxisSize: MainAxisSize.min, children: [
                          Text('${(pct * 100).round()}%',
                              style: Theme.of(context)
                                  .textTheme
                                  .displaySmall
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          Text('storage used', style: TextStyle(color: cs.onSurfaceVariant)),
                        ]),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    Text('${formatBytes(_free)} free of ${formatBytes(_total)}',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            InfoCard(
              icon: full ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded,
              warning: full,
              title: full ? 'Storage is almost full' : 'Your phone has healthy free space',
              body: full
                  ? 'When storage goes above 85%, phones slow down and apps start lagging. '
                      'Free up some space to keep things running smoothly.'
                  : 'Keep at least 15% free so your phone stays smooth. '
                      'A quick clean once a month is plenty.',
            ),
            const SizedBox(height: 12),
            ActionTile(
              icon: Icons.cleaning_services_rounded,
              title: 'Find junk files',
              subtitle: 'Duplicate photos, old screenshots, chat media, big videos',
              onTap: () => widget.onGo(1),
            ),
            ActionTile(
              icon: Icons.apps_rounded,
              title: 'App caches & unused apps',
              subtitle: 'See which apps take the most space',
              onTap: () => widget.onGo(2),
            ),
            ActionTile(
              icon: Icons.alarm_rounded,
              title: 'Reminders',
              subtitle: 'Bills, medicines, meetings, birthdays',
              onTap: () => widget.onGo(3),
            ),
            ListenableBuilder(
              listenable: ScanStore.instance,
              builder: (ctx, _) {
                final s = ScanStore.instance;
                if (!s.scanned) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Card(
                    elevation: 0,
                    color: cs.surfaceContainerLow,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('What is using your space',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 10),
                        _row(Icons.image_outlined, 'Photos', s.photoBytes),
                        _row(Icons.movie_outlined, 'Videos', s.videoBytes),
                        _row(Icons.forum_outlined, 'Chat media (included above)', s.chatBytes),
                        const Divider(height: 24),
                        _row(Icons.auto_delete_outlined, 'Can be freed', s.junkBytes, bold: true),
                      ]),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Center(
              child: Text('Built by GrowWWW',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String label, int bytes, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
          Text(formatBytes(bytes),
              style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
        ]),
      );
}
