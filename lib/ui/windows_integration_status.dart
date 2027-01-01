import 'package:flutter/material.dart';

import '../application/windows_session.dart';
import '../domain/reminders.dart';
import 'library_design.dart';

/// Presentation only. Recreating this widget never restarts native observation.
class WindowsIntegrationStatus extends StatelessWidget {
  const WindowsIntegrationStatus({super.key, required this.session});
  final WindowsSession session;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => Padding(
      padding: const EdgeInsets.only(bottom: LibraryDesign.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: LibraryDesign.xs),
            child: Icon(
              Icons.sensors_rounded,
              size: LibraryDesign.iconSmall,
              color: LibraryDesign.of(context).accent,
            ),
          ),
          const SizedBox(width: LibraryDesign.sm),
          Expanded(
            child: Text(
              '${session.receiver}\n${session.processing}',
              style: TextStyle(
                fontSize: LibraryDesign.labelSize,
                height: LibraryDesign.bodyHeight,
                color: LibraryDesign.of(context).muted,
              ),
            ),
          ),
          LibraryControlFrame(
            child: IconButton(
              tooltip: 'Connection details',
              iconSize: LibraryDesign.icon,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Connection details'),
                  content: SingleChildScrollView(
                    child: ListenableBuilder(
                      listenable: session,
                      builder: (context, _) => Text(
                        [
                          session.receiver,
                          session.notification,
                          session.processing,
                          if (session.lastBrowserReason ==
                                  ReminderReason.extensionUpdateRequired &&
                              session.processing !=
                                  WindowsSession.reloadGuidance)
                            WindowsSession.reloadGuidance,
                        ].join('\n\n'),
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
              icon: const Icon(Icons.info_outline_rounded),
            ),
          ),
        ],
      ),
    ),
  );
}
