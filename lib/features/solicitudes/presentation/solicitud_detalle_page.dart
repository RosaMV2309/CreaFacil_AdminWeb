import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../../core/router/rutas.dart';
import '../../../core/theme/app_colors.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../../cotizaciones/presentation/widgets/comunes_cotizaciones.dart';
import '../../cotizaciones/presentation/widgets/desglose_cotizacion.dart';
import '../../pedidos/presentation/widgets/comunes_pedidos.dart';
import '../../pedidos/presentation/widgets/dialogo_convertir_pedido.dart';
import '../domain/solicitud.dart';
import 'solicitudes_providers.dart';
import 'widgets/dialogo_responder_solicitud.dart';

/// Detalle de una solicitud [RF-21][RF-11][RF-12][RN-05][RNF-05]: cliente
/// con enlace de WhatsApp, descripción, fecha deseada, imágenes (enlaces
/// temporales que se renuevan solos) y cotización.
class SolicitudDetallePage extends ConsumerStatefulWidget {
  const SolicitudDetallePage({required this.id, super.key});

  final String id;

  static const claveVolver = ValueKey('solicitud-volver');
  static const claveAviso = ValueKey('solicitud-aviso');
  static const claveEstado = ValueKey('solicitud-estado');
  static const claveResponder = ValueKey('solicitud-responder');
  static const claveConvertir = ValueKey('solicitud-convertir');
  static const claveVerPedido = ValueKey('solicitud-ver-pedido');
  static const claveVerCotizacion = ValueKey('solicitud-ver-cotizacion');
  static const claveImagenes = ValueKey('solicitud-imagenes');
  static const claveRecargarImagenes = ValueKey('solicitud-recargar-imagenes');
  static const claveManual = ValueKey('solicitud-precio-manual');
  static const claveSinCotizacion = ValueKey('solicitud-sin-cotizacion');

  static const textoManual = 'Precio fijado por la administradora';

  /// Margen con el que se renuevan los enlaces antes de que caduquen.
  static const margenCaducidad = Duration(seconds: 15);

  @override
  ConsumerState<SolicitudDetallePage> createState() =>
      _SolicitudDetallePageState();
}

class _SolicitudDetallePageState extends ConsumerState<SolicitudDetallePage> {
  AvisoCatalogo? _aviso;
  Timer? _renovar;
  DateTime? _caducidadProgramada;

  @override
  void dispose() {
    _renovar?.cancel();
    super.dispose();
  }

  /// Programa la recarga del detalle poco antes de que caduque el primer
  /// enlace de imagen (los enlaces son temporales).
  void _programarRenovacion(SolicitudDetalle s) {
    final caduca = s.primeraCaducidad;
    if (caduca == _caducidadProgramada) {
      return;
    }
    _caducidadProgramada = caduca;
    _renovar?.cancel();
    _renovar = null;
    if (caduca == null) {
      return;
    }
    final espera =
        caduca.difference(ref.read(relojProvider)()) -
        SolicitudDetallePage.margenCaducidad;
    if (espera > Duration.zero) {
      _renovar = Timer(espera, _recargarImagenes);
    }
  }

  void _recargarImagenes() {
    _caducidadProgramada = null;
    ref.invalidate(solicitudDetalleProvider(widget.id));
  }

  Future<void> _responder(SolicitudDetalle s) async {
    setState(() => _aviso = null);
    final r = await DialogoResponderSolicitud.abrir(context, s);
    if (r == null || !mounted) {
      return;
    }
    recargarSolicitud(ref, widget.id);
    setState(
      () => _aviso = switch (r) {
        AccionRealizada() => const AvisoCatalogo(
          'El cliente ya puede aceptar o rechazar el precio.',
          titulo: 'Respuesta enviada',
        ),
        AccionRechazada(:final mensaje) => AvisoCatalogo(
          '$mensaje Se actualizaron los datos.',
          titulo: 'No se pudo responder',
          severidad: CfMessageSeverity.error,
        ),
      },
    );
  }

