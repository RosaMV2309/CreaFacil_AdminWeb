import '../../pedidos/domain/pedido.dart';

/// Agenda de la administradora [RF-15][RF-17][RF-18][RF-19][RN-03][RN-04].
///
/// El panel solo muestra lo que decide el servidor: qué es confirmado o
/// tentativo, y con qué trabajos se cruzan unas fechas. Aquí no se calcula
/// ningún cruce.

/// Tipo de evento: solo los confirmados ocupan la agenda (RN-03).
enum TipoEventoAgenda {
  confirmado('CONFIRMADO', 'Confirmado'),
  tentativo('TENTATIVO', 'Tentativo'),
  entregado('ENTREGADO', 'Entregado');

  const TipoEventoAgenda(this.api, this.etiqueta);

  final String api;
  final String etiqueta;

  static TipoEventoAgenda desdeApi(Object? valor) => values.firstWhere(
    (t) => t.api == valor,
    orElse: () => throw FormatException('Tipo de evento no válido: $valor'),
  );
}

/// De dónde sale el evento: un pedido o una solicitud sin pedido.
enum OrigenEventoAgenda {
  pedido('PEDIDO'),
  solicitud('SOLICITUD');

  const OrigenEventoAgenda(this.api);

  final String api;

  static OrigenEventoAgenda desdeApi(Object? valor) => values.firstWhere(
    (o) => o.api == valor,
    orElse: () => throw FormatException('Origen no válido: $valor'),
  );
}

/// Por qué un evento es tentativo (`codigoTentativo` de la API). `null` si el
/// backend todavía no lo envía o el evento no es tentativo.
enum CodigoTentativo {
  pendienteAnticipo('PENDIENTE_ANTICIPO'),
  solicitudPendiente('SOLICITUD_PENDIENTE'),

  /// Solicitud aceptada a la que aún no se le ha creado el pedido [RF-19].
  aceptadaSinPedido('ACEPTADA_SIN_PEDIDO');

  const CodigoTentativo(this.api);

  final String api;

  /// Desconocido o ausente → `null` (no rompe la agenda).
  static CodigoTentativo? desdeApi(Object? valor) {
    for (final c in values) {
      if (c.api == valor) {
        return c;
      }
    }
    return null;
  }
}

/// Trabajo en la agenda (`fechaFin` inclusiva).
class EventoAgenda {
  const EventoAgenda({
    required this.tipo,
    required this.origen,
    required this.clienteId,
    required this.clienteNombre,
    required this.estado,
    required this.fechaInicio,
    required this.fechaFin,
    this.motivoTentativo,
    this.codigoTentativo,
    this.pedidoId,
    this.solicitudId,
    this.cotizacionId,
    this.servicio,
    this.duracionEstimadaDias,
    this.anticipoConfirmado,
  });

  final TipoEventoAgenda tipo;
  final OrigenEventoAgenda origen;

  /// «Pendiente de anticipo», «Solicitud pendiente» o «Aceptada, falta crear el
  /// pedido» (solo tentativos).
  final String? motivoTentativo;
  final CodigoTentativo? codigoTentativo;

  /// Solicitud aceptada que aún no es pedido: se muestra con otro estilo.
  bool get esAceptadaSinPedido =>
      codigoTentativo == CodigoTentativo.aceptadaSinPedido;
  final String? pedidoId;
  final String? solicitudId;
  final String? cotizacionId;
  final ServicioVinculado? servicio;
  final String clienteId;
  final String clienteNombre;

  /// Estado del pedido o de la solicitud, tal como lo envía la API.
  final String estado;
  final DateTime fechaInicio;
  final DateTime fechaFin;
  final int? duracionEstimadaDias;
  final bool? anticipoConfirmado;

  String get nombreServicio => servicio?.nombre ?? 'Sin servicio';

  /// Estado legible en español (o el texto de la API si no se conoce).
  String get estadoLegible {
    for (final e in EstadoPedido.values) {
      if (e.api == estado) {
        return e.etiqueta;
      }
    }
    return switch (estado) {
      'ENVIADA' => 'Enviada',
      'ACEPTADA' => 'Aceptada',
      'RECHAZADA' => 'Rechazada',
      _ => estado,
    };
  }

  /// Si el evento se dibuja en [dia] (solo para pintar el calendario).
  bool seMuestraEn(DateTime dia) =>
      !dia.isBefore(fechaInicio) && !dia.isAfter(fechaFin);
}

