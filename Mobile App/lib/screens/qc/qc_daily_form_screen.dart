import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/qc_daily_form_definitions.dart';
import '../../providers/auth_provider.dart';
import '../../providers/qc_daily_report_provider.dart';
import '../../services/qc_daily_report_export_service.dart';
import '../../widgets/cpms_page_title.dart';
import '../../widgets/export_options_dialog.dart';

class QcDailyFormScreen extends StatefulWidget {
  const QcDailyFormScreen({
    super.key,
    required this.form,
    required this.reportDate,
    this.readOnly = false,
    this.initialRecord,
  });

  final QcDailyFormDef form;
  final String reportDate;
  final bool readOnly;
  final QcDailyReportRecord? initialRecord;

  @override
  State<QcDailyFormScreen> createState() => _QcDailyFormScreenState();
}

class _QcDailyFormScreenState extends State<QcDailyFormScreen> {
  late Map<String, dynamic> _payload;
  late List<Map<String, String>> _tableRows;
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
    final existing =
        widget.initialRecord ??
        context.read<QcDailyReportProvider>().recordFor(widget.form.id);
    _payload = existing != null
        ? Map<String, dynamic>.from(existing.payload)
        : <String, dynamic>{};

    final userName = context.read<AuthProvider>().user?.fullName.trim() ?? '';
    if (!widget.readOnly &&
        userName.isNotEmpty &&
        (_payload['footer_checked_by']?.toString().trim().isEmpty ?? true)) {
      _payload['footer_checked_by'] = userName;
    }

    if (widget.form.layout == QcFormLayout.repeatingTable) {
      final raw = _payload['table_rows'];
      if (raw is List && raw.isNotEmpty) {
        _tableRows = raw
            .whereType<Map>()
            .map(
              (m) =>
                  m.map((k, v) => MapEntry(k.toString(), v?.toString() ?? '')),
            )
            .toList();
      } else {
        _tableRows = widget.form.initialRows
            .map((r) => Map<String, String>.from(r))
            .toList();
      }
      _payload['table_rows'] = _tableRows;
    } else {
      _tableRows = [];
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrl(String key, String initialValue) {
    return _controllers.putIfAbsent(
      key,
      () => TextEditingController(text: initialValue),
    );
  }

  void _setPayloadValue(String key, String value) {
    setState(() {
      _payload[key] = value;
    });
  }

  Future<void> _save({required bool markCompleted}) async {
    if (widget.form.layout == QcFormLayout.repeatingTable) {
      _payload['table_rows'] = _tableRows;
    }
    final progress = widget.form.calculateProgress(_payload);
    final provider = context.read<QcDailyReportProvider>();
    final ok = await provider.saveDailyReport(
      formId: widget.form.id,
      date: widget.reportDate,
      payload: _payload,
      completedFields: progress.completed,
      totalFields: progress.total,
      markCompleted: markCompleted,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: ok ? AppTheme.ink : const Color(0xFFDC2626),
        content: Text(
          ok
              ? (markCompleted
                    ? '${widget.form.title} marked completed'
                    : 'Draft saved')
              : (provider.errorMessage ?? 'Could not save report'),
        ),
      ),
    );
    if (ok && markCompleted) {
      Navigator.pop(context);
    }
  }

