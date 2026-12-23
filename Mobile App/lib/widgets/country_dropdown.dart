import 'package:flutter/material.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';

class CountryDropdown extends StatefulWidget {
  const CountryDropdown({
    super.key,
    required this.apiClient,
    required this.onChanged,
    this.initialCode,
    this.isRequired = false,
    this.enabled = true,
  });

  final ApiClient apiClient;
  final ValueChanged<String?> onChanged;
  final String? initialCode;
  final bool isRequired;
  final bool enabled;

  @override
  State<CountryDropdown> createState() => _CountryDropdownState();
}

class _CountryDropdownState extends State<CountryDropdown> {
  late Future<List<dynamic>> _countries = _load();

  Future<List<dynamic>> _load() async =>
      await widget.apiClient.get(ApiConstants.countries) as List;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _countries,
      builder: (context, snapshot) {
        final countries = snapshot.data ?? [];
        final loading = snapshot.connectionState != ConnectionState.done;
        final initialCode =
            countries.any((country) => country['code'] == widget.initialCode)
            ? widget.initialCode
            : null;
        return DropdownButtonFormField<String>(
          key: ValueKey(loading),
          initialValue: initialCode,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Country',
            helperText: loading ? 'Loading countries…' : null,
            errorText: snapshot.hasError ? 'Could not load countries.' : null,
            suffixIcon: snapshot.hasError
                ? IconButton(
                    tooltip: 'Retry loading countries',
                    onPressed: () => setState(() => _countries = _load()),
                    icon: const Icon(Icons.refresh),
                  )
                : null,
          ),
          items: [
            if (!widget.isRequired)
              const DropdownMenuItem(value: '', child: Text('No country')),
            for (final country in countries)
              DropdownMenuItem<String>(
                value: country['code'] as String,
                child: Text(
                  country['name'] as String,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: widget.enabled && countries.isNotEmpty
              ? (value) => widget.onChanged(value == '' ? null : value)
              : null,
          validator: (value) =>
              widget.isRequired && (value == null || value.isEmpty)
              ? 'Select a country.'
              : null,
        );
      },
    );
  }
}
