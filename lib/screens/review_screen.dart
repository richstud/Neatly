import 'package:flutter/material.dart';

import '../services/native.dart';
import '../services/scan_store.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/delete_dialogs.dart';

class ReviewScreen extends StatefulWidget {
  final String categoryKey;
  const ReviewScreen({super.key, required this.categoryKey});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final Set<String> _selected = {};
  bool _busy = false;

  JunkCategory? get _cat => ScanStore.instance.byKey(widget.categoryKey);

  @override
  void initState() {
    super.initState();
    final c = _cat;
    if (c != null && c.preselect) _selected.addAll(c.items.map((m) => m.uri));
  }

  int get _selectedBytes =>
      (_cat?.items ?? []).where((m) => _selected.contains(m.uri)).fold(0, (a, b) => a + b.size);

  Future<void> _delete() async {
    final count = _selected.length;
    final bytes = _selectedBytes;
    final trash = await Native.trashSupported();
    if (!mounted) return;

    final mode = await confirmDelete(context, count: count, bytes: bytes, trashAvailable: trash);
    if (mode == null || !mounted) return;

    setState(() => _busy = true);
    final uris = _selected.toList();
    bool ok = false;
    try {
      // Android then shows its own system confirmation as a final check.
      ok = await Native.deleteMedia(uris, toTrash: mode == DeleteMode.trash);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    final messenger = ScaffoldMessenger.of(context);
    if (ok) {
      ScanStore.instance.removeUris(uris.toSet());
      _selected.clear();
      messenger.showSnackBar(SnackBar(
        content: Text(mode == DeleteMode.trash
            ? 'Moved ${formatBytes(bytes)} to Trash. You can restore it within 30 days.'
            : 'Freed ${formatBytes(bytes)}.'),
      ));
      Navigator.pop(context);
    } else {
      messenger.showSnackBar(const SnackBar(content: Text('Nothing was deleted.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = _cat;
    if (c == null) return const Scaffold(body: Center(child: Text('Nothing here')));
    final items = c.items;
    final allSelected = _selected.length == items.length && items.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(c.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        actions: [
          TextButton(
            onPressed: () => setState(() {
              if (allSelected) {
                _selected.clear();
              } else {
                _selected
                  ..clear()
                  ..addAll(items.map((m) => m.uri));
              }
            }),
            child: Text(allSelected ? 'Select none' : 'Select all'),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(c.subtitle, style: TextStyle(color: cs.onSurfaceVariant)),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
            itemCount: items.length,
            itemBuilder: (ctx, i) {
              final m = items[i];
              final sel = _selected.contains(m.uri);
              return GestureDetector(
                onTap: () => setState(() => sel ? _selected.remove(m.uri) : _selected.add(m.uri)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(fit: StackFit.expand, children: [
                    MediaThumb(key: ValueKey(m.uri), item: m),
                    if (sel) Container(color: cs.primary.withAlpha(70)),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Icon(sel ? Icons.check_circle : Icons.radio_button_unchecked,
                          color: sel ? cs.primary : Colors.white),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        color: Colors.black54,
                        child: Row(children: [
                          if (m.isVideo)
                            const Icon(Icons.play_circle_fill, size: 14, color: Colors.white),
                          if (m.isVideo) const SizedBox(width: 4),
                          Expanded(
                            child: Text('${formatBytes(m.size)} · ${formatAgo(m.date)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 11)),
                          ),
                        ]),
                      ),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: cs.error,
              foregroundColor: cs.onError,
            ),
            onPressed: _selected.isEmpty || _busy ? null : _delete,
            icon: _busy
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.delete_outline_rounded),
            label: Text(_selected.isEmpty
                ? 'Select files to delete'
                : 'Delete ${_selected.length} · ${formatBytes(_selectedBytes)}'),
          ),
        ),
      ),
    );
  }
}
