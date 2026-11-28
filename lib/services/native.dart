import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// A photo or video found on the phone.
class MediaItem {
  final int id;
  final String uri;
  final String name;
  final int size;
  final DateTime date;
  final bool isVideo;
  final String bucket;
  final String path;

  MediaItem.fromMap(Map m)
      : id = (m['id'] as num).toInt(),
        uri = m['uri'] as String,
        name = (m['name'] ?? '') as String,
        size = (m['size'] as num?)?.toInt() ?? 0,
        date = DateTime.fromMillisecondsSinceEpoch((m['date'] as num?)?.toInt() ?? 0),
        isVideo = m['type'] == 'video',
        bucket = (m['bucket'] ?? '') as String,
        path = (m['path'] ?? '') as String;
}

/// An installed app with its storage usage.
class AppInfo {
  final String package;
  final String name;
  final int appBytes;
  final int dataBytes;
  final int cacheBytes;
  final DateTime? lastUsed;
  final bool system;

  AppInfo.fromMap(Map m)
      : package = m['package'] as String,
        name = (m['name'] ?? '') as String,
        appBytes = (m['appBytes'] as num?)?.toInt() ?? 0,
        dataBytes = (m['dataBytes'] as num?)?.toInt() ?? 0,
        cacheBytes = (m['cacheBytes'] as num?)?.toInt() ?? 0,
        lastUsed = ((m['lastUsed'] as num?)?.toInt() ?? 0) > 0
            ? DateTime.fromMillisecondsSinceEpoch((m['lastUsed'] as num).toInt())
            : null,
        system = (m['system'] as bool?) ?? false;

  int get totalBytes => appBytes + dataBytes;
}

/// Bridge to the Android side (MainActivity.kt).
class Native {
  static const _ch = MethodChannel('neatly/native');
  static int? _sdk;

  static Future<int> sdkInt() async => _sdk ??= (await _ch.invokeMethod<int>('sdkInt')) ?? 0;

  /// Android 11+ supports a recoverable 30-day Trash.
  static Future<bool> trashSupported() async => (await sdkInt()) >= 30;

  static Future<({int total, int free})> storage() async {
    final m = await _ch.invokeMapMethod<String, dynamic>('storageInfo') ?? {};
    return (total: (m['total'] as num?)?.toInt() ?? 0, free: (m['free'] as num?)?.toInt() ?? 0);
  }

  static Future<bool> hasMediaPermission() async =>
      (await _ch.invokeMethod<bool>('hasMediaPermission')) ?? false;

  static Future<bool> requestMediaPermission() async =>
      (await _ch.invokeMethod<bool>('requestMediaPermission')) ?? false;

  static Future<List<MediaItem>> scanMedia() async {
    final list = await _ch.invokeListMethod<Map>('scanMedia') ?? [];
    return list.map(MediaItem.fromMap).toList();
  }

  static Future<List<List<MediaItem>>> findDuplicates() async {
    final raw = await _ch.invokeMethod<List>('findDuplicates') ?? [];
    return raw
        .map((g) => (g as List).map((m) => MediaItem.fromMap(m as Map)).toList())
        .toList();
  }

  static final _thumbs = LinkedHashMap<String, Uint8List?>();

  static Future<Uint8List?> thumbnail(String uri) async {
    if (_thumbs.containsKey(uri)) return _thumbs[uri];
    Uint8List? bytes;
    try {
      bytes = await _ch.invokeMethod<Uint8List>('thumbnail', {'uri': uri});
    } catch (_) {
      bytes = null;
    }
    _thumbs[uri] = bytes;
    if (_thumbs.length > 400) _thumbs.remove(_thumbs.keys.first);
    return bytes;
  }

  /// Shows Android's own confirmation and deletes (or trashes) the files.
  /// Returns true if the user approved and files were removed.
  static Future<bool> deleteMedia(List<String> uris, {required bool toTrash}) async =>
      (await _ch.invokeMethod<bool>('deleteMedia', {'uris': uris, 'trash': toTrash})) ?? false;

  static Future<bool> hasUsageAccess() async =>
      (await _ch.invokeMethod<bool>('hasUsageAccess')) ?? false;

  static Future<void> openUsageAccess() => _ch.invokeMethod('openUsageAccess');

  static Future<List<AppInfo>> listApps() async {
    final list = await _ch.invokeListMethod<Map>('listApps') ?? [];
    return list.map(AppInfo.fromMap).toList();
  }

  static Future<void> openAppInfo(String pkg) => _ch.invokeMethod('openAppInfo', {'package': pkg});

  static Future<void> uninstall(String pkg) => _ch.invokeMethod('uninstall', {'package': pkg});

  static Future<void> openBatterySettings() => _ch.invokeMethod('openBatterySettings');

  static Future<void> openStorageSettings() => _ch.invokeMethod('openStorageSettings');
}
