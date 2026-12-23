import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/red.dart';
import '../../avisos/presentation/avisos_providers.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../../pedidos/presentation/pedidos_providers.dart';
import '../data/pagos_repository_impl.dart';
import '../domain/pago.dart';

final pagosRepositoryProvider = Provider<PagosRepository>(
  (ref) => PagosRepositoryImpl(ref.watch(apiClientProvider)),
);

/// Configuración de pagos (cuenta, anticipo, plazo y política).
class ConfiguracionPagosController extends AsyncNotifier<ConfiguracionPagos> {
  @override
  Future<ConfiguracionPagos> build() =>
      ref.watch(pagosRepositoryProvider).obtenerConfiguracion();

  /// Guarda y deja la respuesta del servidor como estado.
  Future<ConfiguracionPagos> guardar(DatosConfiguracionPagos datos) async {
    final nueva = await ref
        .read(pagosRepositoryProvider)
        .guardarConfiguracion(datos);
    state = AsyncData(nueva);
    return nueva;
  }

  Future<void> recargar() async => ref.invalidateSelf();
}

final configuracionPagosProvider =
    AsyncNotifierProvider<ConfiguracionPagosController, ConfiguracionPagos>(
      ConfiguracionPagosController.new,
      retry: (_, _) => null,
    );

/// Filtros (estado y tipo) y página de la bandeja. Por defecto, los pagos
/// por revisar.
class FiltroPagos {
  const FiltroPagos({
    this.estado = EstadoPago.pendienteRevision,
    this.tipo,
    this.pagina = 1,
  });

  final EstadoPago? estado;
  final TipoPago? tipo;
  final int pagina;

  bool get porRevisar => estado == EstadoPago.pendienteRevision && tipo == null;
}

class FiltroPagosNotifier extends Notifier<FiltroPagos> {
  @override
  FiltroPagos build() => const FiltroPagos();

  /// Al cambiar un filtro se vuelve a la página 1.
  void filtrarPorEstado(EstadoPago? estado) =>
      state = FiltroPagos(estado: estado, tipo: state.tipo);

  void filtrarPorTipo(TipoPago? tipo) =>
      state = FiltroPagos(estado: state.estado, tipo: tipo);

  void irAPagina(int pagina) => state = FiltroPagos(
    estado: state.estado,
    tipo: state.tipo,
    pagina: pagina,
  );

  /// Vuelve al filtro por defecto «Por revisar» (desde los avisos).
  void porRevisar() => state = const FiltroPagos();
}

final filtroPagosProvider = NotifierProvider<FiltroPagosNotifier, FiltroPagos>(
  FiltroPagosNotifier.new,
);

/// Pago que la bandeja debe abrir al cargar (lo pide un aviso [RF-20]). La
/// bandeja lo consume una sola vez.
class PagoPorAbrirNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void abrir(String id) => state = id;

  void consumir() => state = null;
}

final pagoPorAbrirProvider = NotifierProvider<PagoPorAbrirNotifier, String?>(
  PagoPorAbrirNotifier.new,
);

/// Bandeja paginada (con «Por revisar», lo más antiguo primero).
class BandejaPagosController extends AsyncNotifier<Paginado<PagoBandeja>> {
  static const porPagina = 20;

  @override
  Future<Paginado<PagoBandeja>> build() {
    final f = ref.watch(filtroPagosProvider);
    return ref
        .watch(pagosRepositoryProvider)
        .listar(
          pagina: f.pagina,
          porPagina: porPagina,
          estado: f.estado,
          tipo: f.tipo,
        );
  }

  Future<void> recargar() async => ref.invalidateSelf();
}

final bandejaPagosProvider =
    AsyncNotifierProvider<BandejaPagosController, Paginado<PagoBandeja>>(
      BandejaPagosController.new,
      retry: (_, _) => null,
    );

/// Pagos de un pedido (`GET /admin/pedidos/:id/pago`).
final pagoPedidoProvider = FutureProvider.autoDispose
    .family<PagoPedido, String>(
      (ref, id) => ref.watch(pagosRepositoryProvider).pagoDePedido(id),
      retry: (_, _) => null,
    );

/// Enlace temporal del comprobante de un pago.
final comprobanteProvider = FutureProvider.autoDispose
    .family<EnlaceComprobante, String>(
      (ref, id) => ref.watch(pagosRepositoryProvider).comprobante(id),
      retry: (_, _) => null,
    );

/// Tras registrar, confirmar o rechazar un pago: la bandeja, los pagos del
/// pedido y el pedido (su `ocupaAgenda` y su resumen cambian).
void recargarPagos(WidgetRef ref, {String? pedidoId}) {
  ref.invalidate(bandejaPagosProvider);
  // Un comprobante revisado deja de ser un aviso [RF-20].
  recargarAvisos(ref);
  if (pedidoId != null) {
    ref.invalidate(pagoPedidoProvider(pedidoId));
    recargarPedido(ref, pedidoId);
  } else {
    ref
      ..invalidate(pagoPedidoProvider)
      ..invalidate(pedidoDetalleProvider)
      ..invalidate(pedidosControllerProvider);
  }
}
