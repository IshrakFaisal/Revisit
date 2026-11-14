import 'package:flutter/material.dart';

import '../domain/bookmark.dart';
import 'library_design.dart';

abstract final class RevisitStyle {
  static const ink = Color(0xFF1B1934);
  static const blue = Color(0xFF3438E8);
  static const green = Color(0xFF00875D);
  static const muted = Color(0xFF666985);
  static const line = Color(0xFFE7E9F4);

  static ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final colors = ColorScheme.fromSeed(seedColor: blue, brightness: brightness)
        .copyWith(
          primary: dark ? const Color(0xFFB8BBFF) : blue,
          secondary: dark ? const Color(0xFF74DDB3) : green,
          surface: dark ? const Color(0xFF1B1C2C) : Colors.white,
          onSurface: dark ? const Color(0xFFEEEFFC) : ink,
          onSurfaceVariant: dark ? const Color(0xFFBEC2DA) : muted,
          outlineVariant: dark ? const Color(0xFF37394E) : line,
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      fontFamily: 'Manrope',
    );
    return base.copyWith(
      scaffoldBackgroundColor: dark
          ? const Color(0xFF121321)
          : const Color(0xFFF8F9FE),
      textTheme: base.textTheme.copyWith(
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.55),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.55),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          textStyle: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xFF232538) : const Color(0xFFF8F9FE),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
      ),
      dividerTheme: DividerThemeData(color: colors.outlineVariant),
    );
  }
}

class RevisitBackdrop extends StatelessWidget {
  const RevisitBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      if (Theme.of(context).brightness == Brightness.light)
        Positioned.fill(
          child: ExcludeSemantics(
            child: Image.asset(
              'assets/images/revisit-grid.png',
              fit: BoxFit.cover,
            ),
          ),
        ),
      Positioned.fill(child: child),
    ],
  );
}

class PriorityBadge extends StatelessWidget {
  const PriorityBadge(this.priority, {super.key});
  final Priority priority;
  @override
  Widget build(BuildContext context) {
    final design = LibraryDesign.of(context);
    final color = design.priorityColor(priority);
    final label = switch (priority) {
      Priority.high => 'High',
      Priority.medium => 'Medium',
      Priority.low => 'Low',
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LibraryDesign.sm,
        vertical: LibraryDesign.xs,
      ),
      decoration: BoxDecoration(
        color: design.priorityBackground(priority),
        borderRadius: BorderRadius.circular(LibraryDesign.radiusSmall),
      ),
      child: Text(
        '$label priority',
        style: design.metadata.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class LibraryIntro extends StatelessWidget {
  const LibraryIntro({
    super.key,
    required this.count,
    required this.active,
    required this.onAdd,
  });
  final int count, active;
  final VoidCallback? onAdd;
  @override
  Widget build(BuildContext context) {
    final design = LibraryDesign.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        LibraryDesign.xxl,
        LibraryDesign.hero,
        LibraryDesign.section,
        LibraryDesign.xxl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'A LITTLE INTENTION. A BETTER RETURN.',
            style: TextStyle(
              color: design.accent,
              fontSize: LibraryDesign.labelSize,
              letterSpacing: LibraryDesign.labelTracking,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: LibraryDesign.xxl),
          Text(
            'Save with\nintention.',
            style: TextStyle(
              fontSize: LibraryDesign.displaySize,
              height: LibraryDesign.displayHeight,
              fontWeight: FontWeight.w800,
              letterSpacing: LibraryDesign.displayTracking,
              color: design.text,
            ),
          ),
          Text(
            'Return with\npurpose.',
            style: TextStyle(
              fontSize: LibraryDesign.displaySize,
              height: LibraryDesign.displayHeight,
              fontWeight: FontWeight.w800,
              letterSpacing: LibraryDesign.displayTracking,
              color: design.primary,
            ),
          ),
          const SizedBox(height: LibraryDesign.xxl),
          Text(
            'Keep the links that matter. Remember why you saved them. Pick up where your curiosity left off.',
            style: TextStyle(
              fontSize: LibraryDesign.bodySize,
              height: LibraryDesign.bodyHeight,
              color: design.muted,
            ),
          ),
          const SizedBox(height: LibraryDesign.xxl),
          if (onAdd != null)
            LibraryControlFrame(
              child: FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: LibraryDesign.icon),
                label: const Text('New bookmark'),
              ),
            ),
          const SizedBox(height: LibraryDesign.section),
          Wrap(
            spacing: LibraryDesign.section,
            runSpacing: LibraryDesign.lg,
            children: [
              _Stat('$count', 'Saved in your library'),
              _Stat('$active', 'Active bookmarks'),
            ],
          ),
          const SizedBox(height: LibraryDesign.section),
          Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: LibraryDesign.iconSmall,
                color: design.accent,
              ),
              const SizedBox(width: LibraryDesign.sm),
              Expanded(
                child: Text(
                  'Your links. On your device.',
                  style: TextStyle(
                    fontSize: LibraryDesign.labelSize,
                    color: design.muted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: LibraryDesign.of(context).heading),
      Text(
        label,
        style: TextStyle(
          color: LibraryDesign.of(context).muted,
          fontSize: LibraryDesign.labelSize,
        ),
      ),
    ],
  );
}
