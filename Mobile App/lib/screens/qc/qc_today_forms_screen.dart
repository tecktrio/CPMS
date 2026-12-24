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
    final overallRatio = qcDailyForms.isEmpty
        ? 0.0
        : completedCount / qcDailyForms.length;

    return Scaffold(
      backgroundColor: AppTheme.workspaceCanvas,
      appBar: AppBar(
        backgroundColor: kIsWeb ? const Color(0xFF4A154B) : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const CpmsPageTitle(
          "Today's QC Forms",
          icon: Icons.edit_note_rounded,
        ),
        actions: [
          CpmsToolbarAction(
            label: 'Export',
            tooltip: 'Export Summary',
            onPressed: provider.isLoadingDay
                ? null
                : () {
                    ExportOptionsDialog.show(
                      context,
                      title: "Today's QC Forms",
                      subtitle: _dateKey,
                      baseFileName: 'qc_daily_forms_$_dateKey',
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
              color: kIsWeb ? Colors.white : AppTheme.ink,
            ),
          ),
          CpmsToolbarAction(
            label: 'Refresh',
            tooltip: 'Refresh',
            onPressed: () => provider.loadDailyReports(_dateKey),
            icon: const Icon(
              Icons.refresh_rounded,
              color: kIsWeb ? Colors.white : AppTheme.ink,
            ),
          ),
          const CpmsWebNavActions(),
        ],
      ),
      body: ColoredBox(
        color: AppTheme.workspaceCanvas,
        child: RefreshIndicator(
          color: AppTheme.ink,
          onRefresh: () => provider.loadDailyReports(_dateKey),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.pageMaxWidth,
              ),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.pageHorizontalPadding,
                  10,
                  AppTheme.pageHorizontalPadding,
                  20,
                ),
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
                            labelPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                            ),
                            label: Text(cat),
                            selected: _selectedCategory == cat,
                            selectedColor: AppTheme.ink,
                            backgroundColor: Colors.white,
                            side: BorderSide(
                              color: _selectedCategory == cat
                                  ? AppTheme.ink
                                  : AppTheme.workspaceBorder,
                            ),
                            labelStyle: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _selectedCategory == cat
                                  ? Colors.white
                                  : AppTheme.secondaryInk,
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
              color: AppTheme.ink,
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
                      color: AppTheme.ink,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isToday ? 'Today · $formatted' : formatted,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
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
              color: AppTheme.ink,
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
    final loading = context.watch<QcDailyReportProvider>().isLoadingDay;
    final percent = (ratio * 100).round();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.workspaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppTheme.softSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.fact_check_outlined,
                  color: AppTheme.ink,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Daily QC Completion',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                    if (loading)
                      const CpmsSkeleton()
                    else
                      Text(
                        '$completedCount of $totalForms forms completed'
                        '${inProgressCount > 0 ? ' · $inProgressCount in progress' : ''}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.secondaryInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              if (loading)
                const CpmsSkeleton(width: 32)
              else
                Text(
                  '$percent%',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ink,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (loading)
            const CpmsSkeleton(height: 5)
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: AppTheme.workspaceBorder,
                valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.ink),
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
    final loading = context.watch<QcDailyReportProvider>().isLoadingDay;
    final defaultTotals = form.calculateProgress(const {});
    final totalFields = (record != null && record!.totalFields > 0)
        ? record!.totalFields
        : defaultTotals.total;
    final completedFields = record?.completedFields ?? 0;
    final status = record?.status ?? 'NOT_STARTED';
    final percent = record?.progressPercent ?? 0;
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
        onTap: loading ? null : onTap,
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
                          '${form.docCode} · ${form.category}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink,
                          ),
                        ),
                        Text(
                          form.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.secondaryInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (loading)
                    const CpmsSkeleton(width: 66)
                  else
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
              if (loading)
                const CpmsSkeleton(height: 8)
              else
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
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: AppTheme.muted,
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
