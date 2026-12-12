import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../constants/api_constants.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiClient {
  static final _backgroundRequest = Object();
  final _loading = ValueNotifier(false);
  int _foregroundRequests = 0;
  bool _loadingUpdateScheduled = false;

  String? _authToken;
  String? _activeTenantId;
  int _pageReadSequence = 0;
  final _pageRefreshers = <String, Future<void> Function()>{};
  final _pageRefreshVersions = <String, int>{};

  void setAuthToken(String? token) {
    if (_authToken != token) {
      _pageRefreshers.clear();
      _pageRefreshVersions.clear();
    }
    _authToken = token;
  }

  void setActiveTenantId(String? tenantId) {
    if (_activeTenantId != tenantId) {
      _pageRefreshers.clear();
      _pageRefreshVersions.clear();
    }
    _activeTenantId = tenantId;
  }

  String? get activeTenantId => _activeTenantId;
  String? get authToken => _authToken;

  ValueListenable<bool> get loading => _loading;

  Future<T> runInBackground<T>(Future<T> Function() operation) =>
      runZoned(operation, zoneValues: {_backgroundRequest: true});

  Future<T> _trackLoading<T>(Future<T> Function() operation) async {
    if (Zone.current[_backgroundRequest] == true) return operation();
    _foregroundRequests++;
    _scheduleLoadingUpdate();
    try {
      return await operation();
    } finally {
      _foregroundRequests--;
      _scheduleLoadingUpdate();
    }
  }

  void _scheduleLoadingUpdate() {
    if (_loadingUpdateScheduled) return;
    _loadingUpdateScheduled = true;
    // Some pages start requests while Flutter is building their widgets.
    scheduleMicrotask(() {
      _loadingUpdateScheduled = false;
      _loading.value = _foregroundRequests > 0;
    });
  }

  Future<void> refreshLoadedPages() =>
      Future.wait(_pageRefreshers.values.toList().map((refresh) => refresh()));

  Future<void> loadPage(
    String endpoint, {
    required void Function(dynamic data) onData,
    bool accountWide = false,
    String? refreshGroup,
    void Function(Object error)? onReadError,
  }) async {
    final token = _authToken;
    final tenant = _activeTenantId;
    final sequence = ++_pageReadSequence;
    if (refreshGroup != null) _pageRefreshVersions[refreshGroup] = sequence;
    bool isCurrent() =>
        token == _authToken &&
        (accountWide || tenant == _activeTenantId) &&
        (refreshGroup == null ||
            _pageRefreshVersions[refreshGroup] == sequence);

    String? lastResult;
    var reading = false;
    Future<void> read({bool background = false}) async {
      if (!isCurrent() || reading) return;
      reading = true;
      try {
        final data = await runInBackground(
          () => get(endpoint).timeout(const Duration(seconds: 12)),
        );
        if (!isCurrent()) return;
        final result = refreshGroup == null ? null : jsonEncode(data);
        if (!background || result != lastResult) onData(data);
        lastResult = result;
      } catch (error) {
        if (!isCurrent()) return;
        lastResult = null;
        onReadError?.call(error);
        if (!background) rethrow;
      } finally {
        reading = false;
      }
    }

    if (refreshGroup != null) {
      _pageRefreshers[refreshGroup] = () => read(background: true);
    }
    await _trackLoading(read);
  }

  Map<String, String> _buildHeaders({Map<String, String>? extraHeaders}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (_authToken != null && _authToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_authToken';
    }

    if (_activeTenantId != null && _activeTenantId!.isNotEmpty) {
      headers['X-Tenant-ID'] = _activeTenantId!;
    }

    if (extraHeaders != null) {
      headers.addAll(extraHeaders);
    }

    return headers;
  }

  Future<dynamic> get(String endpoint, {Map<String, String>? headers}) async {
    return _sendRequest(
      () => http.get(
        Uri.parse('${ApiConstants.baseUrl}$endpoint'),
        headers: _buildHeaders(extraHeaders: headers),
      ),
    );
  }

  Future<dynamic> post(
    String endpoint, {
    dynamic body,
    Map<String, String>? headers,
  }) async {
    return _sendRequest(
      () => http.post(
        Uri.parse('${ApiConstants.baseUrl}$endpoint'),
        headers: _buildHeaders(extraHeaders: headers),
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<dynamic> put(
    String endpoint, {
    dynamic body,
    Map<String, String>? headers,
  }) async {
    return _sendRequest(
      () => http.put(
        Uri.parse('${ApiConstants.baseUrl}$endpoint'),
        headers: _buildHeaders(extraHeaders: headers),
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<dynamic> patch(
    String endpoint, {
    dynamic body,
    Map<String, String>? headers,
  }) async {
    return _sendRequest(
      () => http.patch(
        Uri.parse('${ApiConstants.baseUrl}$endpoint'),
        headers: _buildHeaders(extraHeaders: headers),
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<dynamic> delete(
    String endpoint, {
    Map<String, String>? headers,
  }) async {
    return _sendRequest(
      () => http.delete(
        Uri.parse('${ApiConstants.baseUrl}$endpoint'),
        headers: _buildHeaders(extraHeaders: headers),
      ),
    );
  }

  Future<dynamic> multipartPost(
    String endpoint, {
    required List<int> bytes,
    required String filename,
    String fileField = 'image',
    Map<String, String>? fields,
    Map<String, String>? headers,
  }) async {
    final uri = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    final request = http.MultipartRequest('POST', uri);

    if (_authToken != null && _authToken!.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $_authToken';
    }
    if (_activeTenantId != null && _activeTenantId!.isNotEmpty) {
      request.headers['X-Tenant-ID'] = _activeTenantId!;
    }
    if (headers != null) {
      request.headers.addAll(headers);
    }

    if (fields != null) {
      request.fields.addAll(fields);
    }

    final ext = filename.split('.').last.toLowerCase();
    MediaType contentType;
    if (ext == 'png') {
      contentType = MediaType('image', 'png');
    } else if (ext == 'webp') {
      contentType = MediaType('image', 'webp');
    } else if (ext == 'gif') {
      contentType = MediaType('image', 'gif');
    } else if (ext == 'heic') {
      contentType = MediaType('image', 'heic');
    } else if (ext == 'heif') {
      contentType = MediaType('image', 'heif');
    } else {
      contentType = MediaType('image', 'jpeg');
    }

    final multipartFile = http.MultipartFile.fromBytes(
      fileField,
      bytes,
      filename: filename,
      contentType: contentType,
    );
    request.files.add(multipartFile);

    return _sendRequest(() async {
      final streamedResponse = await request.send();
      return http.Response.fromStream(streamedResponse);
    });
  }

  Future<dynamic> _sendRequest(Future<http.Response> Function() requestFn) =>
      _trackLoading(() async {
        try {
          final response = await requestFn().timeout(
            const Duration(seconds: 60),
          );
          final bodyString = response.body;
          dynamic decodedData;

          if (bodyString.isNotEmpty) {
            try {
              decodedData = jsonDecode(bodyString);
            } catch (_) {
              decodedData = bodyString;
            }
          }

          if (response.statusCode >= 200 && response.statusCode < 300) {
            // Backend wraps responses in { statusCode: 200, data: ... }
            if (decodedData is Map<String, dynamic> &&
                decodedData.containsKey('data')) {
              return decodedData['data'];
            }
            return decodedData;
          }

          // Handle NestJS error response structure
          String errorMessage =
              'Request failed with status: ${response.statusCode}';
          if (decodedData is Map<String, dynamic>) {
            if (decodedData['message'] != null) {
              if (decodedData['message'] is List) {
                errorMessage = (decodedData['message'] as List).join(', ');
              } else {
                errorMessage = decodedData['message'].toString();
              }
            } else if (decodedData['error'] != null) {
              errorMessage = decodedData['error'].toString();
            }
          }

          throw ApiException(errorMessage, statusCode: response.statusCode);
        } on TimeoutException {
          throw ApiException('The server took too long to respond.');
        } on SocketException {
          // Architectural rule 5: "Offline barrier: Display 'No network found. Please check your internet connection'"
          throw ApiException(
            'No network found. Please check your internet connection.',
          );
        } on http.ClientException {
          throw ApiException(
            'Cannot connect to backend server. Ensure the server is running.',
          );
        } catch (e) {
          if (e is ApiException) rethrow;
          throw ApiException(e.toString());
        }
      });
}
