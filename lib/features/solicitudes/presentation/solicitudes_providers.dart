import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/red.dart';
import '../../avisos/presentation/avisos_providers.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../../cotizaciones/domain/cotizacion.dart';
import '../../cotizaciones/presentation/cotizaciones_providers.dart';
import '../data/solicitudes_repository_impl.dart';
import '../domain/solicitud.dart';

final solicitudesRepositoryProvider = Provider<SolicitudesRepository>(
  (ref) => SolicitudesRepositoryImpl(ref.watch(apiClientProvider)),
);

/// Filtro y página de la lista de solicitudes (estado `null` = todas).
class FiltroSolicitudes {
  const FiltroSolicitudes({this.estado, this.pagina = 1});

  final EstadoCotizacion? estado;
  final int pagina;
}

class FiltroSolicitudesNotifier extends Notifier<FiltroSolicitudes> {
  @override
  FiltroSolicitudes build() => const FiltroSolicitudes();

  /// Al cambiar el estado se vuelve a la página 1.
  void filtrarPorEstado(EstadoCotizacion? estado) {
    state = FiltroSolicitudes(estado: estado);
  }

  void irAPagina(int pagina) {
    state = FiltroSolicitudes(estado: state.estado, pagina: pagina);
  }
}

final filtroSolicitudesProvider =
    NotifierProvider<FiltroSolicitudesNotifier, FiltroSolicitudes>(
      FiltroSolicitudesNotifier.new,
    );

/// Lista paginada de solicitudes de todos los clientes [RF-21].
class SolicitudesController extends AsyncNotifier<Paginado<SolicitudResumen>> {
  static const porPagina = 20;

  @override
  Future<Paginado<SolicitudResumen>> build() {
    final filtro = ref.watch(filtroSolicitudesProvider);
    return ref
        .watch(solicitudesRepositoryProvider)
        .listar(
          pagina: filtro.pagina,
          porPagina: porPagina,
          estado: filtro.estado,
        );
  }

  Future<void> recargar() async => ref.invalidateSelf();
}

final solicitudesControllerProvider =
    AsyncNotifierProvider<SolicitudesController, Paginado<SolicitudResumen>>(
      SolicitudesController.new,
      retry: (_, _) => null,
    );

/// Detalle de una solicitud; se pide de nuevo cada vez que se abre (los
/// enlaces de las imágenes son temporales).
final solicitudDetalleProvider = FutureProvider.autoDispose
    .family<SolicitudDetalle, String>(
      (ref, id) => ref.watch(solicitudesRepositoryProvider).obtener(id),
      retry: (_, _) => null,
    );

/// Vuelve a pedir la solicitud, su lista y las cotizaciones (responder crea
/// una cotización; convertir cambia su pedido).
void recargarSolicitud(WidgetRef ref, String id) {
  ref
    ..invalidate(solicitudDetalleProvider(id))
    ..invalidate(solicitudesControllerProvider)
    ..invalidate(cotizacionesControllerProvider);
  // Una solicitud respondida deja de ser un aviso [RF-20].
  recargarAvisos(ref);
}
