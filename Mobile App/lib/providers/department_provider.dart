import 'pending_reads.dart';

import 'package:flutter/material.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';

class SystemPermissionModel {
  final String permissionId;
  final String module;
  final String action;
  final String displayName;
  final String description;

  SystemPermissionModel({
    required this.permissionId,
    required this.module,
    required this.action,
    required this.displayName,
    required this.description,
  });

  factory SystemPermissionModel.fromJson(Map<String, dynamic> json) {
    return SystemPermissionModel(
      permissionId: json['permission_id'] ?? '',
      module: json['module'] ?? '',
      action: json['action'] ?? '',
      displayName: json['display_name'] ?? '',
      description: json['description'] ?? '',
    );
  }
}

class TenantUserModel {
  final String userId;
  final String userName;
  final String fullName;
  final String emailAddress;
  final String? avatarUrl;
  final List<String> departmentIds;
  final String accountStatus;
  final bool isOrganizationOwner;

  TenantUserModel({
    required this.userId,
    this.userName = '',
    required this.fullName,
    required this.emailAddress,
    this.avatarUrl,
    required this.departmentIds,
    required this.accountStatus,
    this.isOrganizationOwner = false,
  });

  factory TenantUserModel.fromJson(Map<String, dynamic> json) {
    return TenantUserModel(
      userId: json['user_id'] ?? '',
      userName: json['user_name'] ?? '',
      fullName: json['full_name'] ?? '',
      emailAddress: json['email_address'] ?? '',
      avatarUrl: json['avatar_url'],
      departmentIds:
          (json['department_ids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      accountStatus: json['account_status'] ?? 'ACTIVE',
      isOrganizationOwner: json['is_organization_owner'] == true,
    );
  }
}

class GlobalUserSuggestion {
  final String userId;
  final String userName;
  final String fullName;
  final String emailAddress;
  final String? avatarUrl;
  final String? phoneNumber;
  final bool isInCurrentTenant;
  final bool isInOtherTenant;
  final String? otherTenantName;
  final bool isAvailable;

  GlobalUserSuggestion({
    required this.userId,
    required this.userName,
    required this.fullName,
    required this.emailAddress,
    this.avatarUrl,
    this.phoneNumber,
    required this.isInCurrentTenant,
    required this.isInOtherTenant,
    this.otherTenantName,
    required this.isAvailable,
  });

  factory GlobalUserSuggestion.fromJson(Map<String, dynamic> json) {
    return GlobalUserSuggestion(
      userId: json['user_id'] ?? '',
      userName: json['user_name'] ?? '',
      fullName: json['full_name'] ?? '',
      emailAddress: json['email_address'] ?? '',
      avatarUrl: json['avatar_url'],
      phoneNumber: json['phone_number'],
      isInCurrentTenant: json['is_in_current_tenant'] == true,
      isInOtherTenant: json['is_in_other_tenant'] == true,
      otherTenantName: json['other_tenant_name'],
      isAvailable: json['is_available'] == true,
    );
  }
}

class DepartmentProvider extends ChangeNotifier with PendingReads {
  final ApiClient apiClient;

  List<SystemPermissionModel> _systemPermissions = [];
  final Map<String, List<SystemPermissionModel>> _permissionsByModule = {};
  List<TenantUserModel> _tenantUsers = [];

  bool _isLoading = false;
  String? _errorMessage;

  DepartmentProvider({required this.apiClient});

  List<SystemPermissionModel> get systemPermissions => _systemPermissions;
  Map<String, List<SystemPermissionModel>> get permissionsByModule =>
      _permissionsByModule;
  List<TenantUserModel> get tenantUsers => _tenantUsers;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  bool get isLoadingSystemPermissions =>
      isPending('SystemPermissions') && _systemPermissions.isEmpty;

  Future<void> loadSystemPermissions() => trackRead(
    'SystemPermissions',
    () async {
      _setLoading(_systemPermissions.isEmpty);
      try {
        await apiClient.loadPage(
          ApiConstants.permissions,
          refreshGroup: 'loadSystemPermissions',
          onReadError: (error) {
            _errorMessage = error.toString();
            _systemPermissions = [];
            _permissionsByModule.clear();
            notifyListeners();
          },
          onData: (data) {
            _errorMessage = null;
            if (data is! List) return;
            _systemPermissions = data
                .map((item) => SystemPermissionModel.fromJson(item))
                .toList();
            _permissionsByModule.clear();
            for (final permission in _systemPermissions) {
              (_permissionsByModule[permission.module] ??= []).add(permission);
            }
            _setLoading(false);
          },
        );
      } catch (error) {
        _errorMessage = error.toString();
      } finally {
        if (_isLoading) _setLoading(false);
      }
    },
  );

  Future<bool> createDepartment({
    required String departmentName,
    String? description,
    required List<String> permissionIds,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      await apiClient.post(
        ApiConstants.departments,
        body: {
          'department_name': departmentName.trim(),
          'description': description?.trim() ?? '',
          'permission_ids': permissionIds,
        },
      );
      _setLoading(false);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  Future<bool> updateDepartment({
    required String departmentId,
    required String departmentName,
    String? description,
    required List<String> permissionIds,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      await apiClient.put(
        ApiConstants.departmentDetails(departmentId),
        body: {
          'department_name': departmentName.trim(),
          'description': description?.trim() ?? '',
          'permission_ids': permissionIds,
        },
      );
      _setLoading(false);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  Future<bool> deleteDepartment(String departmentId) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      await apiClient.delete(ApiConstants.departmentDetails(departmentId));
      _setLoading(false);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  bool get isLoadingTenantUsers =>
      isPending('TenantUsers') && _tenantUsers.isEmpty;

  Future<void> loadTenantUsers() => trackRead('TenantUsers', () async {
    _setLoading(_tenantUsers.isEmpty);
    try {
      await apiClient.loadPage(
        ApiConstants.usersDirectory,
        refreshGroup: 'loadTenantUsers',
        onReadError: (error) {
          _errorMessage = error.toString();
          _tenantUsers = [];
          notifyListeners();
        },
        onData: (res) {
          _errorMessage = null;
          if (res is List) {
            _tenantUsers = res
                .map((item) => TenantUserModel.fromJson(item))
                .toList();
          } else {
            _tenantUsers = [];
          }
          _isLoading = false;
          notifyListeners();
        },
      );
      _setLoading(false);
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
    }
  });

  void clear() {
    _tenantUsers = [];
    _systemPermissions = [];
    _permissionsByModule.clear();
    _errorMessage = null;
    notifyListeners();
  }

  static const availableUsersPageSize = 20;

  Future<List<GlobalUserSuggestion>> searchGlobalUsers(
    String query, {
    int offset = 0,
  }) async {
    final encodedQuery = Uri.encodeComponent(query.trim());
    final page = offset == 0 ? '' : '&offset=$offset';
    final result = await apiClient.get(
      '${ApiConstants.searchGlobalUsers}?q=$encodedQuery$page',
    );
    return (result as List)
        .map(
          (item) => GlobalUserSuggestion.fromJson(item as Map<String, dynamic>),
        )
        .where((user) => user.isAvailable && user.userId.isNotEmpty)
        .toList();
  }

  Future<bool> addTenantUser({
    required String userId,
    required List<String> departmentIds,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      final body = {'user_id': userId, 'department_ids': departmentIds};
      await apiClient.post(ApiConstants.addUserToTenant, body: body);
      await loadTenantUsers();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  Future<bool> updateTenantUser({
    required String userId,
    required List<String> departmentIds,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      await apiClient.put(
        ApiConstants.tenantUsers(userId),
        body: {'department_ids': departmentIds},
      );
      await loadTenantUsers();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  Future<bool> removeUserFromTenant(String userId) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      await apiClient.delete(ApiConstants.tenantUsers(userId));
      await loadTenantUsers();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  Future<bool> setTenantUserActive({
    required String userId,
    required bool active,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      await apiClient.put(
        ApiConstants.tenantUserStatus(userId),
        body: {'account_status': active ? 'ACTIVE' : 'INACTIVE'},
      );
      await loadTenantUsers();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  void _setLoading(bool val) {
    _isLoading = val;
    notifyListeners();
  }
}
