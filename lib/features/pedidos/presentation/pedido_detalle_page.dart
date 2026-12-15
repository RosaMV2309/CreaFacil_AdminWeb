import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../../core/router/rutas.dart';
import '../../../core/theme/app_colors.dart';
import '../../agenda/domain/agenda.dart';
import '../../agenda/presentation/widgets/aviso_agenda.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../../cotizaciones/presentation/widgets/comunes_cotizaciones.dart';
import '../../cotizaciones/presentation/widgets/desglose_cotizacion.dart';
import '../../pagos/presentation/pagos_providers.dart';
import '../../pagos/presentation/widgets/tarjeta_pagos_pedido.dart';
import '../domain/pedido.dart';
import 'pedidos_providers.dart';
import 'widgets/comunes_pedidos.dart';
import 'widgets/dialogo_cambio_estado.dart';
import 'widgets/dialogo_editar_pedido.dart';

/// Detalle de un pedido [RF-13][RF-14][RF-16][RN-02][RNF-05]: cliente,
/// precio acordado (no editable), fechas, notas, historial, desglose y
/// solicitud. Solo ofrece las transiciones válidas del estado actual.
class PedidoDetallePage extends ConsumerStatefulWidget {
  const PedidoDetallePage({required this.id, this.avisoAgenda, super.key});

  final String id;

  /// `avisoAgenda` de la conversión en pedido (llega por la navegación).
  final AvisoAgenda? avisoAgenda;

  static const claveAvisoAgenda = ValueKey('pedido-aviso-agenda');

  static const claveVolver = ValueKey('pedido-volver');
  static const claveAviso = ValueKey('pedido-aviso');
  static const claveEstado = ValueKey('pedido-estado');
  static const claveEditar = ValueKey('pedido-editar');
  static const claveHistorial = ValueKey('pedido-historial');
  static const claveNotaPrecio = ValueKey('pedido-nota-rn02');
  static const claveVerSolicitud = ValueKey('pedido-ver-solicitud');
  static const claveVerCotizacion = ValueKey('pedido-ver-cotizacion');
  static const claveAvisoPagos = ValueKey('pedido-aviso-pagos');

  static ValueKey<String> claveTransicion(EstadoPedido destino) =>
      ValueKey('pedido-a-${destino.api}');

  static const textoNotaPrecio =
      'Precio acordado al crear el pedido: no cambia aunque cambien los '
      'costos de los materiales.';

  @override
  ConsumerState<PedidoDetallePage> createState() => _PedidoDetallePageState();
}

class _PedidoDetallePageState extends ConsumerState<PedidoDetallePage> {
  AvisoCatalogo? _aviso;

  /// `avisoPagos` de la respuesta del cambio a ENTREGADO (informativos).
  List<String> _avisosPagos = const [];

  /// Cruces de agenda de la última respuesta (RN-04: solo aviso).
  late AvisoAgenda? _avisoAgenda = widget.avisoAgenda;

  void _mostrarResultado(
    ResultadoAccion<PedidoDetalle>? resultado,
    String titulo,
    String Function(PedidoDetalle) texto,
  ) {
    if (resultado == null || !mounted) {
      return;
    }
    recargarPedido(ref, widget.id);
    ref.invalidate(pagoPedidoProvider(widget.id));
    setState(() {
      _avisosPagos = switch (resultado) {
        AccionRealizada(:final valor) => valor.avisoPagos,
        AccionRechazada() => const [],
      };
      _avisoAgenda = switch (resultado) {
        AccionRealizada(:final valor) => valor.avisoAgenda,
        AccionRechazada() => null,
      };
      _aviso = switch (resultado) {
        AccionRealizada(:final valor) => AvisoCatalogo(
          texto(valor),
          titulo: titulo,
        ),
        AccionRechazada(:final mensaje) => AvisoCatalogo(
          '$mensaje Se actualizaron los datos.',
          titulo: 'No se pudo completar',
          severidad: CfMessageSeverity.error,
        ),
      };
    });
  }

  Future<void> _cambiar(PedidoDetalle p, EstadoPedido destino) async {
    setState(() {
      _aviso = null;
      _avisosPagos = const [];
    });
    final r = await DialogoCambioEstado.abrir(context, p, destino);
    _mostrarResultado(
      r,
      'Estado actualizado',
      (n) => 'El pedido ahora está «${n.estado.etiqueta}».',
    );
  }

