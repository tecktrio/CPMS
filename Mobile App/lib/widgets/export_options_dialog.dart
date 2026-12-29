import 'cpms_form_page.dart';
import 'cpms_page_route.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../core/theme/app_theme.dart';
import '../utils/file_downloader/file_downloader.dart';

class ExportOptionsDialog {
  static Future<void> show(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String baseFileName,
    required Future<Uint8List> Function() onGeneratePdf,
    required Future<Uint8List> Function() onGenerateCsv,
  }) {
    bool isBusy = false;

    return openCpmsPage(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          Future<void> runExport(Future<void> Function() action) async {
            if (isBusy) return;
            setDlgState(() => isBusy = true);
            try {
              await action();
              if (ctx.mounted) Navigator.pop(ctx);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Export failed: $e'),
                    backgroundColor: const Color(0xFFDC2626),
                  ),
                );
              }
            } finally {
              if (ctx.mounted) setDlgState(() => isBusy = false);
            }
          }

          return CpmsFormPage(
            title: Row(
              children: [
                const Icon(Icons.file_download_outlined, color: Color(0xFFF3F4F6), size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.secondaryInk),
                ),
                const SizedBox(height: 16),
                _ExportOptionTile(
                  icon: Icons.picture_as_pdf_outlined,
                  iconColor: const Color(0xFFDC2626),
                  title: 'Download PDF',
                  description: 'Formatted report ready for sharing or archiving',
                  disabled: isBusy,
                  onTap: () => runExport(() async {
                    final bytes = await onGeneratePdf();
                    final filename = '$baseFileName.pdf';
                    await FileDownloader.download(
                      bytes: bytes,
                      filename: filename,
                      mimeType: 'application/pdf',
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Downloaded "$filename"'),
                          backgroundColor: Color(0xFF394653),
                        ),
                      );
                    }
                  }),
                ),
                const SizedBox(height: 10),
                _ExportOptionTile(
                  icon: Icons.table_chart_outlined,
                  iconColor: AppTheme.successGreen,
                  title: 'Download CSV (Excel)',
                  description: 'Spreadsheet-compatible tabular data',
                  disabled: isBusy,
                  onTap: () => runExport(() async {
                    final bytes = await onGenerateCsv();
                    final filename = '$baseFileName.csv';
                    await FileDownloader.download(
                      bytes: bytes,
                      filename: filename,
                      mimeType: 'text/csv',
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Downloaded "$filename"'),
                          backgroundColor: Color(0xFF394653),
                        ),
                      );
                    }
                  }),
                ),
                const SizedBox(height: 10),
                _ExportOptionTile(
                  icon: Icons.print_outlined,
                  iconColor: AppTheme.ink,
                  title: 'Print Document',
                  description: 'Send directly to printer or Save as PDF',
                  disabled: isBusy,
                  onTap: () => runExport(() async {
                    await Printing.layoutPdf(
                      name: baseFileName,
                      onLayout: (_) => onGeneratePdf(),
                    );
                  }),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: isBusy ? null : () => Navigator.pop(ctx),
                child: const Text('Close', style: TextStyle(color: Colors.white)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ExportOptionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;
  final bool disabled;
  final VoidCallback onTap;

  const _ExportOptionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: disabled ? null : onTap,
      borderRadius: AppTheme.componentCorners,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.softSurface,
          borderRadius: AppTheme.componentCorners,
          border: Border.all(color: AppTheme.workspaceBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Color(0xFF20242B),
                borderRadius: AppTheme.componentCorners,
                border: Border.all(color: AppTheme.workspaceBorder),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: AppTheme.muted),
          ],
        ),
      ),
    );
  }
}

