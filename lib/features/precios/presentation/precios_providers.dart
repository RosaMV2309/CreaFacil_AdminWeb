import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/red.dart';
import '../data/configuracion_precios_repository_impl.dart';
import '../domain/configuracion_precios.dart';

final configuracionPreciosRepositoryProvider =
    Provider<ConfiguracionPreciosRepository>(
      (ref) => ConfiguracionPreciosRepositoryImpl(ref.watch(apiClientProvider)),
    );

/// Configuración vigente e historial [RF-08]. `null` si aún no hay vigente.
class PreciosController extends AsyncNotifier<ConfiguracionPrecios?> {
  @override
  Future<ConfiguracionPrecios?> build() =>
      ref.watch(configuracionPreciosRepositoryProvider).obtener();

  /// Envía los valores. Con 201 la respuesta ya trae la vigente y el
  /// historial actualizados y se muestran; con 200 (`creada: false`) no
  /// cambia nada.
  Future<ResultadoGuardarPrecios> guardar(DatosPrecios datos) async {
    final resultado = await ref
        .read(configuracionPreciosRepositoryProvider)
        .guardar(datos);
    state = AsyncData(resultado.configuracion);
    return resultado;
  }

  Future<void> recargar() async => ref.invalidateSelf();
}

final preciosControllerProvider =
    AsyncNotifierProvider<PreciosController, ConfiguracionPrecios?>(
      PreciosController.new,
      retry: (_, _) => null,
    );
