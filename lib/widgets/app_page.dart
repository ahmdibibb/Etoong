import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/app_theme.dart';
import '../utils/responsive.dart';
import 'app_bar_navigation_lead.dart';

/// Kerangka halaman standar (T3 / U1-3 / D4) untuk layar di dalam dan anak `MainShell`.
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
    this.refreshEnabled = true,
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
  final bool refreshEnabled;
  final bool embedded;

  Widget _buildRefreshButton() {
    return IconButton(
      tooltip: 'Muat ulang',
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      onPressed: refreshEnabled ? onRefresh : null,
      icon: const Icon(Icons.refresh_rounded),
    );
  }

  @override
  Widget build(BuildContext context) {
    final refreshButton = onRefresh != null ? _buildRefreshButton() : null;

    if (embedded) {
      final embeddedActions = [
        ...actions,
        ?refreshButton,
      ];
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (embeddedActions.isNotEmpty) ...[
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: embeddedActions,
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
      refreshButton: refreshButton,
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
    required this.refreshButton,
    required this.leading,
    required this.isTablet,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? refreshButton;
  final Widget? leading;
  final bool isTablet;

  static bool _isLabeledAction(Widget widget) => widget is ButtonStyleButton;

  Widget _wrapCompactMobileActions(BuildContext context, Widget child) {
    final base = Theme.of(context);
    const compactPadding = EdgeInsets.symmetric(horizontal: 14, vertical: 10);
    const compactMinSize = Size(48, 44);
    ButtonStyle mergeCompact(ButtonStyle? existing) =>
        (existing ?? const ButtonStyle()).copyWith(
          minimumSize: const WidgetStatePropertyAll(compactMinSize),
          padding: const WidgetStatePropertyAll(compactPadding),
          tapTargetSize: MaterialTapTargetSize.padded,
        );

    return Theme(
      data: base.copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: mergeCompact(base.filledButtonTheme.style),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: mergeCompact(base.elevatedButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: mergeCompact(base.outlinedButtonTheme.style),
        ),
        textButtonTheme: TextButtonThemeData(
          style: mergeCompact(base.textButtonTheme.style),
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNarrowViewport = context.screenWidth < ResponsiveBreakpoints.tablet;
    final titleStyle = GoogleFonts.inter(
      fontSize: isNarrowViewport ? 20 : 24,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
      letterSpacing: -0.4,
      height: 1.2,
    );

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: titleStyle,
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

    if (!isNarrowViewport) {
      final trailingItems = [...actions, ?refreshButton];
      return LayoutBuilder(
        builder: (context, constraints) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 10)],
            Expanded(child: titleBlock),
            if (trailingItems.isNotEmpty) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.55,
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: trailingItems,
                ),
              ),
            ],
          ],
        ),
      );
    }

    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(16) / 16.0;
    final hasLabeledAction = actions.any(_isLabeledAction);
    final minIntactTitleWidth = _computeMinIntactTitleWidth(
      title,
      titleStyle,
      textScaler,
      Directionality.of(context),
    );

    final actionsWidget = actions.isEmpty
        ? null
        : _wrapCompactMobileActions(
            context,
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions,
            ),
          );

    return _MobileHeaderLayout(
      minIntactTitleWidth: minIntactTitleWidth,
      forceStackActions: hasLabeledAction && textScale >= 1.5,
      leading: leading,
      title: titleBlock,
      actions: actionsWidget,
      refresh: refreshButton,
    );
  }
}

double _computeMinIntactTitleWidth(
  String title,
  TextStyle style,
  TextScaler textScaler,
  TextDirection textDirection,
) {
  final words = title
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return 0;

  final painter = TextPainter(
    textDirection: textDirection,
    textScaler: textScaler,
    maxLines: 2,
  );

  var maxWordWidth = 0.0;
  for (final word in words) {
    painter.text = TextSpan(text: word, style: style);
    painter.layout();
    if (painter.width > maxWordWidth) maxWordWidth = painter.width;
  }

  painter.text = TextSpan(text: title, style: style);
  painter.layout();
  final singleLineWidth = painter.width;

  var lo = maxWordWidth.ceilToDouble();
  var hi = singleLineWidth.ceilToDouble();
  if (lo >= hi) {
    painter.dispose();
    return lo;
  }

  while (hi - lo > 1) {
    final mid = ((lo + hi) / 2).floorToDouble();
    painter.layout(maxWidth: mid);
    if (!painter.didExceedMaxLines) {
      hi = mid;
    } else {
      lo = mid;
    }
  }
  painter.dispose();
  return hi;
}

enum _HeaderSlot { leading, title, actions, refresh }

class _HeaderParentData extends ContainerBoxParentData<RenderBox> {
  _HeaderSlot? slot;
}

class _HeaderSlotWidget extends ParentDataWidget<_HeaderParentData> {
  const _HeaderSlotWidget({required this.slot, required super.child});

  final _HeaderSlot slot;