/// Contadores que envía el servidor.
class ResumenAgenda {
  const ResumenAgenda({
    required this.confirmados,
    required this.tentativos,
    required this.entregados,
  });

  final int confirmados;
  final int tentativos;
  final int entregados;
}

/// Respuesta de `GET /admin/agenda`.
class Agenda {
  const Agenda({
    required this.desde,
    required this.hasta,
    required this.exigeAnticipo,
    required this.resumen,
    required this.eventos,
  });

  final DateTime desde;
  final DateTime hasta;

  /// RN-06 (propuesta): sin anticipo confirmado, el pedido es tentativo.
  final bool exigeAnticipo;
  final ResumenAgenda resumen;

  /// En el orden del servidor.
  final List<EventoAgenda> eventos;

  /// Eventos que se dibujan en [dia], en el orden del servidor.
  List<EventoAgenda> delDia(DateTime dia) => [
    for (final e in eventos)
      if (e.seMuestraEn(dia)) e,
  ];
}

/// Cruce de unas fechas con un trabajo, calculado por el servidor.
class CruceAgenda {
  const CruceAgenda({
    required this.evento,
    required this.cruceDesde,
    required this.cruceHasta,
    required this.diasCruzados,
  });

  final EventoAgenda evento;
  final DateTime cruceDesde;
  final DateTime cruceHasta;
  final int diasCruzados;
}

/// `POST /admin/agenda/comprobar` y `avisoAgenda`: informativo, nunca
/// bloquea (RN-04).
class AvisoAgenda {
  const AvisoAgenda({
    required this.hayConflicto,
    this.confirmados = const [],
    this.tentativos = const [],
    this.mensaje,
  });

  static const sinCruces = AvisoAgenda(hayConflicto: false);

  /// Solo con trabajos CONFIRMADOS (criterio de RF-17).
  final bool hayConflicto;
  final List<CruceAgenda> confirmados;
  final List<CruceAgenda> tentativos;
  final String? mensaje;

  bool get tieneCruces => confirmados.isNotEmpty || tentativos.isNotEmpty;
}

/// Rango que se pide a la API (como mucho [rangoMaximoDias]).
class ConsultaAgenda {
  ConsultaAgenda({
    required this.desde,
    required this.hasta,
    this.incluirEntregados = false,
  }) : assert(!hasta.isBefore(desde), 'hasta no puede ser anterior a desde');

  /// Semanas completas (de lunes a domingo) que contienen el mes de [mes].
  factory ConsultaAgenda.mes(DateTime mes, {bool incluirEntregados = false}) {
    final primero = DateTime(mes.year, mes.month);
    final ultimo = DateTime(mes.year, mes.month + 1, 0);
    return ConsultaAgenda(
      desde: DateTime(
        primero.year,
        primero.month,
        primero.day - (primero.weekday - DateTime.monday),
      ),
      hasta: DateTime(
        ultimo.year,
        ultimo.month,
        ultimo.day + (DateTime.sunday - ultimo.weekday),
      ),
      incluirEntregados: incluirEntregados,
    );
  }

  /// Límite por defecto del servidor (`AGENDA_RANGO_MAX_DIAS`).
  static const rangoMaximoDias = 93;

  final DateTime desde;
  final DateTime hasta;
  final bool incluirEntregados;

  /// Días del rango, ambos incluidos.
  int get dias =>
      DateTime.utc(
        hasta.year,
        hasta.month,
        hasta.day,
      ).difference(DateTime.utc(desde.year, desde.month, desde.day)).inDays +
      1;

  /// Días del rango en orden.
  List<DateTime> get diasDelRango => [
    for (var i = 0; i < dias; i++)
      DateTime(desde.year, desde.month, desde.day + i),
  ];

  @override
  bool operator ==(Object other) =>
      other is ConsultaAgenda &&
      other.desde == desde &&
      other.hasta == hasta &&
      other.incluirEntregados == incluirEntregados;

  @override
  int get hashCode => Object.hash(desde, hasta, incluirEntregados);
}

/// Contrato de la agenda de la administradora.
abstract interface class AgendaRepository {
  /// 400 si el rango supera el máximo del servidor.
  Future<Agenda> obtener(ConsultaAgenda consulta);

  /// No guarda nada; [pedidoIdExcluir] evita que un pedido se cruce consigo
  /// mismo.
  Future<AvisoAgenda> comprobar({
    required DateTime fechaInicio,
    required DateTime fechaEntregaPrevista,
    String? pedidoIdExcluir,
  });
}
