import 'dart:async';

import 'package:flutter/material.dart';

import '../data/bookmark_store.dart';
import '../data/reminder_store.dart';
import '../domain/reminders.dart';
import 'bookmark_details.dart' show formatLocalTime;
import 'library_design.dart';

enum _Change {
  resume('Resume reminders'),
  turnOn('Turn on reminders'),
  pauseHour('Pause for 1 hour', Duration(hours: 1)),
  pauseDay('Pause for 24 hours', Duration(hours: 24)),
  turnOff('Turn off reminders');

  const _Change(this.label, [this.pause]);
  final String label;
  final Duration? pause;
}

/// Shows and changes the stored automatic reminder preferences. The text always
/// reflects what was read back from storage, never an assumed result.
class ReminderControls extends StatefulWidget {
  const ReminderControls({super.key, required this.store, required this.clock});
  final BookmarkStore store;
  final ReminderClock clock;

  @override
  State<ReminderControls> createState() => _ReminderControlsState();
}

class _ReminderControlsState extends State<ReminderControls> {
  ReminderState? _saved;
  bool _busy = true;
  Timer? _expiry;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }

  bool get _paused =>
      _saved?.pausedUntil?.isAfter(widget.clock().toUtc()) ?? false;

  Future<void> _load() async {
    ReminderState? saved;
    try {
      saved = await widget.store.readReminderState();
    } catch (_) {
      // Leave the state unknown. The view offers a retry.
    }
    if (!mounted) return;
    setState(() {
      _saved = saved;
      _busy = false;
    });
    _watchExpiry();
  }

  void _watchExpiry() {
    _expiry?.cancel();
    if (!_paused) return;
    final remaining = _saved!.pausedUntil!.difference(widget.clock().toUtc());
    // Check again at expiry, since the system clock can change meanwhile.
    _expiry = Timer(remaining, () {
      setState(() {});
      _watchExpiry();
    });
  }

  Future<void> _retry() {
    setState(() => _busy = true);
    return _load();
  }

  Future<void> _apply(_Change change) async {
    setState(() => _busy = true);
    final pause = change.pause;
    try {
      await widget.store.setReminderPreferences(
        enabled: change != _Change.turnOff,
        pausedUntil: pause == null ? null : widget.clock().toUtc().add(pause),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not change reminders. Try again.'),
            ),
          );
      }
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final design = LibraryDesign.of(context);
    final saved = _saved;
    final paused = _paused;
    final (icon, text) = switch (saved) {
      null when _busy => (
        Icons.notifications_outlined,
        'Loading reminder settings…',
      ),
      null => (Icons.error_outline, 'Reminder settings could not be loaded.'),
      ReminderState(enabled: false) => (
        Icons.notifications_off_outlined,
        'Reminders are off. Your bookmarks are unchanged.',
      ),
      _ when paused => (
        Icons.notifications_paused_outlined,
        'Reminders are paused until ${formatLocalTime(context, saved.pausedUntil!)}.',
      ),
      _ => (Icons.notifications_active_outlined, 'Reminders are on.'),
    };
    final choices = switch (saved) {
      null => const <_Change>[],
      ReminderState(enabled: false) => const [_Change.turnOn],
      _ => [
        if (paused) _Change.resume,
        _Change.pauseHour,
        _Change.pauseDay,
        _Change.turnOff,
      ],
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: LibraryDesign.lg),
      child: Row(
        children: [
          Icon(icon, size: LibraryDesign.iconSmall, color: design.accent),
          const SizedBox(width: LibraryDesign.sm),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(text, style: design.metadata),
            ),
          ),
          LibraryControlFrame(
            child: saved == null
                ? TextButton(
                    onPressed: _busy ? null : _retry,
                    child: const Text('Try again'),
                  )
                : PopupMenuButton<_Change>(
                    enabled: !_busy,
                    tooltip: 'Change reminders',
                    iconSize: LibraryDesign.icon,
                    icon: const Icon(Icons.tune_rounded),
                    onSelected: _apply,
                    itemBuilder: (_) => [
                      for (final change in choices)
                        PopupMenuItem(value: change, child: Text(change.label)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
