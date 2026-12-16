import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/data/repositories/product_repository.dart';
import 'package:sdcc_mobile/features/catalog/application/catalog_providers.dart';
import 'package:sdcc_mobile/features/catalog/presentation/catalog_screen.dart';
import 'package:sdcc_mobile/features/catalog/presentation/product_detail_screen.dart';

/// Productos de ejemplo compartidos por los tests del catálogo.
const laptop = Product(
  productCode: 'PROD-001',
  name: 'Laptop Pro 16',
  description: 'Laptop de 16 pulgadas',
  stock: 18,
  unitPrice: 1899.99,
);

const keyboard = Product(
  productCode: 'PROD-002',
  name: 'Teclado mecánico',
  stock: 5,
  unitPrice: 49.99,
);

/// Repositorio falso: emite el estado actual y luego cada cambio del test.
class FakeProductRepository implements ProductRepository {
  FakeProductRepository({ProductsState? initial, this.refreshedState})
    : _current = initial ?? const ProductsState();

  ProductsState _current;
  final _updates = StreamController<ProductsState>.broadcast();

  /// Estado que se emite al llamar a [refresh]; `null` deja todo igual.
  ProductsState? refreshedState;

  /// Error que lanza [refresh] (el repositorio real no lo hace, pero la UI
  /// debe sobrevivir a un fallo inesperado).
  Object? refreshError;

  /// Si no es `null`, [watchProducts] falla al suscribirse.
  Object? watchError;

  int watchCalls = 0;
  int refreshCalls = 0;

  @override
  Stream<ProductsState> watchProducts() async* {
    watchCalls++;
    final failure = watchError;
    if (failure != null) throw failure;
    yield _current;
    yield* _updates.stream;
  }

  @override
  Future<void> refresh() async {
    refreshCalls++;
    final error = refreshError;
    if (error != null) throw error;
    final next = refreshedState;
    if (next != null) emit(next);
  }

  /// Simula un cambio en la caché o un refresco remoto.
  void emit(ProductsState state) {
    _current = state;
    _updates.add(state);
  }

  Future<void> dispose() => _updates.close();
}

/// Conectividad falsa: estado actual más emisiones cuando el test lo pide.
class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService([ConnectionStatus initial = ConnectionStatus.online])
    : _current = initial;

  ConnectionStatus _current;
  final _changes = StreamController<ConnectionStatus>.broadcast();

  @override
  ConnectionStatus get current => _current;

  @override
  Stream<ConnectionStatus> get changes => _changes.stream;

  @override
  Future<ConnectionStatus> checkNow() async => _current;

  void emit(ConnectionStatus status) {
    _current = status;
    _changes.add(status);
  }

  Future<void> dispose() => _changes.close();
}

/// App mínima del catálogo con repositorio y conectividad inyectados.
Widget buildCatalogApp({
  required ProductRepository repository,
  ConnectivityService? connectivity,
}) {
  return ProviderScope(
    overrides: [
      productRepositoryProvider.overrideWithValue(AsyncValue.data(repository)),
      catalogConnectivityServiceProvider.overrideWithValue(
        connectivity ?? FakeConnectivityService(),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: CatalogScreen()),
    ),
  );
}

/// App mínima del detalle con el estado del catálogo ya resuelto.
Widget buildDetailApp({
  required String productCode,
  AsyncValue<ProductsState>? state,
  OnAddToCart? onAddToCart,
}) {
  return ProviderScope(
    overrides: [
      productsStateProvider.overrideWithValue(
        state ?? AsyncValue.data(const ProductsState()),
      ),
      if (onAddToCart != null)
        onAddToCartProvider.overrideWithValue(onAddToCart),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: ProductDetailScreen(productCode: productCode)),
    ),
  );
}
