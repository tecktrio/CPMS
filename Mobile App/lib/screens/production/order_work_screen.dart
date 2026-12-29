import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../widgets/cpms_export_button.dart';
import '../../widgets/cpms_filter_menu.dart';
import '../../core/theme/app_theme.dart';
import '../purchase_orders/carton_breakdown_table.dart';

import 'dart:async';

import '../../widgets/cpms_page_route.dart';
import '../../widgets/po_search_controls.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/cpms_form_page.dart';
import '../../widgets/cpms_skeleton.dart';
import '../../widgets/cpms_page_title.dart';
import '../../widgets/order_split_view.dart';
import '../../widgets/success_screen.dart';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../../providers/production_provider.dart';
import '../../providers/purchase_order_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../utils/file_downloader/file_downloader.dart';
import '../dashboard/department_workspace.dart';
import 'order_account_detail_screen.dart';

typedef WorkRecord = Map<String, dynamic>;

List<WorkRecord> workRecords(Object? value) =>
    (value as List? ?? const []).cast<WorkRecord>();

String workText(WorkRecord record, String key) => record[key]?.toString() ?? '';

Widget _cartonTable(WorkRecord item, [String key = 'carton_groups']) =>
    CartonBreakdownTable(groups: PurchaseOrderCartonGroup.fromList(item[key]));

int _count(WorkRecord record, String key) =>
    (record[key] as num?)?.toInt() ?? 0;

int _productionTarget(WorkRecord item) =>
    (item['production_cartons'] as num?)?.toInt() ?? _count(item, 'cartons');

int _productionPacketTarget(WorkRecord item) =>
    (item['production_packets'] as num?)?.toInt() ??
    _count(item, 'total_packets');

String workDate(Object? value) {
  final date = DateTime.tryParse(value?.toString() ?? '');
  return date == null ? '' : DateFormat.yMMMd().format(date.toLocal());
}

String workStatus(Object? value) =>
    value.toString().replaceAll('_', ' ').toLowerCase();

class OrderWorkScreen extends StatefulWidget {
  const OrderWorkScreen({
    super.key,
    required this.workspace,
    this.embedded = false,
  });

  final bool embedded;
  final DepartmentWorkspace workspace;

  @override
  State<OrderWorkScreen> createState() => _OrderWorkScreenState();
}

