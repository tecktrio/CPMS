import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/qc_daily_form_definitions.dart';
import '../../providers/qc_daily_report_provider.dart';
import '../../services/qc_daily_report_export_service.dart';
import '../../widgets/cpms_loading_page.dart';
import '../../widgets/cpms_page_title.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/export_options_dialog.dart';
import 'qc_daily_form_screen.dart';
import 'qc_today_forms_screen.dart';

enum _ReportDateFilter { last30Days, singleDay, customRange }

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
  _ReportDateFilter _dateFilter = _ReportDateFilter.last30Days;
  DateTime _selectedDate = DateTime.now();
  DateTimeRange? _dateRange;
  String _selectedCategory = 'All';
  String _selectedStatus = 'ALL'; // ALL, COMPLETED, IN_PROGRESS
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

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

  (String from, String to, String label) _currentRange() {
    final fmt = DateFormat('yyyy-MM-dd');
    final now = DateTime.now();
    switch (_dateFilter) {
      case _ReportDateFilter.singleDay:
        final d = fmt.format(_selectedDate);
        return (d, d, d);
      case _ReportDateFilter.customRange:
        final r = _dateRange ??
            DateTimeRange(
              start: now.subtract(const Duration(days: 6)),
              end: now,
            );
        final f = fmt.format(r.start);
        final t = fmt.format(r.end);
        return (f, t, '$f to $t');
      case _ReportDateFilter.last30Days:
        final f = fmt.format(now.subtract(const Duration(days: 30)));
        final t = fmt.format(now);
        return (f, t, 'Last 30 Days ($f to $t)');
    }
  }

  Future<void> _reload() async {
    final (from, to, _) = _currentRange();
    await context.read<QcDailyReportProvider>().loadDailyReportsRange(from, to);
  }

  Future<void> _pickSingleDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateFilter = _ReportDateFilter.singleDay;
        _selectedDate = picked;
      });
      _reload();
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _dateRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          ),
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateFilter = _ReportDateFilter.customRange;
        _dateRange = picked;
      });
      _reload();
    }
  }

  void _openExport(List<QcDailyReportRecord> records) {
    final (from, to, label) = _currentRange();
    ExportOptionsDialog.show(
      context,
      title: 'QA Daily Reports',
      subtitle: label,
      baseFileName: 'qa_reports_${from}_$to',
      onGeneratePdf: () => QcDailyReportExportService.generateRangePdf(
        rangeLabel: label,
        records: records,
      ),
      onGenerateCsv: () => QcDailyReportExportService.generateRangeCsv(
        records: records,
      ),
    );
  }

  Future<void> _openTodayForms() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const QcTodayFormsScreen()),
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
      if (_selectedCategory != 'All' && form.category != _selectedCategory) {
        return false;
      }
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

    final (_, _, rangeLabel) = _currentRange();

    final body = ColoredBox(
      color: AppTheme.workspaceCanvas,
      child: RefreshIndicator(
        color: AppTheme.brandGreen,
        onRefresh: _reload,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
              children: [
                if (!widget.readOnly) ...[
                  _buildCreateTodayCard(),
                  const SizedBox(height: 8),
                ],
                _buildDateFilterBar(rangeLabel),
                const SizedBox(height: 8),
                CpmsSearchBar(
                  controller: _searchCtrl,
                  hintText: 'Search reports by form, doc code, date, or user...',
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final cat in qcDailyCategories) ...[
                        _filterChip(
                          label: cat,
                          selected: _selectedCategory == cat,
                          onTap: () => setState(() => _selectedCategory = cat),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 6),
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
                if (provider.isLoading && provider.rangeRecords.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: CpmsLoadingView(),
                  )
                else if (filteredRecords.isEmpty)
                  _emptyBox(
                    widget.readOnly
                        ? 'No QA reports found for this filter.'
                        : 'No previous reports found. Tap "Create Today\'s Report" to start filling today\'s QA forms.',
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
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: CpmsPageTitle(
          widget.readOnly ? 'QA Daily Reports (View)' : 'QA Daily Reports',
          icon: Icons.assignment_turned_in_outlined,
        ),
        actions: [
          IconButton(
            tooltip: 'Export Reports',
            onPressed: () => _openExport(filteredRecords),
            icon: const Icon(
              Icons.download_outlined,
              color: AppTheme.brandGreen,
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.brandGreen),
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildCreateTodayCard() {
    final todayStr = DateFormat('EEE, dd MMM yyyy').format(DateTime.now());
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.brandGreenBorder),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.brandGreenBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.add_task_rounded,
              color: AppTheme.brandGreen,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Today's Daily Checklists",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                Text(
                  '$todayStr · ${qcDailyForms.length} forms',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
      ),
    );
  }

  Widget _buildDateFilterBar(String rangeLabel) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
              const Icon(
                Icons.calendar_today_outlined,
                size: 13,
                color: AppTheme.brandGreen,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  rangeLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _filterChip(
                label: 'Last 30 Days',
                selected: _dateFilter == _ReportDateFilter.last30Days,
                onTap: () {
                  setState(() => _dateFilter = _ReportDateFilter.last30Days);
                  _reload();
                },
              ),
              _filterChip(
                label: 'Today',
                selected: _dateFilter == _ReportDateFilter.singleDay &&
                    DateFormat('yyyy-MM-dd').format(_selectedDate) ==
                        DateFormat('yyyy-MM-dd').format(DateTime.now()),
                onTap: () {
                  setState(() {
                    _dateFilter = _ReportDateFilter.singleDay;
                    _selectedDate = DateTime.now();
                  });
                  _reload();
                },
              ),
              _filterChip(
                label: _dateFilter == _ReportDateFilter.singleDay
                    ? 'Date: ${DateFormat('dd MMM').format(_selectedDate)}'
                    : 'Pick Date',
                selected: _dateFilter == _ReportDateFilter.singleDay &&
                    DateFormat('yyyy-MM-dd').format(_selectedDate) !=
                        DateFormat('yyyy-MM-dd').format(DateTime.now()),
                onTap: _pickSingleDay,
              ),
              _filterChip(
                label: _dateFilter == _ReportDateFilter.customRange &&
                        _dateRange != null
                    ? '${DateFormat('dd MMM').format(_dateRange!.start)}–${DateFormat('dd MMM').format(_dateRange!.end)}'
                    : 'Date Range',
                selected: _dateFilter == _ReportDateFilter.customRange,
                onTap: _pickDateRange,
              ),
            ],
          ),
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
      selectedColor: AppTheme.brandGreen,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected ? AppTheme.brandGreen : AppTheme.workspaceBorder,
      ),
      labelStyle: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: selected ? Colors.white : const Color(0xFF475569),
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
            color: Color(0xFF64748B),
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
    final ratio =
        totalFields > 0 ? (completedFields / totalFields).clamp(0.0, 1.0) : 0.0;

    final (statusLabel, statusColor, statusBg) = switch (status) {
      'COMPLETED' => ('Completed', AppTheme.brandGreen, AppTheme.brandGreenBg),
      'IN_PROGRESS' => (
        'In Progress',
        const Color(0xFFD97706),
        const Color(0xFFFFFBEB),
      ),
      _ => (
        'Not Started',
        const Color(0xFF64748B),
        const Color(0xFFF1F5F9),
      ),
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
            border: Border.all(
              color: status == 'COMPLETED'
                  ? AppTheme.brandGreenBorder
                  : AppTheme.workspaceBorder,
            ),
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
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${record.reportDate} · ${form.docCode} · ${form.category}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.brandGreen,
                          ),
                        ),
                        if (record.submittedByName.isNotEmpty)
                          Text(
                            'By ${record.submittedByName}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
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
                        backgroundColor: const Color(0xFFE2E8F0),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          status == 'COMPLETED'
                              ? AppTheme.brandGreen
                              : status == 'IN_PROGRESS'
                                  ? const Color(0xFFD97706)
                                  : const Color(0xFF94A3B8),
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
                      color: AppTheme.brandGreen,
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
                      readOnly ? Icons.visibility_outlined : Icons.edit_outlined,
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
