import 'package:flutter/material.dart';

import '../reminders/notification_service.dart';
import '../reminders/reminder.dart';
import '../reminders/reminder_db.dart';
import '../utils/format.dart';
import '../widgets/delete_dialogs.dart';

class ReminderEditScreen extends StatefulWidget {
  final Reminder? reminder;
  const ReminderEditScreen({super.key, this.reminder});

  @override
  State<ReminderEditScreen> createState() => _ReminderEditScreenState();
}

class _ReminderEditScreenState extends State<ReminderEditScreen> {
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late DateTime _start;
  late RepeatType _repeat;
  late int _hours;
  late Set<int> _days;
  bool _saving = false;

  static const _hourChoices = [1, 2, 3, 4, 6, 8, 12];

  bool get _isNew => widget.reminder == null;

  @override
  void initState() {
    super.initState();
    final r = widget.reminder;
    _title = TextEditingController(text: r?.title ?? '');
    _notes = TextEditingController(text: r?.notes ?? '');
    final soon = DateTime.now().add(const Duration(hours: 1));
    _start = r?.startAt ?? DateTime(soon.year, soon.month, soon.day, soon.hour);
    _repeat = r?.repeat ?? RepeatType.once;
    _hours = r?.intervalHours ?? 1;
    _days = {...?r?.weekdays};
    if (_days.isEmpty) _days = {_start.weekday};
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) {
      setState(() => _start = DateTime(d.year, d.month, d.day, _start.hour, _start.minute));
    }
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_start));
    if (t != null) {
      setState(() => _start = DateTime(_start.year, _start.month, _start.day, t.hour, t.minute));
    }
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return _snack('Please give the reminder a title.');
    if (_repeat == RepeatType.days && _days.isEmpty) return _snack('Pick at least one day.');
    if (_repeat == RepeatType.once && !_start.isAfter(DateTime.now())) {
      return _snack('That time has already passed. Pick a future date and time.');
    }

    setState(() => _saving = true);
    final r = widget.reminder ?? Reminder(title: title, startAt: _start);
    r
      ..title = title
      ..notes = _notes.text.trim()
      ..startAt = _start
      ..repeat = _repeat
      ..intervalHours = _hours
      ..weekdays = (_days.toList()..sort())
      ..enabled = true;

    await ReminderDb.save(r);

    if (!await NotificationService.notificationsAllowed()) {
      await NotificationService.requestNotifications();
    }
    await NotificationService.schedule(r);

    if (!mounted) return;
    final next = r.nextOccurrence();
    if (next != null) _snack('Saved. It will ring ${formatWhen(next)}.');
    Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final r = widget.reminder;
    if (r?.id == null) return;
    final ok = await confirmSimple(
      context,
      title: 'Delete this reminder?',
      message: '"${r!.title}" will be deleted and will not ring again. This cannot be undone.',
    );
    if (!ok) return;
    await NotificationService.cancelFor(r.id!);
    await ReminderDb.delete(r.id!);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New reminder' : 'Edit reminder',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        actions: [
          if (!_isNew)
            IconButton(
                tooltip: 'Delete', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
              labelText: 'Title', hintText: 'e.g. Pay electricity bill', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
              labelText: 'Notes (optional)',
              hintText: 'Account number, address, what to bring…',
              border: OutlineInputBorder()),
        ),
        const SizedBox(height: 20),
        const Text('When', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_rounded),
              label: Text(formatDate(_start)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _pickTime,
              icon: const Icon(Icons.schedule_rounded),
              label: Text(formatTime(_start)),
            ),
          ),
        ]),
        const SizedBox(height: 20),
        const Text('Repeat', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in RepeatType.values)
            ChoiceChip(
              label: Text(t.label),
              selected: _repeat == t,
              onSelected: (_) => setState(() => _repeat = t),
            ),
        ]),
        if (_repeat == RepeatType.hours) ...[
          const SizedBox(height: 16),
          const Text('Every'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final h in _hourChoices)
              ChoiceChip(
                label: Text(h == 1 ? '1 hour' : '$h hours'),
                selected: _hours == h,
                onSelected: (_) => setState(() => _hours = h),
              ),
          ]),
          const SizedBox(height: 6),
          Text('Starting from the date and time above.',
              style: TextStyle(color: cs.onSurfaceVariant)),
        ],
        if (_repeat == RepeatType.days) ...[
          const SizedBox(height: 16),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(weekdayShort[d - 1]),
                selected: _days.contains(d),
                onSelected: (v) => setState(() => v ? _days.add(d) : _days.remove(d)),
              ),
          ]),
        ],
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          color: cs.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Icon(Icons.info_outline_rounded, color: cs.onSecondaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_preview(), style: TextStyle(color: cs.onSecondaryContainer)),
              ),
            ]),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Save reminder', style: TextStyle(fontSize: 16)),
          ),
        ),
      ),
    );
  }

  String _preview() {
    final r = Reminder(
      title: 'x',
      startAt: _start,
      repeat: _repeat,
      intervalHours: _hours,
      weekdays: _days.toList(),
    );
    final next = r.nextOccurrence();
    final when = _repeat == RepeatType.once ? formatWhen(_start) : r.repeatLabel;
    if (next == null) return '$when — this time has passed.';
    return '$when\nFirst reminder: ${formatWhen(next)}';
  }
}