class _OrderWorkScreenState extends State<OrderWorkScreen> {
  List<WorkRecord>? _orders;
  Object? _ordersError;
  int _ordersRequest = 0;
  Timer? _assignedWorkRefreshTimer;
  bool _pollingAssignedWork = false;
  late final ApiClient _api = context.read<TenantProvider>().apiClient;
  String _query = '';
  String _itemSearchField = 'all';
  String _stageFilter = 'ALL';
  PoSort _sort = PoSort.newest;
  bool get _filteringOrders => _query.isNotEmpty || _stageFilter != 'ALL';
  String? _selectedOrderId;
  bool _didSelectInitialDesktopOrder = false;
  String? _selectedItemId;
  String _itemQuery = '';
  final _itemSearchController = TextEditingController();
  bool get _planning =>
      widget.workspace == DepartmentWorkspace.productionManager;
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _assignedWorkRefreshTimer?.cancel();
    _searchController.dispose();
    _itemSearchController.dispose();
    super.dispose();
  }

  bool _saving = false;
  _AssignmentStage? _assignmentStage;
  _PendingAssignment? _pendingAssignment;
  final _assignmentEditorKey = GlobalKey();
  bool _exportingHistory = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    final fastRefresh =
        widget.workspace == DepartmentWorkspace.packing ||
        widget.workspace == DepartmentWorkspace.quality;
    _assignedWorkRefreshTimer = Timer.periodic(
      Duration(seconds: fastRefresh ? 10 : 30),
      (_) => _pollAssignedWork(),
    );
  }

  Future<void> _pollAssignedWork() async {
    if (!mounted ||
        _saving ||
        _pollingAssignedWork ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _pollingAssignedWork = true;
    try {
      await _refresh();
    } finally {
      _pollingAssignedWork = false;
    }
  }

  Future<void> _refresh() async {
    final request = ++_ordersRequest;
    try {
      await _api.loadPage(
        '/order-work?department=${widget.workspace.orderWorkRole}',
        onData: (data) {
          if (!mounted || request != _ordersRequest) return;
          final orders = workRecords(data);
          setState(() {
            _orders = orders;
            _ordersError = null;
            if (!_planning || _selectedOrderId == null) return;
            final order = orders
                .where((order) => workText(order, 'po_id') == _selectedOrderId)
                .firstOrNull;
            if (order == null) {
              _selectedOrderId = null;
              _selectedItemId = null;
              _assignmentStage = null;
              _pendingAssignment = null;
            } else if (_selectedItemId != null &&
                !workRecords(
                  order['items'],
                ).any((item) => workText(item, 'item_id') == _selectedItemId)) {
              _selectedItemId = null;
              _assignmentStage = null;
              _pendingAssignment = null;
            }
          });
        },
      );
    } catch (error) {
      if (!mounted || request != _ordersRequest) return;
      setState(() {
        _orders = null;
        _ordersError = error;
      });
    }
  }

  void _message(Object message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message.toString())));
  }

  Future<void> _save(
    Future<void> Function() action, {
    String? successTitle,
    String? successMessage,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
      if (mounted) await _refresh();
      if (mounted && successTitle != null && successMessage != null) {
        await openCpmsPage<void>(
          context: context,
          builder: (_) => SuccessScreen(
            title: successTitle,
            message: successMessage,
            returnLabel: 'Back to orders',
          ),
        );
      }
    } catch (error) {
      _message(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _assign(
    WorkRecord order,
    WorkRecord item, {
    required _AssignmentStage stage,
    WorkRecord? existingAssignment,
    bool unassign = false,
  }) {
    if (_pendingAssignment != null || _saving) return;
    final remaining = _remainingPackets(
      item,
      editingAssignmentId: existingAssignment?['assignment_id'] as String?,
    );
    if (!unassign && stage == _AssignmentStage.supervisor && remaining < 1) {
      _message('All production packets on this item are already assigned.');
      return;
    }
    final staff = unassign ? null : _loadStaff(stage);
    setState(() {
      _pendingAssignment = _PendingAssignment(
        stage: stage,
        remaining: remaining,
        staff: staff,
        existing: existingAssignment,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final editor = _assignmentEditorKey.currentContext;
      if (editor != null && editor.mounted) {
        Scrollable.ensureVisible(editor, alignment: .1);
      }
    });
  }

  Stream<List<WorkRecord>> _loadStaff(_AssignmentStage stage) =>
      Stream.multi((controller) async {
        try {
          await _api.loadPage(
            '/order-work/staff',
            onData: (response) {
              final staff = response as WorkRecord;
              if (stage.departmentAssignment &&
                  !staff.containsKey(stage.staffKey)) {
                throw ApiException(
                  'The server does not provide ${stage.label} assignees. '
                  'Update the server and try again.',
                );
              }
              controller.add(workRecords(staff[stage.staffKey]));
            },
          );
        } catch (error, stack) {
          controller.addError(error, stack);
        } finally {
          await controller.close();
        }
      });

  void _closeAssignment() {
    if (!_saving) setState(() => _pendingAssignment = null);
  }

  Widget _assignmentPane(
    WorkRecord order,
    WorkRecord item,
    _PendingAssignment pending,
  ) {
    final stage = pending.stage;
    if (pending.staff == null) {
      return CpmsFormPage(
        inline: true,
        title: Text('Unassign ${stage.label}?'),
        content: Text(
          'Remove ${workText(pending.existing ?? const {}, stage == _AssignmentStage.supervisor ? 'assignee' : 'name')} from ${workText(item, 'item_name')}?',
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _closeAssignment,
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving
                ? null
                : () => _saveAssignment(order, item, pending, null),
            child: Text(
              _saving ? 'Saving changes…' : 'Unassign ${stage.label}',
            ),
          ),
        ],
      );
    }
    return StreamBuilder<List<WorkRecord>>(
      stream: pending.staff,
      builder: (context, snapshot) {
        final title = '${stage.label} assignment';
        final people = snapshot.data;
        if (people == null || people.isEmpty) {
          final waiting =
              !snapshot.hasError &&
              snapshot.connectionState != ConnectionState.done;
          final message = snapshot.hasError
              ? 'Could not load assignees. ${snapshot.error}'
              : 'No eligible ${stage.label} assignees found.';
          return CpmsFormPage(
            inline: true,
            title: Text(title),
            content: waiting ? const SkeletonRows() : Text(message),
            actions: [
              TextButton(
                onPressed: _closeAssignment,
                child: const Text('Cancel'),
              ),
            ],
          );
        }
        final existing = pending.existing;
        return _AssignmentPage(
          stage: stage,
          people: people,
          remaining: pending.remaining,
          currentUserId: switch (stage) {
            _AssignmentStage.quality => workText(item, 'qa_user_id'),
            _AssignmentStage.supervisor => workText(
              existing ?? const {},
              'assignee_id',
            ),
            _ => workText(existing ?? const {}, 'user_id'),
          },
          initialPackets: existing == null
              ? pending.remaining
              : _count(existing, 'assigned_packets'),
          initialDate: DateTime.tryParse(
            ((stage == _AssignmentStage.quality
                        ? item['target_date']
                        : existing?['target_date'])
                    ?.toString() ??
                ''),
          )?.toLocal(),
          editing: existing != null,
          saving: _saving,
          onCancel: _closeAssignment,
          onSave: (assignment) =>
              _saveAssignment(order, item, pending, assignment),
        );
      },
    );
  }

  Future<void> _saveAssignment(
    WorkRecord order,
    WorkRecord item,
    _PendingAssignment pending,
    _AssignmentInput? assignment,
  ) async {
    if (_saving || _pendingAssignment != pending) return;
    final stage = pending.stage;
    final existingAssignment = pending.existing;
    final poId = workText(order, 'po_id');
    final itemId = workText(item, 'item_id');
    setState(() => _saving = true);
    try {
      if (stage == _AssignmentStage.quality && assignment != null) {
        await _api.patch(
          '/order-work/$poId/items/$itemId/quality-assignment',
          body: {
            'user_id': assignment.userId,
            'target_date': assignment.date.toUtc().toIso8601String(),
          },
        );
      } else if (stage == _AssignmentStage.supervisor) {
        final production = context.read<ProductionProvider>();
        final saved = assignment == null
            ? await production.cancelAssignment(
                workText(existingAssignment!, 'assignment_id'),
              )
            : existingAssignment == null
            ? await production.createAssignment(
                poId: poId,
                itemId: itemId,
                supervisorUserId: assignment.userId,
                assignedPackets: assignment.packets,
                targetDate: assignment.date,
              )
            : await production.updateAssignment(
                assignmentId: workText(existingAssignment, 'assignment_id'),
                supervisorUserId: assignment.userId,
                assignedPackets: assignment.packets,
                targetDate: assignment.date,
              );
        if (!saved) {
          throw ApiException(
            production.errorMessage ?? 'Assignment could not be saved.',
          );
        }
      } else if (stage.departmentAssignment) {
        final previous = workText(existingAssignment ?? const {}, 'user_id');
        await _api.patch(
          '/order-work/$poId/items/$itemId/assignments/${stage.staffKey}',
          body: {
            'user_id': assignment?.userId,
            'previous_user_id': previous.isEmpty ? null : previous,
            if (assignment != null)
              'target_date': assignment.date.toUtc().toIso8601String(),
          },
        );
      }
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      setState(() => _pendingAssignment = null);
      final editing = stage == _AssignmentStage.quality
          ? workText(item, 'qa_user_id').isNotEmpty
          : existingAssignment != null;
      final action = assignment == null
          ? 'unassigned'
          : editing
          ? 'reassigned'
          : 'assigned';
      _message('${stage.label} $action');
    } catch (error) {
      _message(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _progress(
    WorkRecord order,
    WorkRecord item,
    WorkRecord assignment,
  ) async {
    final production = context.read<ProductionProvider>();
    final assigned = _count(assignment, 'assigned_packets');
    if (assigned <= 0) return;
    final initialSurplus = _count(assignment, 'surplus_packets');
    var completed = _completedPackets(assignment) + initialSurplus;
    final field = TextEditingController(text: '$completed');
    var done = assignment['production_done'] == true;
    var saving = false;
    String? error;
    String? surplusStoreRoomId;
    Future<List<WorkRecord>>? destinations;
    Future<List<WorkRecord>> loadDestinations() async =>
        workRecords(await _api.get(ApiConstants.productionSurplusDestinations));
    final route = MaterialPageRoute<void>(
      builder: (_) => StatefulBuilder(
        builder: (pageContext, update) {
          void changeCompleted(int value) {
            update(() {
              completed = value.clamp(0, 9007199254740991);
              if (completed > assigned) {
                destinations ??= loadDestinations();
              } else {
                surplusStoreRoomId = null;
              }
              if (field.text != '$completed') field.text = '$completed';
            });
          }

          final surplus = (completed - assigned).clamp(0, completed);
          if (surplus > 0 && !done) destinations ??= loadDestinations();

          Future<void> save({required bool markDone}) async {
            update(() {
              saving = true;
              error = null;
            });
            final saved = await production.updateProgress(
              assignmentId: workText(assignment, 'assignment_id'),
              remainingPackets: (assigned - completed).clamp(0, assigned),
              markDone: markDone,
              surplusPackets: surplus > 0 || initialSurplus > 0
                  ? surplus
                  : null,
              surplusStoreRoomId: markDone && surplus > 0
                  ? surplusStoreRoomId
                  : null,
              expectedAssignedPackets: surplus > 0 || initialSurplus > 0
                  ? assigned
                  : null,
            );
            if (saved && mounted) await _refresh();
            if (!pageContext.mounted) return;
            update(() {
              saving = false;
              if (saved) {
                done = markDone;
              } else {
                error =
                    production.errorMessage ?? 'Progress could not be saved.';
              }
            });
            if (saved && !markDone) Navigator.pop(pageContext);
          }

          final theme = Theme.of(pageContext);
          final accent = DepartmentWorkspace.supervisor.color;
          return PopScope(
            canPop: !saving,
            child: CpmsFormPage(
              title: const Text('Update production'),
              icon: Icons.assignment_outlined,
              content: Card.outlined(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        workText(order, 'po_number'),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        workText(item, 'item_name'),
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 20),
                      _SupervisorPacketProgress(
                        assigned: assigned,
                        completed: completed,
                        done: done,
                      ),
                      const SizedBox(height: 20),
                      const Divider(height: 1),
                      const SizedBox(height: 20),
                      Text(
                        'Completed packets',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          IconButton.outlined(
                            tooltip: 'Decrease completed packets',
                            onPressed: saving || done || completed == 0
                                ? null
                                : () => changeCompleted(completed - 1),
                            icon: const Icon(Icons.remove),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 96,
                            child: TextField(
                              controller: field,
                              enabled: !saving && !done,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                border: AppTheme.inputBorder,
                                isDense: true,
                              ),
                              textAlign: TextAlign.center,
                              onChanged: (value) {
                                if (value.isEmpty) {
                                  update(() {});
                                } else {
                                  final quantity = int.tryParse(value);
                                  if (quantity != null)
                                    changeCompleted(quantity);
                                  else
                                    update(() {});
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.outlined(
                            tooltip: 'Increase completed packets',
                            onPressed: saving || done
                                ? null
                                : () => changeCompleted(completed + 1),
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                      if (surplus > 0 && !done) ...[
                        const SizedBox(height: 16),
                        FutureBuilder<List<WorkRecord>>(
                          future: destinations,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState !=
                                ConnectionState.done) {
                              return const SkeletonRows();
                            }
                            if (snapshot.hasError) {
                              return TextButton(
                                onPressed: () => update(() {
                                  destinations = loadDestinations();
                                }),
                                child: const Text('Retry loading cold rooms'),
                              );
                            }
                            final rooms = snapshot.data ?? const [];
                            if (rooms.isEmpty) {
                              return const Text(
                                'No active cold rooms are available for the extra packets.',
                              );
                            }
                            return DropdownButtonFormField<String>(
                              initialValue: surplusStoreRoomId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Cold room for extra packets',
                              ),
                              items: [
                                for (final room in rooms)
                                  DropdownMenuItem(
                                    value: workText(room, 'store_room_id'),
                                    child: Text(
                                      workText(room, 'room_name'),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: saving
                                  ? null
                                  : (value) => update(() {
                                      surplusStoreRoomId = value;
                                    }),
                            );
                          },
                        ),
                      ],
                      if (saving) ...[
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(),
                      ],
                      if (error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(pageContext),
                  child: Text(done ? 'Close' : 'Cancel'),
                ),
                if (!done)
                  OutlinedButton(
                    onPressed: saving || int.tryParse(field.text) == null
                        ? null
                        : () => save(markDone: false),
                    child: const Text('Save progress'),
                  ),
                FilledButton(
                  onPressed:
                      saving ||
                          done ||
                          int.tryParse(field.text) == null ||
                          completed < assigned ||
                          (surplus > 0 && surplusStoreRoomId == null)
                      ? null
                      : () => save(markDone: true),
                  child: const Text('Mark production done'),
                ),
              ],
            ),
          );
        },
      ),
    );
    await Navigator.of(context, rootNavigator: true).push(route);
    await route.completed;
    field.dispose();
  }

  Future<void> _check(
    WorkRecord order,
    WorkRecord item,
    String checkedNote,
  ) async {
    await _save(
      () async {
        final poId = workText(order, 'po_id');
        final itemId = workText(item, 'item_id');
        await _api.patch(
          '/order-work/$poId/items/$itemId/quality-check',
          body: {'note': checkedNote},
        );
      },
      successTitle: 'QC marked done',
      successMessage:
          '${workText(item, 'item_name')} · ${workText(order, 'po_number')}',
    );
  }

  Future<void> _pack(
    WorkRecord order,
    WorkRecord item,
    int quantity,
    List<int>? packetCounts,
  ) async {
    final markPacked =
        quantity == _count(item, 'cartons') && item['checked_at'] != null;
    await _save(
      () async {
        final poId = workText(order, 'po_id');
        final itemId = workText(item, 'item_id');
        await _api.patch(
          '${ApiConstants.purchaseOrders}/$poId/items/$itemId/packing',
          body: {
            'packed_cartons': quantity,
            'mark_packed': markPacked,
            if (packetCounts != null) 'packed_packets_by_carton': packetCounts,
          },
        );
      },
      successTitle: markPacked ? 'Item marked as packed' : null,
      successMessage: markPacked
          ? '${workText(item, 'item_name')} · ${workText(order, 'po_number')}\n$quantity cartons packed'
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final matching =
        (_orders ?? const <WorkRecord>[]).where((order) {
          final matchesSearch =
              '${order['po_number']} ${order['customer_name']}'
                  .toLowerCase()
                  .contains(_query);
          return matchesSearch &&
              (_stageFilter == 'ALL' ||
                  workText(order, 'status').toUpperCase() == _stageFilter);
        }).toList()..sort(
          (a, b) => _sort.compare(
            DateTime.tryParse(workText(a, 'po_date')),
            workText(a, 'po_number'),
            DateTime.tryParse(workText(b, 'po_date')),
            workText(b, 'po_number'),
          ),
        );
    final accent = widget.workspace.color;
    final searchField = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.pageHorizontalPadding,
        10,
        AppTheme.pageHorizontalPadding,
        12,
      ),
      child: PoSearchControls(
        search: TextField(
          controller: _searchController,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink,
          ),
          decoration: InputDecoration(
            filled: false,
            fillColor: Colors.transparent,
            hintText:
                (_planning &&
                        MediaQuery.sizeOf(context).width >=
                            OrderSplitView.minimumWidth) ||
                    MediaQuery.sizeOf(context).width < 500
                ? 'Search POs'
                : 'Search by PO number or customer',
            hintStyle: const TextStyle(color: AppTheme.secondaryInk),
            prefixIcon: const Icon(Icons.search, color: AppTheme.ink),
            border: AppTheme.inputBorder,
            enabledBorder: AppTheme.inputBorder,
            focusedBorder: AppTheme.focusedInputBorder,
          ),
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
        stage: _stageFilter,
        sort: _sort,
        onStageChanged: (value) => setState(() => _stageFilter = value),
        onSortChanged: (value) => setState(() => _sort = value),
      ),
    );
    final selectedOrder = _orders
        ?.where((order) => workText(order, 'po_id') == _selectedOrderId)
        .firstOrNull;
    final hasSelectedOrder = selectedOrder != null;
    final planningTitle =
        _assignmentStage?.pageTitle ??
        (selectedOrder == null
            ? widget.workspace.title
            : 'Purchase order ${workText(selectedOrder, 'po_number')}');
    final handlesOrderBack =
        hasSelectedOrder &&
        (_planning ||
            (widget.embedded &&
                MediaQuery.sizeOf(context).width <
                    OrderSplitView.minimumWidth));
    return PopScope(
      canPop: !handlesOrderBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && handlesOrderBack) _backToPlanningOverview();
      },
      child: Scaffold(
        backgroundColor: _planning
            ? Theme.of(context).colorScheme.surface
            : null,
        appBar: AppBar(
          primary: !widget.embedded,
          backgroundColor: CpmsWebNavActions.usesTopNav(context)
              ? const Color(0xFF111317)
              : _planning
              ? Theme.of(context).colorScheme.surface
              : null,
          bottom: _planning
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(1),
                  child: Divider(height: 1, color: Color(0xFF343A44)),
                )
              : null,
          automaticallyImplyLeading: !widget.embedded,
          leading: handlesOrderBack
              ? BackButton(onPressed: _backToPlanningOverview)
              : null,
          centerTitle: false,
          title: CpmsPageTitle(
            _planning ? planningTitle : widget.workspace.title,
            icon: widget.workspace.icon,
            accent: accent,
          ),
          actions: [
            CpmsExportButton(
              title: '${widget.workspace.label} Orders',
              headers: const ['PO number', 'Customer', 'Order date', 'Stage'],
              rows: [
                for (final order in matching)
                  [
                    for (final field in [
                      'po_number',
                      'customer_name',
                      'po_date',
                      'status',
                    ])
                      workText(order, field),
                  ],
              ],
            ),
            const CpmsWebNavActions(),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final split =
                (widget.embedded || _planning) &&
                constraints.maxWidth >= OrderSplitView.minimumWidth;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: split ? double.infinity : AppTheme.pageMaxWidth,
                ),
                child: Column(
                  children: [
                    if (_saving) LinearProgressIndicator(color: accent),
                    if (!split &&
                        !((_planning || widget.embedded) && hasSelectedOrder))
                      searchField,
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          if (_ordersError != null) {
                            return Center(
                              child: TextButton.icon(
                                onPressed: _refresh,
                                icon: const Icon(Icons.refresh),
                                label: Text(
                                  'Retry loading orders · $_ordersError',
                                ),
                              ),
                            );
                          }
                          final orders = _orders;
                          if (orders == null) {
                            return const SkeletonRows();
                          }
                          if (split) {
                            if (_planning &&
                                !_didSelectInitialDesktopOrder &&
                                matching.isNotEmpty) {
                              _didSelectInitialDesktopOrder = true;
                              if (_selectedOrderId == null) {
                                final firstOrder = matching.first;
                                WidgetsBinding.instance.addPostFrameCallback((_) {
                                  if (mounted && _selectedOrderId == null) {
                                    _selectOrder(firstOrder);
                                  }
                                });
                              }
                            }
                            return _splitOrders(matching, searchField);
                          }
                          if ((_planning || widget.embedded) &&
                              selectedOrder != null) {
                            return _planning
                                ? _planningPane(selectedOrder)
                                : _orderDetail(selectedOrder);
                          }
                          return RefreshIndicator(
                            onRefresh: _refresh,
                            child: ListView.builder(
                              key: _planning
                                  ? const PageStorageKey('planning-orders')
                                  : null,
                              padding: const EdgeInsets.fromLTRB(
                                AppTheme.pageHorizontalPadding,
                                0,
                                AppTheme.pageHorizontalPadding,
                                20,
                              ),
                              physics: const AlwaysScrollableScrollPhysics(),
                              itemCount: matching.length + 1,
                              itemBuilder: (context, index) {
                                if (index > 0) {
                                  return _orderCard(matching[index - 1]);
                                }
                                if (matching.isEmpty) {
                                  return Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                        children: [
                                          Icon(
                                            widget.workspace.icon,
                                            color: accent,
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            !_filteringOrders
                                                ? 'No orders in this workspace yet.'
                                                : 'No orders match your filters.',
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }
                                if (_planning) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    child: Row(
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'Purchase orders',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.8,
                                              color: AppTheme.ink,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${matching.length}',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            color: AppTheme.secondaryInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                return Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    4,
                                    12,
                                    6,
                                  ),
                                  child: Text(
                                    '${matching.length} ${matching.length == 1 ? 'order' : 'orders'}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge,
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _splitOrders(List<WorkRecord> orders, Widget searchField) {
    final selected = (_orders ?? orders)
        .where((order) => workText(order, 'po_id') == _selectedOrderId)
        .firstOrNull;
    final sidebar = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Purchase orders',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink,
                  ),
                ),
              ),
              Text(
                '${orders.length}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.secondaryInk,
                ),
              ),
            ],
          ),
        ),
        searchField,
        const Divider(height: 1),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.builder(
              key: const PageStorageKey('production-order-sidebar'),
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: orders.isEmpty ? 1 : orders.length,
              itemBuilder: (context, index) {
                if (orders.isEmpty)
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      !_filteringOrders
                          ? 'No orders in this workspace yet.'
                          : 'No orders match your filters.',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.secondaryInk,
                      ),
                    ),
                  );
                final order = orders[index];
                final active = workText(order, 'po_id') == _selectedOrderId;
                final summary = [
                  workText(order, 'customer_name'),
                  workStatus(order['status']),
                ].where((part) => part.isNotEmpty).join(' · ');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: ListTile(
                    selected: active,
                    selectedTileColor: AppTheme.brandGreenBg,
                    selectedColor: AppTheme.brandGreen,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppTheme.componentCorners,
                      side: BorderSide(
                        color: active
                            ? AppTheme.brandGreenBorder
                            : Colors.transparent,
                      ),
                    ),
                    horizontalTitleGap: 8,
                    minLeadingWidth: 22,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    leading: Icon(
                      Icons.receipt_long_outlined,
                      size: 21,
                      color: active
                          ? AppTheme.brandGreen
                          : AppTheme.secondaryInk,
                    ),
                    title: Text(
                      workText(order, 'po_number'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.ink,
                      ),
                    ),
                    isThreeLine: true,
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.secondaryInk,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          workDate(order['po_date']).isEmpty
                              ? 'Order date unavailable'
                              : 'Order date: ${workDate(order['po_date'])}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.secondaryInk,
                          ),
                        ),
                      ],
                    ),
                    onTap: _saving || _pendingAssignment != null
                        ? null
                        : () => _selectOrder(order),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
    final detail = selected == null
        ? null
        : (_planning ? _planningPane(selected) : _orderDetail(selected));
    return OrderSplitView(
      orders: sidebar,
      detail: detail,
      emptyMessage: 'Select a purchase order to view its details.',
    );
  }

  void _selectOrder(WorkRecord order) {
    final id = workText(order, 'po_id');
    setState(() {
      _selectedOrderId = id;
      _selectedItemId = null;
      _assignmentStage = null;
      _pendingAssignment = null;
      _itemQuery = '';
      _itemSearchController.clear();
    });
  }

  void _backToPlanningOverview() {
    if (_saving) return;
    setState(() {
      if (_pendingAssignment != null) {
        _pendingAssignment = null;
      } else if (_assignmentStage != null) {
        _assignmentStage = null;
      } else if (_selectedItemId != null) {
        _selectedItemId = null;
      } else {
        _selectedOrderId = null;
      }
    });
  }

  Widget _planningOrderCard(WorkRecord order, String number) {
    final count = workRecords(order['items']).length;
    final summary = [
      workText(order, 'customer_name'),
      workDate(order['po_date']),
      '$count ${count == 1 ? 'item' : 'items'}',
    ].where((part) => part.isNotEmpty).join(' · ');
    final status = workStatus(order['status'] ?? '');
    final active = status == 'in production';
    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: active ? const Color(0xffdcf5e7) : const Color(0xFF343A44),
        borderRadius: AppTheme.componentCorners,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          status.isEmpty
              ? 'No status'
              : status[0].toUpperCase() + status.substring(1),
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 12,
            color: active ? const Color(0xff075e38) : AppTheme.ink,
          ),
        ),
      ),
    );
    return Card(
      color: Color(0xFF20242B),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: const Border(bottom: BorderSide(color: Color(0xFF343A44))),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxWidth < 560 ||
              MediaQuery.textScalerOf(context).scale(14) > 20;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            leading: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.softSurface,
                borderRadius: AppTheme.componentCorners,
              ),
              child: const Icon(Icons.inventory_2_rounded, color: AppTheme.ink),
            ),
            title: Tooltip(
              message: 'PO number: $number',
              child: Text(
                number,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink,
                ),
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  summary,
                  style: const TextStyle(color: AppTheme.secondaryInk),
                ),
                if (compact) ...[const SizedBox(height: 8), badge],
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!compact) ...[badge, const SizedBox(width: 18)],
                const Icon(Icons.arrow_forward, color: AppTheme.ink, size: 21),
              ],
            ),
            onTap: _saving ? null : () => _selectOrder(order),
          );
        },
      ),
    );
  }

  Widget _planningPane(WorkRecord order) {
    final items = workRecords(order['items']);
    final item = items
        .where((item) => workText(item, 'item_id') == _selectedItemId)
        .firstOrNull;
    final stage = _assignmentStage;
    final detail = item == null
        ? _planningOverview(order, items)
        : stage == null
        ? _planningItemOverview(order, item)
        : _planningAssignmentPage(order, item, stage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Purchase order ${workText(order, 'po_number')}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _orderSummary(order),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.secondaryInk,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: detail),
      ],
    );
  }

  int _productionPacketsCompleted(WorkRecord item) {
    final completed = workRecords(item['assignments'])
        .where((assignment) => assignment['status'] != 'CANCELLED')
        .fold<int>(0, (sum, assignment) => sum + _completedPackets(assignment));
    return completed.clamp(0, _productionPacketTarget(item));
  }

  Widget _planningOverview(WorkRecord order, List<WorkRecord> items) {
    final cartons = items.fold(0, (sum, item) => sum + _count(item, 'cartons'));
    final awaitingQa = items
        .where((item) => item['checked_at'] == null)
        .toList();
    final checked = items.length - awaitingQa.length;
    final waitingLabel = awaitingQa.length == 1
        ? '${workText(awaitingQa.single, 'item_name')} waiting'
        : '${awaitingQa.length} waiting';
    final metrics = [
      _PlanningProgress(
        'PRODUCTION',
        items.fold(0, (sum, item) => sum + _productionPacketsCompleted(item)),
        items.fold(0, (sum, item) => sum + _productionPacketTarget(item)),
        unit: 'pkts',
      ),
      _PlanningProgress('QC INSPECTION', checked, items.length),
      _PlanningProgress(
        'PACKING',
        items.fold(0, (sum, item) => sum + _count(item, 'packed_packets')),
        items.fold(0, (sum, item) => sum + _count(item, 'total_packets')),
        unit: 'pkts',
      ),
      _PlanningProgress(
        'EXPORT',
        items.fold(0, (sum, item) => sum + _count(item, 'shipped_cartons')),
        cartons,
      ),
    ];
    final matching = items
        .where(
          (item) => [
            if (_itemSearchField == 'all' || _itemSearchField == 'item')
              workText(item, 'item_name'),
            if (_itemSearchField == 'all' || _itemSearchField == 'qc')
              workText(item, 'qa_assignee'),
            if (_itemSearchField == 'all' || _itemSearchField == 'supervisor')
              ...workRecords(item['assignments'])
                  .map((assignment) => workText(assignment, 'assignee')),
          ].any((value) => value.toLowerCase().contains(_itemQuery)),
        )
        .toList();
    return ListView(
      key: PageStorageKey(('planning', workText(order, 'po_id'))),
      padding: const EdgeInsets.all(16),
      children: [
        PurchaseOrderQuantitySummary(
          cartons: cartons,
          packets: items.fold<int>(0, (sum, item) => sum + _count(item, 'total_packets')),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 800
                ? 4
                : constraints.maxWidth >= 280
                ? 2
                : 1;
            final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final metric in metrics)
                  SizedBox(
                    width: width,
                    child: _planningProgressCard(
                      metric,
                      qcWaiting: metric == metrics[1] ? waitingLabel : null,
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        Text(
          'Order items (${matching.length})',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.6,
            color: AppTheme.ink,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _itemSearchController,
                decoration: InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  prefixIcon: const Icon(Icons.search, color: AppTheme.ink),
                  hintText: MediaQuery.sizeOf(context).width < 500
                      ? 'Search items'
                      : 'Search items, QC, or supervisor',
                  hintStyle: const TextStyle(color: AppTheme.secondaryInk),
                  border: AppTheme.inputBorder,
                  focusedBorder: AppTheme.focusedInputBorder,
                ),
                onChanged: (value) =>
                    setState(() => _itemQuery = value.trim().toLowerCase()),
              ),
            ),
            CpmsFilterMenu(
              label: 'Filter production item search',
              options: const {
                'all': 'All fields',
                'item': 'Item',
                'qc': 'QC assignee',
                'supervisor': 'Supervisor',
              },
              value: _itemSearchField,
              onChanged: (value) => setState(() => _itemSearchField = value),
            ),
            CpmsExportButton(
              title: '${workText(order, 'po_number')} Production Items',
              headers: const [
                'Item',
                'Order packets',
                'QC assignee',
                'Supervisors',
              ],
              rows: [
                for (final item in matching)
                  [
                    workText(item, 'item_name'),
                    workText(item, 'total_packets'),
                    workText(item, 'qa_assignee'),
                    workRecords(item['assignments'])
                        .map((assignment) => workText(assignment, 'assignee'))
                        .join(', '),
                  ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        for (final item in matching) ...[
          Material(
            color: const Color(0xFF20242B),
            shape: RoundedRectangleBorder(
              borderRadius: AppTheme.componentCorners,
              side: const BorderSide(color: AppTheme.workspaceBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () =>
                  setState(() => _selectedItemId = workText(item, 'item_id')),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            workText(item, 'item_name'),
                            style: const TextStyle(
                              fontSize: 15,
                              color: AppTheme.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.arrow_forward,
                          size: 19,
                          color: AppTheme.ink,
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${_count(item, 'cartons')} cartons · ${_count(item, 'total_packets')} ordered packets',
                      style: const TextStyle(color: AppTheme.secondaryInk),
                    ),
                    if (item['carton_groups'] != null) ...[
                      const SizedBox(height: 10),
                      CartonBreakdownCards(groups: PurchaseOrderCartonGroup.fromList(item['carton_groups'])),
                    ],
                    const SizedBox(height: 10),
                    _planningPipeline(item),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (matching.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              items.isEmpty
                  ? 'No items on this order.'
                  : 'No items match your search.',
            ),
          ),
      ],
    );
  }

  Widget _planningProgressCard(_PlanningProgress metric, {String? qcWaiting}) {
    final status = metric.complete
        ? 'Completed'
        : metric.value <= 0
        ? 'Pending'
        : qcWaiting ?? 'In progress';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.softSurface,
        borderRadius: AppTheme.componentCorners,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            metric.title,
            style: const TextStyle(
              color: AppTheme.ink,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${metric.percent}%',
            style: TextStyle(
              color: metric.complete ? metric.color : AppTheme.ink,
              fontWeight: FontWeight.w600,
              fontSize: 22,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: metric.fraction,
            minHeight: 5,
            borderRadius: AppTheme.componentCorners,
            backgroundColor: const Color(0xFF3D444E),
            color: metric.color,
          ),
          const SizedBox(height: 10),
          Text(
            qcWaiting != null
                ? '${metric.value} of ${metric.total} checked'
                : '${metric.value} / ${metric.total} ${metric.unit}',
            style: const TextStyle(fontSize: 12, color: AppTheme.secondaryInk),
          ),
          const SizedBox(height: 3),
          Tooltip(
            message: status,
            child: Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: metric.color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _planningPipeline(WorkRecord item) {
    final total = _count(item, 'cartons');
    final target = _productionPacketTarget(item);
    final orderedPackets = _count(item, 'total_packets');
    final suppliedFromStock = orderedPackets > 0 && target == 0;
    final stages = [
      _PlanningProgress(
        suppliedFromStock ? 'FROM STOCK' : 'PRODUCTION',
        suppliedFromStock ? orderedPackets : _productionPacketsCompleted(item),
        suppliedFromStock ? orderedPackets : target,
      ),
      _PlanningProgress('QC', item['checked_at'] != null ? 1 : 0, 1),
      _PlanningProgress(
        'PACKING',
        _count(item, 'packed_packets'),
        orderedPackets,
      ),
      _PlanningProgress('EXPORT', _count(item, 'shipped_cartons'), total),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final stage in stages)
          Semantics(
            label:
                '${stage.title}, ${stage.complete
                    ? "completed"
                    : stage.value > 0
                    ? "${stage.percent} percent"
                    : "pending"}',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: stage.complete
                    ? const Color(0xffdcf5e7)
                    : AppTheme.softSurface,
                borderRadius: AppTheme.componentCorners,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    stage.complete
                        ? Icons.check_circle
                        : stage.value > 0
                        ? Icons.timelapse
                        : Icons.circle_outlined,
                    color: stage.color,
                    size: 15,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      stage.title,
                      style: TextStyle(
                        color: stage.color,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (!stage.complete && stage.value > 0) ...[
                    const SizedBox(width: 5),
                    Text(
                      '${stage.percent}%',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _planningBadge(String label, Color color, {bool dot = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .05),
        border: Border.all(color: color.withValues(alpha: dot ? .85 : .36)),
        borderRadius: AppTheme.componentCorners,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Icon(Icons.circle, size: 8, color: color),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _planningPanel(Widget child) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border.all(color: const Color(0xFF343A44)),
      borderRadius: AppTheme.componentCorners,
    ),
    child: child,
  );

  Widget _planningSection({
    required String title,
    required Color indicator,
    required String status,
    Widget? action,
    required Widget child,
  }) => _planningPanel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(Icons.circle, size: 9, color: indicator),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  _planningBadge(status, indicator),
                ],
              ),
              ?action,
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFF343A44)),
        child,
      ],
    ),
  );

  Widget _planningItemHeader(WorkRecord item, {required bool overview}) {
    final total = _count(item, 'cartons');
    final stage = switch ((
      _count(item, 'shipped_cartons') >= total && total > 0,
      _count(item, 'packed_cartons') >= total && total > 0,
      item['checked_at'] != null,
    )) {
      (true, _, _) => 'Shipped',
      (_, true, _) => 'Export',
      (_, _, true) => 'Packing',
      _ => 'Production',
    };
    return _planningPanel(
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  workText(item, 'item_name'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                _planningBadge(stage, const Color(0xff065841)),
              ],
            ),
            const SizedBox(height: 6),
            Text("${_count(item, 'total_packets')} ordered packets"),
            if (item['carton_groups'] != null) ...[
              const SizedBox(height: 8),
              CartonBreakdownCards(groups: PurchaseOrderCartonGroup.fromList(item['carton_groups'])),
            ],
            if (overview) ...[
              const SizedBox(height: 14),
              const Divider(color: AppTheme.workspaceBorder),
              const SizedBox(height: 12),
              _planningPipeline(item),
            ],
          ],
        ),
      ),
    );
  }

  Widget _planningItemOverview(WorkRecord order, WorkRecord item) => ListView(
    key: PageStorageKey((
      'planning-item',
      workText(order, 'po_id'),
      workText(item, 'item_id'),
    )),
    padding: const EdgeInsets.all(16),
    children: [
      _planningItemHeader(item, overview: true),
      const SizedBox(height: 18),
      Stack(
        children: [
          const Positioned(
            left: 13,
            top: 14,
            bottom: 14,
            child: SizedBox(
              width: 1,
              child: ColoredBox(color: Color(0xFF343A44)),
            ),
          ),
          Column(
            children: [
              for (final (index, stage) in _AssignmentStage.values.indexed)
                _assignmentOverviewStep(item, stage, index + 1),
            ],
          ),
        ],
      ),
    ],
  );

  Widget _assignmentOverviewStep(
    WorkRecord item,
    _AssignmentStage stage,
    int step,
  ) {
    final assigned = switch (stage) {
      _AssignmentStage.quality =>
        workText(item, 'qa_user_id').isNotEmpty ||
            workText(item, 'qa_assignee').isNotEmpty ||
            item['checked_at'] != null,
      _AssignmentStage.supervisor =>
        _productionPacketTarget(item) == 0 ||
            _remainingPackets(item) < _productionPacketTarget(item),
      _ => item['${stage.staffKey}_assignment'] != null,
    };
    const accent = AppTheme.ink;
    const muted = AppTheme.secondaryInk;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          stage.cardTitle,
          style: const TextStyle(
            color: AppTheme.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: assigned ? 'Assigned' : 'Unassigned',
                style: TextStyle(
                  color: assigned
                      ? stage == _AssignmentStage.quality
                            ? const Color(0xffad580e)
                            : accent
                      : muted,
                  fontWeight: assigned ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
              TextSpan(text: ' · ${stage.description}'),
            ],
          ),
          style: const TextStyle(color: muted, fontSize: 12),
        ),
      ],
    );
    final configure = Tooltip(
      message: 'Configure ${stage.cardTitle}',
      child: OutlinedButton(
        onPressed: () => setState(() => _assignmentStage = stage),
        style: OutlinedButton.styleFrom(
          backgroundColor: AppTheme.primaryActionGreen,
          foregroundColor: Colors.white,
          side: const BorderSide(color: AppTheme.workspaceBorder),
          shape: AppTheme.componentShape,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Configure'),
            SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 16),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: AppTheme.brandGreenBg,
            foregroundColor: AppTheme.brandGreen,
            child: Text(
              '$step',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 22),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 420) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [details, const SizedBox(height: 6), configure],
                  );
                }
                return Padding(
                  padding: const EdgeInsets.only(right: 22),
                  child: Row(
                    children: [
                      Expanded(child: details),
                      const SizedBox(width: 16),
                      configure,
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _planningAssignmentPage(
    WorkRecord order,
    WorkRecord item,
    _AssignmentStage stage,
  ) {
    final pending = _pendingAssignment;
    final editable = !_saving && pending == null && order['editable'] == true;
    final total = _productionPacketTarget(item);
    final remaining = _remainingPackets(item);
    return SingleChildScrollView(
      key: ValueKey((
        'planning-assignment',
        workText(order, 'po_id'),
        workText(item, 'item_id'),
        stage,
      )),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _planningItemHeader(item, overview: false),
          if (_count(item, 'stock_packets') > 0)
            Text(
              "${_count(item, 'stock_packets')} packets from stock · "
              "${_count(item, 'production_packets')} packets to produce",
            ),
          const SizedBox(height: 20),
          switch (stage) {
            _AssignmentStage.quality => _planningSection(
              title: 'QC Inspection Assignment',
              indicator: const Color(0xffa75b00),
              status: item['checked_at'] != null
                  ? 'QC Checked'
                  : 'Pending QC Check',
              child: _qualityAssignment(
                order,
                item,
                workDate(item['target_date']),
                editable,
              ),
            ),
            _AssignmentStage.supervisor => _planningPanel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ColoredBox(
                    color: AppTheme.softSurface,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 16,
                        runSpacing: 8,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${total - remaining}/$total',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Text(
                                'ASSIGNED PACKETS',
                                style: TextStyle(color: AppTheme.secondaryInk),
                              ),
                            ],
                          ),
                          if (editable && remaining > 0)
                            OutlinedButton(
                              onPressed: () =>
                                  _assign(order, item, stage: stage),
                              child: const Text('+ Split Quantity / Add Line'),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFF343A44)),
                  _supervisorAssignments(
                    order,
                    item,
                    workRecords(item['assignments']),
                    editable,
                  ),
                ],
              ),
            ),
            _ => _departmentAssignmentSection(order, item, stage, editable),
          },
          if (pending != null) ...[
            const SizedBox(height: 16),
            KeyedSubtree(
              key: _assignmentEditorKey,
              child: _planningPanel(_assignmentPane(order, item, pending)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _departmentAssignmentSection(
    WorkRecord order,
    WorkRecord item,
    _AssignmentStage stage,
    bool editable,
  ) {
    final packing = stage == _AssignmentStage.packing;
    final assignment = item['${stage.staffKey}_assignment'] as WorkRecord?;
    final total = _count(item, 'cartons');
    final count = _count(item, packing ? 'packed_cartons' : 'shipped_cartons');
    final label = packing ? 'Packed' : 'Shipped';
    return _planningSection(
      title: packing
          ? 'Packing Carton Assignments'
          : 'Exporter Carton Assignments',
      indicator: const Color(0xff065841),
      status: '$count of $total cartons ${label.toLowerCase()}',
      action: editable
          ? OutlinedButton(
              onPressed: () => _assign(
                order,
                item,
                stage: stage,
                existingAssignment: assignment,
              ),
              child: Text(
                assignment == null
                    ? 'Assign ${stage.label}'
                    : 'Reassign ${stage.label}',
              ),
            )
          : null,
      child: ListTile(
        title: Text(
          assignment == null ? 'Unassigned' : workText(assignment, 'name'),
        ),
        subtitle: assignment == null
            ? null
            : Text(
                'Assigned ${workDate(assignment['assigned_at'])} · $total ordered cartons'
                '${assignment['target_date'] == null ? '' : ' · Due ${workDate(assignment['target_date'])}'}',
              ),
        trailing: editable && assignment != null
            ? OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppTheme.dangerButtonBackground,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _assign(
                  order,
                  item,
                  stage: stage,
                  existingAssignment: assignment,
                  unassign: true,
                ),
                child: Text('Unassign ${stage.label}'),
              )
            : null,
      ),
    );
  }

  String _orderSummary(WorkRecord order) => [
    workText(order, 'customer_name'),
    workDate(order['po_date']),
    workStatus(order['status']),
  ].where((part) => part.isNotEmpty).join(' · ');

  Widget _orderDetail(WorkRecord order) {
    if (_planning) return _planningPane(order);
    final id = workText(order, 'po_id');
    if (widget.workspace == DepartmentWorkspace.accounts) {
      return OrderAccountDetailScreen(
        key: ValueKey(id),
        poId: id,
        embedded: true,
      );
    }

    return ListView(
      key: ValueKey(id),
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          workText(order, 'po_number'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Text(_orderSummary(order)),
        const SizedBox(height: 16),
        if (widget.workspace == DepartmentWorkspace.export)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _exportReadiness(order),
              ),
            ),
          )
        else
          ..._orderLines(order),
      ],
    );
  }

  Widget _orderCard(WorkRecord order) {
    final number = workText(order, 'po_number');
    final summary = _orderSummary(order);

    if (widget.embedded && !_planning) {
      return Card(
        child: ListTile(
          title: Text(number),
          subtitle: Text(summary),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _selectOrder(order),
        ),
      );
    }

    if (widget.workspace == DepartmentWorkspace.accounts) {
      return Card(
        child: ListTile(
          title: Text(number),
          subtitle: Text(summary),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  OrderAccountDetailScreen(poId: workText(order, 'po_id')),
            ),
          ),
        ),
      );
    }

    if (widget.workspace == DepartmentWorkspace.export) {
      return Card(
        child: ListTile(
          title: Text(number),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(summary), ..._exportReadiness(order)],
          ),
        ),
      );
    }

    if (_planning) return _planningOrderCard(order, number);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey(workText(order, 'po_id')),
        title: Text(number),
        subtitle: Text(summary),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: _orderLines(order),
      ),
    );
  }

  Future<void> _ship(WorkRecord order, WorkRecord item) async {
    final cartons = _count(item, 'cartons');
    final name = workText(item, 'item_name');
    final confirmed = await openCpmsPage<bool>(
      context: context,
      builder: (context) => CpmsFormPage(
        icon: Icons.local_shipping_outlined,
        title: const Text('Mark item shipped'),
        content: Text(
          '$name · ${workText(order, 'po_number')}\nRecord all $cartons cartons as shipped?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mark shipped'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final poId = workText(order, 'po_id');
    final itemId = workText(item, 'item_id');
    await _save(
      () async {
        await _api.patch(
          '${ApiConstants.purchaseOrders}/$poId/items/$itemId/shipping',
          body: {'shipped_cartons': cartons, 'item_status': 'SHIPPED'},
        );
      },
      successTitle: 'Item marked as shipped',
      successMessage:
          '$name · ${workText(order, 'po_number')}\n$cartons cartons shipped',
    );
  }

  List<Widget> _exportReadiness(WorkRecord order) {
    final total = _count(order, 'total_cartons');
    final packed = _count(order, 'packed_cartons');
    final fraction = total == 0 ? 0.0 : (packed / total).clamp(0.0, 1.0);
    final shippingDate = workDate(order['expected_shipping_date']);
    return [
      if (shippingDate.isNotEmpty) Text('Expected shipping $shippingDate'),
      const SizedBox(height: 8),
      LinearProgressIndicator(value: fraction, color: widget.workspace.color),
      Text(
        '${(fraction * 100).round()}% ready · $packed of $total cartons packed',
      ),
      for (final item in workRecords(order['carton_breakdown'])) ...[
        const SizedBox(height: 8),
        Text(workText(item, 'item_name')),
        _cartonTable(item),
      ],
      for (final item in workRecords(order['assigned_items']))
        _exportItem(order, item),
    ];
  }

  Widget _exportItem(WorkRecord order, WorkRecord item) {
    final cartons = _count(item, 'cartons');
    final shipped = _count(item, 'shipped_cartons');
    final ready = item['packing_done'] == true;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(workText(item, 'item_name')),
      subtitle: Text(
        'Assigned to you · $shipped of $cartons cartons shipped'
        '${item['target_date'] == null ? '' : '\nDue ${workDate(item['target_date'])}'}'
        '${shipped < cartons && !ready ? '\nWaiting for packing' : ''}',
      ),
      trailing: shipped < cartons && ready && order['editable'] == true
          ? FilledButton(
              onPressed: _saving ? null : () => _ship(order, item),
              child: const Text('Mark shipped'),
            )
          : null,
    );
  }

  List<Widget> _orderLines(WorkRecord order) {
    final items = workRecords(order['items']);
    final editable = !_saving && order['editable'] == true;
    return [
      for (final item in items)
        if (widget.workspace == DepartmentWorkspace.packing)
          _PackingItemCard(
            key: ValueKey((
              workText(order, 'po_id'),
              workText(item, 'item_id'),
            )),
            item: item,
            editable: editable,
            onSave: (quantity, packets) =>
                _pack(order, item, quantity, packets),
          )
        else if (widget.workspace == DepartmentWorkspace.quality)
          _QualityItemCard(
            key: ValueKey((
              workText(order, 'po_id'),
              workText(item, 'item_id'),
            )),
            item: item,
            editable: editable,
            onCheck: (remark) => _check(order, item, remark),
          )
        else
          Card.outlined(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _line(order, item, editable),
            ),
          ),
      if (items.isEmpty) const Text('No assigned items on this order.'),
    ];
  }

  Widget _line(WorkRecord order, WorkRecord item, bool editable) {
    final assignments = workRecords(item['assignments']);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          workText(item, 'item_name'),
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (item['carton_groups'] != null) _cartonTable(item),
        if (_count(item, 'stock_packets') > 0)
          Text(
            "${_count(item, 'production_packets')} packets to produce · "
            "${_count(item, 'stock_packets')} from stock",
            style: theme.textTheme.bodySmall,
          ),
        for (final assignment in assignments) ...[
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 14),
          _SupervisorPacketProgress(
            assigned: _count(assignment, 'assigned_packets'),
            completed:
                _completedPackets(assignment) +
                _count(assignment, 'surplus_packets'),
            done: assignment['production_done'] == true,
          ),
          if (item['carton_groups'] != null &&
              assignment['assigned_carton_groups'] != null) ...[
            const SizedBox(height: 8),
            const Text('Production allocation'),
            _cartonTable(assignment, 'assigned_carton_groups'),
          ],
          if (workText(assignment, 'notes').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(workText(assignment, 'notes')),
          ],
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              if (workDate(assignment['target_date']).isNotEmpty)
                Text(
                  'Due ${workDate(assignment['target_date'])}',
                  style: theme.textTheme.bodySmall,
                ),
              if (editable && _count(assignment, 'assigned_packets') > 0)
                if (assignment['production_done'] == true)
                  TextButton.icon(
                    onPressed: () => _progress(order, item, assignment),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('View progress'),
                  )
                else
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryActionGreen,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _progress(order, item, assignment),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Update production'),
                  ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _qualityAssignment(
    WorkRecord order,
    WorkRecord item,
    String dueDate,
    bool editable,
  ) {
    final assignee = workText(item, 'qa_assignee');
    final assigned =
        workText(item, 'qa_user_id').isNotEmpty || assignee.isNotEmpty;
    final checked = item['checked_at'] != null;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: constraints.maxWidth < 540 ? 540 : constraints.maxWidth,
          child: _assignmentTable(
            columns: const ['QC Personnel', 'Due date', 'Assignment', 'Status'],
            columnWidths: const {2: FlexColumnWidth(1.5)},
            rows: [
              TableRow(
                children: [
                  _assignmentCell(
                    _planningPerson(
                      assignee.isNotEmpty
                          ? assignee
                          : assigned
                          ? 'Assigned'
                          : 'Unassigned',
                    ),
                  ),
                  _assignmentCell(Text(dueDate.isEmpty ? '—' : dueDate)),
                  _assignmentCell(
                    editable && !checked
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton(
                              onPressed: () => _assign(
                                order,
                                item,
                                stage: _AssignmentStage.quality,
                              ),
                              child: Text(
                                assigned ? 'Reassign QC' : 'Assign QC',
                              ),
                            ),
                          )
                        : const Text('—'),
                  ),
                  _assignmentCell(
                    checked
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: Tooltip(
                              message: 'View QC history',
                              child: TextButton(
                                style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: AppTheme.primaryActionGreen,
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: () => _showHistory(
                                  order,
                                  item,
                                  item,
                                  quality: true,
                                ),
                                child: const Text('Checked'),
                              ),
                            ),
                          )
                        : const Text('Unchecked'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _supervisorAssignments(
    WorkRecord order,
    WorkRecord item,
    List<WorkRecord> assignments,
    bool editable,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: constraints.maxWidth < 620 ? 620 : constraints.maxWidth,
          child: _assignmentTable(
            columns: const [
              'Supervisor',
              'Packet qty',
              'Assigned date',
              'Completion status',
              'Actions',
            ],
            columnWidths: const {
              0: FlexColumnWidth(1.5),
              4: FixedColumnWidth(166),
            },
            rows: [
              for (final assignment in assignments)
                _supervisorAssignmentRow(order, item, assignment, editable),
            ],
          ),
        ),
      ),
    );
  }

  Widget _planningPerson(String name) => Row(
    children: [
      CircleAvatar(
        radius: 13,
        backgroundColor: AppTheme.workspaceBorder,
        foregroundColor: AppTheme.secondaryInk,
        child: Text(
          name.isEmpty ? '—' : name.characters.first.toUpperCase(),
          style: const TextStyle(fontSize: 11),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(child: Text(name)),
    ],
  );

  Widget _assignmentTable({
    required List<String> columns,
    required Map<int, TableColumnWidth> columnWidths,
    required List<TableRow> rows,
  }) {
    final theme = Theme.of(context);
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: columnWidths,
      border: TableBorder(
        horizontalInside: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      children: [
        TableRow(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
          ),
          children: [
            for (final label in columns)
              _assignmentCell(Text(label, style: theme.textTheme.labelMedium)),
          ],
        ),
        ...rows,
      ],
    );
  }

  TableRow _supervisorAssignmentRow(
    WorkRecord order,
    WorkRecord item,
    WorkRecord assignment,
    bool editable,
  ) {
    final assigned = _count(assignment, 'assigned_packets');
    final completed = _completedPackets(assignment);
    final completion = assigned > 0 ? (completed / assigned * 100).round() : 0;
    final assignedDate = workDate(assignment['assigned_at']);
    final dueDate = workDate(assignment['target_date']);
    final cancelled = assignment['status'] == 'CANCELLED';
    final canChange =
        editable &&
        completed == 0 &&
        !cancelled &&
        assignment['production_done'] != true;

    return TableRow(
      children: [
        _assignmentCell(_planningPerson(workText(assignment, 'assignee'))),
        _assignmentCell(Text('$assigned pkts')),
        _assignmentCell(
          Tooltip(
            message: dueDate.isEmpty ? 'Assigned date' : 'Due $dueDate',
            child: Text(assignedDate.isEmpty ? '—' : assignedDate),
          ),
        ),
        _assignmentCell(Text(cancelled ? 'Cancelled' : '$completion%')),
        _assignmentCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Reassign supervisor',
                icon: const Icon(Icons.edit_outlined, size: 19),
                onPressed: canChange
                    ? () => _assign(
                        order,
                        item,
                        stage: _AssignmentStage.supervisor,
                        existingAssignment: assignment,
                      )
                    : null,
              ),
              IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: AppTheme.dangerButtonBackground,
                  foregroundColor: Colors.white,
                ),
                tooltip: 'Unassign supervisor',
                icon: const Icon(Icons.delete_outline, size: 19),
                color: const Color(0xffc63749),
                onPressed: canChange
                    ? () => _assign(
                        order,
                        item,
                        stage: _AssignmentStage.supervisor,
                        existingAssignment: assignment,
                        unassign: true,
                      )
                    : null,
              ),
              IconButton(
                tooltip: 'View supervisor history',
                icon: const Icon(Icons.history, size: 19),
                onPressed: () =>
                    _showHistory(order, item, assignment, quality: false),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showHistory(
    WorkRecord order,
    WorkRecord item,
    WorkRecord record, {
    required bool quality,
  }) {
    final entries = workRecords(
      record[quality ? 'qa_completion_history' : 'progress_history'],
    );
    final title = quality
        ? 'QC completion history'
        : 'Supervisor progress history';
    final orderNumber = workText(order, 'po_number');
    final itemName = workText(item, 'item_name');
    final assignmentId = workText(record, 'assignment_id');
    final heading = '$orderNumber · $itemName';
    final packetHistory = entries.any(
      (entry) => entry['completed_packets'] != null,
    );
    final columns = quality
        ? const ['Date and time', 'QC assignee', 'Note']
        : [
            'Date and time',
            'Supervisor',
            packetHistory ? 'Previous quantity' : 'Previous cartons',
            packetHistory ? 'Completed quantity' : 'Completed cartons',
          ];
    final rows = [
      for (final entry in entries.reversed)
        [
          _historyTimestamp(entry['at']),
          if (quality) ...[
            workText(entry, 'user_id') == workText(item, 'qa_user_id') &&
                    workText(item, 'qa_assignee').isNotEmpty
                ? workText(item, 'qa_assignee')
                : workText(entry, 'user_id'),
            workText(entry, 'note'),
          ] else ...[
            workText(entry, 'supervisor_name'),
            if (entry['completed_packets'] != null) ...[
              '${workText(entry, 'previous_packets')} pkts',
              '${workText(entry, 'completed_packets')} pkts',
            ] else ...[
              '${workText(entry, 'previous_cartons')}${packetHistory ? ' ctns' : ''}',
              '${workText(entry, 'completed_cartons')}${packetHistory ? ' ctns' : ''}',
            ],
          ],
        ],
    ];

    return openCpmsPage<void>(
      context: context,
      builder: (dialogContext) => CpmsFormPage(
        icon: Icons.history,
        title: Row(
          children: [
            Expanded(child: Text(title, overflow: TextOverflow.ellipsis)),
            FilledButton.icon(
              onPressed: rows.isEmpty
                  ? null
                  : () => _exportHistory(
                      title: title,
                      heading: heading,
                      filename: [
                        orderNumber,
                        workText(item, 'item_id'),
                        quality ? 'qc' : assignmentId,
                        'history',
                      ].join('-').replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_'),
                      columns: columns,
                      rows: rows,
                    ),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Export PDF'),
            ),
          ],
        ),
        content: SizedBox(
          width: 620,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                heading,
                style: Theme.of(dialogContext).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              if (rows.isEmpty)
                const Text('No recorded activity yet.')
              else
                _assignmentTable(
                  columns: columns,
                  columnWidths: const {0: FlexColumnWidth(1.4)},
                  rows: [
                    for (final row in rows)
                      TableRow(
                        children: [
                          for (final value in row) _assignmentCell(Text(value)),
                        ],
                      ),
                  ],
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _historyTimestamp(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '';
    return '${DateFormat.yMMMd().add_jms().format(date)} ${date.timeZoneName}';
  }

  Future<void> _exportHistory({
    required String title,
    required String heading,
    required String filename,
    required List<String> columns,
    required List<List<String>> rows,
  }) async {
    if (_exportingHistory) return;
    _exportingHistory = true;
    try {
      final regular = await PdfGoogleFonts.interRegular();
      final bold = await PdfGoogleFonts.interBold();
      final document = pw.Document();
      document.addPage(
        pw.MultiPage(
          maxPages: rows.length + 1,
          pageFormat: PdfPageFormat.a4,
          theme: pw.ThemeData.withFont(base: regular, bold: bold),
          header: (_) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 12),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(heading),
              ],
            ),
          ),
          build: (_) => [
            pw.TableHelper.fromTextArray(headers: columns, data: rows),
          ],
        ),
      );
      final bytes = await document.save();
      if (!mounted) return;
      await FileDownloader.download(
        bytes: bytes,
        filename: '$filename.pdf',
        mimeType: 'application/pdf',
      );
    } catch (error) {
      _message('Could not export history: $error');
    } finally {
      _exportingHistory = false;
    }
  }

  Widget _assignmentCell(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    child: child,
  );

  int _remainingPackets(WorkRecord item, {String? editingAssignmentId}) {
    final assigned = workRecords(item['assignments'])
        .where(
          (entry) =>
              entry['status'] != 'CANCELLED' &&
              (editingAssignmentId == null ||
                  entry['assignment_id'] != editingAssignmentId),
        )
        .fold<int>(0, (sum, entry) => sum + _count(entry, 'assigned_packets'));
    final target = _productionPacketTarget(item);
    return (target - assigned).clamp(0, target);
  }

  int _completedPackets(WorkRecord assignment) {
    final assigned = _count(assignment, 'assigned_packets');
    return assigned -
        _count(assignment, 'remaining_packets').clamp(0, assigned);
  }
}

class _SupervisorPacketProgress extends StatelessWidget {
  const _SupervisorPacketProgress({
    required this.assigned,
    required this.completed,
    required this.done,
  });

  final int assigned;
  final int completed;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (assigned <= 0) return const Text('Packet count unavailable');
    final accent = done
        ? const Color(0xff065841)
        : DepartmentWorkspace.supervisor.color;
    final surplus = (completed - assigned).clamp(0, completed);
    final hundredths = (completed * 10000.0 / assigned).truncateToDouble();
    final percentage = hundredths == 0 && completed > 0
        ? '<0.01'
        : NumberFormat('0.##').format(hundredths / 100);
    final countLabel = '$completed of $assigned packets completed';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            Text(countLabel, style: theme.textTheme.titleSmall),
            DecoratedBox(
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.10),
                borderRadius: AppTheme.componentCorners,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Text(
                  done ? 'Production done' : '$percentage% complete',
                  style: theme.textTheme.labelMedium?.copyWith(color: accent),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: surplus > 0 ? assigned / completed : completed / assigned,
          minHeight: 6,
          borderRadius: AppTheme.componentCorners,
          color: accent,
          backgroundColor: surplus > 0
              ? AppTheme.dangerRed
              : accent.withValues(alpha: 0.14),
          trackGap: surplus > 0 ? 0 : null,
          semanticsLabel: countLabel,
          semanticsValue: surplus > 0 ? '100' : null,
        ),
        if (surplus > 0) ...[
          const SizedBox(height: 6),
          Text(
            surplus == 1 ? '1 extra packet' : '$surplus extra packets',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppTheme.dangerRed,
            ),
          ),
        ],
      ],
    );
  }
}

class _QualityItemCard extends StatefulWidget {
  const _QualityItemCard({
    required super.key,
    required this.item,
    required this.editable,
    required this.onCheck,
  });

  final WorkRecord item;
  final bool editable;
  final ValueChanged<String> onCheck;

  @override
  State<_QualityItemCard> createState() => _QualityItemCardState();
}

class _QualityItemCardState extends State<_QualityItemCard> {
  final _form = GlobalKey<FormState>();
  String _remark = '';

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final checked = item['checked_at'] != null;
    final ordered = _count(item, 'cartons');
    final ready =
        ordered > 0 &&
        _count(item, 'completed_cartons') >= _productionTarget(item);
    final savedRemark = workText(item, 'note');
    final action = _departmentItemAction(
      widget.editable && !ready ? 'Waiting for production' : 'Mark as checked',
      widget.editable && ready
          ? () {
              if (_form.currentState!.validate()) {
                widget.onCheck(_remark.trim());
              }
            }
          : null,
    );
    return _DepartmentItemCard(
      item: item,
      icon: Icons.fact_check_outlined,
      quantityLabel: "${_count(item, 'total_packets')} ordered packets",
      content: checked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('QC done · ${workDate(item['checked_at'])}'),
                if (savedRemark.isNotEmpty) Text(savedRemark),
              ],
            )
          : Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: PageStorageKey((
                      'qc-remark',
                      workText(item, 'item_id'),
                    )),
                    enabled: widget.editable,
                    decoration: const InputDecoration(
                      labelText: 'Remark',
                      hintText: 'Enter your inspection remark',
                      border: AppTheme.inputBorder,
                    ),
                    minLines: 2,
                    maxLines: 3,
                    maxLength: 1000,
                    onChanged: (value) => _remark = value,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Enter an inspection remark.'
                        : null,
                  ),
                  const SizedBox(height: 8),
                  Align(alignment: Alignment.centerRight, child: action),
                ],
              ),
            ),
    );
  }
}

