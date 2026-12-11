/// Estados de un pedido [RF-13]:
/// `PENDIENTE → EN_PROCESO → LISTO → ENTREGADO` (o `CANCELADO`).
enum EstadoPedido {
  pendiente('PENDIENTE', 'Pendiente'),
  enProceso('EN_PROCESO', 'En proceso'),
  listo('LISTO', 'Listo'),
  entregado('ENTREGADO', 'Entregado'),
  cancelado('CANCELADO', 'Cancelado');

  const EstadoPedido(this.api, this.etiqueta);

  /// Valor del contrato.
  final String api;

  /// Texto para la interfaz.
  final String etiqueta;

  static EstadoPedido desdeApi(Object? valor) => values.firstWhere(
    (e) => e.api == valor,
    orElse: () => throw FormatException('Estado de pedido no válido: $valor'),
  );

  /// Estados a los que se puede pasar, copia EXACTA de la tabla
  /// `TRANSICIONES` del servidor (pedidos.service.ts). Es el único lugar del
  /// panel con esta tabla; el servidor sigue siendo quien decide (409).
  List<EstadoPedido> get siguientes => switch (this) {
    pendiente => const [enProceso, cancelado],
    enProceso => const [listo, cancelado],
    listo => const [entregado, cancelado],
    entregado || cancelado => const [],
  };

  /// ENTREGADO y CANCELADO: ya no cambian de estado ni se editan.
  bool get esFinal => siguientes.isEmpty;

  /// Texto del botón que lleva a este estado.
  String get accion => switch (this) {
    pendiente => 'Volver a pendiente',
    enProceso => 'Iniciar',
    listo => 'Marcar como listo',
    entregado => 'Marcar como entregado',
    cancelado => 'Cancelar pedido',
  };
}

/// Pedido en el que se convirtió una cotización o solicitud [RF-14].
class PedidoVinculado {
  const PedidoVinculado({required this.id, required this.estado});

  final String id;
  final EstadoPedido estado;

  /// `{id, estado}` o `null`; si la API aún no envía la clave, `null`.
  static PedidoVinculado? desdeJson(Object? json) {
    if (json == null) {
      return null;
    }
    if (json is Map && json['id'] is String) {
      return PedidoVinculado(
        id: json['id'] as String,
        estado: EstadoPedido.desdeApi(json['estado']),
      );
    }
    throw const FormatException('Pedido vinculado no válido');
  }
}