  Future<void> _editar(PedidoDetalle p) async {
    setState(() => _aviso = null);
    final r = await DialogoEditarPedido.abrir(context, p);
    _mostrarResultado(
      r,
      'Pedido actualizado',
      (_) => 'Se guardaron las fechas y las notas.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final estado = ref.watch(pedidoDetalleProvider(widget.id));
    final pedido = estado.value;

    final List<Widget> cuerpo;
    if (estado.hasError && !estado.isLoading) {
      final error = estado.error;
      cuerpo = [
        CfErrorState(
          title: 'No se pudo cargar el pedido',
          message: error is ApiException ? error.mensaje : null,
          onRetry: () => ref.invalidate(pedidoDetalleProvider(widget.id)),
        ),
      ];
    } else if (pedido == null) {
      cuerpo = const [Center(child: CfSpinner(label: 'Cargando el pedido…'))];
    } else {
      cuerpo = _contenido(context, pedido, actualizando: estado.isLoading);
    }

    return PaginaCatalogo(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: CfButton(
            key: PedidoDetallePage.claveVolver,
            label: 'Volver a pedidos',
            icon: Icons.arrow_back_rounded,
            variant: CfButtonVariant.text,
            onPressed: () => context.go(Rutas.pedidos),
          ),
        ),
        SizedBox(height: tokens.espacioSm),
        if (_aviso != null) ...[
          _aviso!.mostrar(
            key: PedidoDetallePage.claveAviso,
            onClose: () => setState(() => _aviso = null),
          ),
          SizedBox(height: tokens.espacioLg),
        ],
        if (_avisoAgenda case final aviso? when aviso.tieneCruces) ...[
          AvisoAgendaMensaje(
            key: PedidoDetallePage.claveAvisoAgenda,
            aviso: aviso,
            onClose: () => setState(() => _avisoAgenda = null),
          ),
          SizedBox(height: tokens.espacioLg),
        ],
        if (_avisosPagos.isNotEmpty) ...[
          CfMessage(
            key: PedidoDetallePage.claveAvisoPagos,
            title: 'Pagos pendientes (solo aviso)',
            text: _avisosPagos.join('\n'),
            onClose: () => setState(() => _avisosPagos = const []),
          ),
          SizedBox(height: tokens.espacioLg),
        ],
        ...cuerpo,
      ],
    );
  }

  List<Widget> _contenido(
    BuildContext context,
    PedidoDetalle p, {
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
                'Pedido · ${p.nombreServicio}',
                style: textos.headlineSmall,
              ),
            ),
            SizedBox(height: tokens.espacioSm),
            etiquetaEstadoPedido(p.estado, key: PedidoDetallePage.claveEstado),
          ],
        ),
        Wrap(
          spacing: tokens.espacioSm,
          runSpacing: tokens.espacioSm,
          children: [
            for (final destino in p.estado.siguientes)
              CfButton(
                key: PedidoDetallePage.claveTransicion(destino),
                label: destino.accion,
                variant: destino == EstadoPedido.cancelado
                    ? CfButtonVariant.danger
                    : CfButtonVariant.primary,
                icon: destino == EstadoPedido.cancelado
                    ? Icons.cancel_outlined
                    : Icons.arrow_forward_rounded,
                onPressed: actualizando ? null : () => _cambiar(p, destino),
              ),
            if (!p.estado.esFinal)
              CfButton(
                key: PedidoDetallePage.claveEditar,
                label: 'Editar fechas y notas',
                icon: Icons.edit_calendar_outlined,
                variant: CfButtonVariant.outlined,
                onPressed: actualizando ? null : () => _editar(p),
              ),
          ],
        ),
      ],
    );

    final datos = CfCard(
      title: 'Pedido',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Precio acordado', style: textos.labelLarge),
          Text(p.precioAcordado.formateado, style: textos.headlineSmall),
          SizedBox(height: tokens.espacioSm),
          const CfMessage(
            key: PedidoDetallePage.claveNotaPrecio,
            text: PedidoDetallePage.textoNotaPrecio,
          ),
          SizedBox(height: tokens.espacioMd),
          DatosTarjeta(
            filas: [
              ('Servicio', p.nombreServicio),
              ('Inicio', Dia.formato(p.fechaInicio)),
              ('Entrega prevista', Dia.formato(p.fechaEntregaPrevista)),
              (
                'Duración estimada',
                '${p.duracionEstimadaDias} '
                    '${p.duracionEstimadaDias == 1 ? 'día' : 'días'}',
              ),
              if (p.entregadoEn != null)
                ('Entregado', FormatoCotizacion.fecha(p.entregadoEn!)),
              ('Creado', FormatoCotizacion.fecha(p.creadoEn)),
            ],
          ),
          SizedBox(height: tokens.espacioSm),
          Text(
            'Notas internas',
            style: textos.labelLarge?.copyWith(color: AppColors.complementario),
          ),
          SizedBox(height: tokens.espacioXs),
          Text(p.notas ?? 'Sin notas.', style: textos.bodyMedium),
        ],
      ),
    );

    final historial = CfCard(
      key: PedidoDetallePage.claveHistorial,
      title: 'Historial',
      subtitle: 'Los comentarios los ve también el cliente.',
      child: p.historial.isEmpty
          ? const Text('Sin cambios registrados.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < p.historial.length; i++)
                  _Hito(
                    cambio: p.historial[i],
                    ultimo: i == p.historial.length - 1,
                  ),
              ],
            ),
    );

    final solicitud = p.solicitud;
    final tarjetaSolicitud = solicitud == null
        ? null
        : CfCard(
            title: 'Solicitud del cliente',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(solicitud.descripcion, style: textos.bodyMedium),
                SizedBox(height: tokens.espacioSm),
                DatosTarjeta(
                  filas: [
                    ('Fecha deseada', Dia.formato(solicitud.fechaDeseada)),
                    ('Imágenes', '${solicitud.totalImagenes}'),
                  ],
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: CfButton(
                    key: PedidoDetallePage.claveVerSolicitud,
                    label: 'Ver solicitud',
                    icon: Icons.open_in_new_rounded,
                    variant: CfButtonVariant.text,
                    onPressed: () => context.go(Rutas.solicitud(solicitud.id)),
                  ),
                ),
              ],
            ),
          );

    final cotizacion = p.cotizacion;
    return [
      encabezado,
      SizedBox(height: tokens.espacioXl),
      LayoutBuilder(
        builder: (context, r) {
          final izquierda = [
            TarjetaCliente(cliente: p.cliente),
            separacion,
            datos,
            separacion,
            TarjetaPagosPedido(pedidoId: p.id),
            if (tarjetaSolicitud != null) ...[separacion, tarjetaSolicitud],
          ];
          if (r.maxWidth < 900) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...izquierda, separacion, historial],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: izquierda,
                ),
              ),
              SizedBox(width: tokens.espacioLg),
              Expanded(child: historial),
            ],
          );
        },
      ),
      if (cotizacion != null) ...[
        separacion,
        DesgloseCotizacionTarjeta(cotizacion: cotizacion),
        Align(
          alignment: Alignment.centerLeft,
          child: CfButton(
            key: PedidoDetallePage.claveVerCotizacion,
            label: 'Ver cotización',
            icon: Icons.request_quote_outlined,
            variant: CfButtonVariant.text,
            onPressed: () => context.go(Rutas.cotizacion(cotizacion.id)),
          ),
        ),
      ],
    ];
  }
}

/// Hito de la línea de tiempo del historial.
class _Hito extends StatelessWidget {
  const _Hito({required this.cambio, required this.ultimo});

  final CambioPedido cambio;
  final bool ultimo;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final c = cambio;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: ultimo ? AppColors.primario : AppColors.secundario,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.primario, width: 2),
                ),
              ),
              if (!ultimo)
                Expanded(child: Container(width: 2, color: AppColors.borde)),
            ],
          ),
          SizedBox(width: tokens.espacioMd),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: tokens.espacioLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: tokens.espacioSm,
                    runSpacing: tokens.espacioXs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (c.estadoAnterior != null) ...[
                        etiquetaEstadoPedido(c.estadoAnterior!),
                        const Icon(Icons.arrow_forward_rounded, size: 16),
                      ],
                      etiquetaEstadoPedido(c.estadoNuevo),
                    ],
                  ),
                  SizedBox(height: tokens.espacioXs),
                  Text(
                    '${FormatoCotizacion.fecha(c.fecha)} · ${c.usuario}',
                    style: textos.bodySmall,
                  ),
                  if (c.comentario != null) ...[
                    SizedBox(height: tokens.espacioXs),
                    Text('«${c.comentario}»', style: textos.bodyMedium),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