class _PackingItemCard extends StatefulWidget {
  const _PackingItemCard({
    required super.key,
    required this.item,
    required this.editable,
    required this.onSave,
  });

  final WorkRecord item;
  final bool editable;
  final void Function(int, List<int>?) onSave;

  @override
  State<_PackingItemCard> createState() => _PackingItemCardState();
}

class _PackingItemCardState extends State<_PackingItemCard> {
  late int _quantity = _count(widget.item, 'packed_cartons');
  late List<int> _packets = _savedPackets(widget.item);

  List<int> _savedPackets(WorkRecord item) =>
      (item['packed_packets_by_carton'] as List? ?? const [])
          .map((count) => (count as num).toInt())
          .toList();

  Widget _packetTable(List<int> capacities, bool editable) {
    final available = _count(widget.item, 'packing_available_packets');
    final selected = _packets.fold<int>(0, (sum, count) => sum + count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('$selected packed packets · $available available'),
        const SizedBox(height: 8),
        Table(
          columnWidths: const {0: FlexColumnWidth(), 1: FixedColumnWidth(132)},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder(
            horizontalInside: BorderSide(color: Theme.of(context).dividerColor),
          ),
          children: [
            const TableRow(
              children: [
                Text('Carton'),
                Center(child: Text('Packets')),
              ],
            ),
            for (var index = 0; index < capacities.length; index++)
              TableRow(
                children: [
                  Text('Carton ${index + 1}'),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'Remove packet from carton ${index + 1}',
                        onPressed: editable && _packets[index] > 0
                            ? () => setState(() => _packets[index]--)
                            : null,
                        icon: const Icon(Icons.remove, size: 18),
                      ),
                      Flexible(
                        child: Text(
                          '${_packets[index]} / ${capacities[index]}',
                        ),
                      ),
                      IconButton(
                        tooltip: 'Add packet to carton ${index + 1}',
                        onPressed:
                            editable &&
                                selected < available &&
                                _packets[index] < capacities[index]
                            ? () => setState(() => _packets[index]++)
                            : null,
                        icon: const Icon(Icons.add, size: 18),
                      ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  @override
  void didUpdateWidget(covariant _PackingItemCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final packed = _count(widget.item, 'packed_cartons');
    if (packed != _count(oldWidget.item, 'packed_cartons')) _quantity = packed;
    final saved = _savedPackets(widget.item);
    if (!listEquals(saved, _savedPackets(oldWidget.item))) _packets = saved;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final ordered = _count(item, 'cartons');
    final packed = _count(item, 'packed_cartons');
    final shipped = _count(item, 'shipped_cartons').clamp(0, ordered);
    final capacities = [
      for (final group in PurchaseOrderCartonGroup.fromList(
        item['carton_groups'],
      ))
        for (var index = 0; index < group.cartons; index++)
          group.packetsPerCarton,
    ];
    final split = capacities.isNotEmpty && _packets.length == capacities.length;
    final quantity = split
        ? [
            for (var index = 0; index < capacities.length; index++)
              if (_packets[index] == capacities[index]) index,
          ].length
        : _quantity.clamp(shipped, ordered);
    final done = item['packing_done'] == true;
    final checked = item['checked_at'] != null;
    final readyCartons =
        (ordered - _productionTarget(item) + _count(item, 'completed_cartons'))
            .clamp(0, ordered);
    final waiting = checked
        ? null
        : readyCartons < ordered
        ? 'Waiting for production'
        : 'Waiting for QC';
    final canEdit = widget.editable && !done && shipped == 0 && ordered > 0;
    final finalize = checked && quantity == ordered && ordered > 0;
    final changed = split
        ? !listEquals(_packets, _savedPackets(item))
        : quantity != packed;
    const ink = AppTheme.ink;
    const muted = AppTheme.secondaryInk;
    const border = Color(0xFF343A44);
    final action = _departmentItemAction(
      done
          ? 'Packed'
          : canEdit && finalize
          ? 'Mark packed'
          : 'Update packing',
      canEdit && (finalize || changed)
          ? () => widget.onSave(quantity, split ? List.of(_packets) : null)
          : null,
    );
    return _DepartmentItemCard(
      item: item,
      icon: Icons.inventory_2_outlined,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$packed',
                  style: const TextStyle(
                    color: ink,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextSpan(
                  text: ' / $ordered cartons',
                  style: const TextStyle(color: muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'UPDATE PACKING QUANTITY',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: .5,
              color: ink,
            ),
          ),
          const SizedBox(height: 6),
          if (split) ...[
            _packetTable(capacities, canEdit),
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerRight, child: action),
            if (!checked && quantity == ordered && !done)
              const Text('QC must be marked done before finalizing packing.'),
          ] else
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: border),
                    borderRadius: AppTheme.componentCorners,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Decrease packed cartons',
                        onPressed: canEdit && quantity > shipped
                            ? () => setState(() => _quantity = quantity - 1)
                            : null,
                        icon: const Icon(Icons.remove, size: 18),
                      ),
                      Container(
                        constraints: const BoxConstraints(minWidth: 42),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 10,
                        ),
                        decoration: const BoxDecoration(
                          border: Border.symmetric(
                            vertical: BorderSide(color: border),
                          ),
                        ),
                        child: Text(
                          '$quantity',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Increase packed cartons',
                        onPressed: canEdit && quantity < readyCartons
                            ? () => setState(() => _quantity = quantity + 1)
                            : null,
                        icon: const Icon(Icons.add, size: 18),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: waiting == null || done
                        ? action
                        : Tooltip(message: waiting, child: action),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

Widget _departmentItemAction(String label, VoidCallback? onPressed) =>
    FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.check, size: 17),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.primaryActionGreen,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: AppTheme.componentShape,
      ),
    );

class _DepartmentItemCard extends StatelessWidget {
  const _DepartmentItemCard({
    required this.item,
    required this.icon,
    required this.content,
    this.quantityLabel,
  });

  final WorkRecord item;
  final IconData icon;
  final Widget content;
  final String? quantityLabel;

  @override
  Widget build(BuildContext context) {
    final due = workDate(item['target_date']);
    const ink = AppTheme.ink;
    const muted = AppTheme.secondaryInk;
    const border = Color(0xFF343A44);
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: AppTheme.componentCorners,
        side: const BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: AppTheme.softSurface,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 3,
              ),
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppTheme.softSurface,
                  border: Border.all(color: AppTheme.workspaceBorder),
                  borderRadius: AppTheme.componentCorners,
                ),
                child: Icon(icon, color: AppTheme.ink, size: 18),
              ),
              title: Text(
                workText(item, 'item_name'),
                style: const TextStyle(color: ink, fontWeight: FontWeight.w700),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      'Assigned to you',
                      if (quantityLabel != null) quantityLabel!,
                      if (due.isNotEmpty) 'Due $due',
                    ].join(' · '),
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  if (item['carton_groups'] != null) ...[
                    const SizedBox(height: 6),
                    _cartonTable(item),
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: border),
          Padding(padding: const EdgeInsets.all(20), child: content),
        ],
      ),
    );
  }
}

