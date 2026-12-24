import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/theme/app_theme.dart';

import 'package:flutter/material.dart';

import '../../widgets/cpms_skeleton.dart';

import 'package:provider/provider.dart';

import '../../providers/department_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/user_profile_avatar.dart';
import '../../widgets/app_footer.dart';

class CreateDepartmentScreen extends StatefulWidget {
  final DepartmentModel? existingDepartment;

  const CreateDepartmentScreen({super.key, this.existingDepartment});

  @override
  State<CreateDepartmentScreen> createState() => _CreateDepartmentScreenState();
}

class _CreateDepartmentScreenState extends State<CreateDepartmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final Set<String> _selectedPermissions = {};
  bool _isSubmitting = false;

  bool get isEditing => widget.existingDepartment != null;

  @override
  void initState() {
    super.initState();
    if (isEditing) {
      _nameController.text = widget.existingDepartment!.departmentName;
      _descController.text = widget.existingDepartment!.description;
      _selectedPermissions.addAll(widget.existingDepartment!.permissionIds);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DepartmentProvider>().loadSystemPermissions();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedPermissions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please select at least 1 permission for this department.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final deptProvider = context.read<DepartmentProvider>();
    final tenantProvider = context.read<TenantProvider>();

    final finalPermissions = Set<String>.from(_selectedPermissions);
    for (final permId in _selectedPermissions) {
      final parts = permId.split('.');
      if (parts.length >= 3) {
        finalPermissions.add('permission.${parts[1]}.read');
      }
    }

    bool success;
    if (isEditing) {
      success = await deptProvider.updateDepartment(
        departmentId: widget.existingDepartment!.departmentId,
        departmentName: _nameController.text.trim(),
        description: _descController.text.trim(),
        permissionIds: finalPermissions.toList(),
      );
    } else {
      success = await deptProvider.createDepartment(
        departmentName: _nameController.text.trim(),
        description: _descController.text.trim(),
        permissionIds: finalPermissions.toList(),
      );
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (success) {
      await tenantProvider.loadTenantDepartments();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEditing
                ? 'Department "${_nameController.text.trim()}" updated successfully!'
                : 'Department "${_nameController.text.trim()}" created successfully!',
          ),
          backgroundColor: AppTheme.ink,
        ),
      );
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deptProvider.errorMessage ?? 'Failed to save department.',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final deptProvider = context.watch<DepartmentProvider>();
    final permissions = deptProvider.systemPermissions;

    // Group permissions by module
    final Map<String, List<SystemPermissionModel>> grouped = {};
    for (final p in permissions) {
      grouped.putIfAbsent(p.module, () => []).add(p);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? 'Edit Department & Permissions' : 'Create Department',
        ),
        actions: const [
          if (!kIsWeb) UserProfileAvatar(),
          if (!kIsWeb) SizedBox(width: 4),
          CpmsWebNavActions(),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.softSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.workspaceBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.apartment,
                          color: Color(0xFFD97706),
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isEditing
                                ? 'Operational Module: Departments & Roles\nPermission: permission.department.update'
                                : 'Operational Module: Departments & Roles\nPermission: permission.department.create',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Department Name
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Department Name *',
                      hintText: 'e.g., Cold Chain Quality Control',
                      prefixIcon: Icon(Icons.apartment),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty)
                        return 'Department name is required';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Description
                  TextFormField(
                    controller: _descController,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'Brief summary of roles & responsibilities',
                      prefixIcon: Icon(Icons.description_outlined),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Permissions Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Department Permissions *',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.softSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.workspaceBorder),
                        ),
                        child: Text(
                          '${_selectedPermissions.length} Selected',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (deptProvider.isLoadingSystemPermissions)
                    const SkeletonRows()
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: grouped.keys.length,
                      itemBuilder: (context, idx) {
                        final moduleName = grouped.keys.elementAt(idx);
                        final permsInModule = grouped[moduleName]!;

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: const BorderSide(
                              color: AppTheme.workspaceBorder,
                            ),
                          ),
                          child: ExpansionTile(
                            initiallyExpanded: true,
                            title: Text(
                              moduleName.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              '${permsInModule.where((p) => _selectedPermissions.contains(p.permissionId)).length} of ${permsInModule.length} selected',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.secondaryInk,
                              ),
                            ),
                            children: permsInModule.map((p) {
                              final isChecked = _selectedPermissions.contains(
                                p.permissionId,
                              );
                              return CheckboxListTile(
                                dense: true,
                                title: Text(
                                  p.displayName,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                subtitle: Text(
                                  p.permissionId,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.muted,
                                  ),
                                ),
                                value: isChecked,
                                activeColor: AppTheme.ink,
                                onChanged: (val) {
                                  setState(() {
                                    if (val == true) {
                                      _selectedPermissions.add(p.permissionId);
                                      // Auto-select read permission for this module
                                      for (final m in permsInModule) {
                                        if (m.permissionId.endsWith('.read')) {
                                          _selectedPermissions.add(
                                            m.permissionId,
                                          );
                                        }
                                      }
                                    } else {
                                      // If deselecting read, verify if other write perms are selected
                                      if (p.permissionId.endsWith('.read')) {
                                        final hasOther = permsInModule.any(
                                          (m) =>
                                              m.permissionId !=
                                                  p.permissionId &&
                                              _selectedPermissions.contains(
                                                m.permissionId,
                                              ),
                                        );
                                        if (hasOther) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Read permission is required when action permissions are active.',
                                              ),
                                              duration: Duration(seconds: 2),
                                            ),
                                          );
                                          return;
                                        }
                                      }
                                      _selectedPermissions.remove(
                                        p.permissionId,
                                      );
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        );
                      },
                    ),

                  const SizedBox(height: 30),

                  // Save Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.ink,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(
                        _isSubmitting
                            ? 'Saving...'
                            : (isEditing
                                  ? 'Save Changes'
                                  : 'Create Department'),
                      ),
                      onPressed: _isSubmitting ? null : _submit,
                    ),
                  ),
                  const AppFooter(topPadding: 16, bottomPadding: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
