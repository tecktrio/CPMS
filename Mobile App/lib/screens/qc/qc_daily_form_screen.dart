import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/qc_daily_form_definitions.dart';
import '../../providers/auth_provider.dart';
import '../../providers/qc_daily_report_provider.dart';
import '../../providers/tenant_provider.dart';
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
  Timer? _draftTimer;
  bool _saving = false;
  bool _completing = false;
  bool _restoringDraft = false;
  bool _completedReport = false;
  bool _allowPop = false;
  bool _leaving = false;
  int _revision = 0;
  int _savedRevision = 0;
  String _saveStatus = '';
  String? _draftKey;
  String? _serverVersion;
  Future<bool>? _pendingSave;


  @override
  void initState() {
    super.initState();
    final existing =
        widget.initialRecord ??
        context.read<QcDailyReportProvider>().recordFor(widget.form.id);
    _completedReport = existing?.status == 'COMPLETED';
    _serverVersion = existing?.updatedAt?.toIso8601String();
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
    if (!widget.readOnly) {
      final user = context.read<AuthProvider>().user;
      final tenant = context.read<TenantProvider>().activeTenant;
      if (user != null && tenant != null) {
        _draftKey = 'qc_draft_${jsonEncode([tenant.tenantId, user.userId, widget.form.id, widget.reportDate])}';
        _restoringDraft = true;
        unawaited(_restoreDraft());
      }
    }
  }

  Future<void> _restoreDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_draftKey!);
      if (raw == null || !mounted) return;
      final saved = jsonDecode(raw) as Map<String, dynamic>;
      if (saved['server_version'] != _serverVersion) {
        _saveStatus = 'A newer server report exists; device draft not restored';
        return;
      }
      _payload = Map<String, dynamic>.from(saved['payload'] as Map);
      if (widget.form.layout == QcFormLayout.repeatingTable) {
        _tableRows = (_payload['table_rows'] as List? ?? []).whereType<Map>().map((row) => row.map((key, value) => MapEntry(key.toString(), value?.toString() ?? ''))).toList();
        _payload['table_rows'] = _tableRows;
      }
      _saveStatus = 'Draft restored from this device';
    } catch (_) {
      _saveStatus = 'Could not restore device draft';
    } finally {
      if (mounted) setState(() => _restoringDraft = false);
    }
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    if (!widget.readOnly && !_allowPop && _revision != _savedRevision && _draftKey != null) {
      final snapshot = jsonDecode(jsonEncode(_payload));
      final key = _draftKey!;
      unawaited(() async {
        try {
          await _pendingSave;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(key, jsonEncode({'server_version': _serverVersion, 'payload': snapshot}));
        } catch (_) {
          // A failed device backup must not interfere with navigation.
        }
      }());
    }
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
    if (_payload[key] == value) return;
    setState(() => _payload[key] = value);
    _queueDraft();
  }

  void _queueDraft() {
    if (widget.readOnly) return;
    setState(() {
      _revision++;
      _saveStatus = 'Unsaved changes';
    });
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) unawaited(_save(markCompleted: false, automatic: true));
    });
  }

  Future<bool> _save({required bool markCompleted, bool automatic = false}) async {
    if (widget.readOnly || _restoringDraft) return false;
    _draftTimer?.cancel();
    while (_pendingSave != null) { await _pendingSave; }
    if (!mounted || _allowPop) return false;
    if (markCompleted) FocusScope.of(context).unfocus();
    if (automatic && _savedRevision == _revision) return true;
    if (widget.form.layout == QcFormLayout.repeatingTable) _payload['table_rows'] = _tableRows;
    final snapshot = Map<String, dynamic>.from(jsonDecode(jsonEncode(_payload)) as Map);
    final version = _revision;
    final progress = widget.form.calculateProgress(snapshot);
    final provider = context.read<QcDailyReportProvider>();
    setState(() { _saving = true; _completing = markCompleted; _saveStatus = markCompleted ? 'Completing…' : 'Saving draft…'; });
    final completer = Completer<bool>();
    _pendingSave = completer.future;
    bool ok = false;
    bool deviceOnly = false;
    // Older servers finalize a 100%-filled draft automatically. Never send an
    // implicit finalization, or silently reopen an already completed report.
    final requiresDeviceDraft = !markCompleted &&
        ((progress.total > 0 && progress.completed >= progress.total) ||
         (automatic && _completedReport));
    try {
      if (!requiresDeviceDraft) {
        ok = await provider.saveDailyReport(
          formId: widget.form.id,
          date: widget.reportDate,
          payload: snapshot,
          completedFields: progress.completed,
          totalFields: progress.total,
          markCompleted: markCompleted,
          showSuccess: !automatic && markCompleted,
        );
        if (ok) {
          final record = provider.recordFor(widget.form.id);
          if (record?.reportDate == widget.reportDate) {
            _serverVersion = record?.updatedAt?.toIso8601String();
            _completedReport = record?.status == 'COMPLETED';
          }
          if (_draftKey != null) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.remove(_draftKey!);
          }
        }
      }
      if (!ok && !markCompleted && _draftKey != null) {
        final prefs = await SharedPreferences.getInstance();
        ok = await prefs.setString(_draftKey!, jsonEncode({'server_version': _serverVersion, 'payload': snapshot}));
        deviceOnly = ok;
      }
    } catch (_) {
      // Preserve the visible dirty state and let the user retry.
      ok = false;
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _completing = false;
          if (ok) _savedRevision = version;
          _saveStatus = !ok ? 'Could not save · retry'
              : deviceOnly ? 'Draft saved on this device'
              : markCompleted ? 'Completed' : 'Draft saved';
          if (_revision != version) _saveStatus = 'Unsaved changes';
        });
      }
      _pendingSave = null;
      completer.complete(ok);
    }
    if (!mounted) return ok;
    if (!automatic && !ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(provider.errorMessage ?? 'Could not save report')));
    }
    if (ok && markCompleted) {
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.pop(context); });
    } else if (_revision != version && mounted && !widget.readOnly) {
      _draftTimer?.cancel();
      _draftTimer = Timer(const Duration(milliseconds: 700), () { if (mounted) unawaited(_save(markCompleted: false, automatic: true)); });
    }
    return ok;
  }

  Future<void> _saveBeforeLeaving() async {
    if (_leaving || _restoringDraft || _allowPop) return;
    _leaving = true;
    final ok = await _save(markCompleted: false, automatic: true);
    _leaving = false;
    if (!mounted || _allowPop || !ok || _revision != _savedRevision) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.pop(context); });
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

    return PopScope(
      canPop: _allowPop || (!_saving && _revision == _savedRevision),
      onPopInvokedWithResult: (didPop, _) { if (!didPop) unawaited(_saveBeforeLeaving()); },
      child: Scaffold(
      backgroundColor: AppTheme.workspaceCanvas,
      appBar: AppBar(
        backgroundColor: kIsWeb ? const Color(0xFF111317) : Color(0xFF181B20),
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
            color: Color(0xFF20242B),
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(builder: (context, constraints) {
                  final progressPanel = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 12, runSpacing: 4, children: [
                      Text('${form.docCode} · ${widget.reportDate}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.ink)),
                      Text('${progress.completed}/${progress.total} ($percent%)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.ink)),
                      if (_saveStatus.isNotEmpty) Text(_saveStatus, style: TextStyle(fontSize: 11, color: _saveStatus.startsWith('Could not') ? AppTheme.dangerRed : AppTheme.secondaryInk)),
                    ]),
                    const SizedBox(height: 7),
                    ClipRRect(borderRadius: AppTheme.componentCorners, child: LinearProgressIndicator(value: ratio, minHeight: 4, backgroundColor: AppTheme.workspaceBorder, valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.brandGreen))),
                  ]);
                  final actions = Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
                    if (!widget.readOnly) ...[
                      FilledButton.icon(
                        onPressed: _saving || _restoringDraft || provider.isSaving ? null : () => _save(markCompleted: false),
                        icon: _saving && !_completing
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white, semanticsLabel: 'Saving draft'))
                            : const Icon(Icons.save_outlined, size: 16),
                        label: const Text('Save Draft'),
                      ),
                      FilledButton.icon(
                        onPressed: _saving || _restoringDraft || provider.isSaving ? null : () => _save(markCompleted: true),
                        icon: _saving && _completing
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white, semanticsLabel: 'Completing report'))
                            : const Icon(Icons.check_circle_outline, size: 16),
                        label: const Text('Mark Completed'),
                      ),
                    ],
                  ]);
                  if (widget.readOnly) return progressPanel;
                  if (constraints.maxWidth >= 680) return Row(children: [Expanded(child: progressPanel), const SizedBox(width: 16), actions]);
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [progressPanel, const SizedBox(height: 8), actions]);
                }),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _restoringDraft ? const Center(child: CircularProgressIndicator()) : IgnorePointer(
              ignoring: widget.readOnly || _completing,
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
                          child: _responsiveFields([
                            for (final field in form.headerFields)
                              _buildField(storageKey: 'header_${field.key}', field: field),
                          ], minCellWidth: 260),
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
                          child: _responsiveFields([
                            for (final field in form.footerFields)
                              _buildField(storageKey: 'footer_${field.key}', field: field),
                          ], minCellWidth: 260),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ));
  }

  Widget _responsiveFields(List<Widget> children, {double minCellWidth = 320, int maxColumns = 3}) {
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 10.0;
      final width = constraints.maxWidth;
      final columns = width < 600 ? 1 : ((width + gap) / (minCellWidth + gap)).floor().clamp(1, maxColumns).toInt();
      final cellWidth = (width - (columns - 1) * gap) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final child in children) SizedBox(width: cellWidth, child: child)],
      );
    });
  }

  Widget _groupedQuestions(List<(String, Widget)> questions, {double minCellWidth = 320, int maxColumns = 3}) {
    final groups = <(String, List<Widget>)>[];
    for (final (section, child) in questions) {
      if (groups.isEmpty || groups.last.$1 != section) groups.add((section, <Widget>[]));
      groups.last.$2.add(child);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (section, children) in groups) ...[
          if (section.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Text(section, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.ink)),
          ),
          _responsiveFields(children, minCellWidth: minCellWidth, maxColumns: maxColumns),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Color(0xFF20242B),
        borderRadius: AppTheme.componentCorners,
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
        labelStyle: const TextStyle(fontSize: 12, color: Color(0xFF8E99A8)),
        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF8E99A8)),
        floatingLabelStyle: const TextStyle(fontSize: 12, color: AppTheme.secondaryInk),
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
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
                  selectedColor: AppTheme.primaryActionGreen,
                  checkmarkColor: Colors.white,
                  backgroundColor: Color(0xFF20242B),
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
      minLines: field.multiline ? 2 : 1,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      style: const TextStyle(fontSize: 13, color: AppTheme.ink),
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

    return _groupedQuestions([
        for (final (idx, row) in form.rows.indexed)
          (row.section, Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Color(0xFF20242B),
              borderRadius: AppTheme.componentCorners,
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
                    minLines: 2,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: const TextStyle(fontSize: 13, color: AppTheme.ink),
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
                    minLines: 2,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: const TextStyle(fontSize: 13, color: AppTheme.ink),
                    decoration: _compactInput(form.actionLabel),
                    onChanged: (v) =>
                        _setPayloadValue('row_${row.key}_action', v),
                  ),
                ],
              ],
            ),
          )),
      ], minCellWidth: cols.length > 1 ? 340 : 290,
    );
  }

  Widget _buildMatrixSection(QcDailyFormDef form) {
    return _groupedQuestions([
        for (final row in form.rows)
          (row.section, Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Color(0xFF20242B),
              borderRadius: AppTheme.componentCorners,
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
                              minLines: 1,
                              maxLines: null,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.newline,
                              style: const TextStyle(fontSize: 13, color: AppTheme.ink),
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
          )),
      ], minCellWidth: 440, maxColumns: 2,
    );
  }

  Widget _buildKeyValueSection(QcDailyFormDef form) {
    return _groupedQuestions([
        for (final (idx, row) in form.rows.indexed)
          (row.section, Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Color(0xFF20242B),
              borderRadius: AppTheme.componentCorners,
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
                  minLines: 2,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  style: const TextStyle(fontSize: 13, color: AppTheme.ink),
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
                    minLines: 2,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: const TextStyle(fontSize: 13, color: AppTheme.ink),
                    decoration: _compactInput(form.actionLabel),
                    onChanged: (v) =>
                        _setPayloadValue('row_${row.key}_action', v),
                  ),
                ],
              ],
            ),
          )),
      ], minCellWidth: 290, maxColumns: 3,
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
              color: Color(0xFF20242B),
              borderRadius: AppTheme.componentCorners,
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
                      IconButton(style: IconButton.styleFrom(backgroundColor: AppTheme.dangerButtonBackground, foregroundColor: Colors.white),
                        tooltip: 'Remove row',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setState(() {
                            _tableRows.removeAt(rowIndex);
                            _payload['table_rows'] = _tableRows;
                          });
                          _queueDraft();
                        },
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                _responsiveFields([
                  for (final col in form.tableColumns)
                  TextField(
                    controller: _ctrl(
                      'trow_${rowIndex}_${col.key}',
                      rowData[col.key] ?? '',
                    ),
                    minLines: 1,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: const TextStyle(fontSize: 13, color: AppTheme.ink),
                    decoration: _compactInput(col.label),
                    onChanged: (v) {
                      setState(() {
                        _tableRows[rowIndex][col.key] = v;
                        _payload['table_rows'] = _tableRows;
                      });
                      _queueDraft();
                    },
                  ),
                ], minCellWidth: 260),
              ],
            ),
          ),
        ],
        if (form.allowAddRow)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: AppTheme.primaryActionGreen,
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
                _queueDraft();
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
    required VoidCallback onTap,
  }) {
    const activeColor = AppTheme.primaryActionGreen;
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      label: Text(label),
      selected: selected,
      selectedColor: activeColor,
      checkmarkColor: Colors.white,
      backgroundColor: Color(0xFF20242B),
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