class _PlanningProgress {
  const _PlanningProgress(
    this.label,
    this.value,
    this.total, {
    this.unit = 'ctns',
  });

  final String unit;

  final String label;
  final int value;
  final int total;

  bool get complete => total > 0 && value >= total;
  double get fraction =>
      total <= 0 ? 0 : (value / total).clamp(0, 1).toDouble();
  int get percent => complete ? 100 : (fraction * 100).floor().clamp(0, 99);

  String get title => switch (label) {
    'QC' => 'QC',
    'QC INSPECTION' => 'QC inspection',
    _ => label[0] + label.substring(1).toLowerCase(),
  };

  Color get color => complete
      ? const Color(0xff07634A)
      : value > 0
      ? AppTheme.ink
      : AppTheme.secondaryInk;
}

enum _AssignmentStage {
  supervisor('Supervisor', 'supervisors'),
  quality('QC', 'quality'),
  packing('Packing', 'packing'),
  export('Export', 'export');

  const _AssignmentStage(this.label, this.staffKey);

  final String label;
  final String staffKey;
  String get cardTitle => switch (this) {
    quality => 'QC Inspection',
    supervisor => 'Production / Supervisor Assignment',
    packing => 'Packing Assignment',
    export => 'Export / Shipping Assignment',
  };

