/// Default runtime configuration for backend connectivity.
///
/// API tokens are NEVER hardcoded in source; users configure or supply them
/// via secure storage or `--dart-define`.
abstract final class BackendDefaults {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  static const Duration requestTimeout = Duration(seconds: 8);
  static const Duration commandExecutionTimeout = Duration(seconds: 65);
}

class BackendConnectionConfig {
  final String baseUrl;
  final String apiToken;

  const BackendConnectionConfig({
    required this.baseUrl,
    required this.apiToken,
  });

  bool get hasToken => apiToken.trim().isNotEmpty;

  BackendConnectionConfig copyWith({
    String? baseUrl,
    String? apiToken,
  }) {
    return BackendConnectionConfig(
      baseUrl: baseUrl ?? this.baseUrl,
      apiToken: apiToken ?? this.apiToken,
    );
  }
}
