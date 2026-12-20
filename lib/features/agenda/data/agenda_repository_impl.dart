import '../../../core/datos/lector_json.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../pedidos/data/pedidos_repository_impl.dart';
import '../domain/agenda.dart';

/// Conversión del JSON de la agenda (PR #21 del backend).
abstract final class AgendaModelos {
  static EventoAgenda evento(Object? json) {
    final m = LectorJson.mapa(json);
    final cliente = LectorJson.mapa(m['cliente']);
    final duracion = m['duracionEstimadaDias'];
    final anticipo = m['anticipoConfirmado'];
    return EventoAgenda(
      tipo: TipoEventoAgenda.desdeApi(m['tipo']),
      origen: OrigenEventoAgenda.desdeApi(m['origen']),
      motivoTentativo: LectorJson.textoOpcional(m, 'motivoTentativo'),
      codigoTentativo: CodigoTentativo.desdeApi(m['codigoTentativo']),
      pedidoId: LectorJson.textoOpcional(m, 'pedidoId'),
      solicitudId: LectorJson.textoOpcional(m, 'solicitudId'),
      cotizacionId: LectorJson.textoOpcional(m, 'cotizacionId'),
      servicio: PedidosModelos.servicio(m['servicio']),
      clienteId: LectorJson.texto(cliente, 'id'),
      clienteNombre: LectorJson.texto(cliente, 'nombre'),
      estado: LectorJson.texto(m, 'estado'),
      fechaInicio: Dia.desdeApi(m['fechaInicio']),
      fechaFin: Dia.desdeApi(m['fechaFin']),
      duracionEstimadaDias: duracion is int ? duracion : null,
      anticipoConfirmado: anticipo is bool ? anticipo : null,
    );
  }

  static Agenda agenda(Object? json) {
    final m = LectorJson.mapa(json);
    final resumen = LectorJson.mapa(m['resumen']);
    return Agenda(
      desde: Dia.desdeApi(m['desde']),
      hasta: Dia.desdeApi(m['hasta']),
      exigeAnticipo: m['exigeAnticipo'] != false,
      resumen: ResumenAgenda(
        confirmados: LectorJson.entero(resumen, 'confirmados'),
        tentativos: LectorJson.entero(resumen, 'tentativos'),
        entregados: LectorJson.entero(resumen, 'entregados'),
      ),
      eventos: [for (final e in LectorJson.lista(m, 'eventos')) evento(e)],
    );
  }

  static CruceAgenda cruce(Object? json) {
    final m = LectorJson.mapa(json);
    return CruceAgenda(
      evento: evento(m),
      cruceDesde: Dia.desdeApi(m['cruceDesde']),
      cruceHasta: Dia.desdeApi(m['cruceHasta']),
      diasCruzados: LectorJson.entero(m, 'diasCruzados'),
    );
  }

  static AvisoAgenda aviso(Object? json) {
    final m = LectorJson.mapa(json);
    return AvisoAgenda(
      hayConflicto: m['hayConflicto'] == true,
      confirmados: [
        for (final c in LectorJson.lista(m, 'confirmados')) cruce(c),
      ],
      tentativos: [for (final c in LectorJson.lista(m, 'tentativos')) cruce(c)],
      mensaje: LectorJson.textoOpcional(m, 'mensaje'),
    );
  }

  /// `avisoAgenda` opcional de las respuestas de pedidos y pagos.
  static AvisoAgenda? avisoOpcional(Object? json) =>
      json == null ? null : aviso(json);
}

/// Agenda contra `/admin/agenda` (Bearer de ADMIN).
class AgendaRepositoryImpl implements AgendaRepository {
  AgendaRepositoryImpl(this._api);

  final ApiClient _api;

  static const ruta = '/admin/agenda';

  @override
  Future<Agenda> obtener(ConsultaAgenda consulta) async {
    final r = await _api.get(
      ruta,
      consulta: {
        'desde': Dia.aApi(consulta.desde),
        'hasta': Dia.aApi(consulta.hasta),
        if (consulta.incluirEntregados) 'incluirEntregados': 'true',
      },
    );
    return leerRespuesta(() => AgendaModelos.agenda(r.data));
  }

  @override
  Future<AvisoAgenda> comprobar({
    required DateTime fechaInicio,
    required DateTime fechaEntregaPrevista,
    String? pedidoIdExcluir,
  }) async {
    final r = await _api.post(
      '$ruta/comprobar',
      datos: {
        'fechaInicio': Dia.aApi(fechaInicio),
        'fechaEntregaPrevista': Dia.aApi(fechaEntregaPrevista),
        'pedidoIdExcluir': ?pedidoIdExcluir,
      },
    );
    return leerRespuesta(() => AgendaModelos.aviso(r.data));
  }
}
