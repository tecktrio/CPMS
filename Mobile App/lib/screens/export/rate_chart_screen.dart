import 'package:cpms_mobile/widgets/food_op_logo.dart';
import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'dart:convert';

import 'package:http/http.dart' as http;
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
  String currencyCode,
  double price,
});
typedef _CatalogItem = ({String id, String name});
typedef _Chart = ({List<_Rate> rates, List<_CatalogItem> items});

_Rate _parseRate(Map value) => (
  itemId: value['item_id'] as String,
  country: value['country'] as String,
  countryCode: value['country_code'] as String?,
  currencyCode: value['currency_code'] as String? ?? 'INR',
  price: ((value['price'] ?? value['price_inr']) as num).toDouble(),
);

class RateChartScreen extends StatefulWidget {
  const RateChartScreen({super.key});

  @override
  State<RateChartScreen> createState() => _RateChartScreenState();
}

class _RateChartScreenState extends State<RateChartScreen> {
  late Future<_Chart> _chart;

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
        for (final rate in data['entries'] as List) _parseRate(rate as Map),
      ],
      items: [
        for (final item in data['items'] as List)
          (id: item['item_id'] as String, name: item['item_name'] as String),
      ],
    );
  }

  Future<void> _refresh() async {
    final chart = _load();
    setState(() => _chart = chart);
    // FutureBuilder displays errors for both the initial load and refresh.
    await chart.then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }

  Future<void> _openItem(
    _CatalogItem item,
    List<_Rate> rates,
    bool canEdit,
  ) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            _ItemRatesScreen(item: item, rates: rates, canEdit: canEdit),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final canEdit = tenant.hasPermission(AppPermissions.exportUpdate);
    return Scaffold(
      appBar: AppBar(
        title: FoodOpLogo(pageLabel: 'Rate Chart'),
        actions: const [CpmsWebNavActions()],
      ),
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
                  child: ListTile(
                    title: Text(item.name),
                    subtitle: Text(
                      rates.isEmpty
                          ? 'No rates set'
                          : '${rates.length} country rates',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openItem(item, rates, canEdit),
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

class _ItemRatesScreen extends StatefulWidget {
  const _ItemRatesScreen({
    required this.item,
    required this.rates,
    required this.canEdit,
  });

  final _CatalogItem item;
  final List<_Rate> rates;
  final bool canEdit;

  @override
  State<_ItemRatesScreen> createState() => _ItemRatesScreenState();
}

class _ItemRatesScreenState extends State<_ItemRatesScreen> {
  late Future<List<CountryOption>> _countries = _loadCountries();
  late final _rates = [...widget.rates];

  Future<List<CountryOption>> _loadCountries() =>
      loadCountries(context.read<ApiClient>());

  Future<void> _edit(
    List<CountryOption> countries, {
    _Rate? rate,
    CountryOption? country,
  }) async {
    final saved = await showDialog<_Rate>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RateEditor(
        item: widget.item,
        countries: countries,
        country: country,
        rate: rate,
      ),
    );
    if (!mounted || saved == null) return;
    setState(() {
      if (rate != null) _rates.remove(rate);
      _rates.add(saved);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: FoodOpLogo(pageLabel: widget.item.name),
        actions: const [CpmsWebNavActions()],
      ),
      body: FutureBuilder(
        future: _countries,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() => _countries = _loadCountries()),
                child: const Text('Retry loading countries'),
              ),
            );
          }
          final countries = snapshot.requireData
              .where((country) => country.currencyCode != null)
              .toList();
          final byCode = {
            for (final country in countries) country.code: country,
          };
          final byName = {
            for (final country in countries)
              country.name.toLowerCase(): country,
          };
          final savedCountries = {
            for (final rate in _rates)
              rate:
                  byCode[rate.countryCode] ??
                  byCode[rate.country.toUpperCase()] ??
                  byName[rate.country.toLowerCase()],
          };
          final usedCodes = savedCountries.values
              .map((country) => country?.code)
              .toSet();
          final available = countries
              .where((country) => !usedCodes.contains(country.code))
              .toList();
          final rates = [..._rates]
            ..sort((a, b) => a.country.compareTo(b.country));

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.canEdit)
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: available.isEmpty
                        ? null
                        : () => _edit(available),
                    icon: const Icon(Icons.add),
                    label: const Text('Add country price'),
                  ),
                ),
              if (rates.isEmpty)
                const ListTile(title: Text('No country prices yet')),
              for (final rate in rates)
                ListTile(
                  title: Text(rate.country),
                  subtitle: Text(_formatPrice(rate.price, rate.currencyCode)),
                  trailing: widget.canEdit && savedCountries[rate] != null
                      ? IconButton(
                          tooltip: 'Edit price',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _edit(
                            const [],
                            rate: rate,
                            country: savedCountries[rate],
                          ),
                        )
                      : null,
                ),
            ],
          );
        },
      ),
    );
  }
}

