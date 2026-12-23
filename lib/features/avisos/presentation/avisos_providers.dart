import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/red.dart';
import '../data/avisos_repository_impl.dart';
import '../domain/avisos.dart';

final avisosRepositoryProvider = Provider<AvisosRepository>(
  (ref) => AvisosRepositoryImpl(ref.watch(apiClientProvider)),
);

/// Cada cuánto se vuelven a pedir los avisos mientras la campana está en
/// pantalla (se puede cambiar en las pruebas).
final intervaloAvisosProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 60),
);

/// Avisos de la administradora [RF-20]. Se refrescan:
///
/// - con un temporizador de un solo disparo por consulta (sin bucles): al
///   vencer invalida el estado y la nueva consulta programa el siguiente;
/// - al abrir el panel, al navegar y tras revisar un pago o responder una
///   solicitud ([recargarAvisos]).
///
/// Es `autoDispose`: al cerrar la sesión (la campana sale de pantalla) se
/// cancela el temporizador. Un 404 (API sin la ruta) no es un error: deja
/// [ResumenAvisos.noDisponible] y el panel sigue sin insignia.
class AvisosController extends AsyncNotifier<ResumenAvisos> {
  @override
  Future<ResumenAvisos> build() async {
    final temporizador = Timer(
      ref.watch(intervaloAvisosProvider),
      ref.invalidateSelf,
    );
    ref.onDispose(temporizador.cancel);
    try {
      return await ref.watch(avisosRepositoryProvider).obtener();
    } on ApiException catch (e) {
      if (e.tipo == TipoErrorApi.noEncontrado) {
        return ResumenAvisos.noDisponible;
      }
      rethrow;
    }
  }

  Future<void> recargar() async => ref.invalidateSelf();
}

final avisosProvider =
    AsyncNotifierProvider.autoDispose<AvisosController, ResumenAvisos>(
      AvisosController.new,
      retry: (_, _) => null,
    );

/// Vuelve a pedir los avisos (tras confirmar o rechazar un pago, responder
/// una solicitud, abrir el panel o navegar).
void recargarAvisos(WidgetRef ref) => ref.invalidate(avisosProvider);
