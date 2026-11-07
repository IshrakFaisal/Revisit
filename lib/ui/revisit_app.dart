import 'dart:async';

import 'package:flutter/material.dart';
import 'package:revisit/data/bookmark_store.dart';
import 'package:revisit/data/reminder_store.dart';
import 'package:revisit/domain/bookmark.dart';
import 'package:revisit/ui/bookmark_details.dart';

import 'windows_integration_status.dart';
import 'revisit_theme.dart';
import '../application/windows_session.dart';
import '../platform/windows_reminders.dart';

class RevisitApp extends StatelessWidget {
  const RevisitApp({
    super.key,
    required this.openStore,
    required this.openLink,
    this.clock = DateTime.now,
    this.enableWindowsIntegration = false,
  });

  final BookmarkStore Function() openStore;
  final Future<bool> Function(String) openLink;
  final DateTime Function() clock;
  final bool enableWindowsIntegration;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Revisit',
    debugShowCheckedModeBanner: false,
    theme: RevisitStyle.theme(Brightness.light),
    darkTheme: RevisitStyle.theme(Brightness.dark),
    home: _BookmarkLibrary(
      openStore: openStore,
      openLink: openLink,
      clock: clock,
      enableWindowsIntegration: enableWindowsIntegration,
    ),
  );
}

class _BookmarkLibrary extends StatefulWidget {
  const _BookmarkLibrary({
    required this.openStore,
    required this.openLink,
    required this.clock,
    required this.enableWindowsIntegration,
  });

  final BookmarkStore Function() openStore;
  final Future<bool> Function(String) openLink;
  final DateTime Function() clock;
  final bool enableWindowsIntegration;

  @override
  State<_BookmarkLibrary> createState() => _BookmarkLibraryState();
}

enum _Sort { newest, priority }

