import 'package:flutter/material.dart';

import '../utils/format.dart';

enum DeleteMode { trash, permanent }

/// Two-step delete confirmation.
///
/// Step 1 shows what will be deleted and offers the recoverable Trash
/// (Android 11+). Step 2 — only for permanent deletion — shows a red
/// warning and requires the user to tick "I understand" before the
/// Delete button works. Returns null if the user cancels.
Future<DeleteMode?> confirmDelete(
  BuildContext context, {
  required int count,
  required int bytes,
  required bool trashAvailable,
}) async {
  final what = '$count ${count == 1 ? 'file' : 'files'} (${formatBytes(bytes)})';
  bool useTrash = trashAvailable;

  final step1 = await showDialog<DeleteMode>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        icon: const Icon(Icons.delete_outline_rounded),
        title: const Text('Delete selected files?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('You are about to delete $what from this phone.'),
            const SizedBox(height: 12),
            if (trashAvailable)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: useTrash,
                onChanged: (v) => setState(() => useTrash = v),
                title: const Text('Move to Trash first'),
                subtitle: const Text('Recoverable for 30 days from your Gallery / Files app.'),
              )
            else
              const Text(
                'This phone does not support a recoverable Trash, so deleted files cannot be restored.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, useTrash ? DeleteMode.trash : DeleteMode.permanent),
            child: Text(useTrash ? 'Move to Trash' : 'Continue'),
          ),
        ],
      ),
    ),
  );

  if (step1 != DeleteMode.permanent || !context.mounted) return step1;

  bool understood = false;
  final step2 = await showDialog<DeleteMode>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      return StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          icon: Icon(Icons.warning_amber_rounded, color: cs.error, size: 40),
          title: Text('Permanently delete?', style: TextStyle(color: cs.error)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$what will be permanently deleted.\n\n'
                'This data CANNOT be recovered — not by Neatly, not from the Trash, '
                'and not by anyone else. Back up anything important before you continue.',
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: understood,
                onChanged: (v) => setState(() => understood = v ?? false),
                title: const Text('I understand these files will be gone forever'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
              onPressed: understood ? () => Navigator.pop(ctx, DeleteMode.permanent) : null,
              child: const Text('Delete forever'),
            ),
          ],
        ),
      );
    },
  );
  return step2;
}

/// Simple yes/no confirmation used for reminders.
Future<bool> confirmSimple(BuildContext context,
    {required String title, required String message, String action = 'Delete'}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}