  String get pageTitle =>
      this == supervisor ? 'Production Supervisor' : cardTitle;

  String get description => switch (this) {
    quality => 'Assign an inspector to review the item after production.',
    supervisor =>
      'Allocate packets to production supervisors and manage their due dates.',
    packing => 'Assign a packer to prepare the cartons after QC.',
    export => 'Assign an exporter to ship the packed cartons.',
  };

  bool get departmentAssignment => this == packing || this == export;
}

class _PendingAssignment {
  const _PendingAssignment({
    required this.stage,
    required this.remaining,
    required this.staff,
    required this.existing,
  });

  final _AssignmentStage stage;
  final int remaining;
  final Stream<List<WorkRecord>>? staff;
  final WorkRecord? existing;
}

class _AssignmentInput {
  const _AssignmentInput(this.userId, this.packets, this.date);
  final String userId;
  final int packets;
  final DateTime date;
}

class _AssignmentPage extends StatefulWidget {
  const _AssignmentPage({
    required this.stage,
    required this.people,
    required this.remaining,
    required this.currentUserId,
    required this.initialPackets,
    required this.initialDate,
    required this.editing,
    required this.saving,
    required this.onCancel,
    required this.onSave,
  });

  final _AssignmentStage stage;
  final List<WorkRecord> people;
  final int remaining;
  final String currentUserId;
  final int initialPackets;
  final DateTime? initialDate;
  final bool editing;
  final bool saving;
  final VoidCallback onCancel;
  final ValueChanged<_AssignmentInput> onSave;

