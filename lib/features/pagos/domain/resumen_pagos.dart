import '../../../core/fechas/dia.dart';
import '../../catalogo/domain/precio.dart';

/// Tipos, estados y resumen de los pagos de un pedido (borrador DERCAS v1.1;
/// RN-02, RF-13).
///
/// El panel **no calcula montos**: el anticipo, el saldo, el total pagado y
/// los estados los da el servidor; aquí solo se leen y se formatean.

/// Tipo del pago. Desde la 4.8a todos los nuevos son `ABONO`; `ANTICIPO` y
/// `SALDO` solo aparecen en pagos anteriores (cuentan como abonos).
enum TipoPago {
  anticipo('ANTICIPO', 'Anticipo'),
  saldo('SALDO', 'Saldo'),
  abono('ABONO', 'Abono');

  const TipoPago(this.api, this.etiqueta);

  final String api;
  final String etiqueta;

  static TipoPago desdeApi(Object? valor) => values.firstWhere(
    (t) => t.api == valor,
    orElse: () => throw FormatException('Tipo de pago no válido: $valor'),
  );
}

/// Transferencia o efectivo.
enum MetodoPago {
  transferencia('TRANSFERENCIA', 'Transferencia'),
  efectivo('EFECTIVO', 'Efectivo');

  const MetodoPago(this.api, this.etiqueta);

  final String api;
  final String etiqueta;

  static MetodoPago desdeApi(Object? valor) => values.firstWhere(
    (m) => m.api == valor,
    orElse: () => throw FormatException('Método de pago no válido: $valor'),
  );
}

/// Estado de un pago: `PENDIENTE_REVISION` → `CONFIRMADO` | `RECHAZADO`.
enum EstadoPago {
  pendienteRevision('PENDIENTE_REVISION', 'Por revisar'),
  confirmado('CONFIRMADO', 'Confirmado'),
  rechazado('RECHAZADO', 'Rechazado');

  const EstadoPago(this.api, this.etiqueta);

  final String api;
  final String etiqueta;

  static EstadoPago desdeApi(Object? valor) => values.firstWhere(
    (e) => e.api == valor,
    orElse: () => throw FormatException('Estado de pago no válido: $valor'),
  );
}

/// Estado del anticipo del pedido.
enum EstadoAnticipo {
  pendiente('PENDIENTE', 'Pendiente'),
  enRevision('EN_REVISION', 'En revisión'),
  confirmado('CONFIRMADO', 'Confirmado'),
  noAplica('NO_APLICA', 'No aplica');

  const EstadoAnticipo(this.api, this.etiqueta);

  final String api;
  final String etiqueta;

  static EstadoAnticipo desdeApi(Object? valor) => values.firstWhere(
    (e) => e.api == valor,
    orElse: () => throw FormatException('Estado de anticipo no válido: $valor'),
  );
}

/// Estado del saldo del pedido.
enum EstadoSaldo {
  pendiente('PENDIENTE', 'Pendiente'),
  pagado('PAGADO', 'Pagado'),
  noAplica('NO_APLICA', 'No aplica');

  const EstadoSaldo(this.api, this.etiqueta);

  final String api;
  final String etiqueta;

  static EstadoSaldo desdeApi(Object? valor) => values.firstWhere(
    (e) => e.api == valor,
    orElse: () => throw FormatException('Estado de saldo no válido: $valor'),
  );
}

/// `pagos` de las vistas de pedido: montos exactos del servidor.
class ResumenPagos {
  const ResumenPagos({
    required this.porcentajeAnticipo,
    required this.anticipo,
    required this.saldo,
    required this.estadoAnticipo,
    required this.estadoSaldo,
    required this.anticipoConfirmado,
    required this.saldoPagado,
    required this.totalPagado,
    required this.minimo,
    required this.totalEnRevision,
    required this.saldoPendiente,
    required this.maximoPermitido,
    required this.faltaParaMinimo,
  });

  final int porcentajeAnticipo;

  /// Mínimo para asegurar el pedido (igual que [minimo]; nombre anterior).
  final Precio anticipo;

  /// Precio − mínimo (lo que quedaría tras abonar justo el mínimo).
  final Precio saldo;
  final EstadoAnticipo estadoAnticipo;
  final EstadoSaldo estadoSaldo;

  /// Los abonos confirmados alcanzan el mínimo (o no hay mínimo).
  final bool anticipoConfirmado;

  /// Los abonos confirmados cubren el precio.
  final bool saldoPagado;

  /// Suma de los abonos CONFIRMADOS.
  final Precio totalPagado;

  // --- Abonos (4.8a) ---
  /// Mínimo para asegurar el pedido y que entre en la agenda (RN-06).
  final Precio minimo;

  /// Suma de los abonos pendientes de revisión.
  final Precio totalEnRevision;

  /// Precio − confirmados: lo que el cliente aún debe.
  final Precio saldoPendiente;

  /// El mayor abono que admite ahora el servidor (cuenta lo en revisión).
  final Precio maximoPermitido;

  /// Lo que falta CONFIRMAR para llegar al mínimo.
  final Precio faltaParaMinimo;

  /// Queda algo que se pueda abonar según el servidor.
  bool get puedeAbonar => maximoPermitido.centavos > 0;

  /// Monto que propone el diálogo: lo que falta para el mínimo si no se
  /// alcanzó (nunca por encima del máximo) o el máximo si ya se alcanzó.
  /// Solo SELECCIONA entre montos del servidor; no calcula nada.
  Precio get montoSugerido =>
      !anticipoConfirmado &&
          faltaParaMinimo.centavos > 0 &&
          faltaParaMinimo.compareTo(maximoPermitido) < 0
      ? faltaParaMinimo
      : maximoPermitido;

  /// `true` si [monto] no completa el mínimo (se registra como abono
  /// parcial y el pedido sigue tentativo). Solo compara con el servidor.
  bool esParcial(Precio monto) =>
      !anticipoConfirmado &&
      faltaParaMinimo.centavos > 0 &&
      monto.compareTo(faltaParaMinimo) < 0;
}

/// `pagoSaldo` de `PATCH /admin/pedidos/:id/estado` con ENTREGADO: el pago
/// final. Nunca lleva el monto (lo fija el servidor).
class DatosPagoSaldo {
  const DatosPagoSaldo({
    required this.metodo,
    required this.fechaPago,
    this.referencia,
  });

  final MetodoPago metodo;
  final DateTime fechaPago;

  /// Obligatoria en transferencia; no se envía en efectivo.
  final String? referencia;

  Map<String, Object?> aJson() {
    final r = referencia?.trim() ?? '';
    return {
      'metodo': metodo.api,
      'fechaPago': Dia.aApi(fechaPago),
      if (metodo == MetodoPago.transferencia && r.isNotEmpty) 'referencia': r,
    };
  }
}
