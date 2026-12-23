import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/constants/permissions.dart';
import '../../core/network/api_client.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/country_dropdown.dart';

typedef _Rate = ({
  String itemId,
  String country,
  String? countryCode,
  double price,
});
typedef _CatalogItem = ({String id, String name, String? countryCode});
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
            countryCode: rate['country_code'] as String?,
            price: (rate['price_inr'] as num).toDouble(),
          ),
      ],
      items: [
        for (final item in data['items'] as List)
          (
            id: item['item_id'] as String,
            name: item['item_name'] as String,
            countryCode: item['country_code'] as String?,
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

  Future<void> _edit(_CatalogItem item, {_Rate? rate}) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RateEditor(item: item, rate: rate),
    );
    if (mounted && saved == true) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final canEdit = tenant.hasPermission(AppPermissions.exportUpdate);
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
          final ratesByItem = <String, List<_Rate>>{};
          for (final rate in chart.rates) {
            (ratesByItem[rate.itemId] ??= []).add(rate);
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: chart.items.isEmpty ? 1 : chart.items.length,
              itemBuilder: (context, index) {
                if (chart.items.isEmpty) {
                  return const Text('No active catalog items.');
                }
                final item = chart.items[index];
                final rates = ratesByItem[item.id] ?? const <_Rate>[];
                return Card(
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(item.name),
                        subtitle: rates.isEmpty
                            ? const Text('No rates set')
                            : null,
                        trailing: canEdit
                            ? TextButton(
                                onPressed: () => _edit(item),
                                child: const Text('Set rate'),
                              )
                            : null,
                      ),
                      for (final rate in rates)
                        ListTile(
                          title: Text(rate.country),
                          subtitle: Text(_currency.format(rate.price)),
                          trailing: canEdit
                              ? IconButton(
                                  tooltip: 'Edit rate',
                                  onPressed: () => _edit(item, rate: rate),
                                  icon: const Icon(Icons.edit_outlined),
                                )
                              : null,
                        ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _RateEditor extends StatefulWidget {
  const _RateEditor({required this.item, this.rate});

  final _CatalogItem item;
  final _Rate? rate;

  @override
  State<_RateEditor> createState() => _RateEditorState();
}

class _RateEditorState extends State<_RateEditor> {
  final _form = GlobalKey<FormState>();
  late String? _country =
      widget.rate?.countryCode ??
      widget.rate?.country ??
      widget.item.countryCode;
  late final _price = TextEditingController(
    text: widget.rate?.price.toStringAsFixed(2),
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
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
          'item_id': widget.item.id,
          'country': _country,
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
        title: Text(editing ? 'Edit rate' : 'Set rate'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(widget.item.name),
                    subtitle: editing ? Text(widget.rate!.country) : null,
                  ),
                  if (!editing)
                    CountryDropdown(
                      apiClient: context.read<ApiClient>(),
                      initialCode: _country,
                      isRequired: true,
                      enabled: !_saving,
                      onChanged: (code) => _country = code,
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
