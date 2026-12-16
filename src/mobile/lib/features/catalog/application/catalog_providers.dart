import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/connectivity/connectivity_service.dart';
import 'package:sdcc_mobile/data/local/product_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/data/remote/product_api.dart';
import 'package:sdcc_mobile/data/repositories/product_repository.dart';
import 'package:sdcc_mobile/data/repositories/product_repository_impl.dart';
import 'package:sdcc_mobile/features/cart/application/cart_controller.dart';

/// DAO de productos sobre la base local compartida de la app.
///
/// La base se abre de forma perezosa: el provider espera la conexión y el
/// resto de la feature consume el DAO ya listo.
final productDaoProvider = FutureProvider<ProductDao>((ref) async {
  final appDatabase = ref.watch(appDatabaseProvider);
  return ProductDao(await appDatabase.database);
});

/// Repositorio del catálogo: caché de SQLite primero y refresco al Gateway.
///
/// Es la única construcción del repositorio en la app; los tests lo
/// sobreescriben con un doble para no tocar base de datos ni red.
final productRepositoryProvider = FutureProvider<ProductRepository>((
  ref,
) async {
  final dio = ref.watch(dioProvider);
  final products = await ref.watch(productDaoProvider.future);
  final repository = ProductRepositoryImpl(
    products: products,
    syncMetadata: SyncMetadataDao(products.database, changes: products.changes),
    remoteApi: DioProductApi(dio),
  );
  ref.onDispose(() => unawaited(repository.dispose()));
  return repository;
});

/// Estado del catálogo (productos, origen y última actualización).
///
/// Mientras el repositorio se construye el stream está vacío y el provider
/// queda en carga; cuando está listo se reenvía su stream completo (caché
/// primero, refresco remoto después).
final productsStateProvider = StreamProvider<ProductsState>((ref) {
  final repository = ref.watch(productRepositoryProvider);
  return repository.when(
    data: (value) => value.watchProducts(),
    loading: () => const Stream<ProductsState>.empty(),
    error: (error, stackTrace) =>
        Stream<ProductsState>.error(error, stackTrace),
  );
});

/// Estado de red del dispositivo y del backend.
final catalogConnectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final service = DefaultConnectivityService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// Stream del estado de conectividad empezando por el último conocido.
final catalogConnectionStatusProvider = StreamProvider<ConnectionStatus>((ref) {
  final service = ref.watch(catalogConnectivityServiceProvider);
  return Stream<ConnectionStatus>.multi((controller) {
    controller.add(service.current);
    final subscription = service.changes.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
  });
});

/// Acción de «Agregar al carrito» desde el detalle de producto.
typedef OnAddToCart = Future<void> Function(Product product, int quantity);

/// Punto de integración con el carrito (W4).
///
/// Delega en [cartControllerProvider], pero se expone como provider propio
/// para que la pantalla de producto se pruebe con un doble sin almacén ni
/// preferencias reales.
final onAddToCartProvider = Provider<OnAddToCart>((ref) {
  return (product, quantity) => ref
      .read(cartControllerProvider.notifier)
      .add(product, quantity: quantity);
});
