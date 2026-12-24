import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/qc_daily_form_definitions.dart';
import '../../providers/qc_daily_report_provider.dart';
import '../../services/qc_daily_report_export_service.dart';
import '../../widgets/cpms_skeleton.dart';
import '../../widgets/cpms_page_title.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/export_options_dialog.dart';
import 'qc_daily_form_screen.dart';
import 'qc_today_forms_screen.dart';

class QcDailyReportsListScreen extends StatefulWidget {
  const QcDailyReportsListScreen({
    super.key,
    this.embedded = false,
    this.readOnly = false,
  });

  final bool embedded;
  final bool readOnly;

  @override
  State<QcDailyReportsListScreen> createState() =>
      _QcDailyReportsListScreenState();
}

class _QcDailyReportsListScreenState extends State<QcDailyReportsListScreen> {
  DateTime _selectedDate = DateTime.now();
  String _selectedStatus = 'ALL'; // ALL, COMPLETED, IN_PROGRESS
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  String get _dateKey => DateFormat('yyyy-MM-dd').format(_selectedDate);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reload();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    await context.read<QcDailyReportProvider>().loadDailyReportsRange(
      _dateKey,
      _dateKey,
    );
  }

  Future<void> _pickSingleDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
      _reload();
    }
  }

  void _openExport(List<QcDailyReportRecord> records) {
    ExportOptionsDialog.show(
      context,
      title: 'QC Daily Reports',
      subtitle: _dateKey,
      baseFileName: 'qc_reports_$_dateKey',
      onGeneratePdf: () => QcDailyReportExportService.generateRangePdf(
        rangeLabel: _dateKey,
        records: records,
      ),
      onGenerateCsv: () =>
          QcDailyReportExportService.generateRangeCsv(records: records),
    );
  }

  Future<void> _openTodayForms() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QcTodayFormsScreen(initialDate: _selectedDate),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openFormRecord(
    QcDailyFormDef form,
    QcDailyReportRecord rec,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QcDailyFormScreen(
          form: form,
          reportDate: rec.reportDate,
          readOnly: widget.readOnly,
          initialRecord: rec,
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<QcDailyReportProvider>();
    final query = _searchQuery.trim().toLowerCase();
    final formMap = {for (final f in qcDailyForms) f.id: f};

    final filteredRecords = provider.rangeRecords.where((rec) {
      final form = formMap[rec.formId];
      if (form == null) return false;
      if (_selectedStatus != 'ALL' && rec.status != _selectedStatus) {
        return false;
      }
      if (query.isEmpty) return true;
      return form.title.toLowerCase().contains(query) ||
          form.docCode.toLowerCase().contains(query) ||
          form.category.toLowerCase().contains(query) ||
          rec.reportDate.contains(query) ||
          rec.submittedByName.toLowerCase().contains(query);
    }).toList();

    final body = ColoredBox(
      color: AppTheme.workspaceCanvas,
      child: RefreshIndicator(
        color: AppTheme.ink,
        onRefresh: _reload,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppTheme.pageHorizontalPadding,
                10,
                AppTheme.pageHorizontalPadding,
                20,
              ),
              children: [
                _buildDateAndCreateRow(),
                const SizedBox(height: 8),
                CpmsSearchBar(
                  controller: _searchCtrl,
                  hintText: 'Search reports by form, doc code, or user...',
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (code, label) in const [
                        ('ALL', 'All Status'),
                        ('COMPLETED', 'Completed'),
                        ('IN_PROGRESS', 'In Progress'),
                      ]) ...[
                        _filterChip(
                          label: label,
                          selected: _selectedStatus == code,
                          onTap: () => setState(() => _selectedStatus = code),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (provider.isLoadingRange)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: SkeletonRows(),
                  )
                else if (filteredRecords.isEmpty)
                  _emptyBox(
                    widget.readOnly
                        ? 'No QC reports found for $_dateKey.'
                        : 'No reports found for $_dateKey. Tap "Create Today\'s Report" to start filling forms.',
                  )
                else
                  for (final (index, rec) in filteredRecords.indexed) ...[
                    _PreviousReportCard(
                      index: index + 1,
                      form: formMap[rec.formId]!,
                      record: rec,
                      readOnly: widget.readOnly,
                      onOpen: () => _openFormRecord(formMap[rec.formId]!, rec),
                      onExport: () {
                        final form = formMap[rec.formId]!;
                        ExportOptionsDialog.show(
                          context,
                          title: form.title,
                          subtitle: '${form.docCode} · ${rec.reportDate}',
                          baseFileName: '${form.id}_${rec.reportDate}',
                          onGeneratePdf: () =>
                              QcDailyReportExportService.generateSingleFormPdf(
                                form: form,
                                reportDate: rec.reportDate,
                                payload: rec.payload,
                              ),
                          onGenerateCsv: () =>
                              QcDailyReportExportService.generateSingleFormCsv(
                                form: form,
                                reportDate: rec.reportDate,
                                payload: rec.payload,
                              ),
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                  ],
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      backgroundColor: AppTheme.workspaceCanvas,
      appBar: AppBar(
        backgroundColor: kIsWeb ? const Color(0xFF4A154B) : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: CpmsPageTitle(
          widget.readOnly ? 'QC Daily Reports (View)' : 'QC Daily Reports',
          icon: Icons.assignment_turned_in_outlined,
        ),
        actions: [
          CpmsToolbarAction(
            label: 'Export',
            tooltip: 'Export Reports',
            onPressed: () => _openExport(filteredRecords),
            icon: const Icon(
              Icons.download_outlined,
              color: kIsWeb ? Colors.white : AppTheme.ink,
            ),
          ),
          CpmsToolbarAction(
            label: 'Refresh',
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(
              Icons.refresh_rounded,
              color: kIsWeb ? Colors.white : AppTheme.ink,
            ),
          ),
          const CpmsWebNavActions(),
        ],
      ),
      body: body,
    );
  }

  Widget _buildDateAndCreateRow() {
    final isToday = _dateKey == DateFormat('yyyy-MM-dd').format(DateTime.now());
    final formatted = DateFormat('dd MMM yyyy').format(_selectedDate);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.workspaceBorder),
      ),
      child: Flex(
        direction: MediaQuery.sizeOf(context).width < 540
            ? Axis.vertical
            : Axis.horizontal,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: InkWell(
              onTap: _pickSingleDay,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.workspaceCanvas,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.workspaceBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 14,
                      color: AppTheme.ink,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        isToday ? 'Today · $formatted' : formatted,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 18,
                      color: AppTheme.secondaryInk,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!widget.readOnly) ...[
            const SizedBox(width: 8, height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                minimumSize: const Size(0, 36),
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: _openTodayForms,
              icon: const Icon(Icons.edit_note_rounded, size: 16),
              label: const Text("Create Today's Report"),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      label: Text(label),
      selected: selected,
      selectedColor: AppTheme.ink,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected ? AppTheme.ink : AppTheme.workspaceBorder,
      ),
      labelStyle: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: selected ? Colors.white : AppTheme.secondaryInk,
      ),
      onSelected: (_) => onTap(),
    );
  }

  Widget _emptyBox(String message) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.workspaceBorder),
      ),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            color: AppTheme.secondaryInk,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _PreviousReportCard extends StatelessWidget {
  const _PreviousReportCard({
    required this.index,
    required this.form,
    required this.record,
    required this.readOnly,
    required this.onOpen,
    required this.onExport,
  });

  final int index;
  final QcDailyFormDef form;
  final QcDailyReportRecord record;
  final bool readOnly;
  final VoidCallback onOpen;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final status = record.status;
    final totalFields = record.totalFields > 0
        ? record.totalFields
        : form.calculateProgress(record.payload).total;
    final completedFields = record.completedFields;
    final percent = record.progressPercent;
    final ratio = totalFields > 0
        ? (completedFields / totalFields).clamp(0.0, 1.0)
        : 0.0;

    final (statusLabel, statusColor, statusBg) = switch (status) {
      'COMPLETED' => ('Completed', AppTheme.ink, AppTheme.softSurface),
      'IN_PROGRESS' => (
        'In Progress',
        const Color(0xFFD97706),
        const Color(0xFFFFFBEB),
      ),
      _ => ('Not Started', AppTheme.secondaryInk, AppTheme.softSurface),
    };

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.workspaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: statusBg,
                    foregroundColor: statusColor,
                    child: status == 'COMPLETED'
                        ? const Icon(Icons.check_rounded, size: 14)
                        : Text(
                            '$index',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          form.title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${record.reportDate} · ${form.docCode} · ${form.category}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink,
                          ),
                        ),
                        if (record.submittedByName.isNotEmpty)
                          Text(
                            'By ${record.submittedByName}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.secondaryInk,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: status == 'COMPLETED' ? 1.0 : ratio,
                        minHeight: 4,
                        backgroundColor: AppTheme.workspaceBorder,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          status == 'COMPLETED'
                              ? AppTheme.ink
                              : status == 'IN_PROGRESS'
                              ? const Color(0xFFD97706)
                              : AppTheme.muted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$completedFields/$totalFields ($percent%)',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Export',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    onPressed: onExport,
                    icon: const Icon(
                      Icons.download_outlined,
                      size: 16,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(width: 2),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: onOpen,
                    icon: Icon(
                      readOnly
                          ? Icons.visibility_outlined
                          : Icons.edit_outlined,
                      size: 13,
                    ),
                    label: Text(readOnly ? 'View' : 'Edit'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
