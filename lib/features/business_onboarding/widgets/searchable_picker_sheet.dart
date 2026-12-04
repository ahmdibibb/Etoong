import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../config/app_theme.dart';
import '../../../utils/adaptive_modal.dart';
import '../models/business_type.dart';

/// Membuka pencarian modal untuk satu daftar pilihan. Mengembalikan nilai
/// terpilih, atau `null` saat ditutup.
///
/// [items] yang kosong tidak membuka modal: pemanggil bertanggung jawab
/// menampilkan keadaan kosong beserta sebabnya.
Future<T?> showSearchablePicker<T>({
  required BuildContext context,
  required String title,
  required List<T> items,
  required String Function(T) labelOf,
  required String Function(T) valueOf,
  String Function(T)? subtitleOf,
  String Function(T)? searchTextOf,
  String? selectedValue,
  String searchHint = 'Cari',
  String emptyMessage = 'Tidak ada pilihan',
  String? errorMessage,
}) {
  if (items.isEmpty && errorMessage == null) return Future.value(null);
  return showAdaptiveSheet<T>(
    context: context,
    builder: (_) => SearchablePickerSheet<T>(
      title: title,
      items: items,
      labelOf: labelOf,
      valueOf: valueOf,
      subtitleOf: subtitleOf,
      searchTextOf: searchTextOf,
      selectedValue: selectedValue,
      searchHint: searchHint,
      emptyMessage: emptyMessage,
      errorMessage: errorMessage,
    ),
  );
}

class SearchablePickerSheet<T> extends StatefulWidget {
  const SearchablePickerSheet({
    super.key,
    required this.title,
    required this.items,
    required this.labelOf,
    required this.valueOf,
    this.subtitleOf,
    this.searchTextOf,
    this.selectedValue,
    this.searchHint = 'Cari',
    this.emptyMessage = 'Tidak ada pilihan',
    this.errorMessage,
  });

  final String title;
  final List<T> items;
  final String Function(T) labelOf;
  final String Function(T) valueOf;
  final String Function(T)? subtitleOf;
  final String Function(T)? searchTextOf;
  final String? selectedValue;
  final String searchHint;
  final String emptyMessage;
  final String? errorMessage;

  @override
  State<SearchablePickerSheet<T>> createState() =>
      _SearchablePickerSheetState<T>();
}

class _SearchablePickerSheetState<T> extends State<SearchablePickerSheet<T>> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<T> get _filtered {
    final folded = foldForSearch(_query);
    if (folded.isEmpty) return widget.items;
    return [
      for (final item in widget.items)
        if (foldForSearch(_matcher(item)).contains(folded)) item,
    ];
  }

  String _matcher(T item) {
    final extra = widget.searchTextOf?.call(item) ?? '';
    final label = widget.labelOf(item);
    return extra.isEmpty ? label : '$label $extra';
  }

  void _select(T item) => Navigator.of(context).pop(item);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _filtered;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final height = MediaQuery.sizeOf(context).height;
    final titleStyle = theme.textTheme.titleMedium!;
    final searchStyle = theme.textTheme.bodyLarge!;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
      child: Row(
        children: [
          Expanded(child: Text(widget.title, style: titleStyle)),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'Tutup',
            iconSize: 22,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
    final search = Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: TextField(
          controller: _searchController,
          autofocus: true,
          style: searchStyle,
          textInputAction: TextInputAction.search,
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            hintText: widget.searchHint,
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Hapus pencarian',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.clear, size: 20),
                  ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
    );
    final notice =
        widget.errorMessage ??
        (filtered.isNotEmpty
            ? null
            : _query.isEmpty
            ? widget.emptyMessage
            : 'Tidak ada hasil untuk "$_query". Ubah kata pencarian.');
    Widget row(BuildContext context, int index) {
      final item = filtered[index];
      return _PickerRow(
        label: widget.labelOf(item),
        subtitle: widget.subtitleOf?.call(item),
        selected: widget.valueOf(item) == widget.selectedValue,
        onTap: () => _select(item),
      );
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.only(bottom: keyboard),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.max(0, math.min(height * 0.8, height - keyboard)),
          ),
          child: FocusTraversalGroup(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scaler = MediaQuery.textScalerOf(context);
                final title = TextPainter(
                  text: TextSpan(text: widget.title, style: titleStyle),
                  textDirection: Directionality.of(context),
                  textScaler: scaler,
                )..layout(maxWidth: math.max(0, constraints.maxWidth - 76));
                final headerHeight = 12 + math.max(48, title.height);
                title.dispose();
                final searchHeight =
                    16 +
                    math.max(
                      48,
                      scaler.scale(searchStyle.fontSize!) *
                              (searchStyle.height ?? 1.35) +
                          24,
                    );
                if (constraints.maxHeight <= headerHeight + searchHeight) {
                  return CustomScrollView(
                    shrinkWrap: true,
                    slivers: [
                      SliverToBoxAdapter(child: header),
                      SliverToBoxAdapter(child: search),
                      if (notice != null)
                        SliverToBoxAdapter(
                          child: _PickerNotice(message: notice),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.only(bottom: 12),
                          sliver: SliverList.builder(
                            itemCount: filtered.length,
                            itemBuilder: row,
                          ),
                        ),
                    ],
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    search,
                    Flexible(
                      child: notice == null
                          ? ListView.builder(
                              shrinkWrap: true,
                              padding: const EdgeInsets.only(bottom: 12),
                              itemCount: filtered.length,
                              itemBuilder: row,
                            )
                          : SingleChildScrollView(
                              child: _PickerNotice(message: notice),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PickerNotice extends StatelessWidget {
  const _PickerNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
    child: Text(
      message,
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
    ),
  );
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Focus(
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key != LogicalKeyboardKey.enter &&
            key != LogicalKeyboardKey.space) {
          return KeyEventResult.ignored;
        }
        onTap();
        return KeyEventResult.handled;
      },
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: theme.textTheme.bodyLarge),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Text(
                            subtitle!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (selected)
                    const Icon(Icons.check, size: 20, color: AppColors.primary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
