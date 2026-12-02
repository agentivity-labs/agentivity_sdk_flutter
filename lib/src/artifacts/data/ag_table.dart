import 'dart:convert';

import 'package:flutter/material.dart';

import '../../ag_ui/widgets/ag_ui_markdown_body.dart';
import '../registry.dart';
import '../shell/ag_artifact_image.dart';

/// A table of rows compared on the same columns: the standard AG-UI `Table` widget.
///
/// Agent props (the same in the React SDK and in the platform's widget catalog):
/// ```json
/// {
///   "title": "Inbox — 3 e-mails",
///   "caption": "Received in the last 24 hours",
///   "columns": [
///     {"label": "Priority", "type": "status"},
///     {"label": "From"},
///     {"label": "Received", "type": "date"},
///     {"label": "Amount", "type": "number"}
///   ],
///   "rows": [
///     {"id": "m1", "group": "Urgent", "cells": [{"label": "Urgent", "tone": "danger"}, "Sarah Chen", "2026-12-02T09:12:00Z", 1200],
///      "detail": {"text": "**Draft reply**\n> Hi Sarah, …"}, "actions": [{"id": "archive", "label": "Archive"}]}
///   ],
///   "actions": [{"id": "reply", "label": "Reply", "tone": "primary"}],
///   "emptyText": "Nothing new"
/// }
/// ```
/// Columns are typed (`text`, `number`, `date`, `link`, `status`, `progress`); a cell may also hold a widget that only shows
/// (`{"widget": {"type", "props"}}`). A row may open onto a `detail` and belong to a `group`. With `actions`, each row gets buttons
/// and the table asks: a click answers `{"action", "row", "label"}` through `__onSubmit`, then the table is answered. Without
/// actions, it only shows.
class AgTable extends StatefulWidget {
  const AgTable({super.key, required this.props});

  final Map<String, dynamic> props;

  /// Whether a Table with these props asks the person something: it has actions, on the table or on a row.
  static bool asks(Map<String, dynamic> props) {
    bool any(Object? actions) => actions is List && actions.isNotEmpty;
    if (any(props['actions'])) return true;
    final rows = props['rows'];
    return rows is List && rows.any((row) => row is Map && any(row['actions']));
  }

  @override
  State<AgTable> createState() => _AgTableState();
}

enum _ColumnType { text, number, date, link, status, progress }

class _Column {
  _Column(this.label, this.type, this.align, this.sortable);

  final String label;
  final _ColumnType type;
  final TextAlign? align;
  final bool sortable;

  static _Column of(Object? raw) {
    final map = raw is Map ? raw : const {};
    final type = switch (map['type']?.toString()) {
      'number' => _ColumnType.number,
      'date' => _ColumnType.date,
      'link' => _ColumnType.link,
      'status' => _ColumnType.status,
      'progress' => _ColumnType.progress,
      _ => _ColumnType.text,
    };
    final align = switch (map['align']?.toString()) {
      'start' => TextAlign.start,
      'center' => TextAlign.center,
      'end' => TextAlign.end,
      _ => null,
    };
    return _Column(map['label']?.toString() ?? (raw is String ? raw : ''), type, align, map['sortable'] != false);
  }

  TextAlign get textAlign => align ?? (type == _ColumnType.number ? TextAlign.end : TextAlign.start);

  double get minWidth => switch (type) {
    _ColumnType.progress => 120,
    _ColumnType.number => 90,
    _ColumnType.status => 110,
    _ColumnType.date => 110,
    _ => 130,
  };
}

class _Row {
  _Row(this.index, this.id, this.cells, this.group, this.detail, this.actions);

  final int index;
  final String id;
  final List<Object?> cells;
  final String? group;
  final Map? detail;
  final List<Map> actions;

  Object? cell(int column) => column < cells.length ? cells[column] : null;
}

class _AgTableState extends State<AgTable> {
  int? _sortColumn;
  bool _ascending = true;
  final Set<int> _open = {};

  /// The action chosen, once the person answered: the table is then answered and its buttons inert.
  String? _answered;

  static const double _rowHeight = 38;

