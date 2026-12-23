import 'package:flutter/foundation.dart' show kIsWeb;

import 'web_api_environment_stub.dart'
    if (dart.library.js_interop) 'web_api_environment.dart';

class ApiConstants {
  static const _configuredHost = String.fromEnvironment('SERVER_HOST');
  static const _remoteHost = 'https://api.cpms.bigburry.com';

  static final String serverHost = _resolveServerHost();

  static String _resolveServerHost() {
    if (_configuredHost.isNotEmpty) {
      return _configuredHost.replaceFirst(RegExp(r'/+$'), '');
    }
    if (!kIsWeb) return _remoteHost;

    final setting = webApiOrigin?.trim();
    if (setting == null || setting.isEmpty) return Uri.base.origin;

    final origin = Uri.tryParse(setting);
    if (origin == null ||
        origin.host.isEmpty ||
        !const ['http', 'https'].contains(origin.scheme) ||
        (Uri.base.scheme == 'https' && origin.scheme == 'http')) {
      return Uri.base.origin;
    }
    return origin.origin;
  }

  static String get baseUrl => '$serverHost/api/v1';

  static String? resolveImageUrl(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.trim().isEmpty) return null;
    final trimmed = pathOrUrl.trim();

    // Map any private S3 direct URLs to our secure backend storage proxy
    if (trimmed.contains('.amazonaws.com/')) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null && uri.pathSegments.isNotEmpty) {
        final relativePath = uri.pathSegments.join('/');
        return '$serverHost/api/v1/storage/$relativePath';
      }
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '$serverHost$trimmed';
    }
    return '$serverHost/$trimmed';
  }

  // Auth & Profile endpoints
  static const String signUp = '/auth/sign-up';
  static const String signIn = '/auth/sign-in';
  static const String verifyOtp = '/auth/verify-otp';
  static const String resendOtp = '/auth/resend-otp';
  static const String forgotPassword = '/auth/forgot-password';
  static const String resetPassword = '/auth/reset-password';
  static const String findUsernames = '/auth/find-usernames';
  static const String userProfile = '/auth/me';

  // Tenant endpoints
  static const String tenants = '/tenants';
  static String tenantById(String tenantId) => '/tenants/$tenantId';
  static String tenantPermissions(String tenantId) =>
      '/tenants/$tenantId/permissions';
  static String tenantMyPermissions(String tenantId) =>
      '/tenants/$tenantId/my-permissions';
  static const String addUserToTenant = '/tenants/add-user';
  static String tenantUsers(String userId) => '/tenants/users/$userId';
  static String tenantUserStatus(String userId) =>
      '/tenants/users/$userId/status';
  static String removeUserFromDepartment(String userId, String deptId) =>
      '/tenants/users/$userId/departments/$deptId';

  // Directory users
  static const String usersDirectory = '/users';
  static const String searchGlobalUsers = '/users/search-global';

  // Departments & Permissions
  static const String departments = '/departments';
  static String departmentDetails(String id) => '/departments/$id';
  static const String permissions = '/permissions';

  // Inventory & Store Rooms
  static const String storeRooms = '/store-rooms';
  static const String countries = '/countries';
  static const String items = '/items';
  static const String itemCategories = '/items/categories/all';
  static const String itemCategoryBase = '/items/categories';
  static String itemCategoryItemsCount(String code) =>
      '/items/categories/$code/items-count';
  static String itemCategoryDetail(String code) => '/items/categories/$code';
  static const String packagingMaterials = '/items/packaging-materials/all';
  static const String packagingMaterialBase = '/items/packaging-materials';
  static String packagingMaterialItemsCount(String idOrName) =>
      '/items/packaging-materials/$idOrName/items-count';
  static String packagingMaterialDetail(String idOrName) =>
      '/items/packaging-materials/$idOrName';
  static const String stockBatches = '/stock-batches';
  static const String expiringSoonBatches = '/stock-batches/expiring-soon';
  static const String suggestFefo = '/stock-batches/suggest-fefo';
  static const String deductBatches = '/stock-batches/deduct-batches';

  // Purchase Orders & Customers
  static const String purchaseOrders = '/purchase-orders';
  static const String customers = '/customers';
  static String poItemProduction(String poId, String itemId) =>
      '/purchase-orders/$poId/items/$itemId/production';
  static String poItemPacking(String poId, String itemId) =>
      '/purchase-orders/$poId/items/$itemId/packing';
  static String poItemShipping(String poId, String itemId) =>
      '/purchase-orders/$poId/items/$itemId/shipping';

  // Production Module
  static const String productionAssignments = '/production/assignments';
  static const String productionAssignmentsMy = '/production/assignments/my';
  static const String productionSurplusDestinations =
      '/production/surplus-destinations';
  static String productionAssignmentsByPo(String poId) =>
      '/production/assignments/po/$poId';
  static String productionAssignmentProgress(String id) =>
      '/production/assignments/$id/progress';
  static String productionAssignmentCancel(String id) =>
      '/production/assignments/$id';

  // Quality Control (QC)
  static const String qcRateChart = '/qc/ratechart';
  static const String qcReports = '/qc/reports';
  static String qcReportsByPo(String poId) => '/qc/reports/po/$poId';
  static String qcReportDetail(String reportId) => '/qc/reports/$reportId';
  static String qcDailyReports(String date) => '/qc/daily-reports?date=$date';
  static String qcDailyReportsRange(String from, String to) =>
      '/qc/daily-reports?from=$from&to=$to';
  static String qcDailyReportByForm(String formId, [String? date]) =>
      date == null
      ? '/qc/daily-reports/$formId'
      : '/qc/daily-reports/$formId?date=$date';

  // Emergency Contacts
  static const String emergencyContacts = '/emergency-contacts';
  static String emergencyContactById(String id) => '/emergency-contacts/$id';
}
