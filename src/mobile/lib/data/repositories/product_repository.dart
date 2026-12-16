import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';

/// Estado del catálogo emitido por [ProductRepository.watchProducts].
class ProductsState {
  const ProductsState({
    this.items = const [],
    this.source = DataSource.cache,
    this.lastUpdatedAt,
  });

  /// Productos en caché (o los últimos traídos del backend).
  final List<Product> items;

  /// De dónde salieron los datos del último refresco.
  final DataSource source;

  /// Última sincronización con el backend (de `sync_metadata`), o `null` si
  /// nunca se sincronizó.
  final DateTime? lastUpdatedAt;

  bool get isEmpty => items.isEmpty;
}

/// Contrato congelado del catálogo (docs/plan/mobile/README.md).
abstract class ProductRepository {
  /// Emite primero la caché y luego la refresca en segundo plano.
  Stream<ProductsState> watchProducts();

  /// Fuerza un intento de refresco remoto.
  Future<void> refresh();
}
