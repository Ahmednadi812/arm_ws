import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:voice_robot_arm/src/core/config/backend_config.dart';

abstract interface class SettingsRepository {
  Future<BackendConnectionConfig> loadConnectionConfig();
  Future<void> saveConnectionConfig(BackendConnectionConfig config);
}

class SecureSettingsRepository implements SettingsRepository {
  static const _baseUrlKey = 'backend_base_url';
  static const _apiTokenKey = 'backend_api_token';

  final FlutterSecureStorage _storage;

  const SecureSettingsRepository([
    this._storage = const FlutterSecureStorage(),
  ]);

  @override
  Future<BackendConnectionConfig> loadConnectionConfig() async {
    final storedUrl = await _storage.read(key: _baseUrlKey);
    final storedToken = await _storage.read(key: _apiTokenKey);
    return BackendConnectionConfig(
      baseUrl: (storedUrl != null && storedUrl.trim().isNotEmpty)
          ? storedUrl.trim()
          : BackendDefaults.apiBaseUrl,
      apiToken: storedToken ?? '',
    );
  }

  @override
  Future<void> saveConnectionConfig(BackendConnectionConfig config) async {
    await _storage.write(key: _baseUrlKey, value: config.baseUrl.trim());
    await _storage.write(key: _apiTokenKey, value: config.apiToken.trim());
  }
}
