import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferencesをラップするRepository
class PreferencesRepository {
  SharedPreferences? _prefs;

  /// SharedPreferencesインスタンス取得
  Future<SharedPreferences> getInstance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  /// SharedPreferencesに保存されているすべての値を取得
  Future<Map<String, Object?>> getAll() async {
    final prefs = await getInstance();
    return <String, Object?>{
      for (final key in prefs.getKeys()) key: prefs.get(key),
    };
  }

  /// バックアップから復元するため、既存値を置き換えてすべての値を保存
  Future<void> replaceAll(Map<String, Object?> values) async {
    final prefs = await getInstance();
    if (!await prefs.clear()) {
      throw StateError('既存の設定を削除できませんでした');
    }
    for (final entry in values.entries) {
      final value = entry.value;
      final saved = switch (value) {
        final bool boolValue => await prefs.setBool(entry.key, boolValue),
        final int intValue => await prefs.setInt(entry.key, intValue),
        final double doubleValue => await prefs.setDouble(
          entry.key,
          doubleValue,
        ),
        final String stringValue => await prefs.setString(
          entry.key,
          stringValue,
        ),
        final List<String> listValue => await prefs.setStringList(
          entry.key,
          listValue,
        ),
        _ => throw FormatException(
          '未対応の設定値です: ${entry.key} (${value.runtimeType})',
        ),
      };
      if (!saved) {
        throw StateError('設定を保存できませんでした: ${entry.key}');
      }
    }
  }

  /// Int値を保存
  Future<bool> setInt(String key, int value) async {
    final prefs = await getInstance();
    return prefs.setInt(key, value);
  }

  /// Double値を保存
  Future<bool> setDouble(String key, double value) async {
    final prefs = await getInstance();
    return prefs.setDouble(key, value);
  }

  /// String値を保存
  Future<bool> setString(String key, String value) async {
    final prefs = await getInstance();
    return prefs.setString(key, value);
  }

  /// StringList値を保存
  Future<bool> setStringList(String key, List<String> value) async {
    final prefs = await getInstance();
    return prefs.setStringList(key, value);
  }

  /// Bool値を保存
  // ignore: avoid_positional_boolean_parameters
  Future<bool> setBool(String key, bool value) async {
    final prefs = await getInstance();
    return prefs.setBool(key, value);
  }

  /// Int値を取得
  Future<int?> getInt(String key) async {
    final prefs = await getInstance();
    return prefs.getInt(key);
  }

  /// Double値を取得
  Future<double?> getDouble(String key) async {
    final prefs = await getInstance();
    return prefs.getDouble(key);
  }

  /// String値を取得
  Future<String?> getString(String key) async {
    final prefs = await getInstance();
    return prefs.getString(key);
  }

  /// StringList値を取得
  Future<List<String>?> getStringList(String key) async {
    final prefs = await getInstance();
    return prefs.getStringList(key);
  }

  /// Bool値を取得
  Future<bool?> getBool(String key) async {
    final prefs = await getInstance();
    return prefs.getBool(key);
  }
}
