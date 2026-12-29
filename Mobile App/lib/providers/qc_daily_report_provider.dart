import 'package:flutter/foundation.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';

class QcDailyReportRecord {
  final String reportId;
  final String formId;
  final String reportDate;
  final String status; // NOT_STARTED, IN_PROGRESS, COMPLETED
  final int completedFields;
  final int totalFields;
  final int progressPercent;
  final Map<String, dynamic> payload;
  final String submittedByName;
  final DateTime? submittedAt;
  final DateTime? updatedAt;

  QcDailyReportRecord({
    required this.reportId,
    required this.formId,
    required this.reportDate,
    required this.status,
    required this.completedFields,
    required this.totalFields,
    required this.progressPercent,
    required this.payload,
    this.submittedByName = '',
    this.submittedAt,
    this.updatedAt,
  });

  factory QcDailyReportRecord.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    return QcDailyReportRecord(
      reportId: json['report_id']?.toString() ?? '',
      formId: json['form_id']?.toString() ?? '',
      reportDate: json['report_date']?.toString() ?? '',
      status: json['status']?.toString() ?? 'NOT_STARTED',
      completedFields: (json['completed_fields'] as num?)?.toInt() ?? 0,
      totalFields: (json['total_fields'] as num?)?.toInt() ?? 0,
      progressPercent: (json['progress_percent'] as num?)?.toInt() ?? 0,
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : <String, dynamic>{},
      submittedByName: json['submitted_by_name']?.toString() ?? '',
      submittedAt: DateTime.tryParse(json['submitted_at']?.toString() ?? ''),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? ''),
    );
  }
}

class QcDailyReportProvider extends ChangeNotifier {
  final ApiClient apiClient;

  QcDailyReportProvider({required this.apiClient});

  String _activeDate = DateTime.now().toIso8601String().substring(0, 10);
  Map<String, QcDailyReportRecord> _recordsByFormId = {};
  List<QcDailyReportRecord> _rangeRecords = [];
  int _dayRequest = 0;
  int _rangeRequest = 0;
  bool _dayPending = false;
  bool _rangePending = false;
  (String, String)? _range;
  bool _isSaving = false;
  String? _errorMessage;

  String get activeDate => _activeDate;
  Map<String, QcDailyReportRecord> get recordsByFormId => _recordsByFormId;
  List<QcDailyReportRecord> get rangeRecords => _rangeRecords;
  bool get isLoading => _dayPending || _rangePending;
  bool get isLoadingDay => _dayPending && _recordsByFormId.isEmpty;
  bool get isLoadingRange => _rangePending && _rangeRecords.isEmpty;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  QcDailyReportRecord? recordFor(String formId) => _recordsByFormId[formId];

  Future<void> loadDailyReports([String? date]) async {
    final targetDate = date ?? _activeDate;
    if (_activeDate != targetDate) _recordsByFormId = {};
    _activeDate = targetDate;
    final request = ++_dayRequest;
    _dayPending = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await apiClient.get(ApiConstants.qcDailyReports(targetDate));
      if (request != _dayRequest) return;
      final map = <String, QcDailyReportRecord>{};
      if (res is List) {
        for (final entry in res) {
          if (entry is Map) {
            final record = QcDailyReportRecord.fromJson(
              Map<String, dynamic>.from(entry),
            );
            if (record.formId.isNotEmpty) {
              map[record.formId] = record;
            }
          }
        }
      }
      _recordsByFormId = map;
      _errorMessage = null;
    } catch (e) {
      if (request == _dayRequest) _errorMessage = e.toString();
    } finally {
      if (request == _dayRequest) {
        _dayPending = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadDailyReportsRange(String from, String to) async {
    if (_range != (from, to)) _rangeRecords = [];
    _range = (from, to);
    final request = ++_rangeRequest;
    _rangePending = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await apiClient.get(
        ApiConstants.qcDailyReportsRange(from, to),
      );
      if (request != _rangeRequest) return;
      final list = <QcDailyReportRecord>[];
      if (res is List) {
        for (final entry in res) {
          if (entry is Map) {
            list.add(
              QcDailyReportRecord.fromJson(Map<String, dynamic>.from(entry)),
            );
          }
        }
      }
      _rangeRecords = list;
      _errorMessage = null;
    } catch (e) {
      if (request == _rangeRequest) _errorMessage = e.toString();
    } finally {
      if (request == _rangeRequest) {
        _rangePending = false;
        notifyListeners();
      }
    }
  }

  Future<bool> saveDailyReport({
    required String formId,
    required String date,
    required Map<String, dynamic> payload,
    required int completedFields,
    required int totalFields,
    bool markCompleted = false,
    bool showSuccess = true,
  }) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await apiClient.put(
        ApiConstants.qcDailyReportByForm(formId),
        reportSuccess: showSuccess,
        body: {
          'report_date': date,
          'payload': payload,
          'completed_fields': completedFields,
          'total_fields': totalFields,
          'mark_completed': markCompleted,
        },
      );
      if (res is Map) {
        final saved = QcDailyReportRecord.fromJson(
          Map<String, dynamic>.from(res),
        );
        _recordsByFormId = {..._recordsByFormId, formId: saved};
      }
      _isSaving = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isSaving = false;
      notifyListeners();
      return false;
    }
  }

  void clear() {
    _recordsByFormId = {};
    _errorMessage = null;
    notifyListeners();
  }
}
