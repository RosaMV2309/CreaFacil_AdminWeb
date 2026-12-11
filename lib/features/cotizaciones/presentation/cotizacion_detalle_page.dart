import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/network/red.dart';
import '../../../core/router/rutas.dart';
import '../../../core/theme/app_colors.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../../pedidos/presentation/widgets/dialogo_convertir_pedido.dart';
import '../domain/cotizacion.dart';
import 'cotizaciones_providers.dart';
import 'widgets/comunes_cotizaciones.dart';
import 'widgets/desglose_cotizacion.dart';
import 'widgets/dialogo_enviar_cotizacion.dart';

/// Detalle de una cotización con su desglose completo [RF-09][RF-11]
/// [RN-01][RN-02][RNF-05]. Todos los importes vienen del servidor.
class CotizacionDetallePage extends ConsumerStatefulWidget {
  const CotizacionDetallePage({required this.id, super.key});

  final String id;

  static const claveVolver = ValueKey('cotizacion-volver');
  static const claveEnviar = ValueKey('cotizacion-enviar');
  static const claveAviso = ValueKey('cotizacion-aviso');
  static const claveNotaPrecios = DesgloseCotizacionTarjeta.claveNotaPrecios;
  static const claveMateriales = DesgloseCotizacionTarjeta.claveMateriales;
  static const claveResumen = DesgloseCotizacionTarjeta.claveResumen;
  static const claveEstado = ValueKey('cotizacion-estado');
  static const claveConvertir = ValueKey('cotizacion-convertir');
  static const claveVerPedido = ValueKey('cotizacion-ver-pedido');

  static const textoNotaPrecios = DesgloseCotizacionTarjeta.textoNotaPrecios;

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

  /// RF-12: convierte la cotización ACEPTADA; si va bien, navega al pedido.
  Future<void> _convertir(CotizacionDetalle cotizacion) async {
    setState(() => _aviso = null);
    final rechazo = await DialogoConvertirPedido.convertirYNavegar(
      context,
      ref,
      cotizacion,
    );
    if (rechazo == null || !mounted) {
      return;
    }
    recargarCotizacion(ref, widget.id);
    setState(
      () => _aviso = AvisoCatalogo(
        '$rechazo Se actualizaron los datos.',
        titulo: 'No se pudo convertir',
        severidad: CfMessageSeverity.error,
      ),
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
        if (c.sePuedeConvertir)
          CfButton(
            key: CotizacionDetallePage.claveConvertir,
            label: 'Convertir en pedido',
            icon: Icons.assignment_turned_in_outlined,
            onPressed: actualizando ? null : () => _convertir(c),
          ),
        if (c.pedido != null)
          CfButton(
            key: CotizacionDetallePage.claveVerPedido,
            label: 'Ver pedido (${c.pedido!.estado.etiqueta.toLowerCase()})',
            icon: Icons.assignment_outlined,
            variant: CfButtonVariant.secondary,
            onPressed: () => context.go(Rutas.pedido(c.pedido!.id)),
          ),
      ],
    );

    final cliente = CfCard(
      title: 'Cliente',
      child: DatosTarjeta(
        filas: [('Nombre', c.cliente.nombre), ('Correo', c.cliente.email)],
      ),
    );

    final pedido = CfCard(
      title: 'Pedido',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DatosTarjeta(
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
      child: DatosTarjeta(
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
      DesgloseCotizacionTarjeta(cotizacion: c),
    ];
  }
}
