import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/app_theme.dart';
import '../utils/responsive.dart';
import 'app_bar_navigation_lead.dart';

/// Kerangka halaman standar (T3 / U1-3) untuk layar di dalam dan anak `MainShell`.
///
/// Mengisi seluruh lebar tersedia dengan padding horizontal 24 dp di tablet
/// (16 dp di HP), padding atas 20 dp di tablet (12 dp di HP), dan membatasi
/// lebar konten maksimum 1.680 dp di tablet (dipusatkan hanya bila viewport
/// konten lebih lebar dari 1.680 dp).
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const <Widget>[],
    required this.child,
    this.scrollable = true,
    this.maxWidth = AppTheme.kMaxPageWidth,
    this.floatingActionButton,
    this.backgroundColor = AppColors.bg,
    this.leading,
    this.onRefresh,
    this.embedded = false,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;
  final bool scrollable;
  final double maxWidth;
  final Widget? floatingActionButton;
  final Color backgroundColor;
  final Widget? leading;
  final Future<void> Function()? onRefresh;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    if (embedded) {
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (actions.isNotEmpty) ...[
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: actions,
            ),
            const SizedBox(height: 12),
          ],
          if (scrollable) child else Expanded(child: child),
        ],
      );
      if (!scrollable) return body;
      final scroll = SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: body,
      );
      return onRefresh == null
          ? scroll
          : RefreshIndicator(onRefresh: onRefresh!, child: scroll);
    }
    final isTablet = context.isTablet;
    final horizontalPad = isTablet ? 24.0 : 16.0;
    final topPad = isTablet ? 20.0 : 12.0;
    final bottomPad = isTablet ? 24.0 : 16.0;
    final resolvedLead = leading ?? appBarNavigationLead(context);
    final effectiveMaxWidth = isTablet ? maxWidth : double.infinity;

    final header = _AppPageHeader(
      title: title,
      subtitle: subtitle,
      actions: actions,
      leading: resolvedLead,
      isTablet: isTablet,
    );

    Widget wrapWidth(Widget inner) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: effectiveMaxWidth),
          child: SizedBox(width: double.infinity, child: inner),
        ),
      );
    }

    Widget content;
    if (scrollable) {
      final bodyColumn = wrapWidth(
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPad,
            topPad,
            horizontalPad,
            bottomPad,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              SizedBox(height: isTablet ? 20 : 14),
              child,
            ],
          ),
        ),
      );
      final scroll = SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: bodyColumn,
      );
      content = onRefresh != null
          ? RefreshIndicator(onRefresh: onRefresh!, child: scroll)
          : scroll;
    } else {
      content = wrapWidth(
        Padding(
          padding: EdgeInsets.fromLTRB(horizontalPad, topPad, horizontalPad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              SizedBox(height: isTablet ? 16 : 12),
              Expanded(child: child),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: backgroundColor,
      floatingActionButton: floatingActionButton,
      body: SafeArea(child: content),
    );
  }
}

class _AppPageHeader extends StatelessWidget {
  const _AppPageHeader({
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.leading,
    required this.isTablet,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? leading;
  final bool isTablet;

  @override
  Widget build(BuildContext context) {
    final stackActions =
        actions.isNotEmpty &&
        context.screenWidth < ResponsiveBreakpoints.tablet;

    return LayoutBuilder(
      builder: (context, constraints) {
        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: stackActions ? 20 : 24,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                letterSpacing: -0.4,
                height: 1.2,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ],
        );

        final actionWrap = Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions,
        );

        final mainRow = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 10)],
            Expanded(child: titleBlock),
            if (actions.isNotEmpty && !stackActions) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.55,
                ),
                child: actionWrap,
              ),
            ],
          ],
        );

        if (!stackActions) return mainRow;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            mainRow,
            const SizedBox(height: 12),
            if (actions.length == 1)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: actions.single,
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final action in actions)
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: action,
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// Grid kartu responsif yang menghitung jumlah kolom dari lebar tersedia
/// dan turun menjadi 1 kolom saat skala teks >= 1,5 di HP.
class AppResponsiveGrid extends StatelessWidget {
  const AppResponsiveGrid({
    super.key,
    required this.children,
    this.minTileWidth = 260,
    this.spacing = 12,
    this.maxColumns,
  });

  final List<Widget> children;
  final double minTileWidth;
  final double spacing;
  final int? maxColumns;

  static int computeColumns({
    required double availableWidth,
    required double minTileWidth,
    required double spacing,
    required bool isTablet,
    required double textScale,
    int? maxColumns,
  }) {
    if (!isTablet && textScale >= 1.5) return 1;
    final raw = ((availableWidth + spacing) / (minTileWidth + spacing)).floor();
    final clamped = raw < 1 ? 1 : raw;
    if (maxColumns != null && clamped > maxColumns) return maxColumns;
    return clamped;
  }

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final isTablet = context.isTablet;
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = computeColumns(
          availableWidth: constraints.maxWidth,
          minTileWidth: minTileWidth,
          spacing: spacing,
          isTablet: isTablet,
          textScale: textScale,
          maxColumns: maxColumns,
        );
        final tileWidth = (constraints.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children)
              SizedBox(width: tileWidth, child: child),
          ],
        );
      },
    );
  }
}
