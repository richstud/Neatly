import 'package:flutter/material.dart';

import '../services/native.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

class AppsScreen extends StatefulWidget {
  const AppsScreen({super.key});

  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

enum _View { cache, size, unused }

class _AppsScreenState extends State<AppsScreen> with WidgetsBindingObserver {
  bool? _access;
  bool _loading = false;
  List<AppInfo> _apps = [];
  _View _view = _View.cache;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // User may come back from Settings after granting access or clearing a cache.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final access = await Native.hasUsageAccess();
    if (!mounted) return;
    setState(() => _access = access);
    if (!access || _loading) return;
    setState(() => _loading = true);
    try {
      final apps = await Native.listApps();
      if (mounted) setState(() => _apps = apps);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<AppInfo> get _list {
    final list = [..._apps];
    switch (_view) {
      case _View.cache:
        list.sort((a, b) => b.cacheBytes.compareTo(a.cacheBytes));
        return list.where((a) => a.cacheBytes > 0).toList();
      case _View.size:
        list.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
        return list;
      case _View.unused:
        final cutoff = DateTime.now().subtract(const Duration(days: 30));
        final unused = list
            .where((a) => !a.system && (a.lastUsed == null || a.lastUsed!.isBefore(cutoff)))
            .toList()
          ..sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
        return unused;
    }
  }

  void _clearCache(AppInfo a) {
    Native.openAppInfo(a.package);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      content: Text('In ${a.name}\'s settings tap Storage → Clear cache. '
          'Do not tap "Clear data" unless you want to reset the app.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Apps')),
      body: switch (_access) {
        null => const Center(child: CircularProgressIndicator()),
        false => ListView(padding: const EdgeInsets.all(16), children: [
            InfoCard(
              icon: Icons.query_stats_rounded,
              title: 'Allow usage access',
              body: 'To show how much cache each app holds and which apps you have not opened '
                  'in a while, Android needs you to turn on "Usage access" for Neatly. '
                  'This information never leaves your phone.',
              action: FilledButton.icon(
                onPressed: Native.openUsageAccess,
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Open settings'),
              ),
            ),
          ]),
        true => Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SegmentedButton<_View>(
                segments: const [
                  ButtonSegment(value: _View.cache, label: Text('Cache'), icon: Icon(Icons.layers_clear_outlined)),
                  ButtonSegment(value: _View.size, label: Text('Biggest'), icon: Icon(Icons.sd_storage_outlined)),
                  ButtonSegment(value: _View.unused, label: Text('Unused'), icon: Icon(Icons.bedtime_outlined)),
                ],
                selected: {_view},
                onSelectionChanged: (s) => setState(() => _view = s.first),
              ),
            ),
            if (_view == _View.cache && _apps.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  'Total app cache: ${formatBytes(_apps.fold(0, (a, b) => a + b.cacheBytes))}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            if (_view == _View.unused)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text('Apps you have not opened in the last 30 days.',
                    style: TextStyle(color: cs.onSurfaceVariant)),
              ),
            Expanded(
              child: _loading && _apps.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                        itemCount: _list.length,
                        itemBuilder: (ctx, i) => _tile(_list[i], cs),
                      ),
                    ),
            ),
          ]),
      },
    );
  }

  Widget _tile(AppInfo a, ColorScheme cs) {
    final subtitle = switch (_view) {
      _View.cache => 'Cache ${formatBytes(a.cacheBytes)}',
      _View.size => 'App ${formatBytes(a.appBytes)} · Data ${formatBytes(a.dataBytes)}',
      _View.unused => a.lastUsed == null
          ? 'No recent use · ${formatBytes(a.totalBytes)}'
          : 'Last used ${formatAgo(a.lastUsed!)} · ${formatBytes(a.totalBytes)}',
    };
    return Card(
      elevation: 0,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: cs.primaryContainer,
          child: Text(a.name.isEmpty ? '?' : a.name[0].toUpperCase(),
              style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.w700)),
        ),
        title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle),
        trailing: _view == _View.unused
            ? OutlinedButton(onPressed: () => Native.uninstall(a.package), child: const Text('Uninstall'))
            : FilledButton.tonal(onPressed: () => _clearCache(a), child: const Text('Clear')),
        onTap: () => Native.openAppInfo(a.package),
      ),
    );
  }
}
