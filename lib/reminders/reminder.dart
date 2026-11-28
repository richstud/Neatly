import 'package:timezone/timezone.dart' as tz;

import '../utils/format.dart';

enum RepeatType { once, hours, daily, days, weekly, monthly, yearly }

extension RepeatTypeLabel on RepeatType {
  String get label => switch (this) {
        RepeatType.once => 'Once',
        RepeatType.hours => 'Every few hours',
        RepeatType.daily => 'Daily',
        RepeatType.days => 'Selected days',
        RepeatType.weekly => 'Weekly',
        RepeatType.monthly => 'Monthly',
        RepeatType.yearly => 'Yearly',
      };
}

class Reminder {
  int? id;
  String title;
  String notes;
  DateTime startAt;
  RepeatType repeat;
  int intervalHours;
  List<int> weekdays; // 1 = Monday … 7 = Sunday
  bool enabled;

  Reminder({
    this.id,
    required this.title,
    this.notes = '',
    required this.startAt,
    this.repeat = RepeatType.once,
    this.intervalHours = 1,
    List<int>? weekdays,
    this.enabled = true,
  }) : weekdays = weekdays ?? [];

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'notes': notes,
        'start_at': startAt.millisecondsSinceEpoch,
        'repeat': repeat.name,
        'interval_hours': intervalHours,
        'weekdays': weekdays.join(','),
        'enabled': enabled ? 1 : 0,
      };

  factory Reminder.fromMap(Map<String, Object?> m) => Reminder(
        id: m['id'] as int,
        title: m['title'] as String,
        notes: (m['notes'] as String?) ?? '',
        startAt: DateTime.fromMillisecondsSinceEpoch(m['start_at'] as int),
        repeat: RepeatType.values.byName(m['repeat'] as String),
        intervalHours: (m['interval_hours'] as int?) ?? 1,
        weekdays: ((m['weekdays'] as String?) ?? '')
            .split(',')
            .where((s) => s.isNotEmpty)
            .map(int.parse)
            .toList(),
        enabled: (m['enabled'] as int?) != 0,
      );

  String get repeatLabel {
    final t = formatTime(startAt);
    switch (repeat) {
      case RepeatType.once:
        return 'Once';
      case RepeatType.hours:
        return intervalHours == 1 ? 'Every hour' : 'Every $intervalHours hours';
      case RepeatType.daily:
        return 'Every day at $t';
      case RepeatType.days:
        final d = [...weekdays]..sort();
        if (d.length == 5 && !d.contains(6) && !d.contains(7)) return 'Weekdays at $t';
        if (d.length == 7) return 'Every day at $t';
        return '${d.map((x) => weekdayShort[x - 1]).join(', ')} at $t';
      case RepeatType.weekly:
        return 'Every ${weekdayLong[startAt.weekday - 1]} at $t';
      case RepeatType.monthly:
        return 'Monthly on day ${startAt.day} at $t';
      case RepeatType.yearly:
        return 'Every year on ${startAt.day} ${monthShort[startAt.month - 1]}';
    }
  }

  /// Next time this reminder will ring, or null if it is finished.
  tz.TZDateTime? nextOccurrence([tz.TZDateTime? now]) {
    final n = now ?? tz.TZDateTime.now(tz.local);
    final start = tz.TZDateTime.from(startAt, tz.local);
    switch (repeat) {
      case RepeatType.once:
        return start.isAfter(n) ? start : null;
      case RepeatType.hours:
        return Recur.nextHourly(start, intervalHours, n);
      case RepeatType.daily:
        return Recur.nextDaily(start, n);
      case RepeatType.weekly:
        return Recur.nextWeekday(start, start.weekday, n);
      case RepeatType.days:
        if (weekdays.isEmpty) return null;
        final all = weekdays.map((d) => Recur.nextWeekday(start, d, n)).toList()
          ..sort((a, b) => a.compareTo(b));
        return all.first;
      case RepeatType.monthly:
        return Recur.nextMonthly(start, n);
      case RepeatType.yearly:
        return Recur.nextYearly(start, n);
    }
  }
}

/// Date maths for repeating reminders. "start" carries the time of day
/// (and day/month for monthly/yearly). The first ring is never before start.
class Recur {
  static tz.TZDateTime _from(tz.TZDateTime start, tz.TZDateTime now) =>
      start.isAfter(now) ? start : now;

  static tz.TZDateTime _at(int y, int m, int d, tz.TZDateTime t) =>
      tz.TZDateTime(tz.local, y, m, d, t.hour, t.minute);

  static tz.TZDateTime nextDaily(tz.TZDateTime start, tz.TZDateTime now) {
    final from = _from(start, now);
    var c = _at(from.year, from.month, from.day, start);
    if (c.isBefore(from)) c = c.add(const Duration(days: 1));
    return c;
  }

  static tz.TZDateTime nextWeekday(tz.TZDateTime start, int weekday, tz.TZDateTime now) {
    final from = _from(start, now);
    var c = _at(from.year, from.month, from.day, start);
    var guard = 0;
    while ((c.weekday != weekday || c.isBefore(from)) && guard < 15) {
      c = c.add(const Duration(days: 1));
      guard++;
    }
    return c;
  }

  static tz.TZDateTime nextMonthly(tz.TZDateTime start, tz.TZDateTime now) {
    final from = _from(start, now);
    final dom = start.day;
    for (var k = 0; k < 48; k++) {
      final ym = from.year * 12 + (from.month - 1) + k;
      final y = ym ~/ 12;
      final m = ym % 12 + 1;
      final daysInMonth = DateTime(y, m + 1, 0).day;
      if (dom > daysInMonth) continue; // e.g. day 31 skips 30-day months
      final c = _at(y, m, dom, start);
      if (!c.isBefore(from)) return c;
    }
    return _at(from.year + 4, start.month, start.day, start);
  }

  static tz.TZDateTime nextYearly(tz.TZDateTime start, tz.TZDateTime now) {
    final from = _from(start, now);
    for (var k = 0; k < 9; k++) {
      final y = from.year + k;
      if (start.month == 2 && start.day == 29 && DateTime(y, 3, 0).day != 29) continue;
      final c = _at(y, start.month, start.day, start);
      if (!c.isBefore(from)) return c;
    }
    return _at(from.year + 8, start.month, start.day, start);
  }

  static tz.TZDateTime nextHourly(tz.TZDateTime start, int hours, tz.TZDateTime now) {
    if (start.isAfter(now)) return start;
    final step = hours * 60;
    final diff = now.difference(start).inMinutes;
    final steps = diff ~/ step + 1;
    return start.add(Duration(minutes: step * steps));
  }
}
