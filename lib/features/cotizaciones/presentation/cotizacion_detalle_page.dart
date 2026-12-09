import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/network/red.dart';
import '../../../core/router/rutas.dart';
import '../../../core/theme/app_colors.dart';
import '../../catalogo/domain/precio.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../domain/cotizacion.dart';
import 'cotizaciones_providers.dart';
import 'widgets/comunes_cotizaciones.dart';
import 'widgets/dialogo_enviar_cotizacion.dart';

/// Detalle de una cotización con su desglose completo [RF-09][RF-11]
/// [RN-01][RN-02][RNF-05]. Todos los importes vienen del servidor.
class CotizacionDetallePage extends ConsumerStatefulWidget {
  const CotizacionDetallePage({required this.id, super.key});

  final String id;

  static const claveVolver = ValueKey('cotizacion-volver');
  static const claveEnviar = ValueKey('cotizacion-enviar');
  static const claveAviso = ValueKey('cotizacion-aviso');
  static const claveNotaPrecios = ValueKey('cotizacion-nota-rn02');
  static const claveMateriales = ValueKey('cotizacion-materiales');
  static const claveResumen = ValueKey('cotizacion-resumen');
  static const claveEstado = ValueKey('cotizacion-estado');

  static const textoNotaPrecios =
      'Los precios quedan guardados al cotizar; no cambian si después se '
      'modifican materiales o recetas.';

  @override
  ConsumerState<CotizacionDetallePage> createState() =>
      _CotizacionDetallePageState();
}

class _CotizacionDetallePageState extends ConsumerState<CotizacionDetallePage> {
  AvisoCatalogo? _aviso;

  Future<void> _enviar(CotizacionDetalle cotizacion) async {
    setState(() => _aviso = null);
    final resultado = await DialogoEnviarCotizacion.abrir(context, cotizacion);
    if (resultado == null || !mounted) {
      return;
    }
    recargarCotizacion(ref, widget.id);
    setState(
      () => _aviso = switch (resultado) {
        EnvioRealizado(:final cotizacion) => AvisoCatalogo(
          'Se envió la cotización a ${cotizacion.cliente.nombre} con el '
          'precio final ${FormatoCotizacion.precio(cotizacion.precioFinal)}.',
          titulo: 'Cotización enviada',
        ),
        EnvioRechazado(:final mensaje) => AvisoCatalogo(
          '$mensaje Se actualizaron los datos.',
          titulo: 'No se pudo enviar',
          severidad: CfMessageSeverity.error,
        ),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final estado = ref.watch(cotizacionDetalleProvider(widget.id));
    final cotizacion = estado.value;

    final List<Widget> cuerpo;
    if (estado.hasError && !estado.isLoading) {
      final error = estado.error;
      cuerpo = [
        CfErrorState(
          title: 'No se pudo cargar la cotización',
          message: error is ApiException ? error.mensaje : null,
          onRetry: () => ref.invalidate(cotizacionDetalleProvider(widget.id)),
        ),
      ];
    } else if (cotizacion == null) {
      cuerpo = const [
        Center(child: CfSpinner(label: 'Cargando la cotización…')),
      ];
    } else {
      cuerpo = _contenido(context, cotizacion, actualizando: estado.isLoading);
    }

    return PaginaCatalogo(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: CfButton(
            key: CotizacionDetallePage.claveVolver,
            label: 'Volver a cotizaciones',
            icon: Icons.arrow_back_rounded,
            variant: CfButtonVariant.text,
            onPressed: () => context.go(Rutas.cotizaciones),
          ),
        ),
        SizedBox(height: tokens.espacioSm),
        if (_aviso != null) ...[
          _aviso!.mostrar(
            key: CotizacionDetallePage.claveAviso,
            onClose: () => setState(() => _aviso = null),
          ),
          SizedBox(height: tokens.espacioLg),
        ],
        ...cuerpo,
      ],
    );
  }

  List<Widget> _contenido(
    BuildContext context,
    CotizacionDetalle c, {
    required bool actualizando,
  }) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final separacion = SizedBox(height: tokens.espacioLg);

