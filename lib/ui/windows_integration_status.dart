import 'package:flutter/material.dart';

import '../application/windows_session.dart';

/// Presentation only. Recreating this widget never restarts native observation.
class WindowsIntegrationStatus extends StatelessWidget {
  const WindowsIntegrationStatus({super.key, required this.session});
  final WindowsSession session;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Icon(
              Icons.sensors_rounded,
              size: 16,
              color: Theme.of(context).colorScheme.secondary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${session.receiver}\n${session.processing}',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Connection details',
            iconSize: 18,
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Connection details'),
                content: SingleChildScrollView(
                  child: Text(
                    '${session.receiver}\n\n${session.notification}\n\n${session.processing}',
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
        ],
      ),
    ),
  );
}
