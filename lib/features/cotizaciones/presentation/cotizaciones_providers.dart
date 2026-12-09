import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/red.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../data/cotizaciones_repository_impl.dart';
import '../domain/cotizacion.dart';

final cotizacionesRepositoryProvider = Provider<CotizacionesRepository>(
  (ref) => CotizacionesRepositoryImpl(ref.watch(apiClientProvider)),
);

/// Opciones del filtro por estado de la lista (Todas = sin filtro).
enum FiltroEstadoCotizacion {
  todas(null, 'Todas'),
  pendiente(EstadoCotizacion.pendiente, 'Pendiente'),
  enviada(EstadoCotizacion.enviada, 'Enviada'),
  aceptada(EstadoCotizacion.aceptada, 'Aceptada'),
  rechazada(EstadoCotizacion.rechazada, 'Rechazada');

  const FiltroEstadoCotizacion(this.estado, this.etiqueta);

  final EstadoCotizacion? estado;
  final String etiqueta;
}

/// Filtro y página de la lista de cotizaciones.
class FiltroCotizaciones {
  const FiltroCotizaciones({
    this.estado = FiltroEstadoCotizacion.todas,
    this.pagina = 1,
  });

  final FiltroEstadoCotizacion estado;
  final int pagina;
}

class FiltroCotizacionesNotifier extends Notifier<FiltroCotizaciones> {
  @override
  FiltroCotizaciones build() => const FiltroCotizaciones();

  /// Al cambiar el estado se vuelve a la página 1.
  void filtrarPorEstado(FiltroEstadoCotizacion estado) {
    state = FiltroCotizaciones(estado: estado);
  }

  void irAPagina(int pagina) {
    state = FiltroCotizaciones(estado: state.estado, pagina: pagina);
  }
}

final filtroCotizacionesProvider =
    NotifierProvider<FiltroCotizacionesNotifier, FiltroCotizaciones>(
      FiltroCotizacionesNotifier.new,
    );

/// Lista paginada de cotizaciones de todos los clientes [RF-09].
class CotizacionesController
    extends AsyncNotifier<Paginado<CotizacionResumen>> {
  static const porPagina = 20;

  @override
  Future<Paginado<CotizacionResumen>> build() {
    final filtro = ref.watch(filtroCotizacionesProvider);
    return ref
        .watch(cotizacionesRepositoryProvider)
        .listar(
          pagina: filtro.pagina,
          porPagina: porPagina,
          estado: filtro.estado.estado,
        );
  }

  Future<void> recargar() async => ref.invalidateSelf();
}

final cotizacionesControllerProvider =
    AsyncNotifierProvider<CotizacionesController, Paginado<CotizacionResumen>>(
      CotizacionesController.new,
      retry: (_, _) => null,
    );

/// Detalle con el desglose de una cotización [RF-09][RN-02]. Se pide de
/// nuevo cada vez que se abre.
final cotizacionDetalleProvider = FutureProvider.autoDispose
    .family<CotizacionDetalle, String>(
      (ref, id) => ref.watch(cotizacionesRepositoryProvider).obtener(id),
      retry: (_, _) => null,
    );

/// Vuelve a pedir el detalle y la lista al servidor (tras enviar o un 409).
void recargarCotizacion(WidgetRef ref, String id) {
  ref
    ..invalidate(cotizacionDetalleProvider(id))
    ..invalidate(cotizacionesControllerProvider);
}
