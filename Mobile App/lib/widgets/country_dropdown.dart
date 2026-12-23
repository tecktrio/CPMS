import 'package:flutter/material.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';

typedef CountryOption = ({
  String code,
  String name,
  String? currencyCode,
  int? currencyDecimals,
});

Future<List<CountryOption>> loadCountries(ApiClient apiClient) async {
  final data = await apiClient.get(ApiConstants.countries) as List;
  return [
    for (final country in data)
      (
        code: country['code'] as String,
        name: country['name'] as String,
        currencyCode: country['currency_code'] as String?,
        currencyDecimals: (country['currency_decimals'] as num?)?.toInt(),
      ),
  ];
}

class CountryDropdown extends StatefulWidget {
  const CountryDropdown({
    super.key,
    required this.apiClient,
    required this.onChanged,
    this.initialCode,
    this.countries,
    this.emptyLabel = 'No country',
    this.isRequired = false,
    this.enabled = true,
  });

  final ApiClient apiClient;
  final ValueChanged<String?> onChanged;
  final String? initialCode;
  final List<CountryOption>? countries;
  final String emptyLabel;
  final bool isRequired;
  final bool enabled;

  @override
  State<CountryDropdown> createState() => _CountryDropdownState();
}

class _CountryDropdownState extends State<CountryDropdown> {
  late Future<List<CountryOption>> _countries = widget.countries == null
      ? loadCountries(widget.apiClient)
      : Future.value(widget.countries);

  Future<String?> _pickCountry(
    List<CountryOption> countries,
    String? selected,
  ) {
    var query = '';
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final matches = countries.where((country) {
            return country.name.toLowerCase().contains(query) ||
                country.code.toLowerCase() == query;
          }).toList();
          return AlertDialog(
            title: const Text('Select country'),
            content: SizedBox(
              width: 400,
              height: 360,
              child: Column(
                children: [
                  TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Search countries',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (value) => setDialogState(
                      () => query = value.trim().toLowerCase(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: matches.isEmpty && query.isNotEmpty
                        ? const Center(child: Text('No matching countries'))
                        : ListView(
                            children: [
                              if (!widget.isRequired && query.isEmpty)
                                ListTile(
                                  title: Text(widget.emptyLabel),
                                  onTap: () => Navigator.pop(context, ''),
                                ),
                              for (final country in matches)
                                ListTile(
                                  title: Text(country.name),
                                  selected: selected == country.code,
                                  onTap: () =>
                                      Navigator.pop(context, country.code),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _countries,
      builder: (context, snapshot) {
        final countries = snapshot.data ?? const <CountryOption>[];
        final loading = snapshot.connectionState != ConnectionState.done;
        final names = {
          for (final country in countries) country.code: country.name,
        };
        final enabled = widget.enabled && countries.isNotEmpty;
        return FormField<String>(
          key: ValueKey(loading),
          initialValue: names.containsKey(widget.initialCode)
              ? widget.initialCode
              : null,
          builder: (field) => InkWell(
            onTap: enabled
                ? () async {
                    final code = await _pickCountry(countries, field.value);
                    if (!mounted || !field.mounted || code == null) return;
                    final value = code.isEmpty ? null : code;
                    field.didChange(value);
                    widget.onChanged(value);
                  }
                : null,
            child: InputDecorator(
              isEmpty: field.value == null && widget.isRequired,
              decoration: InputDecoration(
                enabled: enabled,
                labelText: 'Country',
                helperText: loading ? 'Loading countries…' : null,
                errorText: snapshot.hasError
                    ? 'Could not load countries.'
                    : field.errorText,
                suffixIcon: snapshot.hasError
                    ? IconButton(
                        tooltip: 'Retry loading countries',
                        onPressed: () => setState(
                          () => _countries = loadCountries(widget.apiClient),
                        ),
                        icon: const Icon(Icons.refresh),
                      )
                    : const Icon(Icons.arrow_drop_down),
              ),
              child: Text(
                names[field.value] ??
                    (widget.isRequired ? '' : widget.emptyLabel),
              ),
            ),
          ),
          validator: (value) =>
              widget.isRequired && value == null ? 'Select a country.' : null,
        );
      },
    );
  }
}
