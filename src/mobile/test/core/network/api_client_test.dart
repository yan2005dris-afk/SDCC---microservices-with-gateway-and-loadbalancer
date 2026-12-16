import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/network/api_client.dart';
import 'package:sdcc_mobile/core/network/safe_log_interceptor.dart';
import 'package:sdcc_mobile/core/network/token_interceptor.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';

class _FakeTokenStore implements TokenStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String token) async {}

  @override
  Future<void> clear() async {}
}

void main() {
  test('createApiClient configura base URL, timeouts e interceptores', () {
    final dio = createApiClient(
      tokenStore: _FakeTokenStore(),
      baseUrl: 'http://test.local:8080',
      enableLogging: false,
    );

    expect(dio.options.baseUrl, 'http://test.local:8080');
    expect(dio.options.connectTimeout, const Duration(seconds: 5));
    expect(dio.options.receiveTimeout, const Duration(seconds: 30));
    expect(dio.interceptors.whereType<TokenInterceptor>(), hasLength(1));
    expect(dio.interceptors.whereType<SafeLogInterceptor>(), hasLength(1));
  });
}