  @override
  void applyParentData(RenderObject renderObject) {
    final parentData = renderObject.parentData! as _HeaderParentData;
    if (parentData.slot != slot) {
      parentData.slot = slot;
      renderObject.parent?.markNeedsLayout();
    }
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _MobileHeaderLayout;
}

class _MobileHeaderLayout extends MultiChildRenderObjectWidget {
  _MobileHeaderLayout({
    required this.minIntactTitleWidth,
    required this.forceStackActions,
    Widget? leading,
    required Widget title,
    Widget? actions,
    Widget? refresh,
  }) : super(
         children: [
           if (leading != null)
             _HeaderSlotWidget(slot: _HeaderSlot.leading, child: leading),
           _HeaderSlotWidget(slot: _HeaderSlot.title, child: title),
           if (actions != null)
             _HeaderSlotWidget(slot: _HeaderSlot.actions, child: actions),
           if (refresh != null)
             _HeaderSlotWidget(slot: _HeaderSlot.refresh, child: refresh),
         ],
       );

  final double minIntactTitleWidth;
  final bool forceStackActions;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderMobileHeader(
      minIntactTitleWidth: minIntactTitleWidth,
      forceStackActions: forceStackActions,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMobileHeader renderObject,
  ) {
    renderObject
      ..minIntactTitleWidth = minIntactTitleWidth
      ..forceStackActions = forceStackActions;
  }
}

class _RenderMobileHeader extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _HeaderParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _HeaderParentData> {
  _RenderMobileHeader({
    required double minIntactTitleWidth,
    required bool forceStackActions,
  }) : _minIntactTitleWidth = minIntactTitleWidth,
       _forceStackActions = forceStackActions;

  double _minIntactTitleWidth;
  set minIntactTitleWidth(double value) {
    if (_minIntactTitleWidth == value) return;
    _minIntactTitleWidth = value;
    markNeedsLayout();
  }

  bool _forceStackActions;
  set forceStackActions(bool value) {
    if (_forceStackActions == value) return;
    _forceStackActions = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _HeaderParentData) {
      child.parentData = _HeaderParentData();
    }
  }

  RenderBox? _childFor(_HeaderSlot slot) {
    var child = firstChild;
    while (child != null) {
      final pd = child.parentData! as _HeaderParentData;
      if (pd.slot == slot) return child;
      child = pd.nextSibling;
    }
    return null;
  }

  @override
  void performLayout() {
    final maxW = constraints.maxWidth;
    final leading = _childFor(_HeaderSlot.leading);
    final title = _childFor(_HeaderSlot.title)!;
    final actions = _childFor(_HeaderSlot.actions);
    final refresh = _childFor(_HeaderSlot.refresh);

    const leadGap = 10.0;
    const actionGap = 8.0;
    const rowGap = 10.0;

    var leadW = 0.0;
    var leadH = 0.0;
    if (leading != null) {
      leading.layout(BoxConstraints(maxWidth: maxW), parentUsesSize: true);
      leadW = leading.size.width + leadGap;
      leadH = leading.size.height;
    }

    var refreshW = 0.0;
    var refreshH = 0.0;
    if (refresh != null) {
      refresh.layout(BoxConstraints(maxWidth: maxW), parentUsesSize: true);
      refreshW = refresh.size.width + actionGap;
      refreshH = refresh.size.height;
    }

    var actionsW = 0.0;
    var actionsH = 0.0;
    var inlineActions = false;
    if (actions != null) {
      actions.layout(BoxConstraints(maxWidth: maxW), parentUsesSize: true);
      actionsW = actions.size.width;
      actionsH = actions.size.height;
      final remainingForTitle = maxW - leadW - refreshW - (actionsW + actionGap);
      inlineActions =
          !_forceStackActions && remainingForTitle >= _minIntactTitleWidth;
    }

    final titleMaxW = math.max(
      0.0,
      maxW - leadW - refreshW - (inlineActions ? actionsW + actionGap : 0.0),
    );
    title.layout(
      BoxConstraints(minWidth: titleMaxW, maxWidth: titleMaxW),
      parentUsesSize: true,
    );

    final topRowH = math.max(
      math.max(leadH, title.size.height),
      math.max(refreshH, inlineActions ? actionsH : 0.0),
    );

    if (leading != null) {
      (leading.parentData! as _HeaderParentData).offset = Offset.zero;
    }
    (title.parentData! as _HeaderParentData).offset = Offset(leadW, 0);

    if (refresh != null) {
      (refresh.parentData! as _HeaderParentData).offset = Offset(
        maxW - refresh.size.width,
        0,
      );
    }

    var totalH = topRowH;
    if (actions != null) {
      final pd = actions.parentData! as _HeaderParentData;
      if (inlineActions) {
        pd.offset = Offset(maxW - refreshW - actionsW, 0);
      } else {
        pd.offset = Offset(math.max(0.0, maxW - actionsW), topRowH + rowGap);
        totalH = topRowH + rowGap + actionsH;
      }
    }

    size = constraints.constrain(Size(maxW, totalH));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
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