  List<_Column> get _columns => [for (final c in (widget.props['columns'] as List? ?? const [])) _Column.of(c)];

  List<Map> _actionsOf(Object? raw) => [
    for (final a in (raw is List ? raw : const []))
      if (a is Map && a['id'] != null) a,
  ];

  List<_Row> get _rows {
    final raw = widget.props['rows'] as List? ?? const [];
    return [
      for (var i = 0; i < raw.length; i++)
        if (raw[i] is Map)
          _Row(
            i,
            (raw[i] as Map)['id']?.toString() ?? '${i + 1}',
            (raw[i] as Map)['cells'] is List ? List<Object?>.from((raw[i] as Map)['cells'] as List) : const [],
            (raw[i] as Map)['group']?.toString(),
            (raw[i] as Map)['detail'] is Map ? (raw[i] as Map)['detail'] as Map : null,
            _actionsOf((raw[i] as Map)['actions']),
          ),
    ];
  }

  void _sortBy(int column) => setState(() {
    if (_sortColumn == column) {
      _ascending = !_ascending;
    } else {
      _sortColumn = column;
      _ascending = true;
    }
  });

  void _act(_Row row, Map action) {
    final onSubmit = widget.props['__onSubmit'] as Function?;
    if (onSubmit == null || _answered != null) return;
    final id = action['id'].toString();
    setState(() => _answered = '$id:${row.id}');
    onSubmit(jsonEncode({'action': id, 'row': row.id, 'label': action['label']?.toString() ?? id}));
  }

  // ── Values, sorted the way their column says ───────────────────────────────

  static String _textOf(Object? value) => switch (value) {
    null => '',
    final Map m when m['label'] != null => m['label'].toString(),
    final Map m when m['widget'] is Map => (m['widget'] as Map)['type']?.toString() ?? '',
    _ => value.toString(),
  };

  static num? _numberOf(Object? value) => switch (value) {
    final num n => n,
    final String s => num.tryParse(s.replaceAll(RegExp(r'[\s,]'), '')),
    _ => null,
  };

  static DateTime? _dateOf(Object? value) => value is String ? DateTime.tryParse(value.trim()) : null;

  int _compare(_Column column, Object? a, Object? b) {
    switch (column.type) {
      case _ColumnType.number:
      case _ColumnType.progress:
        final x = _numberOf(a), y = _numberOf(b);
        if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1;
        return x.compareTo(y);
      case _ColumnType.date:
        final x = _dateOf(a), y = _dateOf(b);
        if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1;
        return x.compareTo(y);
      default:
        return _textOf(a).toLowerCase().compareTo(_textOf(b).toLowerCase());
    }
  }

  /// The rows in display order: by group (in the order groups first appear), sorted inside each group.
  List<(String?, List<_Row>)> _arranged(List<_Column> columns, List<_Row> rows) {
    final groups = <String?, List<_Row>>{};
    for (final row in rows) {
      groups.putIfAbsent(row.group, () => []).add(row);
    }
    final sort = _sortColumn;
    if (sort != null && sort < columns.length) {
      for (final list in groups.values) {
        list.sort((a, b) {
          final order = _compare(columns[sort], a.cell(sort), b.cell(sort));
          return _ascending ? order : -order;
        });
      }
    }
    return [for (final entry in groups.entries) (entry.key, entry.value)];
  }

  // ── Drawing ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final columns = _columns;
    final rows = _rows;
    final title = widget.props['title']?.toString() ?? 'Table';
    final caption = widget.props['caption']?.toString();
    final tableActions = _actionsOf(widget.props['actions']);
    final hasActions = tableActions.isNotEmpty || rows.any((r) => r.actions.isNotEmpty);
    final hasDetail = rows.any((r) => r.detail != null);
    final grouped = rows.any((r) => r.group != null);
    final actionsSide = hasActions ? 20.0 + 78.0 * (tableActions.length + rows.fold<int>(0, (m, r) => r.actions.length > m ? r.actions.length : m)) : 0.0;

