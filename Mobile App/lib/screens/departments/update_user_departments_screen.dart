import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cpms_mobile/widgets/cpms_skeleton.dart';

import '../../widgets/cpms_filter_menu.dart';
import 'available_staff_picker.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_page_title.dart';

import 'package:provider/provider.dart';

import '../../providers/department_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/user_profile_avatar.dart';
import '../../widgets/cpms_search_bar.dart';

class UpdateUserDepartmentsScreen extends StatefulWidget {
  final TenantUserModel? existingUser;

  final DepartmentModel? department;
  final bool embedded;
  final ValueChanged<bool>? onClose;

  const UpdateUserDepartmentsScreen({
    super.key,
    this.existingUser,
    this.department,
    this.embedded = false,
    this.onClose,
  });

  @override
  State<UpdateUserDepartmentsScreen> createState() =>
      _UpdateUserDepartmentsScreenState();
}

class _UpdateUserDepartmentsScreenState
    extends State<UpdateUserDepartmentsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _searchController = TextEditingController();
  String? _selectedDepartmentId;
  String _searchQuery = '';
  String _departmentSearchField = 'all';
  bool _isSubmitting = false;

  GlobalUserSuggestion? _selectedSuggestion;

  bool get _canSubmit =>
      !_isSubmitting &&
      (_selectedDepartmentId?.isNotEmpty ?? false) &&
      (isEditing || _selectedSuggestion != null);

  bool get isEditing => widget.existingUser != null;

  @override
  void initState() {
    super.initState();
    _selectedDepartmentId = widget.department?.departmentId;
    if (isEditing) {
      if (widget.existingUser!.departmentIds.isNotEmpty) {
        _selectedDepartmentId = widget.existingUser!.departmentIds.first;
      }
    }
    if (widget.department == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<TenantProvider>().loadTenantDepartments();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    final selectedUser = _selectedSuggestion;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    final deptProvider = context.read<DepartmentProvider>();
    bool success;

    if (isEditing) {
      success = await deptProvider.updateTenantUser(
        userId: widget.existingUser!.userId,
        departmentIds: [_selectedDepartmentId!],
      );
    } else {
      success = await deptProvider.addTenantUser(
        userId: selectedUser!.userId,
        departmentIds: [_selectedDepartmentId!],
      );
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (success) {
      final displayName = isEditing
          ? (widget.existingUser!.fullName.isNotEmpty
                ? widget.existingUser!.fullName
                : widget.existingUser!.userName.isNotEmpty
                ? '@${widget.existingUser!.userName}'
                : widget.existingUser!.emailAddress)
          : '@${selectedUser!.userName}';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEditing
                ? 'Staff user $displayName department reassigned successfully!'
                : 'Staff user $displayName added to department successfully!',
          ),
          backgroundColor: AppTheme.ink,
        ),
      );
      if (widget.embedded) {
        widget.onClose?.call(true);
      } else {
        Navigator.pop(context, true);
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deptProvider.errorMessage ?? 'Failed to update user departments.',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final allDepartments = tenant.tenantDepartments;

    final filteredDepartments = allDepartments.where((d) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return [
        if (_departmentSearchField != 'description') d.departmentName,
        if (_departmentSearchField != 'name') d.description,
      ].any((value) => value.toLowerCase().contains(q));
    }).toList();

    return Scaffold(
      backgroundColor: AppTheme.adminCanvas,
      appBar: AppBar(
        primary: !widget.embedded,
        automaticallyImplyLeading: !widget.embedded,
        backgroundColor: kIsWeb
            ? const Color(0xFF4A154B)
            : AppTheme.adminCanvas,
        foregroundColor: kIsWeb ? Colors.white : AppTheme.adminInk,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: kIsWeb
              ? const BackButtonIcon()
              : const Icon(Icons.arrow_back, color: Colors.black, size: 24),
          onPressed: () {
            if (widget.embedded) {
              widget.onClose?.call(false);
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: CpmsPageTitle(
          isEditing ? 'Reassign Department' : 'Add Staff Member',
          icon: Icons.manage_accounts_outlined,
        ),
        actions: [
          if (!kIsWeb && !widget.embedded)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: UserProfileAvatar(),
            ),
          const CpmsWebNavActions(),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.softSurface),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: widget.embedded
              ? const BoxConstraints()
              : const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Top Card: Assign Departments
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.softSurface),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppTheme.workspaceBorder,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.manage_accounts_outlined,
                            size: 24,
                            color: AppTheme.successGreen,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.department?.departmentName ??
                                    (isEditing
                                        ? 'Reassign Department'
                                        : 'Assign Department'),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.black,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isEditing
                                    ? 'Select one of the system fixed departments to reassign this staff user.'
                                    : widget.department == null
                                    ? 'Select one of the system fixed departments to assign to this new staff user.'
                                    : 'Add a staff member to this department.',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.secondaryInk,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // 2. Staff Member / User Search
                  if (isEditing) ...[
                    Row(
                      children: const [
                        Text(
                          'STAFF MEMBER',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.secondaryInk,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.softSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.workspaceBorder),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: AppTheme.ink,
                            child: Text(
                              (widget.existingUser!.fullName.isNotEmpty
                                      ? widget.existingUser!.fullName[0]
                                      : widget.existingUser!.userName.isNotEmpty
                                      ? widget.existingUser!.userName[0]
                                      : 'U')
                                  .toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.existingUser!.fullName.isNotEmpty
                                      ? widget.existingUser!.fullName
                                      : 'Staff Member',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.existingUser!.userName.isNotEmpty
                                      ? '@${widget.existingUser!.userName} • ${widget.existingUser!.emailAddress}'
                                      : widget.existingUser!.emailAddress,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.secondaryInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.softSurface,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock,
                                  size: 12,
                                  color: AppTheme.secondaryInk,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'User Fixed',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.secondaryInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else
                    AvailableStaffPicker(
                      selected: _selectedSuggestion,
                      enabled: !_isSubmitting,
                      onSelected: (user) =>
                          setState(() => _selectedSuggestion = user),
                    ),

                  const SizedBox(height: 24),

                  if (widget.department == null) ...[
                    // 3. Assign Departments Section Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: const [
                            Text(
                              'FIXED SYSTEM DEPARTMENT',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: Colors.black,
                                letterSpacing: 0.5,
                              ),
                            ),
                            Text(
                              ' *',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFEF4444),
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedDepartmentId != null
                                ? AppTheme.ink
                                : Colors.black,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            _selectedDepartmentId != null
                                ? '1 Selected'
                                : 'Required',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // 4. Search Departments Input
                    CpmsSearchBar(
                      controller: _searchController,
                      hintText: 'Search departments...',
                      filter: CpmsFilterMenu(
                        label: 'Filter department search',
                        options: const {
                          'all': 'All fields',
                          'name': 'Name',
                          'description': 'Description',
                        },
                        value: _departmentSearchField,
                        onChanged: (value) =>
                            setState(() => _departmentSearchField = value),
                      ),
                      accentColor: AppTheme.adminPeople,
                      onChanged: (val) {
                        setState(() => _searchQuery = val.trim());
                      },
                      onClear: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),

                    const SizedBox(height: 14),

                    // 5. Department Cards List
                    if (tenant.isLoadingDepartments && allDepartments.isEmpty)
                      const SkeletonRows()
                    else if (allDepartments.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppTheme.softSurface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.workspaceBorder),
                        ),
                        child: const Text(
                          'No departments created yet. Create a department first.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.secondaryInk,
                          ),
                        ),
                      )
                    else if (filteredDepartments.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(20),
                        alignment: Alignment.center,
                        child: Text(
                          'No departments matching "$_searchQuery"',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.secondaryInk,
                          ),
                        ),
                      )
                    else
                      ...filteredDepartments.map((dept) {
                        final isSelected =
                            _selectedDepartmentId == dept.departmentId;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppTheme.softSurface
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? AppTheme.ink
                                  : AppTheme.workspaceBorder,
                              width: isSelected ? 1.5 : 1.0,
                            ),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                setState(() {
                                  _selectedDepartmentId = dept.departmentId;
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            dept.departmentName,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                              color: isSelected
                                                  ? AppTheme.ink
                                                  : Colors.black,
                                            ),
                                          ),
                                          if (dept.description.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              dept.description,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppTheme.secondaryInk,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    // Radio-style indicator
                                    Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppTheme.ink
                                            : Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isSelected
                                              ? AppTheme.ink
                                              : AppTheme.strongBorder,
                                          width: 1.5,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: isSelected
                                          ? const Icon(
                                              Icons.check,
                                              size: 14,
                                              color: Colors.white,
                                            )
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),

                    const SizedBox(height: 24),
                  ],

                  // 6. Action Button: Save Changes
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.adminPeople,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _canSubmit ? _submit : null,
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              isEditing
                                  ? 'Reassign Department'
                                  : 'Add Staff Member',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // 7. Cancel Button
                  Center(
                    child: TextButton(
                      onPressed: () {
                        if (widget.embedded) {
                          widget.onClose?.call(false);
                        } else {
                          Navigator.pop(context);
                        }
                      },
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: AppTheme.secondaryInk,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // 8. Footer
                  const Center(
                    child: Text(
                      'Developed by Bigburry Hypersystems',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
