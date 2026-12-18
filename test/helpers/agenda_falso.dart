import 'package:creafacil_admin/core/fechas/dia.dart';
import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/agenda/domain/agenda.dart';
import 'package:creafacil_admin/features/agenda/presentation/agenda_providers.dart';
import 'package:creafacil_admin/features/pedidos/domain/pedido.dart';
import 'package:flutter_riverpod/misc.dart';

/// Evento de agenda de prueba como lo devolvería el servidor.
EventoAgenda eventoPrueba({
  TipoEventoAgenda tipo = TipoEventoAgenda.confirmado,
  String? pedidoId = 'p1',
  String? solicitudId,
  String servicio = 'Mural infantil',
  String cliente = 'Ana Cliente',
  String estado = 'EN_PROCESO',
  DateTime? inicio,
  DateTime? fin,
  String? motivo,
  CodigoTentativo? codigo,
  int? duracion = 3,
  bool? anticipo = true,
}) => EventoAgenda(
  tipo: tipo,
  origen: pedidoId == null
      ? OrigenEventoAgenda.solicitud
      : OrigenEventoAgenda.pedido,
  motivoTentativo: motivo,
  codigoTentativo: codigo,
  pedidoId: pedidoId,
  solicitudId: solicitudId,
  cotizacionId: 'c-$pedidoId',
  servicio: ServicioVinculado(id: 's1', nombre: servicio),
  clienteId: 'u-$cliente',
  clienteNombre: cliente,
  estado: estado,
  fechaInicio: inicio ?? DateTime(2026, 12, 14),
  fechaFin: fin ?? inicio ?? DateTime(2026, 12, 16),
  duracionEstimadaDias: duracion,
  anticipoConfirmado: anticipo,
);

CruceAgenda crucePrueba(EventoAgenda e, {DateTime? desde, DateTime? hasta}) =>
    CruceAgenda(
      evento: e,
      cruceDesde: desde ?? e.fechaInicio,
      cruceHasta: hasta ?? e.fechaFin,
      diasCruzados:
          (hasta ?? e.fechaFin).difference(desde ?? e.fechaInicio).inDays + 1,
    );

/// Aviso con un cruce confirmado (y opcionalmente un tentativo).
AvisoAgenda avisoConConflicto({bool conTentativo = false}) => AvisoAgenda(
  hayConflicto: true,
  confirmados: [
    crucePrueba(
      eventoPrueba(servicio: 'Mural infantil', cliente: 'Beatriz'),
      desde: DateTime(2026, 12, 15),
      hasta: DateTime(2026, 12, 16),
    ),
  ],
  tentativos: [
    if (conTentativo)
      crucePrueba(
        eventoPrueba(
          tipo: TipoEventoAgenda.tentativo,
          pedidoId: null,
          solicitudId: 's9',
          servicio: 'Piñata',
          cliente: 'Carla',
          inicio: DateTime(2026, 12, 15),
          motivo: 'Solicitud pendiente',
          duracion: null,
          anticipo: null,
        ),
      ),
  ],
  mensaje:
      'Las fechas se cruzan con 1 trabajo confirmado. Puedes registrarlo '
      'igualmente, modificar las fechas o reprogramar.',
);

/// Aviso solo con tentativos (sin conflicto).
AvisoAgenda avisoSoloTentativos() => AvisoAgenda(
  hayConflicto: false,
  tentativos: [
    crucePrueba(
      eventoPrueba(
        tipo: TipoEventoAgenda.tentativo,
        motivo: 'Pendiente de anticipo',
        anticipo: false,
      ),
    ),
  ],
  mensaje:
      'Las fechas se cruzan con 1 trabajo tentativo. No ocupan todavía la '
      'agenda.',
);

/// Repositorio en memoria que imita a `/admin/agenda`: filtra los eventos
/// por rango y entregados, y responde a `comprobar` con [aviso].
class RepositorioAgendaFalso implements AgendaRepository {
  RepositorioAgendaFalso({
    List<EventoAgenda>? eventos,
    this.aviso = AvisoAgenda.sinCruces,
    this.exigeAnticipo = true,
  }) : eventos = [...?eventos];

  final List<EventoAgenda> eventos;
  AvisoAgenda aviso;
  bool exigeAnticipo;
  ApiException? errorObtener;
  ApiException? errorComprobar;

  /// Si se indica, las respuestas esperan a que termine (estado de carga).
  Future<void>? espera;
  final consultas = <ConsultaAgenda>[];
  final llamadas = <String>[];

  @override
  Future<Agenda> obtener(ConsultaAgenda consulta) async {
    consultas.add(consulta);
    llamadas.add(
      'obtener:${Dia.aApi(consulta.desde)}:${Dia.aApi(consulta.hasta)}:'
      '${consulta.incluirEntregados}',
    );
    if (espera != null) await espera;
    if (errorObtener != null) throw errorObtener!;
    if (consulta.dias > ConsultaAgenda.rangoMaximoDias) {
      throw const ApiException(
        tipo: TipoErrorApi.validacion,
        codigo: 'VALIDACION',
        mensaje: 'El rango de la agenda no puede superar 93 días.',
        estadoHttp: 400,
      );
    }
    final visibles = [
      for (final e in eventos)
        if (!e.fechaFin.isBefore(consulta.desde) &&
            !e.fechaInicio.isAfter(consulta.hasta) &&
            (consulta.incluirEntregados ||
                e.tipo != TipoEventoAgenda.entregado))
          e,
    ];
    int cuenta(TipoEventoAgenda t) => visibles.where((e) => e.tipo == t).length;
    return Agenda(
      desde: consulta.desde,
      hasta: consulta.hasta,
      exigeAnticipo: exigeAnticipo,
      resumen: ResumenAgenda(
        confirmados: cuenta(TipoEventoAgenda.confirmado),
        tentativos: cuenta(TipoEventoAgenda.tentativo),
        entregados: cuenta(TipoEventoAgenda.entregado),
      ),
      eventos: visibles,
    );
  }

  @override
  Future<AvisoAgenda> comprobar({
    required DateTime fechaInicio,
    required DateTime fechaEntregaPrevista,
    String? pedidoIdExcluir,
  }) async {
    llamadas.add(
      'comprobar:${Dia.aApi(fechaInicio)}:${Dia.aApi(fechaEntregaPrevista)}:'
      '${pedidoIdExcluir ?? '-'}',
    );
    if (espera != null) await espera;
    if (errorComprobar != null) throw errorComprobar!;
    return aviso;
  }
}

List<Override> agendaSimulada([RepositorioAgendaFalso? repo]) => [
  agendaRepositoryProvider.overrideWithValue(repo ?? RepositorioAgendaFalso()),
];
