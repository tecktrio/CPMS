import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/qc_daily_form_definitions.dart';
import '../providers/qc_daily_report_provider.dart';

class QcDailyReportExportService {
  static String _csvEscape(String? value) {
    final s = (value ?? '').replaceAll('"', '""');
    if (s.contains(',') || s.contains('"') || s.contains('\n')) {
      return '"$s"';
    }
    return s;
  }

  static Future<Uint8List> generateDailySummaryPdf({
    required String dateLabel,
    required List<QcDailyFormDef> forms,
    required Map<String, QcDailyReportRecord> recordsByFormId,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Text(
            'CYAN INTERNATIONAL - QC DAILY REPORTS SUMMARY',
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Date: $dateLabel',
            style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF15803D),
            ),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headers: const [
              '#',
              'Doc Code',
              'Form Name',
              'Category',
              'Status',
              'Progress',
              'Submitted By',
            ],
            data: [
              for (final (i, form) in forms.indexed)
                () {
                  final rec = recordsByFormId[form.id];
                  final total = (rec != null && rec.totalFields > 0)
                      ? rec.totalFields
                      : form.calculateProgress(const {}).total;
                  final completed = rec?.completedFields ?? 0;
                  final pct = rec?.progressPercent ?? 0;
                  final status = (rec?.status ?? 'NOT_STARTED').replaceAll('_', ' ');
                  return [
                    '${i + 1}',
                    form.docCode,
                    form.title,
                    form.category,
                    status,
                    '$completed/$total ($pct%)',
                    rec?.submittedByName ?? '',
                  ];
                }(),
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> generateDailySummaryCsv({
    required String dateLabel,
    required List<QcDailyFormDef> forms,
    required Map<String, QcDailyReportRecord> recordsByFormId,
  }) async {
    final buf = StringBuffer();
    buf.writeln('Date,Sl.No,Doc Code,Form Name,Category,Status,Completed,Total,Progress %,Submitted By');
    for (final (i, form) in forms.indexed) {
      final rec = recordsByFormId[form.id];
      final total = (rec != null && rec.totalFields > 0)
          ? rec.totalFields
          : form.calculateProgress(const {}).total;
      final completed = rec?.completedFields ?? 0;
      final pct = rec?.progressPercent ?? 0;
      final status = rec?.status ?? 'NOT_STARTED';
      buf.writeln([
        _csvEscape(dateLabel),
        '${i + 1}',
        _csvEscape(form.docCode),
        _csvEscape(form.title),
        _csvEscape(form.category),
        _csvEscape(status),
        '$completed',
        '$total',
        '$pct%',
        _csvEscape(rec?.submittedByName ?? ''),
      ].join(','));
    }
    return Uint8List.fromList(utf8.encode(buf.toString()));
  }

  static Future<Uint8List> generateRangePdf({
    required String rangeLabel,
    required List<QcDailyReportRecord> records,
  }) async {
    final formMap = {for (final f in qcDailyForms) f.id: f};
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Text(
            'CYAN INTERNATIONAL - QC REPORTS ($rangeLabel)',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF15803D),
            ),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headers: const [
              'Date',
              'Doc Code',
              'Form Name',
              'Status',
              'Progress',
              'Submitted By',
            ],
            data: [
              for (final rec in records)
                [
                  rec.reportDate,
                  formMap[rec.formId]?.docCode ?? '',
                  formMap[rec.formId]?.title ?? rec.formId,
                  rec.status.replaceAll('_', ' '),
                  '${rec.completedFields}/${rec.totalFields} (${rec.progressPercent}%)',
                  rec.submittedByName,
                ],
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> generateRangeCsv({
    required List<QcDailyReportRecord> records,
  }) async {
    final formMap = {for (final f in qcDailyForms) f.id: f};
    final buf = StringBuffer();
    buf.writeln('Date,Doc Code,Form Name,Category,Status,Completed,Total,Progress %,Submitted By');
    for (final rec in records) {
      final form = formMap[rec.formId];
      buf.writeln([
        _csvEscape(rec.reportDate),
        _csvEscape(form?.docCode ?? ''),
        _csvEscape(form?.title ?? rec.formId),
        _csvEscape(form?.category ?? ''),
        _csvEscape(rec.status),
        '${rec.completedFields}',
        '${rec.totalFields}',
        '${rec.progressPercent}%',
        _csvEscape(rec.submittedByName),
      ].join(','));
    }
    return Uint8List.fromList(utf8.encode(buf.toString()));
  }

  static Future<Uint8List> generateSingleFormPdf({
    required QcDailyFormDef form,
    required String reportDate,
    required Map<String, dynamic> payload,
  }) async {
    final progress = form.calculateProgress(payload);
    final pct = progress.total > 0
        ? ((progress.completed / progress.total) * 100).round()
        : 0;
    final doc = pw.Document();
    final rowsData = <List<String>>[];

    if (form.layout == QcFormLayout.checklist) {
      final cols = form.statusColumns.isEmpty
          ? [const QcFieldDef('status', 'Status')]
          : form.statusColumns;
      for (final (i, r) in form.rows.indexed) {
        final statuses = cols
            .map((c) => '${c.label}: ${payload['row_${r.key}_${c.key}'] ?? '-'}')
            .join(' | ');
        rowsData.add([
          '${i + 1}',
          r.label,
          statuses,
          payload['row_${r.key}_obs']?.toString() ?? '',
          payload['row_${r.key}_action']?.toString() ?? '',
        ]);
      }
    } else if (form.layout == QcFormLayout.matrix) {
      for (final (i, r) in form.rows.indexed) {
        final obs = [1, 2, 3, 4, 5]
            .map((o) => payload['row_${r.key}_obs_$o']?.toString() ?? '')
            .toList();
        rowsData.add(['${i + 1}', r.label, ...obs]);
      }
    } else if (form.layout == QcFormLayout.keyValue) {
      for (final (i, r) in form.rows.indexed) {
        rowsData.add([
          '${i + 1}',
          r.label,
          payload['row_${r.key}_obs']?.toString() ?? '',
          payload['row_${r.key}_action']?.toString() ?? '',
        ]);
      }
    } else {
      final raw = payload['table_rows'];
      if (raw is List) {
        for (final (i, item) in raw.indexed) {
          if (item is Map) {
            rowsData.add([
              '${i + 1}',
              for (final col in form.tableColumns)
                item[col.key]?.toString() ?? '',
            ]);
          }
        }
      }
    }

    final headers = switch (form.layout) {
      QcFormLayout.checklist => [
        '#',
        'Check Point',
        'Status',
        form.observationLabel,
        form.actionLabel,
      ],
      QcFormLayout.matrix => [
        '#',
        'Parameter',
        'Obs 1',
        'Obs 2',
        'Obs 3',
        'Obs 4',
        'Obs 5',
      ],
      QcFormLayout.keyValue => [
        '#',
        'Check Point',
        form.observationLabel,
        form.actionLabel,
      ],
      QcFormLayout.repeatingTable => [
        '#',
        for (final col in form.tableColumns) col.label,
      ],
    };

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        build: (context) => [
          pw.Text(
            'CYAN INTERNATIONAL - ${form.title.toUpperCase()}',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            'Doc: ${form.docCode} | Date: $reportDate | Progress: ${progress.completed}/${progress.total} ($pct%)',
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          ),
          if (form.headerFields.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                for (final f in form.headerFields)
                  pw.Text(
                    '${f.label}: ${payload['header_${f.key}'] ?? '-'}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
              ],
            ),
          ],
          pw.SizedBox(height: 10),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF15803D),
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headers: headers,
            data: rowsData,
          ),
          if (form.footerFields.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            for (final f in form.footerFields)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 3),
                child: pw.Text(
                  '${f.label}: ${payload['footer_${f.key}'] ?? '-'}',
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> generateSingleFormCsv({
    required QcDailyFormDef form,
    required String reportDate,
    required Map<String, dynamic> payload,
  }) async {
    final buf = StringBuffer();
    buf.writeln('Form,${_csvEscape(form.title)}');
    buf.writeln('Doc Code,${_csvEscape(form.docCode)}');
    buf.writeln('Date,${_csvEscape(reportDate)}');
    for (final f in form.headerFields) {
      buf.writeln('${_csvEscape(f.label)},${_csvEscape(payload['header_${f.key}']?.toString())}');
    }
    buf.writeln('');

    if (form.layout == QcFormLayout.checklist) {
      final cols = form.statusColumns.isEmpty
          ? [const QcFieldDef('status', 'Status')]
          : form.statusColumns;
      buf.writeln([
        'Sl.No',
        'Check Point',
        for (final c in cols) _csvEscape(c.label),
        _csvEscape(form.observationLabel),
        _csvEscape(form.actionLabel),
      ].join(','));
      for (final (i, r) in form.rows.indexed) {
        buf.writeln([
          '${i + 1}',
          _csvEscape(r.label),
          for (final c in cols)
            _csvEscape(payload['row_${r.key}_${c.key}']?.toString()),
          _csvEscape(payload['row_${r.key}_obs']?.toString()),
          _csvEscape(payload['row_${r.key}_action']?.toString()),
        ].join(','));
      }
    } else if (form.layout == QcFormLayout.matrix) {
      buf.writeln('Sl.No,Parameter,Obs 1,Obs 2,Obs 3,Obs 4,Obs 5');
      for (final (i, r) in form.rows.indexed) {
        buf.writeln([
          '${i + 1}',
          _csvEscape(r.label),
          for (var o = 1; o <= 5; o++)
            _csvEscape(payload['row_${r.key}_obs_$o']?.toString()),
        ].join(','));
      }
    } else if (form.layout == QcFormLayout.keyValue) {
      buf.writeln('Sl.No,Check Point,${_csvEscape(form.observationLabel)},${_csvEscape(form.actionLabel)}');
      for (final (i, r) in form.rows.indexed) {
        buf.writeln([
          '${i + 1}',
          _csvEscape(r.label),
          _csvEscape(payload['row_${r.key}_obs']?.toString()),
          _csvEscape(payload['row_${r.key}_action']?.toString()),
        ].join(','));
      }
    } else {
      buf.writeln(['Sl.No', for (final col in form.tableColumns) _csvEscape(col.label)].join(','));
      final raw = payload['table_rows'];
      if (raw is List) {
        for (final (i, item) in raw.indexed) {
          if (item is Map) {
            buf.writeln([
              '${i + 1}',
              for (final col in form.tableColumns)
                _csvEscape(item[col.key]?.toString()),
            ].join(','));
          }
        }
      }
    }

    buf.writeln('');
    for (final f in form.footerFields) {
      buf.writeln('${_csvEscape(f.label)},${_csvEscape(payload['footer_${f.key}']?.toString())}');
    }
    return Uint8List.fromList(utf8.encode(buf.toString()));
  }
}
