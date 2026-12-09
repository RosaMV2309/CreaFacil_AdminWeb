import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../catalogo/domain/precio.dart';
import '../../domain/cotizacion.dart';

/// Formatos de las cotizaciones. Solo dan formato a lo que envía el servidor:
/// nunca calculan importes (RF-07: el cálculo es del servidor).
abstract final class FormatoCotizacion {
  static final _fecha = DateFormat('dd/MM/yyyy HH:mm');

  /// Fecha y hora locales: «08/12/2026 10:30».
  static String fecha(DateTime fecha) => _fecha.format(fecha.toLocal());

  /// Fecha opcional («—» si no hay).
  static String fechaOpcional(DateTime? fecha) =>
      fecha == null ? '—' : FormatoCotizacion.fecha(fecha);

  /// Decimal del servidor («5.00») con coma decimal («5,00»). Si no tiene
  /// el formato esperado se muestra tal cual.
  static String decimal(String texto) {
    final valor = Precio.intentar(texto);
    return valor == null ? texto : valor.formateado.substring(2);
  }

  /// Precio opcional («—» si no hay).
  static String precio(Precio? precio) => precio?.formateado ?? '—';

  /// Medidas «120,00 × 80,00 cm», solo una o «Sin medidas».
  static String medidas(String? ancho, String? alto) {
    if (ancho == null && alto == null) {
      return 'Sin medidas';
    }
    if (ancho != null && alto != null) {
      return '${decimal(ancho)} × ${decimal(alto)} cm';
    }
    return ancho != null
        ? 'Ancho ${decimal(ancho)} cm'
        : 'Alto ${decimal(alto!)} cm';
  }

  /// «1 unidad» / «20 unidades».
  static String unidades(int cantidad) =>
      '$cantidad ${cantidad == 1 ? 'unidad' : 'unidades'}';
}

/// Etiqueta del estado con su color de la paleta: pendiente con acento
/// dorado, enviada en azul tenue, aceptada en azul y rechazada en coral.
CfTag etiquetaEstadoCotizacion(EstadoCotizacion estado, {Key? key}) => CfTag(
  key: key,
  label: estado.etiqueta,
  rounded: true,
  severity: switch (estado) {
    EstadoCotizacion.pendiente => CfTagSeverity.warning,
    EstadoCotizacion.enviada => CfTagSeverity.info,
    EstadoCotizacion.aceptada => CfTagSeverity.success,
    EstadoCotizacion.rechazada => CfTagSeverity.danger,
  },
  icon: switch (estado) {
    EstadoCotizacion.pendiente => null,
    EstadoCotizacion.enviada => Icons.send_outlined,
    EstadoCotizacion.aceptada => Icons.check_rounded,
    EstadoCotizacion.rechazada => Icons.close_rounded,
  },
);

/// RN-01: «Estimada» mientras no haya precio final confirmado.
CfTag etiquetaEstimada({required bool esEstimada, Key? key}) => CfTag(
  key: key,
  label: esEstimada ? 'Estimada' : 'Precio confirmado',
  severity: esEstimada ? CfTagSeverity.primary : CfTagSeverity.neutral,
  icon: esEstimada ? Icons.calculate_outlined : Icons.verified_outlined,
  rounded: true,
);