    final encabezado = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: tokens.espacioLg,
      runSpacing: tokens.espacioMd,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Cotización · ${c.servicioNombre}',
                style: textos.headlineSmall,
              ),
            ),
            SizedBox(height: tokens.espacioSm),
            Wrap(
              spacing: tokens.espacioSm,
              runSpacing: tokens.espacioSm,
              children: [
                etiquetaEstadoCotizacion(
                  c.estado,
                  key: CotizacionDetallePage.claveEstado,
                ),
                etiquetaEstimada(esEstimada: c.esEstimada),
              ],
            ),
          ],
        ),
        if (c.sePuedeEnviar)
          CfButton(
            key: CotizacionDetallePage.claveEnviar,
            label: 'Enviar con precio final',
            icon: Icons.send_rounded,
            onPressed: actualizando ? null : () => _enviar(c),
          ),
      ],
    );

    final cliente = CfCard(
      title: 'Cliente',
      child: _Datos(
        filas: [('Nombre', c.cliente.nombre), ('Correo', c.cliente.email)],
      ),
    );

    final pedido = CfCard(
      title: 'Pedido',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Datos(
            filas: [
              ('Servicio', c.servicioNombre),
              ('Complejidad', c.complejidad.etiqueta),
              ('Cantidad', FormatoCotizacion.unidades(c.cantidad)),
              ('Medidas', FormatoCotizacion.medidas(c.anchoCm, c.altoCm)),
            ],
          ),
          SizedBox(height: tokens.espacioMd),
          Text(
            'Detalles del diseño',
            style: textos.labelLarge?.copyWith(color: AppColors.complementario),
          ),
          SizedBox(height: tokens.espacioXs),
          Text(c.detallesDiseno, style: textos.bodyMedium),
          if (c.observacionesAdmin != null) ...[
            SizedBox(height: tokens.espacioMd),
            Text(
              'Observaciones para el cliente',
              style: textos.labelLarge?.copyWith(
                color: AppColors.complementario,
              ),
            ),
            SizedBox(height: tokens.espacioXs),
            Text(c.observacionesAdmin!, style: textos.bodyMedium),
          ],
        ],
      ),
    );

    final fechas = CfCard(
      title: 'Versión de precios y fechas',
      child: _Datos(
        filas: [
          (
            'Versión de precios',
            'Vigente desde '
                '${FormatoCotizacion.fecha(c.desglose.vigenteDesde)}',
          ),
          ('Creada', FormatoCotizacion.fecha(c.creadaEn)),
          ('Enviada', FormatoCotizacion.fechaOpcional(c.enviadaEn)),
          ('Respondida', FormatoCotizacion.fechaOpcional(c.respondidaEn)),
        ],
      ),
    );

    return [
      encabezado,
      SizedBox(height: tokens.espacioXl),
      LayoutBuilder(
        builder: (context, restricciones) {
          if (restricciones.maxWidth < 900) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [cliente, separacion, pedido, separacion, fechas],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [cliente, separacion, fechas],
                ),
              ),
              SizedBox(width: tokens.espacioLg),
              Expanded(flex: 2, child: pedido),
            ],
          );
        },
      ),
      separacion,
      _Desglose(cotizacion: c),
    ];
  }
}

/// Pares «etiqueta: valor» de una tarjeta.
class _Datos extends StatelessWidget {
  const _Datos({required this.filas});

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

/// Desglose: materiales, mano de obra, factor y totales (RN-02).
class _Desglose extends StatelessWidget {
  const _Desglose({required this.cotizacion});

  final CotizacionDetalle cotizacion;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final c = cotizacion;
    final d = c.desglose;

    Widget linea(
      String titulo,
      String valor, {
      String? detalle,
      bool total = false,
    }) {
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
                  if (detalle != null) Text(detalle, style: textos.bodySmall),
                ],
              ),
            ),
            SizedBox(width: tokens.espacioMd),
            Text(valor, style: estilo, textAlign: TextAlign.right),
          ],
        ),
      );
    }

    return CfCard(
      title: 'Desglose de la cotización',
      subtitle: 'Valores calculados y guardados por el servidor al cotizar.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CfMessage(
            key: CotizacionDetallePage.claveNotaPrecios,
            text: CotizacionDetallePage.textoNotaPrecios,
          ),
          SizedBox(height: tokens.espacioLg),
          Text('Materiales', style: textos.titleMedium),
          SizedBox(height: tokens.espacioSm),
          CfDataTable<LineaMaterialCotizada>(
            key: CotizacionDetallePage.claveMateriales,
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
            key: CotizacionDetallePage.claveResumen,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              linea('Subtotal de materiales', d.subtotalMateriales.formateado),
              linea(
                'Mano de obra',
                d.costoManoObra.formateado,
                detalle:
                    '${FormatoCotizacion.decimal(d.horasManoObra)} h por '
                    'unidad × ${d.costoManoObraHora.formateado}/h × '
                    '${FormatoCotizacion.unidades(c.cantidad)}',
              ),
              linea(
                'Factor de complejidad (${c.complejidad.etiqueta})',
                '×${FormatoCotizacion.decimal(d.factorComplejidad)}',
              ),
              linea('Total estimado', d.valorEstimado.formateado, total: true),
              if (c.precioFinal != null)
                linea(
                  'Precio final confirmado',
                  _precio(c.precioFinal!),
                  total: true,
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _precio(Precio p) => p.formateado;
}