String _formatPrice(double price, String code) =>
    NumberFormat.currency(name: code, symbol: '$code ').format(price);

class _RateEditor extends StatefulWidget {
  const _RateEditor({
    required this.item,
    required this.countries,
    this.country,
    this.rate,
  });

  final _CatalogItem item;
  final List<CountryOption> countries;
  final CountryOption? country;
  final _Rate? rate;

  @override
  State<_RateEditor> createState() => _RateEditorState();
}

class _RateEditorState extends State<_RateEditor> {
  final _form = GlobalKey<FormState>();
  late CountryOption? _country = widget.country;
  late final _price = TextEditingController(
    text: widget.rate?.currencyCode == _country?.currencyCode
        ? widget.rate?.price.toStringAsFixed(_country?.currencyDecimals ?? 2)
        : null,
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  String? _validatePrice(String? text) {
    final input = text?.trim() ?? '';
    final decimals = _country?.currencyDecimals ?? 2;
    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(input) ||
        (input.contains('.') && input.split('.').last.length > decimals) ||
        (double.tryParse(input) ?? double.infinity) > 900719925474.0991) {
      return 'Enter a valid price with up to $decimals decimal places.';
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final response = await context.read<ApiClient>().put(
        ApiConstants.qcRateChart,
        body: {
          'item_id': widget.item.id,
          'country': _country!.code,
          'price': double.parse(_price.text.trim()),
          'create_only': widget.rate == null,
        },
      ) as Map;
      if (mounted) Navigator.pop(context, _parseRate(response));
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.toString();
        });
      }
    }
  }

  void _showConversion() {
    if (!_form.currentState!.validate()) return;
    final currency = _country!.currencyCode!;
    final amount = double.parse(_price.text.trim());
    final quote = _inrQuote(currency);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('INR conversion'),
        content: FutureBuilder(
          future: quote,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Text(
                'An INR exchange rate is unavailable for this currency right now.',
              );
            }
            if (!snapshot.hasData) {
              return const SizedBox(
                height: 52,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final (rate: rate, date: date) = snapshot.requireData;
            final inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
            return Text(
              '${_formatPrice(amount, currency)} ≈ ${inr.format(amount * rate)}'
              '${date == null ? '' : '\n\n1 $currency = ₹$rate\nFrankfurter reference rate dated $date'}',
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.rate != null;
    final currency = _country?.currencyCode;
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text(editing ? 'Edit country price' : 'Add country price'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (editing)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_country!.name),
                    )
                  else
                    CountryDropdown(
                      apiClient: context.read<ApiClient>(),
                      countries: widget.countries,
                      isRequired: true,
                      enabled: !_saving,
                      onChanged: (code) {
                        final selected = widget.countries.firstWhere(
                          (country) => country.code == code,
                        );
                        if (selected.currencyCode != _country?.currencyCode) {
                          _price.clear();
                        }
                        setState(() => _country = selected);
                      },
                    ),
                  if (editing && widget.rate!.currencyCode != currency)
                    Text(
                      'Previous price: ${_formatPrice(widget.rate!.price, widget.rate!.currencyCode)}',
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _price,
                    enabled: !_saving && currency != null,
                    decoration: InputDecoration(
                      labelText: currency == null
                          ? 'Price'
                          : 'Price in $currency',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.currency_exchange),
                        tooltip: 'Convert to INR',
                        onPressed: _saving || currency == null
                            ? null
                            : _showConversion,
                      ),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: _validatePrice,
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
            onPressed: _saving || currency == null ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}

Future<({double rate, String? date})> _inrQuote(String currency) async {
  if (currency == 'INR') return (rate: 1.0, date: null);
  final url = Uri.https('api.frankfurter.dev', '/v2/rate/$currency/INR');
  final response = await http.get(url).timeout(const Duration(seconds: 10));
  if (response.statusCode != 200) throw StateError('Exchange rate unavailable');
  final quote = jsonDecode(response.body) as Map;
  final rate = (quote['rate'] as num).toDouble();
  final date = quote['date'] as String;
  if (!rate.isFinite || rate <= 0 || DateTime.tryParse(date) == null) {
    throw StateError('Invalid exchange rate');
  }
  return (rate: rate, date: date);
}
