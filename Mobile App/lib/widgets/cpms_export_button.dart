import 'package:flutter/material.dart';

import '../services/data_export_service.dart';
import 'export_options_dialog.dart';
import 'cpms_web_nav_actions.dart';

class CpmsExportButton extends StatelessWidget {
  const CpmsExportButton({
    super.key,
    required this.title,
    required this.headers,
    required this.rows,
  });

  final String title;
  final List<String> headers;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) => CpmsToolbarAction(
    label: 'Export',
    tooltip: 'Export $title',
    icon: const Icon(Icons.file_download_outlined),
    onPressed: rows.isEmpty
        ? null
        : () => ExportOptionsDialog.show(
            context,
            title: 'Export $title',
            subtitle: '${rows.length} records',
            baseFileName:
                'CPMS-${title.replaceAll(RegExp(r"[^a-zA-Z0-9_-]+"), "-")}',
            onGeneratePdf: () => DataExportService.generateTablePdf(
              title: title,
              headers: headers,
              rows: rows,
            ),
            onGenerateCsv: () async =>
                DataExportService.generateTableCsv(headers, rows),
          ),
  );
}
