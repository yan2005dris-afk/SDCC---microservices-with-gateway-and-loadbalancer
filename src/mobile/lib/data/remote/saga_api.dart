import 'package:dio/dio.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/core/network/error_mapper.dart';
import 'package:sdcc_mobile/data/models/saga.dart';

/// Consulta remota del estado de la Saga de un pedido.
abstract class SagaApi {
  /// Estado persistido de la Saga de [orderNumber].
  Future<Saga> fetchSaga(String orderNumber);
}

/// Implementación sobre un [Dio] inyectado.
class DioSagaApi implements SagaApi {
  DioSagaApi(this._dio);

  final Dio _dio;

  /// Ruta del estado de la Saga en el Gateway.
  static String sagaPath(String orderNumber) =>
      '/api/orders/${Uri.encodeComponent(orderNumber)}/saga';

  @override
  Future<Saga> fetchSaga(String orderNumber) async {
    try {
      final response = await _dio.get<Object?>(sagaPath(orderNumber));
      final data = response.data;
      if (data is! Map) {
        throw const ServerException(
          message: 'El estado de la Saga llegó en un formato inesperado.',
        );
      }
      return Saga.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }
}
