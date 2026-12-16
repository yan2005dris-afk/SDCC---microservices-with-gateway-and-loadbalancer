import 'package:dio/dio.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/core/network/error_mapper.dart';
import 'package:sdcc_mobile/data/models/product.dart';

/// Lecturas remotas del catálogo (`inventory-service` a través del Gateway).
///
/// No contiene lógica de negocio: solo habla HTTP y traduce la respuesta al
/// modelo local.
abstract class ProductApi {
  /// Catálogo completo del backend (recorriendo todas las páginas si las hay).
  Future<List<Product>> fetchProducts();
}

/// Implementación sobre un [Dio] inyectado.
class DioProductApi implements ProductApi {
  DioProductApi(this._dio);

  final Dio _dio;

  /// Ruta del catálogo en el Gateway.
  static const catalogPath = '/api/inventory';

  /// Tamaño de página pedido (el máximo por defecto del backend es 100).
  static const pageSize = 100;

  /// Tope de seguridad para no recorrer páginas sin fin.
  static const maxPages = 100;

  @override
  Future<List<Product>> fetchProducts() async {
    final products = <Product>[];
    var page = 0;
    while (true) {
      final result = await _fetchPage(page);
      products.addAll(result.items);
      if (!result.hasNext || page + 1 >= maxPages) break;
      page++;
    }
    return products;
  }

  Future<_CatalogPage> _fetchPage(int page) async {
    try {
      final response = await _dio.get<Object?>(
        catalogPath,
        queryParameters: {'page': page, 'size': pageSize},
      );
      return _CatalogPage.parse(response.data);
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }
}

/// Página del sobre `{content, totalPages, currentPage, ...}`.
class _CatalogPage {
  const _CatalogPage({required this.items, required this.hasNext});

  factory _CatalogPage.parse(Object? data) {
    // Sobre paginado documentado.
    if (data is Map) {
      final rawItems = data['content'];
      if (rawItems is! List) {
        throw const ServerException(
          message: 'El catálogo llegó en un formato inesperado.',
        );
      }
      final currentPage = _asInt(data['currentPage']) ?? 0;
      final totalPages = _asInt(data['totalPages']) ?? (currentPage + 1);
      return _CatalogPage(
        items: _toProducts(rawItems),
        hasNext: currentPage + 1 < totalPages,
      );
    }
    // Tolerancia: lista plana (sin paginación).
    if (data is List) {
      return _CatalogPage(items: _toProducts(data), hasNext: false);
    }
    throw const ServerException(
      message: 'El catálogo llegó en un formato inesperado.',
    );
  }

  final List<Product> items;
  final bool hasNext;

  static List<Product> _toProducts(List<dynamic> rawItems) => [
    for (final item in rawItems)
      if (item is Map) Product.fromJson(Map<String, dynamic>.from(item)),
  ];

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}
