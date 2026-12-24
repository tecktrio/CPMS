import '../../widgets/cpms_filter_menu.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../widgets/cpms_skeleton.dart';

import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/department_provider.dart';
import '../../widgets/cpms_search_bar.dart';

class AvailableStaffPicker extends StatefulWidget {
  const AvailableStaffPicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });

  final GlobalUserSuggestion? selected;
  final ValueChanged<GlobalUserSuggestion?> onSelected;
  final bool enabled;

  @override
  State<AvailableStaffPicker> createState() => _AvailableStaffPickerState();
}

class _AvailableStaffPickerState extends State<AvailableStaffPicker> {
  final _searchController = TextEditingController();
  final _users = <GlobalUserSuggestion>[];
  Timer? _debounce;
  int _request = 0;
  bool _loading = true;
  bool _hasMore = false;
  bool _failed = false;
  String _searchField = 'all';

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _filter(String query) {
    _debounce?.cancel();
    _request++;
    if (widget.selected != null) widget.onSelected(null);
    setState(() {
      _users.clear();
      _loading = true;
      _hasMore = false;
      _failed = false;
    });
    if (query.trim().isEmpty) {
      _loadUsers();
    } else {
      _debounce = Timer(const Duration(milliseconds: 250), _loadUsers);
    }
  }

  Future<void> _loadUsers() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final users = await context.read<DepartmentProvider>().searchGlobalUsers(
        _searchController.text,
        offset: _users.length,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _users.addAll(users);
        _hasMore = users.length == DepartmentProvider.availableUsersPageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text
        .trim()
        .replaceFirst(RegExp(r'^@'), '')
        .toLowerCase();
    final visibleUsers = _users
        .where(
          (user) => switch (_searchField) {
            'username' => user.userName.toLowerCase().contains(query),
            'email' => user.emailAddress.toLowerCase().contains(query),
            'name' => user.fullName.toLowerCase().contains(query),
            _ => true,
          },
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Available users', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        CpmsSearchBar(
          controller: _searchController,
          hintText: 'Search available users',
          filter: CpmsFilterMenu(
            label: 'Filter staff search',
            options: const {
              'all': 'All fields',
              'username': 'Username',
              'email': 'Email',
              'name': 'Name',
            },
            value: _searchField,
            onChanged: (value) => setState(() => _searchField = value),
          ),
          accentColor: AppTheme.adminPeople,
          onChanged: _filter,
          onClear: () {
            _searchController.clear();
            _filter('');
          },
        ),
        const SizedBox(height: 8),
        if (visibleUsers.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: ListView.separated(
                shrinkWrap: true,
                primary: false,
                itemCount: visibleUsers.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final user = visibleUsers[index];
                  final selected = user.userId == widget.selected?.userId;
                  final imageUrl = ApiConstants.resolveImageUrl(user.avatarUrl);
                  return CheckboxListTile(
                    key: ValueKey(user.userId),
                    value: selected,
                    selected: selected,
                    activeColor: AppTheme.adminPeople,
                    onChanged: widget.enabled
                        ? (checked) =>
                              widget.onSelected(checked == true ? user : null)
                        : null,
                    secondary: CircleAvatar(
                      backgroundColor: AppTheme.adminPeopleTint,
                      foregroundColor: AppTheme.adminPeople,
                      foregroundImage: imageUrl == null
                          ? null
                          : NetworkImage(imageUrl),
                      onForegroundImageError: imageUrl == null
                          ? null
                          : (_, _) {},
                      child: Text(
                        user.userName.characters.take(2).join().toUpperCase(),
                      ),
                    ),
                    title: Text('@${user.userName}'),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.emailAddress.isEmpty
                              ? 'No email address'
                              : user.emailAddress,
                        ),
                        Text(
                          user.phoneNumber?.trim().isNotEmpty == true
                              ? user.phoneNumber!
                              : 'No contact number',
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        if (_loading)
          const SkeletonRows()
        else if (_failed)
          Row(
            children: [
              const Expanded(child: Text('Could not load available users.')),
              TextButton(onPressed: _loadUsers, child: const Text('Retry')),
            ],
          )
        else if (_hasMore)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _loadUsers,
              child: const Text('Load more users'),
            ),
          )
        else if (visibleUsers.isEmpty)
          Text(
            _searchField == 'all'
                ? 'No available registered users found.'
                : 'No available users match the search and filters.',
          ),
      ],
    );
  }
}
