import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../data/agenda_repository_impl.dart';
import '../domain/agenda.dart';

final agendaRepositoryProvider = Provider<AgendaRepository>(
  (ref) => AgendaRepositoryImpl(ref.watch(apiClientProvider)),
);

/// Mes visible y si se muestran los entregados.
class VistaAgenda {
  const VistaAgenda({required this.mes, this.incluirEntregados = false});

  /// Primer día del mes visible.
  final DateTime mes;
  final bool incluirEntregados;

  ConsultaAgenda get consulta =>
      ConsultaAgenda.mes(mes, incluirEntregados: incluirEntregados);
}

class VistaAgendaNotifier extends Notifier<VistaAgenda> {
  DateTime get _mesDeHoy {
    final hoy = ref.read(relojProvider)();
    return DateTime(hoy.year, hoy.month);
  }

  @override
  VistaAgenda build() => VistaAgenda(mes: _mesDeHoy);

  void _irA(DateTime mes) =>
      state = VistaAgenda(mes: mes, incluirEntregados: state.incluirEntregados);

  void anterior() => _irA(DateTime(state.mes.year, state.mes.month - 1));

  void siguiente() => _irA(DateTime(state.mes.year, state.mes.month + 1));

  void hoy() => _irA(_mesDeHoy);

  void mostrarEntregados({required bool mostrar}) =>
      state = VistaAgenda(mes: state.mes, incluirEntregados: mostrar);
}

final vistaAgendaProvider = NotifierProvider<VistaAgendaNotifier, VistaAgenda>(
  VistaAgendaNotifier.new,
);

/// Agenda del rango pedido (lo calcula todo el servidor).
final agendaProvider = FutureProvider.autoDispose
    .family<Agenda, ConsultaAgenda>(
      (ref, consulta) => ref.watch(agendaRepositoryProvider).obtener(consulta),
      retry: (_, _) => null,
    );
