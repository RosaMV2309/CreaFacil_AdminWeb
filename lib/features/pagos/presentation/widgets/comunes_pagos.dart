import 'package:flutter/material.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../domain/pago.dart';

/// Etiquetas de estado de los pagos con la paleta oficial (CfTag).

CfTag etiquetaEstadoPago(EstadoPago estado, {Key? key}) => CfTag(
  key: key,
  label: estado.etiqueta,
  rounded: true,
  severity: switch (estado) {
    EstadoPago.pendienteRevision => CfTagSeverity.warning,
    EstadoPago.confirmado => CfTagSeverity.success,
    EstadoPago.rechazado => CfTagSeverity.danger,
  },
  icon: switch (estado) {
    EstadoPago.pendienteRevision => Icons.hourglass_top_rounded,
    EstadoPago.confirmado => Icons.check_rounded,
    EstadoPago.rechazado => Icons.close_rounded,
  },
);

CfTag etiquetaEstadoAnticipo(EstadoAnticipo estado, {Key? key}) => CfTag(
  key: key,
  label: estado.etiqueta,
  rounded: true,
  severity: switch (estado) {
    EstadoAnticipo.pendiente => CfTagSeverity.warning,
    EstadoAnticipo.enRevision => CfTagSeverity.info,
    EstadoAnticipo.confirmado => CfTagSeverity.success,
    EstadoAnticipo.noAplica => CfTagSeverity.neutral,
  },
);

CfTag etiquetaEstadoSaldo(EstadoSaldo estado, {Key? key}) => CfTag(
  key: key,
  label: estado.etiqueta,
  rounded: true,
  severity: switch (estado) {
    EstadoSaldo.pendiente => CfTagSeverity.warning,
    EstadoSaldo.pagado => CfTagSeverity.success,
    EstadoSaldo.noAplica => CfTagSeverity.neutral,
  },
);

/// «Ocupa agenda: Sí/No» (RN-06 propuesta).
CfTag etiquetaOcupaAgenda({required bool ocupa, Key? key}) => CfTag(
  key: key,
  label: ocupa ? 'Ocupa agenda: sí' : 'Ocupa agenda: no (tentativo)',
  rounded: true,
  severity: ocupa ? CfTagSeverity.success : CfTagSeverity.neutral,
  icon: ocupa ? Icons.event_available_rounded : Icons.event_busy_outlined,
);

/// «Anticipo · Transferencia».
String descripcionPago(Pago p) => '${p.tipo.etiqueta} · ${p.metodo.etiqueta}';