  Future<void> _convertir(SolicitudDetalle s) async {
    setState(() => _aviso = null);
    final rechazo = await DialogoConvertirPedido.convertirYNavegar(
      context,
      ref,
      s.cotizacionDetalle!,
    );
    if (rechazo == null || !mounted) {
      return;
    }
    recargarSolicitud(ref, widget.id);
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
    final estado = ref.watch(solicitudDetalleProvider(widget.id));
    final solicitud = estado.value;

    final List<Widget> cuerpo;
    if (estado.hasError && !estado.isLoading) {
      final error = estado.error;
      cuerpo = [
        CfErrorState(
          title: 'No se pudo cargar la solicitud',
          message: error is ApiException ? error.mensaje : null,
          onRetry: () => ref.invalidate(solicitudDetalleProvider(widget.id)),
        ),
      ];
    } else if (solicitud == null) {
      cuerpo = const [
        Center(child: CfSpinner(label: 'Cargando la solicitud…')),
      ];
    } else {
      _programarRenovacion(solicitud);
      cuerpo = _contenido(context, solicitud, actualizando: estado.isLoading);
    }

    return PaginaCatalogo(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: CfButton(
            key: SolicitudDetallePage.claveVolver,
            label: 'Volver a solicitudes',
            icon: Icons.arrow_back_rounded,
            variant: CfButtonVariant.text,
            onPressed: () => context.go(Rutas.solicitudes),
          ),
        ),
        SizedBox(height: tokens.espacioSm),
        if (_aviso != null) ...[
          _aviso!.mostrar(
            key: SolicitudDetallePage.claveAviso,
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
    SolicitudDetalle s, {
    required bool actualizando,
  }) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final separacion = SizedBox(height: tokens.espacioLg);
    final cotizacion = s.cotizacionDetalle;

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
                'Solicitud · ${s.nombreServicio}',
                style: textos.headlineSmall,
              ),
            ),
            SizedBox(height: tokens.espacioSm),
            etiquetaEstadoCotizacion(
              s.estado,
              key: SolicitudDetallePage.claveEstado,
            ),
          ],
        ),
        Wrap(
          spacing: tokens.espacioSm,
          runSpacing: tokens.espacioSm,
          children: [
            if (s.sePuedeResponder)
              CfButton(
                key: SolicitudDetallePage.claveResponder,
                label: 'Responder con precio',
                icon: Icons.price_check_rounded,
                onPressed: actualizando ? null : () => _responder(s),
              ),
            if (s.sePuedeConvertir)
              CfButton(
                key: SolicitudDetallePage.claveConvertir,
                label: 'Convertir en pedido',
                icon: Icons.assignment_turned_in_outlined,
                onPressed: actualizando ? null : () => _convertir(s),
              ),
            if (s.pedido != null)
              CfButton(
                key: SolicitudDetallePage.claveVerPedido,
                label:
                    'Ver pedido (${s.pedido!.estado.etiqueta.toLowerCase()})',
                icon: Icons.assignment_outlined,
                variant: CfButtonVariant.secondary,
                onPressed: () => context.go(Rutas.pedido(s.pedido!.id)),
              ),
          ],
        ),
      ],
    );

    final datos = CfCard(
      title: 'Solicitud',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DatosTarjeta(
            filas: [
              ('Servicio', s.nombreServicio),
              ('Fecha deseada', Dia.formato(s.fechaDeseada)),
              ('Recibida', FormatoCotizacion.fecha(s.creadaEn)),
            ],
          ),
          Text(
            'Descripción',
            style: textos.labelLarge?.copyWith(color: AppColors.complementario),
          ),
          SizedBox(height: tokens.espacioXs),
          Text(s.descripcion, style: textos.bodyMedium),
        ],
      ),
    );

    final sinEnlace = s.imagenes.where((i) => i.url == null).length;
    final imagenes = CfCard(
      key: SolicitudDetallePage.claveImagenes,
      title: 'Imágenes de referencia (${s.imagenes.length})',
      subtitle: 'Enlaces temporales: se renuevan solos antes de caducar.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CfGalleria(
            textoVacio: 'El cliente no adjuntó imágenes',
            anchoMinimo: 180,
            items: [
              for (final i in s.imagenes)
                if (i.url != null)
                  CfGaleriaItem(
                    url: i.url!,
                    descripcion:
                        'Imagen ${s.imagenes.indexOf(i) + 1} de la solicitud',
                    clave: ValueKey('solicitud-imagen-${i.id}'),
                  ),
            ],
          ),
          if (sinEnlace > 0) ...[
            SizedBox(height: tokens.espacioMd),
            CfMessage(
              text:
                  '$sinEnlace imagen(es) no están disponibles ahora mismo. '
                  'Vuelve a cargarlas en unos minutos.',
              severity: CfMessageSeverity.warning,
            ),
          ],
          if (s.imagenes.isNotEmpty) ...[
            SizedBox(height: tokens.espacioSm),
            Align(
              alignment: Alignment.centerLeft,
              child: CfButton(
                key: SolicitudDetallePage.claveRecargarImagenes,
                label: 'Volver a cargar las imágenes',
                icon: Icons.refresh_rounded,
                variant: CfButtonVariant.text,
                onPressed: actualizando ? null : _recargarImagenes,
              ),
            ),
          ],
        ],
      ),
    );

    final Widget tarjetaCotizacion;
    if (cotizacion == null) {
      tarjetaCotizacion = const CfCard(
        key: SolicitudDetallePage.claveSinCotizacion,
        title: 'Cotización',
        child: Text(
          'Esta solicitud aún no tiene cotización. Respóndela con un precio '
          'o escribe al cliente por WhatsApp.',
        ),
      );
    } else if (s.origen == OrigenCotizacion.manual) {
      tarjetaCotizacion = CfCard(
        key: SolicitudDetallePage.claveManual,
        title: 'Cotización',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CfMessage(text: SolicitudDetallePage.textoManual),
            SizedBox(height: tokens.espacioMd),
            LineaImporte(
              titulo: 'Precio final confirmado',
              valor: FormatoCotizacion.precio(cotizacion.precioFinal),
              total: true,
            ),
            if (cotizacion.observacionesAdmin != null) ...[
              SizedBox(height: tokens.espacioMd),
              Text(
                'Observaciones para el cliente',
                style: textos.labelLarge?.copyWith(
                  color: AppColors.complementario,
                ),
              ),
              Text(cotizacion.observacionesAdmin!, style: textos.bodyMedium),
            ],
          ],
        ),
      );
    } else {
      tarjetaCotizacion = DesgloseCotizacionTarjeta(cotizacion: cotizacion);
    }

    return [
      encabezado,
      SizedBox(height: tokens.espacioXl),
      LayoutBuilder(
        builder: (context, r) {
          final cliente = TarjetaCliente(cliente: s.cliente);
          if (r.maxWidth < 900) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [cliente, separacion, datos],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cliente),
              SizedBox(width: tokens.espacioLg),
              Expanded(flex: 2, child: datos),
            ],
          );
        },
      ),
      separacion,
      imagenes,
      separacion,
      tarjetaCotizacion,
      if (cotizacion != null)
        Align(
          alignment: Alignment.centerLeft,
          child: CfButton(
            key: SolicitudDetallePage.claveVerCotizacion,
            label: 'Ver la cotización',
            icon: Icons.request_quote_outlined,
            variant: CfButtonVariant.text,
            onPressed: () => context.go(Rutas.cotizacion(cotizacion.id)),
          ),
        ),
    ];
  }
}
