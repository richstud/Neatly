import 'package:flutter/material.dart';

import '../reminders/notification_service.dart';
import '../reminders/reminder.dart';
import '../reminders/reminder_db.dart';
import '../services/native.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'reminder_edit_screen.dart';

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> with WidgetsBindingObserver {
  List<Reminder> _items = [];
  bool _loaded = false;
  bool _notifOk = true;
  bool _exactOk = true;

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
    final items = await ReminderDb.all();
    final n = await NotificationService.notificationsAllowed();
    final e = await NotificationService.exactAlarmsAllowed();
    if (!mounted) return;
    items.sort((a, b) {
      final na = a.enabled ? a.nextOccurrence() : null;
      final nb = b.enabled ? b.nextOccurrence() : null;
      if (na == null && nb == null) return 0;
      if (na == null) return 1;
      if (nb == null) return -1;
      return na.compareTo(nb);
    });
    setState(() {
      _items = items;
      _loaded = true;
      _notifOk = n;
      _exactOk = e;
    });
  }

  Future<void> _open([Reminder? r]) async {
    final changed = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => ReminderEditScreen(reminder: r)));
    if (changed == true) _load();
  }

  Future<void> _toggle(Reminder r, bool v) async {
    r.enabled = v;
    await ReminderDb.save(r);
    await NotificationService.schedule(r);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(),
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('New reminder'),
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 96), children: [
                if (!_notifOk || !_exactOk) _reliabilityCard(),
                if (_items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 80),
                    child: Column(children: [
                      Icon(Icons.alarm_add_rounded, size: 80, color: cs.primary),
                      const SizedBox(height: 12),
                      const Text('No reminders yet',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text('Bills, medicines, meetings, birthdays — add one now.',
                          style: TextStyle(color: cs.onSurfaceVariant)),
                    ]),
                  ),
                for (final r in _items) _tile(r, cs),
                if (_items.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ActionTile(
                    icon: Icons.battery_saver_outlined,
                    title: 'Reminders not ringing?',
                    subtitle: 'Set Neatly to "No restrictions" / "Unrestricted" in battery settings',
                    onTap: Native.openBatterySettings,
                  ),
                ],
              ]),
            ),
    );
  }

  Widget _reliabilityCard() => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: InfoCard(
          icon: Icons.notifications_active_outlined,
          warning: true,
          title: 'Make reminders reliable',
          body: [
            if (!_notifOk) '• Notifications are turned off for Neatly.',
            if (!_exactOk) '• "Alarms & reminders" permission is off, so reminders may ring a few minutes late.',
            '• On Xiaomi, Oppo, Vivo, Realme & Samsung phones also set Neatly\'s battery usage to "No restrictions".',
          ].join('\n'),
          action: Wrap(spacing: 8, runSpacing: 8, children: [
            if (!_notifOk)
              FilledButton(
                onPressed: () async {
                  await NotificationService.requestNotifications();
                  _load();
                },
                child: const Text('Allow notifications'),
              ),
            if (!_exactOk)
              FilledButton(
                onPressed: () async {
                  await NotificationService.requestExactAlarms();
                },
                child: const Text('Allow exact timing'),
              ),
            OutlinedButton(onPressed: Native.openBatterySettings, child: const Text('Battery settings')),
          ]),
        ),
      );

  Widget _tile(Reminder r, ColorScheme cs) {
    final next = r.enabled ? r.nextOccurrence() : null;
    final finished = r.repeat == RepeatType.once && next == null;
    final status = !r.enabled
        ? 'Paused'
        : finished
            ? 'Completed'
            : next == null
                ? 'No upcoming time'
                : 'Next: ${formatWhen(next)}';
    return Card(
      elevation: 0,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        leading: CircleAvatar(
          backgroundColor: r.enabled && !finished ? cs.primaryContainer : cs.surfaceContainerHighest,
          child: Icon(r.repeat == RepeatType.once ? Icons.alarm_rounded : Icons.repeat_rounded,
              color: r.enabled && !finished ? cs.onPrimaryContainer : cs.onSurfaceVariant),
        ),
        title: Text(r.title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              decoration: finished ? TextDecoration.lineThrough : null,
            )),
        subtitle: Text([
          if (r.notes.isNotEmpty) r.notes,
          r.repeat == RepeatType.once ? formatWhen(r.startAt) : r.repeatLabel,
          status,
        ].join('\n'), maxLines: 4, overflow: TextOverflow.ellipsis),
        isThreeLine: true,
        trailing: Switch(value: r.enabled, onChanged: (v) => _toggle(r, v)),
        onTap: () => _open(r),
      ),
    );
  }
}
