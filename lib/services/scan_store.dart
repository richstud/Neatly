import 'package:flutter/material.dart';

import 'native.dart';

class JunkCategory {
  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<MediaItem> items;

  /// Whether items start selected on the review screen.
  final bool preselect;

  JunkCategory({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.items,
    required this.preselect,
  });

  int get bytes => items.fold(0, (a, b) => a + b.size);
}

/// Holds the latest scan of photos/videos so every tab sees the same results.
class ScanStore extends ChangeNotifier {
  ScanStore._();
  static final instance = ScanStore._();

  List<MediaItem>? items;
  List<List<MediaItem>> duplicateGroups = [];
  List<JunkCategory> categories = [];
  bool scanning = false;
  String status = '';
  String? error;

  bool get scanned => items != null;

  Future<void> scan() async {
    if (scanning) return;
    scanning = true;
    error = null;
    status = 'Reading photos and videos…';
    notifyListeners();
    try {
      items = await Native.scanMedia();
      status = 'Checking for duplicate photos…';
      notifyListeners();
      duplicateGroups = await Native.findDuplicates();
      _build();
    } catch (e) {
      error = 'Scan failed. Please try again.\n$e';
    } finally {
      scanning = false;
      notifyListeners();
    }
  }

  int get photoBytes =>
      (items ?? []).where((m) => !m.isVideo).fold(0, (a, b) => a + b.size);
  int get videoBytes =>
      (items ?? []).where((m) => m.isVideo).fold(0, (a, b) => a + b.size);
  int get chatBytes =>
      (items ?? []).where((m) => _isChat(m)).fold(0, (a, b) => a + b.size);

  /// Total reclaimable space, counting each file once.
  int get junkBytes {
    final seen = <String>{};
    var total = 0;
    for (final c in categories) {
      for (final m in c.items) {
        if (seen.add(m.uri)) total += m.size;
      }
    }
    return total;
  }

  static String _loc(MediaItem m) => '${m.bucket} ${m.path}'.toLowerCase();
  static bool _isChat(MediaItem m) {
    final l = _loc(m);
    return l.contains('whatsapp') || l.contains('telegram');
  }

  void _build() {
    final all = items ?? [];
    final now = DateTime.now();
    bool olderThan(MediaItem m, int days) => now.difference(m.date).inDays >= days;

    final dupExtras = <MediaItem>[];
    for (final g in duplicateGroups) {
      final sorted = [...g]..sort((a, b) => a.date.compareTo(b.date));
      dupExtras.addAll(sorted.skip(1)); // keep the oldest copy
    }

    categories = [
      JunkCategory(
        key: 'dups',
        title: 'Duplicate photos',
        subtitle: 'Exact copies of the same photo. The oldest copy of each is always kept.',
        icon: Icons.copy_all_rounded,
        items: dupExtras,
        preselect: true,
      ),
      JunkCategory(
        key: 'shots',
        title: 'Old screenshots',
        subtitle: 'Screenshots older than 30 days.',
        icon: Icons.screenshot_rounded,
        items: all.where((m) => _loc(m).contains('screenshot') && olderThan(m, 30)).toList(),
        preselect: true,
      ),
      JunkCategory(
        key: 'chat',
        title: 'Old chat media',
        subtitle: 'WhatsApp & Telegram photos and videos older than 90 days.',
        icon: Icons.forum_rounded,
        items: all.where((m) => _isChat(m) && olderThan(m, 90)).toList(),
        preselect: false,
      ),
      JunkCategory(
        key: 'videos',
        title: 'Large videos',
        subtitle: 'Videos bigger than 100 MB. Review them before deleting.',
        icon: Icons.movie_rounded,
        items: (all.where((m) => m.isVideo && m.size >= 100 * 1024 * 1024).toList()
          ..sort((a, b) => b.size.compareTo(a.size))),
        preselect: false,
      ),
    ];
  }

  JunkCategory? byKey(String key) {
    for (final c in categories) {
      if (c.key == key) return c;
    }
    return null;
  }

  void removeUris(Set<String> uris) {
    items?.removeWhere((m) => uris.contains(m.uri));
    for (final g in duplicateGroups) {
      g.removeWhere((m) => uris.contains(m.uri));
    }
    duplicateGroups.removeWhere((g) => g.length < 2);
    _build();
    notifyListeners();
  }
}
