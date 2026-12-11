import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/red.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../../cotizaciones/presentation/cotizaciones_providers.dart';
import '../../solicitudes/presentation/solicitudes_providers.dart';
import '../data/pedidos_repository_impl.dart';
import '../domain/pedido.dart';

final pedidosRepositoryProvider = Provider<PedidosRepository>(
  (ref) => PedidosRepositoryImpl(ref.watch(apiClientProvider)),
);

/// Filtros (estado y rango de la fecha de entrega) y página de la lista.
class FiltroPedidos {
  const FiltroPedidos({
    this.estado,
    this.entregaDesde,
    this.entregaHasta,
    this.pagina = 1,
  });

  final EstadoPedido? estado;
  final DateTime? entregaDesde;
  final DateTime? entregaHasta;
  final int pagina;

  bool get sinFiltros =>
      estado == null && entregaDesde == null && entregaHasta == null;
}

class FiltroPedidosNotifier extends Notifier<FiltroPedidos> {
  @override
  FiltroPedidos build() => const FiltroPedidos();

  /// Al cambiar un filtro se vuelve a la página 1.
  void filtrarPorEstado(EstadoPedido? estado) {
    state = FiltroPedidos(
      estado: estado,
      entregaDesde: state.entregaDesde,
      entregaHasta: state.entregaHasta,
    );
  }

  void filtrarPorEntrega(DateTime? desde, DateTime? hasta) {
    state = FiltroPedidos(
      estado: state.estado,
      entregaDesde: desde,
      entregaHasta: hasta,
    );
  }

  void irAPagina(int pagina) {
    state = FiltroPedidos(
      estado: state.estado,
      entregaDesde: state.entregaDesde,
      entregaHasta: state.entregaHasta,
      pagina: pagina,
    );
  }
}

final filtroPedidosProvider =
    NotifierProvider<FiltroPedidosNotifier, FiltroPedidos>(
      FiltroPedidosNotifier.new,
    );

/// Lista paginada de pedidos, ordenada por el servidor por fecha de entrega.
class PedidosController extends AsyncNotifier<Paginado<PedidoResumen>> {
  static const porPagina = 20;

  @override
  Future<Paginado<PedidoResumen>> build() {
    final f = ref.watch(filtroPedidosProvider);
    return ref
        .watch(pedidosRepositoryProvider)
        .listar(
          pagina: f.pagina,
          porPagina: porPagina,
          estado: f.estado,
          entregaDesde: f.entregaDesde,
          entregaHasta: f.entregaHasta,
        );
  }

  Future<void> recargar() async => ref.invalidateSelf();
}

final pedidosControllerProvider =
    AsyncNotifierProvider<PedidosController, Paginado<PedidoResumen>>(
      PedidosController.new,
      retry: (_, _) => null,
    );

final pedidoDetalleProvider = FutureProvider.autoDispose
    .family<PedidoDetalle, String>(
      (ref, id) => ref.watch(pedidosRepositoryProvider).obtener(id),
      retry: (_, _) => null,
    );

/// Vuelve a pedir el pedido y su lista.
void recargarPedido(WidgetRef ref, String id) {
  ref
    ..invalidate(pedidoDetalleProvider(id))
    ..invalidate(pedidosControllerProvider);
}

/// Tras crear un pedido: la lista de pedidos, las cotizaciones y las
/// solicitudes muestran ahora el pedido vinculado.
void recargarTrasConvertir(WidgetRef ref) {
  ref
    ..invalidate(pedidosControllerProvider)
    ..invalidate(cotizacionesControllerProvider)
    ..invalidate(solicitudesControllerProvider);
}
