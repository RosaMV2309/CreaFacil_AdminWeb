import '../../../core/fechas/dia.dart';
import '../../catalogo/domain/precio.dart';

/// Tipos, estados y resumen de los pagos de un pedido (borrador DERCAS v1.1;
/// RN-02, RF-13).
///
/// El panel **no calcula montos**: el anticipo, el saldo, el total pagado y
/// los estados los da el servidor; aquí solo se leen y se formatean.

/// Anticipo o saldo.
enum TipoPago {
  anticipo('ANTICIPO', 'Anticipo'),
  saldo('SALDO', 'Saldo');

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
  });

  final int porcentajeAnticipo;
  final Precio anticipo;
  final Precio saldo;
  final EstadoAnticipo estadoAnticipo;
  final EstadoSaldo estadoSaldo;
  final bool anticipoConfirmado;
  final bool saldoPagado;
  final Precio totalPagado;

  /// Monto pendiente EXACTO de [tipo] tal como lo dio el servidor, o `null`
  /// si ese tipo no está pendiente (no se calcula nada).
  Precio? pendiente(TipoPago tipo) => switch (tipo) {
    TipoPago.anticipo =>
      estadoAnticipo == EstadoAnticipo.pendiente ? anticipo : null,
    TipoPago.saldo => estadoSaldo == EstadoSaldo.pendiente ? saldo : null,
  };

  /// Tipos que todavía se pueden registrar (en el orden anticipo, saldo).
  List<TipoPago> get tiposPendientes => [
    for (final t in TipoPago.values)
      if (pendiente(t) != null) t,
  ];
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
