import 'package:flutter/material.dart';

import '../services/native.dart';
import '../services/scan_store.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'review_screen.dart';

class CleanScreen extends StatefulWidget {
  const CleanScreen({super.key});

  @override
  State<CleanScreen> createState() => _CleanScreenState();
}

class _CleanScreenState extends State<CleanScreen> {
  bool? _hasPerm;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final ok = await Native.hasMediaPermission();
    if (mounted) setState(() => _hasPerm = ok);
  }

  Future<void> _ask() async {
    final ok = await Native.requestMediaPermission();
    if (!mounted) return;
    setState(() => _hasPerm = ok);
    if (ok) {
      ScanStore.instance.scan();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Neatly needs "Allow all" photo & video access to find junk. '
              'You can change this in Settings → Apps → Neatly → Permissions.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Clean')),
      body: ListenableBuilder(
        listenable: ScanStore.instance,
        builder: (ctx, _) => _body(ctx, ScanStore.instance),
      ),
    );
  }

  Widget _body(BuildContext context, ScanStore s) {
    final cs = Theme.of(context).colorScheme;

    if (_hasPerm == null) return const Center(child: CircularProgressIndicator());

    if (_hasPerm == false) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        InfoCard(
          icon: Icons.photo_library_outlined,
          title: 'Allow access to photos & videos',
          body: 'Neatly looks through your photos and videos on this phone to find duplicates, '
              'old screenshots and large files. Nothing is uploaded — everything stays on your phone.',
          action: FilledButton.icon(
            onPressed: _ask,
            icon: const Icon(Icons.lock_open_rounded),
            label: const Text('Allow access'),
          ),
        ),
      ]);
    }

    if (s.scanning) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 64, height: 64, child: CircularProgressIndicator(strokeWidth: 6)),
          const SizedBox(height: 20),
          Text(s.status, style: const TextStyle(fontSize: 16)),
        ]),
      );
    }

    if (!s.scanned) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        const SizedBox(height: 40),
        Icon(Icons.cleaning_services_rounded, size: 96, color: cs.primary),
        const SizedBox(height: 16),
        const Text('Find what is wasting space',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text('Nothing is deleted without your approval.',
            textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
        const SizedBox(height: 24),
        Center(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16)),
            onPressed: s.scan,
            icon: const Icon(Icons.search_rounded),
            label: const Text('Scan phone', style: TextStyle(fontSize: 16)),
          ),
        ),
        if (s.error != null) ...[
          const SizedBox(height: 16),
          Text(s.error!, textAlign: TextAlign.center, style: TextStyle(color: cs.error)),
        ],
      ]);
    }

    return RefreshIndicator(
      onRefresh: s.scan,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Card(
          elevation: 0,
          color: cs.primaryContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('You can free up', style: TextStyle(color: cs.onPrimaryContainer)),
              Text(formatBytes(s.junkBytes),
                  style: TextStyle(
                      color: cs.onPrimaryContainer, fontSize: 40, fontWeight: FontWeight.w800)),
              Text('Tap a group to review before deleting.',
                  style: TextStyle(color: cs.onPrimaryContainer)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        for (final c in s.categories)
          ActionTile(
            icon: c.icon,
            title: c.title,
            subtitle: c.items.isEmpty
                ? 'Nothing found'
                : '${c.items.length} files · ${formatBytes(c.bytes)}',
            onTap: c.items.isEmpty
                ? null
                : () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => ReviewScreen(categoryKey: c.key))),
          ),
        const SizedBox(height: 8),
        const InfoCard(
          icon: Icons.info_outline_rounded,
          title: 'About app caches',
          body: 'Android does not allow any app to wipe other apps\' caches in one tap. '
              'Use the Apps tab to see which apps hold the most cache and clear them in two taps.',
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton.icon(
              onPressed: s.scan, icon: const Icon(Icons.refresh), label: const Text('Scan again')),
        ),
      ]),
    );
  }
}
