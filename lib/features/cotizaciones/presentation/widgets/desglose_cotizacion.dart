import 'package:flutter/material.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/cotizacion.dart';
import 'comunes_cotizaciones.dart';

/// Pares «etiqueta: valor» de una tarjeta.
class DatosTarjeta extends StatelessWidget {
  const DatosTarjeta({required this.filas, super.key});

  final List<(String, String)> filas;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (etiqueta, valor) in filas)
          Padding(
            padding: EdgeInsets.only(bottom: tokens.espacioSm),
            child: Wrap(
              spacing: tokens.espacioSm,
              children: [
                Text(
                  '$etiqueta:',
                  style: textos.labelLarge?.copyWith(
                    color: AppColors.complementario,
                  ),
                ),
                Text(valor, style: textos.bodyMedium),
              ],
            ),
          ),
      ],
    );
  }
}

/// Línea «concepto … importe» del desglose.
class LineaImporte extends StatelessWidget {
  const LineaImporte({
    required this.titulo,
    required this.valor,
    this.detalle,
    this.total = false,
    super.key,
  });

  final String titulo;
  final String valor;
  final String? detalle;
  final bool total;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final estilo = total
        ? textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)
        : textos.bodyMedium;
    return Container(
      padding: EdgeInsets.symmetric(vertical: tokens.espacioSm),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borde)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: estilo),
                if (detalle != null) Text(detalle!, style: textos.bodySmall),
              ],
            ),
          ),
          SizedBox(width: tokens.espacioMd),
          Text(valor, style: estilo, textAlign: TextAlign.right),
        ],
      ),
    );
  }
}

/// Desglose de una cotización: materiales, mano de obra, factor y totales
/// (RN-02). Todos los importes vienen del servidor.
class DesgloseCotizacionTarjeta extends StatelessWidget {
  const DesgloseCotizacionTarjeta({
    required this.cotizacion,
    this.titulo = 'Desglose de la cotización',
    super.key,
  });

  final CotizacionDetalle cotizacion;
  final String titulo;

  static const claveNotaPrecios = ValueKey('cotizacion-nota-rn02');
  static const claveMateriales = ValueKey('cotizacion-materiales');
  static const claveResumen = ValueKey('cotizacion-resumen');

  static const textoNotaPrecios =
      'Los precios quedan guardados al cotizar; no cambian si después se '
      'modifican materiales o recetas.';

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final c = cotizacion;
    final d = c.desglose;

    return CfCard(
      title: titulo,
      subtitle: 'Valores calculados y guardados por el servidor al cotizar.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CfMessage(key: claveNotaPrecios, text: textoNotaPrecios),
          SizedBox(height: tokens.espacioLg),
          Text('Materiales', style: textos.titleMedium),
          SizedBox(height: tokens.espacioSm),
          CfDataTable<LineaMaterialCotizada>(
            key: claveMateriales,
            etiqueta: 'Materiales de la cotización',
            filas: d.materiales,
            anchoMinimoTabla: 640,
            tituloVacio: 'Sin materiales',
            columnas: [
              CfColumna(
                titulo: 'Material',
                flex: 3,
                celda: (l) => Text(
                  l.nombre,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              CfColumna(
                titulo: 'Cantidad',
                flex: 2,
                numerica: true,
                celda: (l) => Text(
                  '${FormatoCotizacion.decimal(l.cantidad)} ${l.unidad}',
                ),
              ),
              CfColumna(
                titulo: 'Precio unitario',
                flex: 2,
                numerica: true,
                celda: (l) => Text(l.precioUnitario.formateado),
              ),
              CfColumna(
                titulo: 'Subtotal',
                flex: 2,
                numerica: true,
                celda: (l) => Text(l.subtotal.formateado),
              ),
            ],
          ),
          SizedBox(height: tokens.espacioLg),
          Column(
            key: claveResumen,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LineaImporte(
                titulo: 'Subtotal de materiales',
                valor: d.subtotalMateriales.formateado,
              ),
              LineaImporte(
                titulo: 'Mano de obra',
                valor: d.costoManoObra.formateado,
                detalle:
                    '${FormatoCotizacion.decimal(d.horasManoObra)} h por '
                    'unidad × ${d.costoManoObraHora.formateado}/h × '
                    '${FormatoCotizacion.unidades(c.cantidad)}',
              ),
              LineaImporte(
                titulo: 'Factor de complejidad (${c.complejidad.etiqueta})',
                valor: '×${FormatoCotizacion.decimal(d.factorComplejidad)}',
              ),
              LineaImporte(
                titulo: 'Total estimado',
                valor: d.valorEstimado.formateado,
                total: true,
              ),
              if (c.precioFinal != null)
                LineaImporte(
                  titulo: 'Precio final confirmado',
                  valor: c.precioFinal!.formateado,
                  total: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
