import 'package:shared_preferences/shared_preferences.dart';

class LastOpenedPo {
  LastOpenedPo({
    required String? account,
    required String? tenant,
    required String workspace,
  }) : _key = account == null || tenant == null
           ? null
           : 'cpms_last_po/$account/${Uri.encodeComponent(tenant)}/${Uri.encodeComponent(workspace)}';

  final String? _key;

  Future<String?> read() async {
    if (_key == null) return null;
    try {
      return (await SharedPreferences.getInstance()).getString(_key);
    } catch (_) {
      return null;
    }
  }

  Future<void> remember(String id) async {
    if (_key == null || id.isEmpty) return;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, id);
    } catch (_) {
      // The order can still be opened when local storage is unavailable.
    }
  }
}
