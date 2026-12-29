import 'package:cpms_mobile/widgets/food_op_logo.dart';
import 'package:cpms_mobile/widgets/cpms_skeleton.dart';

import '../../core/theme/app_theme.dart';
import 'available_staff_picker.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/department_provider.dart';
import '../../providers/tenant_provider.dart';

class AddTenantUserDialog extends StatefulWidget {
  final TenantUserModel? existingUser;

  const AddTenantUserDialog({super.key, this.existingUser});

  @override
  State<AddTenantUserDialog> createState() => _AddTenantUserDialogState();
}

class _AddTenantUserDialogState extends State<AddTenantUserDialog> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedDepartmentId;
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
    if (isEditing) {
      if (widget.existingUser!.departmentIds.isNotEmpty) {
        _selectedDepartmentId = widget.existingUser!.departmentIds.first;
      }
    }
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
      Navigator.pop(context);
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
                ? 'Staff department assignments updated!'
                : 'User $displayName added to organization departments!',
          ),
          backgroundColor: Color(0xFF394653),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(deptProvider.errorMessage ?? 'Operation failed.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final departments = tenant.tenantDepartments;

    return Scaffold(
      appBar: AppBar(title: FoodOpLogo(pageLabel: isEditing ? 'Edit user' : 'Add user')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 650),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.ink.withValues(alpha: 0.1),
                          borderRadius: AppTheme.componentCorners,
                        ),
                        child: Icon(
                          isEditing ? Icons.manage_accounts : Icons.person_add,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isEditing
                                  ? 'Update Staff Departments'
                                  : 'Add Staff to Organization',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Text(
                              'Assign user to one or more organization departments.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.secondaryInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Staff User Search / Selected User
                  if (isEditing)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.softSurface,
                        borderRadius: AppTheme.componentCorners,
                        border: Border.all(color: AppTheme.workspaceBorder),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: Color(0xFF394653),
                            child: Text(
                              (widget.existingUser!.fullName.isNotEmpty
                                      ? widget.existingUser!.fullName[0]
                                      : widget.existingUser!.userName.isNotEmpty
                                      ? widget.existingUser!.userName[0]
                                      : 'U')
                                  .toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.existingUser!.fullName.isNotEmpty
                                      ? widget.existingUser!.fullName
                                      : 'Staff Member',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  widget.existingUser!.userName.isNotEmpty
                                      ? '@${widget.existingUser!.userName} • ${widget.existingUser!.emailAddress}'
                                      : widget.existingUser!.emailAddress,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.secondaryInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    AvailableStaffPicker(
                      selected: _selectedSuggestion,
                      enabled: !_isSubmitting,
                      onSelected: (user) =>
                          setState(() => _selectedSuggestion = user),
                    ),

                  const SizedBox(height: 16),

                  // Department Single-Select Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Assign Department *',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        _selectedDepartmentId != null
                            ? '1 Selected'
                            : 'Required',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Departments Radio List
                  Expanded(
                    child: tenant.isLoadingDepartments && departments.isEmpty
                        ? const SkeletonRows(count: 2)
                        : departments.isEmpty
                        ? Center(
                            child: Text(
                              'No departments created yet. Create a department first!',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 13,
                              ),
                            ),
                          )
                        : Container(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AppTheme.workspaceBorder,
                              ),
                              borderRadius: AppTheme.componentCorners,
                            ),
                            child: ListView.separated(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              itemCount: departments.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final d = departments[index];
                                final isChecked =
                                    _selectedDepartmentId == d.departmentId;

                                return InkWell(
                                  onTap: () {
                                    setState(() {
                                      _selectedDepartmentId = d.departmentId;
                                    });
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                d.departmentName,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                  color: isChecked
                                                      ? AppTheme.ink
                                                      : AppTheme.ink,
                                                ),
                                              ),
                                              Text(
                                                d.description.isNotEmpty
                                                    ? d.description
                                                    : '${d.permissionIds.length} permissions granted',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: AppTheme.secondaryInk,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          width: 18,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            color: isChecked
                                                ? Color(0xFF394653)
                                                : Color(0xFF20242B),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: isChecked
                                                  ? AppTheme.ink
                                                  : AppTheme.strongBorder,
                                              width: 1.5,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: isChecked
                                              ? const Icon(
                                                  Icons.check,
                                                  size: 12,
                                                  color: Colors.white,
                                                )
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                  ),
                  const SizedBox(height: 16),

                  // Actions
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _isSubmitting
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryActionGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                        ),
                        onPressed: _canSubmit ? _submit : null,
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(isEditing ? 'Save Changes' : 'Add User'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
