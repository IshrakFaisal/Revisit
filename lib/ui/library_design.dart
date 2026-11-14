import 'package:flutter/material.dart';

import '../domain/bookmark.dart';

/// Design tokens for the library only. Flutter's native equivalent of CSS
/// variables; the editor, details, storage and application theme are unchanged.
class LibraryDesign {
  LibraryDesign.of(BuildContext context) : theme = Theme.of(context);
  final ThemeData theme;

  static const zero = 0.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const section = 32.0;
  static const hero = 40.0;
  static const radiusSmall = 8.0;
  static const radiusControl = 12.0;
  static const radiusCard = 18.0;
  static const radiusPanel = 24.0;
  static const borderWidth = 1.0;
  static const focusWidth = 2.0;
  static const iconSmall = 16.0;
  static const icon = 20.0;
  static const iconLarge = 32.0;
  static const labelSize = 12.0;
  static const bodySize = 14.0;
  static const titleSize = 18.0;
  static const headingSize = 24.0;
  static const displaySize = 46.0;
  static const bodyHeight = 1.5;
  static const headingHeight = 1.2;
  static const displayHeight = 1.09;
  static const tightTracking = -0.5;
  static const displayTracking = -2.0;
  static const labelTracking = 1.3;
  static const transition = Duration(milliseconds: 140);
  static const easing = Curves.easeOut;
  static const compactMax = 700.0;
  static const splitAt = 840.0;
  static const introAt = 1000.0;
  static const introHeight = 540.0;
  static const maxWidth = 1440.0;
  static const filtersInlineAt = 480.0;
  static const headerLabelsAt = 600.0;
  static const maxDecorativeTextSize = 20.0;
  static const lightAccent = Color(0xFF00734F);

  Color get surface => theme.colorScheme.surface;
  Color get text => theme.colorScheme.onSurface;
  Color get muted => theme.colorScheme.onSurfaceVariant;
  Color get primary => theme.colorScheme.primary;
  Color get accent => theme.brightness == Brightness.dark
      ? theme.colorScheme.secondary
      : lightAccent;
  Color get border => theme.colorScheme.outlineVariant;
  Color get hoverBorder =>
      Color.alphaBlend(primary.withValues(alpha: 0.45), surface);
  Color get clear => Colors.transparent;
  Color get hover => Color.alphaBlend(primary.withValues(alpha: 0.04), surface);
  Color get pressed =>
      Color.alphaBlend(primary.withValues(alpha: 0.08), surface);
  Color get selected =>
      Color.alphaBlend(primary.withValues(alpha: 0.06), surface);
  Color get iconBackground => selected;
  Color get accentBackground =>
      Color.alphaBlend(accent.withValues(alpha: 0.04), surface);
  List<BoxShadow> get panelShadow => [
    BoxShadow(
      color: primary.withValues(alpha: 0.04),
      blurRadius: hero,
      offset: const Offset(zero, md),
    ),
  ];

  Color priorityColor(Priority priority) => switch (priority) {
    Priority.high =>
      theme.brightness == Brightness.dark
          ? const Color(0xFFFFBFAB)
          : const Color(0xFFA83B22),
    Priority.medium => primary,
    Priority.low =>
      theme.brightness == Brightness.dark
          ? const Color(0xFF7AE0B5)
          : lightAccent,
  };
  Color priorityBackground(Priority priority) => Color.alphaBlend(
    priorityColor(priority).withValues(alpha: 0.06),
    surface,
  );

  TextStyle get title => TextStyle(
    fontFamily: theme.textTheme.titleMedium?.fontFamily,
    color: text,
    fontSize: titleSize,
    fontWeight: FontWeight.w700,
    height: headingHeight,
  );
  TextStyle get body => TextStyle(
    fontFamily: theme.textTheme.bodyMedium?.fontFamily,
    color: text,
    fontSize: bodySize,
    height: bodyHeight,
  );
  TextStyle get secondary => body.copyWith(color: muted);
  TextStyle get metadata => TextStyle(
    fontFamily: theme.textTheme.labelMedium?.fontFamily,
    color: muted,
    fontSize: labelSize,
    height: bodyHeight,
  );
  TextStyle get heading => TextStyle(
    fontFamily: theme.textTheme.headlineSmall?.fontFamily,
    color: text,
    fontSize: headingSize,
    fontWeight: FontWeight.w800,
    height: headingHeight,
    letterSpacing: tightTracking,
  );
}

/// A non-focusable ancestor of an existing control. It shows the child's
/// keyboard focus without adding a Tab stop or replacing its input behavior.
class LibraryControlFrame extends StatefulWidget {
  const LibraryControlFrame({
    super.key,
    required this.child,
    this.card = false,
    this.selected = false,
  });
  final Widget child;
  final bool card;
  final bool selected;

  @override
  State<LibraryControlFrame> createState() => _LibraryControlFrameState();
}

class _LibraryControlFrameState extends State<LibraryControlFrame> {
  bool _focused = false, _hovered = false, _pressed = false;

  @override
  Widget build(BuildContext context) {
    final design = LibraryDesign.of(context);
    final background = _pressed
        ? design.pressed
        : _hovered
        ? design.hover
        : widget.selected
        ? design.selected
        : design.surface;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (value) => setState(() => _focused = value),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : LibraryDesign.transition,
            curve: LibraryDesign.easing,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(
                widget.card
                    ? LibraryDesign.radiusCard
                    : LibraryDesign.radiusControl,
              ),
              border: Border.all(
                color: _focused
                    ? design.primary
                    : _hovered
                    ? design.hoverBorder
                    : widget.card
                    ? design.border
                    : design.clear,
                width: LibraryDesign.focusWidth,
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
