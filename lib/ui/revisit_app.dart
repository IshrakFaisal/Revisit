import 'dart:async';

import 'package:flutter/material.dart';
import 'package:revisit/data/bookmark_store.dart';
import 'package:revisit/data/reminder_store.dart';
import 'package:revisit/domain/bookmark.dart';
import 'package:revisit/ui/bookmark_details.dart';

import 'windows_integration_status.dart';
import 'revisit_theme.dart';
import 'library_design.dart';
import 'reminder_controls.dart';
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
                      action: LibraryControlFrame(
                        child: FilledButton(
                          onPressed: _retry,
                          child: const Text('Try again'),
                        ),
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
                      final design = LibraryDesign.of(context);
                      final wide =
                          constraints.maxWidth >= LibraryDesign.splitAt;
                      final showIntro =
                          constraints.maxWidth >= LibraryDesign.introAt &&
                          constraints.maxHeight >= LibraryDesign.introHeight &&
                          MediaQuery.textScalerOf(context)
                                  .scale(LibraryDesign.bodySize) <=
                              LibraryDesign.maxDecorativeTextSize;
                      final introVisible = showIntro && selected == null;
                      final list = _buildList(
                        context,
                        store,
                        records,
                        visible,
                        wide,
                        !introVisible && records.isNotEmpty,
                      );
                      if (!wide) {
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: LibraryDesign.compactMax,
                            ),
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
                                    onAdd: records.isEmpty
                                        ? null
                                        : () => showBookmarkEditor(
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
                          constraints: const BoxConstraints(
                            maxWidth: LibraryDesign.maxWidth,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              LibraryDesign.xxl,
                              LibraryDesign.lg,
                              LibraryDesign.xxl,
                              LibraryDesign.xxl,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(flex: 5, child: detail),
                                const SizedBox(width: LibraryDesign.xxl),
                                Expanded(
                                  flex: 7,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: design.surface,
                                      borderRadius: BorderRadius.circular(
                                        LibraryDesign.radiusPanel,
                                      ),
                                      border: Border.all(
                                        color: design.border,
                                        width: LibraryDesign.borderWidth,
                                      ),
                                      boxShadow: design.panelShadow,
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
    final design = LibraryDesign.of(context);
    final count = records.length;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            LibraryDesign.xl,
            LibraryDesign.lg,
            LibraryDesign.xl,
            LibraryDesign.zero,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text('Your library', style: design.heading),
                ),
                const SizedBox(height: LibraryDesign.sm),
                Text(
                  count == 0
                      ? 'Save with intention. Return with purpose.'
                      : '$count saved ${count == 1 ? 'bookmark' : 'bookmarks'}',
                  style: design.secondary,
                ),
                const SizedBox(height: LibraryDesign.lg),
                if (showAdd)
                  LibraryControlFrame(
                    child: FilledButton.icon(
                      onPressed: () =>
                          showBookmarkEditor(context, store, widget.openLink),
                      icon: const Icon(Icons.add),
                      label: const Text('New bookmark'),
                    ),
                  ),
                if (count != 0) ...[
                  const SizedBox(height: LibraryDesign.md),
                  _LibraryFilters(
                    children: [
                      LibraryControlFrame(
                        child: Semantics(
                          label: 'Filter by priority',
                          child: DropdownButton<Priority?>(
                            padding: const EdgeInsets.symmetric(
                              horizontal: LibraryDesign.md,
                            ),
                            style: design.body,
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
                      ),
                      LibraryControlFrame(
                        child: Semantics(
                          label: 'Sort bookmarks',
                          child: DropdownButton<_Sort>(
                            padding: const EdgeInsets.symmetric(
                              horizontal: LibraryDesign.md,
                            ),
                            style: design.body,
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
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: LibraryDesign.lg),
                if (_windows case final session?) ...[
                  WindowsIntegrationStatus(session: session),
                  // Only Windows delivers automatic reminders to control.
                  ReminderControls(store: store, clock: widget.clock),
                ],
                if (count == 0)
                  _LibraryMessage(
                    title: 'No bookmarks saved',
                    description: 'Add a link and a note about why you want to return to it.',
                    icon: Icons.bookmark_outline,
                    action: LibraryControlFrame(
                      child: FilledButton.icon(
                        onPressed: () =>
                            showBookmarkEditor(context, store, widget.openLink),
                        icon: const Icon(Icons.add),
                        label: const Text('New bookmark'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (visible.isEmpty && count != 0)
          SliverToBoxAdapter(
            child: _LibraryMessage(
              title: 'No bookmarks match this priority',
              description: 'Choose All priorities to see your full library.',
              icon: Icons.bookmark_outline,
              action: LibraryControlFrame(
                child: TextButton(
                  onPressed: () => setState(() => _priority = null),
                  child: const Text('Clear filter'),
                ),
              ),
            ),
          )
        else if (visible.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              LibraryDesign.xl,
              LibraryDesign.zero,
              LibraryDesign.xl,
              LibraryDesign.xl,
            ),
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
    final design = LibraryDesign.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: LibraryDesign.md),
      child: LibraryControlFrame(
        card: true,
        selected: selected,
        child: Material(
          type: MaterialType.transparency,
          child: Semantics(
            button: true,
            selected: selected,
            child: InkWell(
              onTap: onTap,
              // The frame owns interaction colors. Avoid Material's default
              // grey focus wash reducing contrast under secondary card text.
              overlayColor: WidgetStatePropertyAll(design.clear),
              borderRadius: BorderRadius.circular(LibraryDesign.radiusCard),
              child: Padding(
                padding: const EdgeInsets.all(LibraryDesign.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(LibraryDesign.sm),
                          decoration: BoxDecoration(
                            color: design.iconBackground,
                            borderRadius: BorderRadius.circular(
                              LibraryDesign.radiusControl,
                            ),
                          ),
                          child: Icon(
                            Icons.bookmark_outline_rounded,
                            color: design.primary,
                            size: LibraryDesign.icon,
                          ),
                        ),
                        const SizedBox(width: LibraryDesign.md),
                        Expanded(
                          child: Text(
                            bookmark.title,
                            style: design.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: LibraryDesign.sm),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: LibraryDesign.icon,
                          color: design.muted,
                        ),
                      ],
                    ),
                    const SizedBox(height: LibraryDesign.sm),
                    Text(
                      bookmark.sourceDomain,
                      style: design.secondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: LibraryDesign.xs),
                    Text(
                      bookmark.url,
                      style: design.metadata,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: LibraryDesign.md),
                    Text(
                      bookmark.intention.text,
                      style: design.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: LibraryDesign.md),
                    DefaultTextStyle(
                      style: design.metadata,
                      child: Wrap(
                        spacing: LibraryDesign.md,
                        runSpacing: LibraryDesign.sm,
                        children: [
                          PriorityBadge(bookmark.priority),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: LibraryDesign.xs,
                            ),
                            child: Text('Trigger: ${bookmark.trigger.label}'),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: LibraryDesign.xs,
                            ),
                            child: Text(bookmark.status.label),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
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
    final design = LibraryDesign.of(context);
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(LibraryDesign.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(
              icon,
              size: LibraryDesign.iconLarge,
              color: design.primary,
            ),
          ),
          const SizedBox(height: LibraryDesign.lg),
          Semantics(header: true, child: Text(title, style: design.heading)),
          const SizedBox(height: LibraryDesign.sm),
          Text(description, style: design.body),
          if (action != null) ...[
            const SizedBox(height: LibraryDesign.lg),
            action!,
          ],
        ],
      ),
    );
  }
}

class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader();
  @override
  Widget build(BuildContext context) {
    final design = LibraryDesign.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        MediaQuery.sizeOf(context).width >= LibraryDesign.splitAt
            ? LibraryDesign.section
            : LibraryDesign.lg,
        LibraryDesign.xl,
        MediaQuery.sizeOf(context).width >= LibraryDesign.splitAt
            ? LibraryDesign.section
            : LibraryDesign.lg,
        LibraryDesign.sm,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: LibraryDesign.xxl,
          vertical: LibraryDesign.lg,
        ),
        decoration: BoxDecoration(
          color: design.surface,
          borderRadius: BorderRadius.circular(LibraryDesign.radiusPanel),
          border: Border.all(
            color: design.border,
            width: LibraryDesign.borderWidth,
          ),
          boxShadow: design.panelShadow,
        ),
        child: Row(
          children: [
            Icon(
              Icons.bookmarks_rounded,
              color: design.primary,
              size: LibraryDesign.xxl,
            ),
            const SizedBox(width: LibraryDesign.md),
            Expanded(child: Text('Revisit', style: design.heading)),
            if (MediaQuery.sizeOf(context).width >=
                    LibraryDesign.headerLabelsAt &&
                MediaQuery.textScalerOf(context)
                        .scale(LibraryDesign.bodySize) <=
                    LibraryDesign.maxDecorativeTextSize) ...[
              Text(
                'LIBRARY',
                style: TextStyle(
                  color: design.primary,
                  fontSize: LibraryDesign.labelSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: LibraryDesign.labelTracking,
                ),
              ),
              const SizedBox(width: LibraryDesign.xxl),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: LibraryDesign.lg,
                  vertical: LibraryDesign.sm,
                ),
                decoration: BoxDecoration(
                  color: design.accentBackground,
                  borderRadius: BorderRadius.circular(
                    LibraryDesign.radiusPanel,
                  ),
                ),
                child: Text(
                  'Saved on this device',
                  style: TextStyle(
                    color: design.accent,
                    fontSize: LibraryDesign.labelSize,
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
      if (constraints.maxWidth >= LibraryDesign.filtersInlineAt &&
          MediaQuery.textScalerOf(context).scale(LibraryDesign.bodySize) <=
              LibraryDesign.maxDecorativeTextSize) {
        return Row(
          children: [
            Expanded(child: children.first),
            const SizedBox(width: LibraryDesign.xxl),
            Expanded(child: children.last),
          ],
        );
      }
      return Column(
        children: [
          children.first,
          const SizedBox(height: LibraryDesign.sm),
          children.last,
        ],
      );
    },
  );
}
