import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/constants/permissions.dart';
import '../../core/network/api_client.dart';
import '../../providers/tenant_provider.dart';

typedef _Rate = ({String itemId, String country, double price});
typedef _CatalogItem = ({String id, String name, bool active});
typedef _Chart = ({List<_Rate> rates, List<_CatalogItem> items});

class RateChartScreen extends StatefulWidget {
  const RateChartScreen({super.key});

  @override
  State<RateChartScreen> createState() => _RateChartScreenState();
}

class _RateChartScreenState extends State<RateChartScreen> {
  late Future<_Chart> _chart;
  final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  void initState() {
    super.initState();
    _chart = _load();
  }

  Future<_Chart> _load() async {
    final data =
        await context.read<ApiClient>().get(ApiConstants.qcRateChart) as Map;
    return (
      rates: [
        for (final rate in data['entries'] as List)
          (
            itemId: rate['item_id'] as String,
            country: rate['country'] as String,
            price: (rate['price_inr'] as num).toDouble(),
          ),
      ],
      items: [
        for (final item in data['items'] as List)
          (
            id: item['item_id'] as String,
            name: item['item_name'] as String,
            active: item['is_active'] != false,
          ),
      ],
    );
  }

  Future<void> _refresh() async {
    final chart = _load();
    setState(() => _chart = chart);
    // FutureBuilder displays errors for both the initial load and refresh.
    await chart.then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }

  Future<void> _edit(List<_CatalogItem> items, {_Rate? rate}) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RateEditor(items: items, rate: rate),
    );
    if (mounted && saved == true) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final canEdit =
        tenant.hasPermission(AppPermissions.qcCheck) ||
        tenant.hasPermission(AppPermissions.qcUpdate);
    return Scaffold(
      appBar: AppBar(title: const Text('Rate Chart')),
      body: FutureBuilder<_Chart>(
        future: _chart,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(snapshot.error.toString()),
                    TextButton(onPressed: _refresh, child: const Text('Retry')),
                  ],
                ),
              ),
            );
          }
          final chart = snapshot.requireData;
          final items = {for (final item in chart.items) item.id: item};
          final activeItems = chart.items.where((item) => item.active).toList();
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (canEdit && activeItems.isNotEmpty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: () => _edit(activeItems),
                      icon: const Icon(Icons.add),
                      label: const Text('Add rate'),
                    ),
                  ),
                if (chart.rates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      canEdit && activeItems.isEmpty
                          ? 'Add an item to the catalog before setting a rate.'
                          : 'No rates recorded.',
                    ),
                  ),
                for (final rate in chart.rates)
                  Card(
                    child: ListTile(
                      title: Text(items[rate.itemId]?.name ?? rate.itemId),
                      subtitle: Text(
                        '${rate.country} · ${_currency.format(rate.price)}',
                      ),
                      trailing: canEdit && items[rate.itemId]?.active == true
                          ? IconButton(
                              tooltip: 'Edit rate',
                              onPressed: () => _edit(activeItems, rate: rate),
                              icon: const Icon(Icons.edit_outlined),
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RateEditor extends StatefulWidget {
  const _RateEditor({required this.items, this.rate});

  final List<_CatalogItem> items;
  final _Rate? rate;

  @override
  State<_RateEditor> createState() => _RateEditorState();
}

class _RateEditorState extends State<_RateEditor> {
  final _form = GlobalKey<FormState>();
  late final _country = TextEditingController(text: widget.rate?.country);
  late final _price = TextEditingController(
    text: widget.rate?.price.toStringAsFixed(2),
  );
  late String? _itemId = widget.rate?.itemId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _country.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<ApiClient>().put(
        ApiConstants.qcRateChart,
        body: {
          'item_id': _itemId,
          'country': _country.text.trim(),
          'price_inr': double.parse(_price.text.trim()),
        },
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.toString();
        });
      }
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.rate != null;
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text(editing ? 'Edit rate' : 'Add rate'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _itemId,
                    decoration: const InputDecoration(labelText: 'Item'),
                    isExpanded: true,
                    items: [
                      for (final item in widget.items)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(item.name),
                        ),
                    ],
                    onChanged: editing || _saving
                        ? null
                        : (value) => _itemId = value,
                    validator: (value) =>
                        value == null ? 'Select an item.' : null,
                  ),
                  TextFormField(
                    controller: _country,
                    enabled: !_saving && !editing,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'Country'),
                    validator: (value) =>
                        value!.trim().isEmpty ? 'Enter a country.' : null,
                  ),
                  TextFormField(
                    controller: _price,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                      labelText: 'Price in INR',
                      prefixText: '₹ ',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) {
                      final input = value!.trim();
                      if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(input) ||
                          double.parse(input) > 90071992547409.91) {
                        return 'Enter a price with up to two decimal places.';
                      }
                      return null;
                    },
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}