  @override
  State<_AssignmentPage> createState() => _AssignmentPageState();
}

class _AssignmentPageState extends State<_AssignmentPage> {
  final _form = GlobalKey<FormState>();
  late String _packets = '${widget.initialPackets}';
  late String? _userId =
      widget.people.any((person) => person['user_id'] == widget.currentUserId)
      ? widget.currentUserId
      : null;
  late DateTime? _date = widget.initialDate;

  @override
  void didUpdateWidget(covariant _AssignmentPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_userId != null &&
        !widget.people.any((person) => person['user_id'] == _userId)) {
      _userId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CpmsFormPage(
      inline: true,
      icon: widget.stage == _AssignmentStage.quality
          ? Icons.fact_check_outlined
          : Icons.assignment_ind_outlined,
      title: Text(
        '${widget.editing || widget.currentUserId.isNotEmpty ? 'Reassign' : 'Assign'} ${widget.stage.label}',
      ),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Select an assignee for ${widget.stage.label}',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _userId,
              onChanged: (value) => setState(() => _userId = value),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const gap = 12.0;
                  final width = constraints.maxWidth;
                  final cardWidth = width >= 500 ? (width - gap) / 2 : width;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final person in widget.people)
                        SizedBox(
                          width: cardWidth,
                          child: _assigneeCard(person),
                        ),
                    ],
                  );
                },
              ),
            ),
            if (widget.stage == _AssignmentStage.supervisor) ...[
              const SizedBox(height: 14),
              TextFormField(
                initialValue: _packets,
                decoration: InputDecoration(
                  labelText: 'Packets to assign',
                  helperText: '${widget.remaining} available',
                  prefixIcon: const Icon(Icons.inventory_2_outlined),
                  border: AppTheme.inputBorder,
                ),
                keyboardType: TextInputType.number,
                onChanged: (value) => _packets = value,
                validator: (value) {
                  final count = int.tryParse(value?.trim() ?? '');
                  return count == null || count < 1 || count > widget.remaining
                      ? 'Enter 1 to ${widget.remaining} packets.'
                      : null;
                },
              ),
            ],
            const SizedBox(height: 12),
            Center(
              child: SizedBox(
                width: 320,
                child: Column(
                  children: [
                    Text(
                      _date == null
                          ? 'Due date (required)'
                          : 'Due ${workDate(_date)}',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    IgnorePointer(
                      ignoring: widget.saving,
                      child: CalendarDatePicker(
                        initialDate: widget.initialDate,
                        firstDate: DateTime(
                          (widget.initialDate?.year ?? 2020).clamp(1, 2020),
                        ),
                        lastDate: DateTime(
                          (widget.initialDate?.year ?? 2100).clamp(2100, 9999),
                          12,
                          31,
                        ),
                        onDateChanged: (date) => setState(() => _date = date),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: widget.saving ? null : widget.onCancel,
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _userId == null || _date == null || widget.saving
              ? null
              : () {
                  if (!_form.currentState!.validate()) return;
                  widget.onSave(
                    _AssignmentInput(
                      _userId!,
                      int.tryParse(_packets.trim()) ?? 0,
                      _date!,
                    ),
                  );
                },
          child: Text(widget.saving ? 'Saving changes…' : 'Save assignment'),
        ),
      ],
    );
  }

  Widget _assigneeCard(WorkRecord person) {
    final theme = Theme.of(context);
    final id = workText(person, 'user_id');
    final name = workText(person, 'name');
    final email = workText(person, 'email_address').trim();
    final phone = workText(person, 'phone_number').trim();
    final photoUrl = ApiConstants.resolveImageUrl(
      workText(person, 'avatar_url'),
    );
    final photo = photoUrl == null ? null : NetworkImage(photoUrl);
    final selected = _userId == id;

    return Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: selected ? theme.colorScheme.secondaryContainer : null,
      child: RadioListTile<String>(
        value: id,
        selected: selected,
        controlAffinity: ListTileControlAffinity.trailing,
        secondary: CircleAvatar(
          foregroundImage: photo,
          onForegroundImageError: photo == null ? null : (_, _) {},
          child: const Icon(Icons.person_outline),
        ),
        title: Text(name),
        subtitle: email.isEmpty && phone.isEmpty
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (email.isNotEmpty) Text(email, softWrap: true),
                  if (phone.isNotEmpty) Text(phone),
                ],
              ),
      ),
    );
  }
}