    final muted = cs.onSurface.withValues(alpha: 0.55);
    final count = rows.length == 1 ? '1 row' : '${rows.length} rows';
    // No card around it: a title line, then the table in one thin frame.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 8,
              children: [
                Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: cs.onSurface)),
                if (rows.isNotEmpty || (caption != null && caption.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 1),
                    child: Text([if (rows.isNotEmpty) count, if (caption != null && caption.isNotEmpty) caption].join(' · '), style: TextStyle(fontSize: 12, color: muted)),
                  ),
              ],
            ),
          ),
          if (columns.isEmpty || rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(widget.props['emptyText']?.toString() ?? 'No rows', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: muted)),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                // Each column as wide as it needs at least; the room left is shared, so a narrow table fills its card.
                final leading = hasDetail ? 28.0 : 0.0;
                final cellsWidth = columns.fold<double>(0, (sum, c) => sum + c.minWidth) + leading;
                // Short of room (a chat), the buttons of a row go under it, where they are in sight without scrolling sideways.
                final actionsBelow = hasActions && constraints.maxWidth.isFinite && cellsWidth + actionsSide > constraints.maxWidth;
                final actionsWidth = actionsBelow ? 0.0 : actionsSide;
                final minTotal = cellsWidth + actionsWidth;
                final spare = constraints.maxWidth.isFinite && constraints.maxWidth > minTotal ? (constraints.maxWidth - minTotal) / columns.length : 0.0;
                final widths = [for (final c in columns) c.minWidth + spare];
                final total = widths.fold<double>(0, (s, w) => s + w) + leading + actionsWidth;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: DecoratedBox(
                    decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)), borderRadius: BorderRadius.circular(12)),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: total,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _header(context, columns, widths, leading, actionsWidth),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 420),
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final (group, list) in _arranged(columns, rows)) ...[
                                      if (grouped) _groupHeader(context, group, list.length),
                                      for (var i = 0; i < list.length; i++) ..._row(context, columns, widths, leading, actionsWidth, list[i], i.isOdd, tableActions, actionsBelow: actionsBelow),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, List<_Column> columns, List<double> widths, double leading, double actionsWidth) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: _rowHeight,
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)))),
      child: Row(
        children: [
          SizedBox(width: leading),
          for (var i = 0; i < columns.length; i++)
            SizedBox(
              width: widths[i],
              child: InkWell(
                key: ValueKey('ag-table-header-$i'),
                onTap: columns[i].sortable ? () => _sortBy(i) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisAlignment: switch (columns[i].textAlign) {
                      TextAlign.end => MainAxisAlignment.end,
                      TextAlign.center => MainAxisAlignment.center,
                      _ => MainAxisAlignment.start,
                    },
                    children: [
                      Flexible(child: Text(columns[i].label, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: cs.onSurface.withValues(alpha: _sortColumn == i ? 0.85 : 0.55)))),
                      if (_sortColumn == i) Icon(_ascending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 13, color: cs.onSurface.withValues(alpha: 0.7)),
                    ],
                  ),
                ),
              ),
            ),
          SizedBox(width: actionsWidth),
        ],
      ),
    );
  }

  Widget _groupHeader(BuildContext context, String? group, int count) {
    final cs = Theme.of(context).colorScheme;
    // A group is a quiet heading over its rows, not a colored band.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: group ?? 'Other', style: TextStyle(fontWeight: FontWeight.w600, color: cs.onSurface.withValues(alpha: 0.75))),
          TextSpan(text: ' · $count', style: TextStyle(color: cs.onSurface.withValues(alpha: 0.45))),
        ]),
        style: const TextStyle(fontSize: 12),
      ),
    );
  }

  List<Widget> _row(BuildContext context, List<_Column> columns, List<double> widths, double leading, double actionsWidth, _Row row, bool odd, List<Map> tableActions, {bool actionsBelow = false}) {
    final cs = Theme.of(context).colorScheme;
    final open = _open.contains(row.index);
    final actions = [...tableActions, ...row.actions];
    final line = Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('ag-table-row-${row.id}'),
        onTap: row.detail == null ? null : () => setState(() => open ? _open.remove(row.index) : _open.add(row.index)),
        child: Container(
          constraints: const BoxConstraints(minHeight: _rowHeight),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.3)))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: leading,
                    child: row.detail == null ? null : Icon(open ? Icons.expand_more_rounded : Icons.chevron_right_rounded, size: 18, color: cs.onSurface.withValues(alpha: 0.6)),
                  ),
                  for (var i = 0; i < columns.length; i++)
                    SizedBox(
                      width: widths[i],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Align(
                          alignment: switch (columns[i].textAlign) {
                            TextAlign.end => Alignment.centerRight,
                            TextAlign.center => Alignment.center,
                            _ => Alignment.centerLeft,
                          },
                          child: _cell(context, columns[i], row.cell(i)),
                        ),
                      ),
                    ),
                  if (actionsWidth > 0)
                    SizedBox(
                      width: actionsWidth,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Wrap(alignment: WrapAlignment.end, spacing: 6, runSpacing: 4, children: [for (final action in actions) _actionButton(context, row, action)]),
                      ),
                    ),
                ],
              ),
              if (actionsBelow && actions.isNotEmpty)
                Padding(padding: EdgeInsets.fromLTRB(leading + 12, 0, 12, 10), child: Wrap(spacing: 6, runSpacing: 4, children: [for (final action in actions) _actionButton(context, row, action)])),
            ],
          ),
        ),
      ),
    );
    if (!open || row.detail == null) return [line];
    return [
      line,
      Container(
        padding: EdgeInsets.fromLTRB(leading + 12, 10, 12, 12),
        decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.025), border: Border(bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.3)))),
        child: _detail(context, row.detail!),
      ),
    ];
  }

  Widget _actionButton(BuildContext context, _Row row, Map action) {
    final cs = Theme.of(context).colorScheme;
    final id = action['id'].toString();
    final label = action['label']?.toString() ?? id;
    final chosen = _answered == '$id:${row.id}';
    final enabled = _answered == null && widget.props['__onSubmit'] != null;
    final tone = action['tone']?.toString();
    // Small buttons inside the rows: they should not weigh more than the cells.
    final style = ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
      minimumSize: const WidgetStatePropertyAll(Size(0, 24)),
      fixedSize: const WidgetStatePropertyAll(Size.fromHeight(24)),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
      side: tone == 'primary' ? null : WidgetStatePropertyAll(BorderSide(color: cs.outlineVariant)),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500)),
      foregroundColor: tone == 'danger' ? WidgetStatePropertyAll(cs.error) : (tone == 'primary' ? null : WidgetStatePropertyAll(cs.onSurface.withValues(alpha: 0.8))),
    );
    final key = ValueKey('ag-table-action-$id-${row.id}');
    final text = Text(chosen ? '✓ $label' : label);
    // The main action is a solid button: a tonal one reads as switched off on a light theme.
    if (tone == 'primary') {
      return FilledButton(
        key: key,
        style: style.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? cs.onSurface.withValues(alpha: 0.08) : cs.onSurface),
          foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? cs.onSurface.withValues(alpha: 0.4) : cs.surface),
        ),
        onPressed: enabled ? () => _act(row, action) : null,
        child: text,
      );
    }
    return chosen ? FilledButton.tonal(key: key, style: style, onPressed: null, child: text) : OutlinedButton(key: key, style: style, onPressed: enabled ? () => _act(row, action) : null, child: text);
  }

  Widget _detail(BuildContext context, Map detail) {
    final cs = Theme.of(context).colorScheme;
    if (_nested(context, detail['widget']) case final widget?) return widget;
    final text = detail['text']?.toString() ?? '';
    return AgUiMarkdownBody(data: text, textColor: cs.onSurface, textStyle: const TextStyle(fontSize: 12.5));
  }

  /// A widget held in a cell or a detail, when it is one that only shows; null otherwise (shown as its type).
  Widget? _nested(BuildContext context, Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type']?.toString();
    if (type == null || !artifactDisplayComponents.contains(type) || type == 'Table') return null;
    final props = raw['props'] is Map ? Map<String, dynamic>.from(raw['props'] as Map) : <String, dynamic>{};
    return buildArtifactsRegistry()[type]?.call(context, props);
  }

  Widget _cell(BuildContext context, _Column column, Object? value) {
    final cs = Theme.of(context).colorScheme;
    final style = TextStyle(fontSize: 13, color: cs.onSurface);
    if (value is Map && value['widget'] != null) {
      return _nested(context, value['widget']) ?? Text((value['widget'] as Map?)?['type']?.toString() ?? '', style: style.copyWith(color: cs.onSurface.withValues(alpha: 0.5)));
    }
    switch (column.type) {
      case _ColumnType.status:
        return _badge(context, value);
      case _ColumnType.progress:
        final n = (_numberOf(value is Map ? value['value'] : value) ?? 0).clamp(0, 100).toDouble();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: SizedBox(width: 64, child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: n / 100, minHeight: 6, backgroundColor: cs.surfaceContainerHighest)))),
            const SizedBox(width: 6),
            Text('${n.round()}%', style: style.copyWith(fontSize: 11.5)),
          ],
        );
      case _ColumnType.link:
        final href = value is Map ? value['href']?.toString() : value?.toString();
        final label = value is Map ? (value['label'] ?? value['href'])?.toString() ?? '' : value?.toString() ?? '';
        final url = agSafeHttpUrl(href);
        return InkWell(
          onTap: url == null ? null : () => AgArtifactLinks.open(context, url),
          child: Text(label, overflow: TextOverflow.ellipsis, style: style.copyWith(color: url == null ? cs.onSurface : cs.primary, decoration: url == null ? null : TextDecoration.underline)),
        );
      case _ColumnType.number:
        final n = _numberOf(value);
        return Text(n == null ? _textOf(value) : _formatNumber(n), textAlign: column.textAlign, style: style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
      case _ColumnType.date:
        final date = _dateOf(value);
        return Text(date == null ? _textOf(value) : _formatDate(context, date, value as String), style: style);
      case _ColumnType.text:
        if (value is Map && value['tone'] != null) return _badge(context, value);
        return Text(_textOf(value), style: style, softWrap: true);
    }
  }

  /// A status: a colored badge. A plain text is a neutral one, unless it starts with a mark (🔴 🟠 🟡 🟢 🔵 ⚪).
  Widget _badge(BuildContext context, Object? value) {
    final cs = Theme.of(context).colorScheme;
    var label = _textOf(value).trim();
    var tone = value is Map ? value['tone']?.toString() : null;
    if (tone == null) {
      const marks = {'🔴': 'danger', '🟠': 'warning', '🟡': 'warning', '🟢': 'success', '🔵': 'info', '⚪': 'neutral'};
      for (final mark in marks.entries) {
        if (label.startsWith(mark.key)) {
          tone = mark.value;
          label = label.substring(mark.key.length).trim();
          break;
        }
      }
    }
    final color = switch (tone) {
      'success' => const Color(0xFF10b981),
      'warning' => const Color(0xFFf59e0b),
      'danger' || 'error' => const Color(0xFFef4444),
      'info' => const Color(0xFF3b82f6),
      _ => cs.onSurface.withValues(alpha: 0.55),
    };
    if (label.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: tone == null || tone == 'neutral' ? cs.onSurface.withValues(alpha: 0.75) : Color.lerp(color, Colors.black, 0.25)))),
        ],
      ),
    );
  }

  static String _formatNumber(num n) {
    final negative = n < 0;
    final abs = n.abs();
    final whole = abs.truncate().toString();
    final grouped = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    final fraction = abs is double && abs != abs.truncateToDouble() ? abs.toStringAsFixed(2).split('.').last.replaceFirst(RegExp(r'0+$'), '') : '';
    return '${negative ? '-' : ''}$grouped${fraction.isEmpty ? '' : '.$fraction'}';
  }

  static String _formatDate(BuildContext context, DateTime date, String raw) {
    final local = date.toLocal();
    final day = MaterialLocalizations.of(context).formatMediumDate(local);
    final hasTime = raw.contains('T') || raw.contains(' ');
    return hasTime ? '$day ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(local))}' : day;
  }
}