  void _openExportDialog() {
    if (widget.form.layout == QcFormLayout.repeatingTable) {
      _payload['table_rows'] = _tableRows;
    }
    ExportOptionsDialog.show(
      context,
      title: widget.form.title,
      subtitle: '${widget.form.docCode} · ${widget.reportDate}',
      baseFileName: '${widget.form.id}_${widget.reportDate}',
      onGeneratePdf: () => QcDailyReportExportService.generateSingleFormPdf(
        form: widget.form,
        reportDate: widget.reportDate,
        payload: _payload,
      ),
      onGenerateCsv: () => QcDailyReportExportService.generateSingleFormCsv(
        form: widget.form,
        reportDate: widget.reportDate,
        payload: _payload,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    final provider = context.watch<QcDailyReportProvider>();
    final progress = form.calculateProgress(_payload);
    final ratio = progress.total > 0
        ? (progress.completed / progress.total).clamp(0.0, 1.0)
        : 0.0;
    final percent = (ratio * 100).round();

    return Scaffold(
      backgroundColor: AppTheme.workspaceCanvas,
      appBar: AppBar(
        backgroundColor: kIsWeb ? const Color(0xFF4A154B) : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: CpmsPageTitle(form.title, icon: Icons.assignment_outlined),
        actions: [
          CpmsToolbarAction(
            label: 'Export',
            tooltip: 'Export Report',
            onPressed: _openExportDialog,
            icon: const Icon(
              Icons.download_outlined,
              color: kIsWeb ? Colors.white : AppTheme.ink,
            ),
          ),
          const CpmsWebNavActions(),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${form.docCode} · ${widget.reportDate}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${progress.completed}/${progress.total} ($percent%)',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 4,
                    backgroundColor: AppTheme.workspaceBorder,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppTheme.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: IgnorePointer(
              ignoring: widget.readOnly,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppTheme.pageMaxWidth,
                  ),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.pageHorizontalPadding,
                      10,
                      AppTheme.pageHorizontalPadding,
                      20,
                    ),
                    children: [
                      if (form.headerFields.isNotEmpty) ...[
                        _sectionCard(
                          title: 'Report Details',
                          child: Column(
                            children: [
                              for (final (i, field)
                                  in form.headerFields.indexed) ...[
                                _buildField(
                                  storageKey: 'header_${field.key}',
                                  field: field,
                                ),
                                if (i + 1 < form.headerFields.length)
                                  const SizedBox(height: 8),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (form.layout == QcFormLayout.checklist)
                        _buildChecklistSection(form)
                      else if (form.layout == QcFormLayout.matrix)
                        _buildMatrixSection(form)
                      else if (form.layout == QcFormLayout.keyValue)
                        _buildKeyValueSection(form)
                      else
                        _buildRepeatingTableSection(form),
                      const SizedBox(height: 8),
                      if (form.footerFields.isNotEmpty)
                        _sectionCard(
                          title: 'Verification & Sign-off',
                          child: Column(
                            children: [
                              for (final (i, field)
                                  in form.footerFields.indexed) ...[
                                _buildField(
                                  storageKey: 'footer_${field.key}',
                                  field: field,
                                ),
                                if (i + 1 < form.footerFields.length)
                                  const SizedBox(height: 8),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.pageHorizontalPadding,
              8,
              AppTheme.pageHorizontalPadding,
              10,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppTheme.workspaceBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth:
                        AppTheme.pageMaxWidth -
                        2 * AppTheme.pageHorizontalPadding,
                  ),
                  child: widget.readOnly
                      ? SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: _openExportDialog,
                            icon: const Icon(Icons.download_outlined, size: 16),
                            label: const Text('Export Report (PDF / CSV)'),
                          ),
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                onPressed: provider.isSaving
                                    ? null
                                    : () => _save(markCompleted: false),
                                icon: const Icon(Icons.save_outlined, size: 16),
                                label: const Text('Save Draft'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                onPressed: provider.isSaving
                                    ? null
                                    : () => _save(markCompleted: true),
                                icon: provider.isSaving
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.check_circle_outline,
                                        size: 16,
                                      ),
                                label: const Text('Mark Completed'),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.workspaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  InputDecoration _compactInput(String label, {String? hint}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(fontSize: 12),
        hintStyle: const TextStyle(fontSize: 12),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      );

  Widget _buildField({required String storageKey, required QcFieldDef field}) {
    final current = _payload[storageKey]?.toString() ?? '';
    if (field.options.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            field.label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final opt in field.options)
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text(opt),
                  selected: current == opt,
                  selectedColor: opt == 'NOT OK' || opt == 'NO'
                      ? const Color(0xFFDC2626)
                      : AppTheme.ink,
                  backgroundColor: Colors.white,
                  side: BorderSide(
                    color: current == opt
                        ? Colors.transparent
                        : AppTheme.workspaceBorder,
                  ),
                  labelStyle: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: current == opt ? Colors.white : AppTheme.ink,
                  ),
                  onSelected: (_) =>
                      _setPayloadValue(storageKey, current == opt ? '' : opt),
                ),
            ],
          ),
        ],
      );
    }

    return TextField(
      controller: _ctrl(storageKey, current),
      maxLines: field.multiline ? 2 : 1,
      style: const TextStyle(fontSize: 12.5),
      decoration: _compactInput(
        field.label,
        hint: field.hint.isEmpty ? null : field.hint,
      ),
      onChanged: (val) => _setPayloadValue(storageKey, val),
    );
  }

  Widget _buildChecklistSection(QcDailyFormDef form) {
    final cols = form.statusColumns.isEmpty
        ? [const QcFieldDef('status', 'Status')]
        : form.statusColumns;

    return Column(
      children: [
        for (final (idx, row) in form.rows.indexed) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.workspaceBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${idx + 1}. ${row.label}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 6),
                for (final col in cols) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (cols.length > 1)
                          SizedBox(
                            width: 96,
                            child: Text(
                              col.label,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.secondaryInk,
                              ),
                            ),
                          ),
                        for (final opt in form.statusOptions)
                          _statusChip(
                            label: opt,
                            selected:
                                _payload['row_${row.key}_${col.key}'] == opt,
                            isNegative: opt == 'NOT OK' || opt == 'NO',
                            onTap: () {
                              final key = 'row_${row.key}_${col.key}';
                              _setPayloadValue(
                                key,
                                _payload[key] == opt ? '' : opt,
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
                if (form.includeObservation) ...[
                  const SizedBox(height: 4),
                  TextField(
                    controller: _ctrl(
                      'row_${row.key}_obs',
                      _payload['row_${row.key}_obs']?.toString() ?? '',
                    ),
                    style: const TextStyle(fontSize: 12),
                    decoration: _compactInput(form.observationLabel),
                    onChanged: (v) => _setPayloadValue('row_${row.key}_obs', v),
                  ),
                ],
                if (form.includeCorrectiveAction) ...[
                  const SizedBox(height: 6),
                  TextField(
                    controller: _ctrl(
                      'row_${row.key}_action',
                      _payload['row_${row.key}_action']?.toString() ?? '',
                    ),
                    style: const TextStyle(fontSize: 12),
                    decoration: _compactInput(form.actionLabel),
                    onChanged: (v) =>
                        _setPayloadValue('row_${row.key}_action', v),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _buildMatrixSection(QcDailyFormDef form) {
    String lastSection = '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in form.rows) ...[
          if (row.section.isNotEmpty && row.section != lastSection) ...[
            Builder(
              builder: (_) {
                lastSection = row.section;
                return Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Text(
                    row.section,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: AppTheme.ink,
                    ),
                  ),
                );
              },
            ),
          ],
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.workspaceBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 600 ? 5 : 2;
                    final itemW =
                        (constraints.maxWidth - (cols - 1) * 6) / cols;
                    return Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var obs = 1; obs <= 5; obs++)
                          SizedBox(
                            width: itemW,
                            child: TextField(
                              controller: _ctrl(
                                'row_${row.key}_obs_$obs',
                                _payload['row_${row.key}_obs_$obs']
                                        ?.toString() ??
                                    '',
                              ),
                              style: const TextStyle(fontSize: 12),
                              decoration: _compactInput('Obs $obs'),
                              onChanged: (v) => _setPayloadValue(
                                'row_${row.key}_obs_$obs',
                                v,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildKeyValueSection(QcDailyFormDef form) {
    String lastSection = '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (idx, row) in form.rows.indexed) ...[
          if (row.section.isNotEmpty && row.section != lastSection) ...[
            Builder(
              builder: (_) {
                lastSection = row.section;
                return Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Text(
                    row.section,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: AppTheme.ink,
                    ),
                  ),
                );
              },
            ),
          ],
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.workspaceBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${idx + 1}. ${row.label}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _ctrl(
                    'row_${row.key}_obs',
                    _payload['row_${row.key}_obs']?.toString() ?? '',
                  ),
                  style: const TextStyle(fontSize: 12),
                  decoration: _compactInput(form.observationLabel),
                  onChanged: (v) => _setPayloadValue('row_${row.key}_obs', v),
                ),
                if (form.includeCorrectiveAction) ...[
                  const SizedBox(height: 6),
                  TextField(
                    controller: _ctrl(
                      'row_${row.key}_action',
                      _payload['row_${row.key}_action']?.toString() ?? '',
                    ),
                    style: const TextStyle(fontSize: 12),
                    decoration: _compactInput(form.actionLabel),
                    onChanged: (v) =>
                        _setPayloadValue('row_${row.key}_action', v),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRepeatingTableSection(QcDailyFormDef form) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (rowIndex, rowData) in _tableRows.indexed) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.workspaceBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Entry #${rowIndex + 1}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                    const Spacer(),
                    if (form.allowAddRow && _tableRows.length > 1)
                      IconButton(
                        tooltip: 'Remove row',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setState(() {
                            _tableRows.removeAt(rowIndex);
                            _payload['table_rows'] = _tableRows;
                          });
                        },
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 16,
                          color: Color(0xFFDC2626),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final (ci, col) in form.tableColumns.indexed) ...[
                  TextField(
                    controller: _ctrl(
                      'trow_${rowIndex}_${col.key}',
                      rowData[col.key] ?? '',
                    ),
                    style: const TextStyle(fontSize: 12),
                    decoration: _compactInput(col.label),
                    onChanged: (v) {
                      setState(() {
                        _tableRows[rowIndex][col.key] = v;
                        _payload['table_rows'] = _tableRows;
                      });
                    },
                  ),
                  if (ci + 1 < form.tableColumns.length)
                    const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        ],
        if (form.allowAddRow)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: () {
                setState(() {
                  _tableRows.add({
                    for (final col in form.tableColumns) col.key: '',
                  });
                  _payload['table_rows'] = _tableRows;
                });
              },
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add Row'),
            ),
          ),
      ],
    );
  }

  Widget _statusChip({
    required String label,
    required bool selected,
    required bool isNegative,
    required VoidCallback onTap,
  }) {
    final activeColor = isNegative ? const Color(0xFFDC2626) : AppTheme.ink;
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      label: Text(label),
      selected: selected,
      selectedColor: activeColor,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected ? activeColor : AppTheme.workspaceBorder,
      ),
      labelStyle: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: selected ? Colors.white : AppTheme.ink,
      ),
      onSelected: (_) => onTap(),
    );
  }
}
