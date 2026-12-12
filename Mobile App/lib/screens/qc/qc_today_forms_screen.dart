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

class QcTodayFormsScreen extends StatefulWidget {
  const QcTodayFormsScreen({super.key, this.initialDate});

  final DateTime? initialDate;

  @override
  State<QcTodayFormsScreen> createState() => _QcTodayFormsScreenState();
}

class _QcTodayFormsScreenState extends State<QcTodayFormsScreen> {
  late DateTime _selectedDate;
  String _selectedCategory = 'All';
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  String get _dateKey => DateFormat('yyyy-MM-dd').format(_selectedDate);

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate ?? DateTime.now();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<QcDailyReportProvider>().loadDailyReports(_dateKey);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _changeDate(DateTime date) {
    setState(() => _selectedDate = date);
    context.read<QcDailyReportProvider>().loadDailyReports(_dateKey);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (picked != null && mounted) {
      _changeDate(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<QcDailyReportProvider>();
    final query = _searchQuery.trim().toLowerCase();

    final filteredForms = qcDailyForms.where((form) {
      if (_selectedCategory != 'All' && form.category != _selectedCategory) {
        return false;
      }
      if (query.isEmpty) return true;
      return form.title.toLowerCase().contains(query) ||
          form.docCode.toLowerCase().contains(query) ||
          form.subtitle.toLowerCase().contains(query) ||
          form.category.toLowerCase().contains(query);
    }).toList();

    var completedCount = 0;
    var inProgressCount = 0;
    for (final form in qcDailyForms) {
      final rec = provider.recordFor(form.id);
      if (rec?.status == 'COMPLETED') {
        completedCount++;
      } else if (rec?.status == 'IN_PROGRESS') {
        inProgressCount++;
      }
    }
    final overallRatio =
        qcDailyForms.isEmpty ? 0.0 : completedCount / qcDailyForms.length;

    return Scaffold(
      backgroundColor: AppTheme.workspaceCanvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const CpmsPageTitle(
          "Today's QA Forms",
          icon: Icons.edit_note_rounded,
        ),
        actions: [
          IconButton(
            tooltip: 'Export Summary',
            onPressed: () {
              ExportOptionsDialog.show(
                context,
                title: "Today's QA Forms",
                subtitle: _dateKey,
                baseFileName: 'qa_daily_forms_$_dateKey',
                onGeneratePdf: () =>
                    QcDailyReportExportService.generateDailySummaryPdf(
                  dateLabel: _dateKey,
                  forms: filteredForms,
                  recordsByFormId: provider.recordsByFormId,
                ),
                onGenerateCsv: () =>
                    QcDailyReportExportService.generateDailySummaryCsv(
                  dateLabel: _dateKey,
                  forms: filteredForms,
                  recordsByFormId: provider.recordsByFormId,
                ),
              );
            },
            icon: const Icon(
              Icons.download_outlined,
              color: AppTheme.brandGreen,
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => provider.loadDailyReports(_dateKey),
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.brandGreen),
          ),
        ],
      ),
      body: ColoredBox(
        color: AppTheme.workspaceCanvas,
        child: RefreshIndicator(
          color: AppTheme.brandGreen,
          onRefresh: () => provider.loadDailyReports(_dateKey),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                children: [
                  _buildDateHeader(),
                  const SizedBox(height: 8),
                  _buildSummaryCard(
                    completedCount: completedCount,
                    inProgressCount: inProgressCount,
                    totalForms: qcDailyForms.length,
                    ratio: overallRatio,
                  ),
                  const SizedBox(height: 10),
                  CpmsSearchBar(
                    controller: _searchCtrl,
                    hintText: 'Search forms by name or doc code...',
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final cat in qcDailyCategories) ...[
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            labelPadding:
                                const EdgeInsets.symmetric(horizontal: 4),
                            label: Text(cat),
                            selected: _selectedCategory == cat,
                            selectedColor: AppTheme.brandGreen,
                            backgroundColor: Colors.white,
                            side: BorderSide(
                              color: _selectedCategory == cat
                                  ? AppTheme.brandGreen
                                  : AppTheme.workspaceBorder,
                            ),
                            labelStyle: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _selectedCategory == cat
                                  ? Colors.white
                                  : const Color(0xFF475569),
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedCategory = cat),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (provider.isLoading && provider.recordsByFormId.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: CpmsLoadingView(),
                    )
                  else
                    for (final (index, form) in filteredForms.indexed) ...[
                      _TodayFormCard(
                        index: index + 1,
                        form: form,
                        record: provider.recordFor(form.id),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => QcDailyFormScreen(
                                form: form,
                                reportDate: _dateKey,
                              ),
                            ),
                          );
                          if (mounted) {
                            provider.loadDailyReports(_dateKey);
                          }
                        },
                      ),
                      const SizedBox(height: 6),
                    ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDateHeader() {
    final isToday = _dateKey == DateFormat('yyyy-MM-dd').format(DateTime.now());
    final formatted = DateFormat('EEE, dd MMM yyyy').format(_selectedDate);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.workspaceBorder),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous day',
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                _changeDate(_selectedDate.subtract(const Duration(days: 1))),
            icon: const Icon(
              Icons.chevron_left_rounded,
              size: 20,
              color: AppTheme.brandGreen,
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 14,
                      color: AppTheme.brandGreen,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isToday ? 'Today · $formatted' : formatted,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next day',
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                _changeDate(_selectedDate.add(const Duration(days: 1))),
            icon: const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppTheme.brandGreen,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required int completedCount,
    required int inProgressCount,
    required int totalForms,
    required double ratio,
  }) {
    final percent = (ratio * 100).round();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.brandGreenBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppTheme.brandGreenBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.fact_check_outlined,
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
                      'Daily QA Completion',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      '$completedCount of $totalForms forms completed'
                      '${inProgressCount > 0 ? ' · $inProgressCount in progress' : ''}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$percent%',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.brandGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppTheme.brandGreen),
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayFormCard extends StatelessWidget {
  const _TodayFormCard({
    required this.index,
    required this.form,
    required this.record,
    required this.onTap,
  });

  final int index;
  final QcDailyFormDef form;
  final QcDailyReportRecord? record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final defaultTotals = form.calculateProgress(const {});
    final totalFields =
        (record != null && record!.totalFields > 0)
            ? record!.totalFields
            : defaultTotals.total;
    final completedFields = record?.completedFields ?? 0;
    final status = record?.status ?? 'NOT_STARTED';
    final percent = record?.progressPercent ?? 0;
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
        onTap: onTap,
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
                          '${form.docCode} · ${form.category}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.brandGreen,
                          ),
                        ),
                        Text(
                          form.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: Color(0xFF94A3B8),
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