class _BookmarkLibraryState extends State<_BookmarkLibrary> {
  BookmarkStore? _store;
  WindowsSession? _windows;
  late Stream<List<Bookmark>> _library;
  Priority? _priority;
  _Sort _sort = _Sort.newest;
  int? _selectedId;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    final store = widget.openStore();
    _store = store;
    _library = _initialize(store);
  }

  Stream<List<Bookmark>> _initialize(BookmarkStore store) async* {
    await store.recoverReminders(widget.clock());
    if (mounted &&
        identical(_store, store) &&
        widget.enableWindowsIntegration) {
      final session = WindowsSession(
        store,
        WindowsReminders(clock: widget.clock),
        widget.clock,
        openBookmark: (id) async {
          if (!mounted || !identical(store, _store)) return;
          await showBookmarkDetails(context, store, widget.openLink, id);
        },
        openCapture: (capture) async {
          if (!mounted || !identical(store, _store)) return;
          if (Navigator.of(context).canPop()) {
            throw StateError('An editor or detail view is already open');
          }
          await showBookmarkEditor(
            context,
            store,
            widget.openLink,
            capture: capture,
          );
        },
      );
      _windows = session;
      unawaited(session.start());
    }
    yield* store.watchBookmarks();
  }

  Future<void> _retry() async {
    final previous = _store;
    if (previous == null) return;
    final windows = _windows;
    _windows = null;
    setState(() => _store = null);
    await windows?.close();
    await _close(previous);
    if (mounted) setState(_connect);
  }

  Future<void> _close(BookmarkStore store) async {
    try {
      await store.close();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'Revisit'),
      );
    }
  }

  @override
  void dispose() {
    final store = _store;
    final windows = _windows;
    unawaited(() async {
      await windows?.close();
      if (store != null) await _close(store);
    }());
    super.dispose();
  }

  List<Bookmark> _visibleBookmarks(List<Bookmark> records) {
    final visible = records
        .where(
          (bookmark) => _priority == null || bookmark.priority == _priority,
        )
        .toList();
    visible.sort((a, b) {
      if (_sort == _Sort.priority) {
        final priority = b.priority.index.compareTo(a.priority.index);
        if (priority != 0) return priority;
      }
      final date = b.createdAt.compareTo(a.createdAt);
      return date == 0 ? b.id!.compareTo(a.id!) : date;
    });
    return visible;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: RevisitBackdrop(
      child: SafeArea(
        child: Column(
          children: [
            const _LibraryHeader(),
            Expanded(
              child: StreamBuilder<List<Bookmark>>(
                stream: _library,
                builder: (context, snapshot) {
                  final store = _store;
                  if (store == null ||
                      snapshot.connectionState == ConnectionState.waiting) {
                    return const _LibraryMessage(
                      title: 'Opening your library',
                      description: 'Loading bookmarks from this device.',
                      icon: Icons.folder_open_outlined,
                      action: LinearProgressIndicator(),
                    );
                  }
                  if (snapshot.hasError) {
                    return _LibraryMessage(
                      title: 'Your library could not be opened',
                      description: 'Try opening local storage again.',
                      icon: Icons.error_outline,
                      action: FilledButton(
                        onPressed: _retry,
                        child: const Text('Try again'),
                      ),
                    );
                  }
                  final records = snapshot.requireData;
                  final visible = _visibleBookmarks(records);
                  final selected = visible
                      .where((b) => b.id == _selectedId)
                      .firstOrNull;

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 840;
                      final showIntro =
                          constraints.maxWidth >= 1000 &&
                          constraints.maxHeight >= 540 &&
                          MediaQuery.textScalerOf(context).scale(14) <= 20;
                      final introVisible = showIntro && selected == null;
                      final list = _buildList(
                        context,
                        store,
                        records,
                        visible,
                        wide,
                        !introVisible,
                      );
                      if (!wide) {
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 700),
                            child: list,
                          ),
                        );
                      }
                      final detail = selected == null
                          ? (showIntro
                                ? LibraryIntro(
                                    count: records.length,
                                    active: records
                                        .where(
                                          (b) =>
                                              b.status !=
                                                  BookmarkStatus.completed &&
                                              !(b.snoozedUntil?.isAfter(
                                                    widget.clock(),
                                                  ) ??
                                                  false),
                                        )
                                        .length,
                                    onAdd: () => showBookmarkEditor(
                                      context,
                                      store,
                                      widget.openLink,
                                    ),
                                  )
                                : const _LibraryMessage(
                                    title: 'Select a bookmark',
                                    description: 'Its details and actions will appear here.',
                                    icon: Icons.bookmark_outline,
                                  ))
                          : BookmarkDetails(
                              key: ValueKey(selected.id),
                              bookmark: selected,
                              store: store,
                              openLink: widget.openLink,
                            );
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1440),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(28, 16, 28, 28),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(flex: 5, child: detail),
                                const SizedBox(width: 28),
                                Expanded(
                                  flex: 7,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surface,
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outlineVariant,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x0D3438A0),
                                          blurRadius: 40,
                                          offset: Offset(0, 12),
                                        ),
                                      ],
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: list,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildList(
    BuildContext context,
    BookmarkStore store,
    List<Bookmark> records,
    List<Bookmark> visible,
    bool wide,
    bool showAdd,
  ) {
    final theme = Theme.of(context);
    final count = records.length;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Your library',
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  count == 0
                      ? 'Save with intention. Return with purpose.'
                      : '$count saved ${count == 1 ? 'bookmark' : 'bookmarks'}',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                if (showAdd)
                  FilledButton.icon(
                    onPressed: () =>
                        showBookmarkEditor(context, store, widget.openLink),
                    icon: const Icon(Icons.add),
                    label: const Text('New bookmark'),
                  ),
                if (count != 0) ...[
                  const SizedBox(height: 12),
                  _LibraryFilters(
                    children: [
                      Semantics(
                        label: 'Filter by priority',
                        child: DropdownButton<Priority?>(
                          isExpanded: true,
                          itemHeight: null,
                          value: _priority,
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('All priorities'),
                            ),
                            for (final priority in Priority.values.reversed)
                              DropdownMenuItem(
                                value: priority,
                                child: Text(priority.label),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _priority = value),
                        ),
                      ),
                      Semantics(
                        label: 'Sort bookmarks',
                        child: DropdownButton<_Sort>(
                          isExpanded: true,
                          itemHeight: null,
                          value: _sort,
                          items: const [
                            DropdownMenuItem(
                              value: _Sort.newest,
                              child: Text('Newest first'),
                            ),
                            DropdownMenuItem(
                              value: _Sort.priority,
                              child: Text('Priority first'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) setState(() => _sort = value);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                if (_windows case final session?)
                  WindowsIntegrationStatus(session: session),
                if (count == 0)
                  const _LibraryMessage(
                    title: 'No bookmarks saved',
                    description: 'Add a link and a note about why you want to return to it.',
                    icon: Icons.bookmark_outline,
                  ),
              ],
            ),
          ),
        ),
        if (visible.isEmpty && count != 0)
          SliverToBoxAdapter(
            child: _LibraryMessage(
              title: count == 0
                  ? 'No bookmarks saved'
                  : 'No bookmarks match this priority',
              description: count == 0
                  ? 'Add a link and a note about why you want to return to it.'
                  : 'Choose All priorities to see your full library.',
              icon: Icons.bookmark_outline,
              action: count == 0
                  ? null
                  : TextButton(
                      onPressed: () => setState(() => _priority = null),
                      child: const Text('Clear filter'),
                    ),
            ),
          )
        else if (visible.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            sliver: SliverList.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final bookmark = visible[index];
                final isSelected = wide && bookmark.id == _selectedId;
                return _BookmarkCard(
                  key: ValueKey(bookmark.id),
                  bookmark: bookmark,
                  selected: isSelected,
                  onTap: () {
                    if (wide) {
                      setState(() => _selectedId = bookmark.id);
                    } else {
                      showBookmarkDetails(
                        context,
                        store,
                        widget.openLink,
                        bookmark.id!,
                      );
                    }
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

class _BookmarkCard extends StatelessWidget {
  const _BookmarkCard({
    super.key,
    required this.bookmark,
    required this.selected,
    required this.onTap,
  });

  final Bookmark bookmark;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 12),
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
          : null,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.06,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.bookmark_outline_rounded,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        bookmark.title,
                        style: theme.textTheme.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.arrow_outward_rounded,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  bookmark.sourceDomain,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Text(
                  bookmark.intention.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
                DefaultTextStyle(
                  style: theme.textTheme.labelMedium!,
                  child: Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      PriorityBadge(bookmark.priority),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Text('Trigger: ${bookmark.trigger.label}'),
                      ),
                      if (bookmark.status != BookmarkStatus.active)
                        Text(bookmark.status.label),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryMessage extends StatelessWidget {
  const _LibraryMessage({
    required this.title,
    required this.description,
    required this.icon,
    this.action,
  });

  final String title;
  final String description;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: 32, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.titleLarge),
          ),
          const SizedBox(height: 8),
          Text(description, style: theme.textTheme.bodyLarge),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        MediaQuery.sizeOf(context).width >= 840 ? 36 : 16,
        20,
        MediaQuery.sizeOf(context).width >= 840 ? 36 : 16,
        8,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.colorScheme.outlineVariant),
          boxShadow: const [
            BoxShadow(
              color: Color(0x073438A0),
              blurRadius: 22,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(
              Icons.bookmarks_rounded,
              color: theme.colorScheme.primary,
              size: 25,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('Revisit', style: theme.textTheme.titleLarge)),
            if (MediaQuery.sizeOf(context).width >= 600 &&
                MediaQuery.textScalerOf(context).scale(14) <= 20) ...[
              Text(
                'LIBRARY',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(width: 28),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondary.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  'Saved on this device',
                  style: TextStyle(
                    color: theme.colorScheme.secondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LibraryFilters extends StatelessWidget {
  const _LibraryFilters({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth >= 480 &&
          MediaQuery.textScalerOf(context).scale(14) <= 20) {
        return Row(
          children: [
            Expanded(child: children.first),
            const SizedBox(width: 24),
            Expanded(child: children.last),
          ],
        );
      }
      return Column(children: children);
    },
  );
}
