import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/network/red.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../../../cotizaciones/presentation/widgets/comunes_cotizaciones.dart';
import '../../../cotizaciones/presentation/widgets/desglose_cotizacion.dart';
import '../../../pedidos/presentation/widgets/comunes_pedidos.dart';
import '../../domain/pago.dart';
import '../pagos_providers.dart';
import 'comunes_pagos.dart';
import 'visor_comprobante.dart';

/// Revisión de un pago de la bandeja: comprobante (enlace temporal), datos y
/// «Confirmar» o «Rechazar» con motivo obligatorio. Un 409 cierra el
/// diálogo y la bandeja se recarga.
class DialogoRevisarPago extends ConsumerStatefulWidget {
  const DialogoRevisarPago({required this.pago, super.key});

  final PagoBandeja pago;

  static const claveConfirmar = ValueKey('revisar-confirmar');
  static const claveRechazar = ValueKey('revisar-rechazar');
  static const claveEnviarRechazo = ValueKey('revisar-enviar-rechazo');
  static const claveMotivo = ValueKey('revisar-motivo');
  static const claveCerrar = ValueKey('revisar-cerrar');
  static const claveError = ValueKey('revisar-error');
  static const claveComprobante = ValueKey('revisar-comprobante');
  static const claveRecargar = ValueKey('revisar-recargar-comprobante');
  static const claveCaducado = ValueKey('revisar-comprobante-caducado');
  static const claveImagen = ValueKey('revisar-comprobante-imagen');
  static const claveVerCompleto = ValueKey('revisar-comprobante-ver-completo');

  static Future<ResultadoAccion<PagoBandeja>?> abrir(
    BuildContext context,
    PagoBandeja pago,
  ) => CfDialog.mostrar<ResultadoAccion<PagoBandeja>>(
    context,
    builder: (_) => DialogoRevisarPago(pago: pago),
  );

  @override
  ConsumerState<DialogoRevisarPago> createState() => _DialogoRevisarPagoState();
}

class _DialogoRevisarPagoState extends ConsumerState<DialogoRevisarPago> {
  final _formulario = GlobalKey<FormState>();
  final _motivo = TextEditingController();
  bool _rechazando = false;
  bool _enviando = false;
  String? _errorMotivo;
  String? _error;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _enviar({required bool confirmar}) async {
    if (_enviando) {
      return;
    }
    if (!confirmar && !(_formulario.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
      _errorMotivo = null;
    });
    final repo = ref.read(pagosRepositoryProvider);
    try {
      final r = confirmar
          ? await repo.confirmar(widget.pago.id)
          : await repo.rechazar(widget.pago.id, _motivo.text);
      if (mounted) {
        Navigator.of(context).pop(AccionRealizada(r));
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      final r = repartirError<PagoBandeja>(error, const {'motivo'});
      if (r.rechazo != null) {
        Navigator.of(context).pop(r.rechazo);
        return;
      }
      setState(() {
        _enviando = false;
        _errorMotivo = r.porCampo['motivo'];
        _error = r.aviso;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final p = widget.pago;
    final separacion = SizedBox(height: tokens.espacioMd);
    return CfDialog(
      titulo: 'Pago · ${descripcionPago(p)}',
      subtitulo: '${p.cliente.nombre} · ${p.monto.formateado}',
      anchoMaximo: 640,
      cerrable: !_enviando,
      acciones: [
        CfButton(
          key: DialogoRevisarPago.claveCerrar,
          label: _rechazando ? 'Volver' : 'Cerrar',
          variant: CfButtonVariant.text,
          onPressed: _enviando
              ? null
              : () => _rechazando
                    ? setState(() => _rechazando = false)
                    : Navigator.of(context).pop(),
        ),
        if (p.porRevisar && !_rechazando) ...[
          CfButton(
            key: DialogoRevisarPago.claveRechazar,
            label: 'Rechazar',
            icon: Icons.close_rounded,
            variant: CfButtonVariant.danger,
            onPressed: _enviando
                ? null
                : () => setState(() => _rechazando = true),
          ),
          CfButton(
            key: DialogoRevisarPago.claveConfirmar,
            label: 'Confirmar',
            icon: Icons.check_rounded,
            loading: _enviando,
            onPressed: () => _enviar(confirmar: true),
          ),
        ],
        if (_rechazando)
          CfButton(
            key: DialogoRevisarPago.claveEnviarRechazo,
            label: 'Rechazar el pago',
            icon: Icons.close_rounded,
            variant: CfButtonVariant.danger,
            loading: _enviando,
            onPressed: () => _enviar(confirmar: false),
          ),
      ],
      child: Form(
        key: _formulario,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null) ...[
              CfMessage(
                key: DialogoRevisarPago.claveError,
                title: 'No se pudo completar',
                text: _error!,
                severity: CfMessageSeverity.error,
              ),
              separacion,
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: etiquetaEstadoPago(p.estado),
            ),
            separacion,
            DatosTarjeta(
              filas: [
                ('Cliente', '${p.cliente.nombre} (${p.cliente.email})'),
                ('Pedido', 'Precio acordado ${p.precioAcordado.formateado}'),
                ('Estado del pedido', p.estadoPedido.etiqueta),
                ('Tipo', p.tipo.etiqueta),
                ('Método', p.metodo.etiqueta),
                ('Monto declarado', p.monto.formateado),
                ('Referencia', p.referencia ?? '—'),
                ('Fecha del pago', Dia.formato(p.fechaPago)),
                ('Registrado', FormatoCotizacion.fecha(p.creadoEn)),
                ('Registrado por', p.registradoPor.nombre),
                if (p.revisadoPor != null)
                  (
                    'Revisado por',
                    '${p.revisadoPor!.nombre}'
                        '${p.revisadoEn == null ? '' : ' · ${FormatoCotizacion.fecha(p.revisadoEn!)}'}',
                  ),
                if (p.motivoRechazo != null)
                  ('Motivo del rechazo', p.motivoRechazo!),
                if (p.comentario != null) ('Comentario interno', p.comentario!),
              ],
            ),
            separacion,
            ResumenPedidoRevision(pedidoId: p.pedidoId),
            if (p.tieneComprobante) ...[
              separacion,
              ComprobantePago(pagoId: p.id),
            ],
            if (_rechazando) ...[
              separacion,
              const CfMessage(
                text:
                    'El cliente verá el motivo y podrá enviar otro '
                    'comprobante. La referencia y el archivo quedan libres.',
              ),
              separacion,
              CfTextarea(
                key: DialogoRevisarPago.claveMotivo,
                label: 'Motivo del rechazo',
                controller: _motivo,
                enabled: !_enviando,
                minLines: 2,
                maxLength: ValidacionesPagos.maximoMotivo,
                validator: ValidacionesPagos.motivo,
                errorText: _errorMotivo,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Resumen de los abonos del pedido para decidir la revisión (4.8b): precio,
/// confirmado, en revisión y saldo pendiente, tal como los da el servidor.
class ResumenPedidoRevision extends ConsumerWidget {
  const ResumenPedidoRevision({required this.pedidoId, super.key});

  final String pedidoId;

  static const clave = ValueKey('revisar-resumen-pedido');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(pagoPedidoProvider(pedidoId));
    final p = estado.value;
    final Widget contenido;
    if (p != null) {
      final r = p.resumen;
      contenido = DatosTarjeta(
        filas: [
          ('Precio acordado', p.precioAcordado.formateado),
          ('Mínimo para asegurar', r.minimo.formateado),
          ('Total confirmado', r.totalPagado.formateado),
          ('En revisión', r.totalEnRevision.formateado),
          ('Saldo pendiente', r.saldoPendiente.formateado),
          ('Ocupa agenda', p.ocupaAgenda ? 'Sí' : 'No (tentativo)'),
        ],
      );
    } else if (estado.hasError) {
      contenido = const CfMessage(
        text: 'No se pudo cargar el resumen de pagos del pedido.',
        severity: CfMessageSeverity.warning,
      );
    } else {
      contenido = const Center(child: CfSpinner(label: 'Cargando el resumen…'));
    }
    return CfCard(
      key: clave,
      title: 'Abonos del pedido',
      variant: CfCardVariant.pastel,
      child: contenido,
    );
  }
}

/// Imagen del comprobante con su enlace temporal: si caducó o no carga, se
/// pide otro con «Recargar imagen».
class ComprobantePago extends ConsumerWidget {
  const ComprobantePago({required this.pagoId, super.key});

  final String pagoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final estado = ref.watch(comprobanteProvider(pagoId));
    final enlace = estado.value;
    final ahora = ref.read(relojProvider)();
    final caducado =
        enlace?.caducaEn != null && !enlace!.caducaEn!.isAfter(ahora);

    final Widget contenido;
    if (estado.isLoading) {
      contenido = const Center(
        child: CfSpinner(label: 'Cargando comprobante…'),
      );
    } else if (estado.hasError || enlace?.url == null) {
      final error = estado.error;
      contenido = CfMessage(
        title: 'Comprobante no disponible',
        text: error is ApiException
            ? error.mensaje
            : 'No se pudo obtener el enlace del comprobante.',
        severity: CfMessageSeverity.error,
      );
    } else if (caducado) {
      contenido = const CfMessage(
        key: DialogoRevisarPago.claveCaducado,
        text: 'El enlace del comprobante caducó. Pulsa «Recargar imagen».',
        severity: CfMessageSeverity.warning,
      );
    } else {
      // La imagen se muestra ENTERA (las capturas de teléfono son largas):
      // nada de recortes. «Ver completo» la abre en grande con zoom.
      final url = enlace!.url!;
      contenido = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: AppColors.fondo,
            borderRadius: BorderRadius.circular(tokens.radioMd),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: DialogoRevisarPago.claveImagen,
              onTap: () => VisorComprobante.abrir(context, url),
              child: SizedBox(
                height: 480,
                child: CfMiniatura(
                  url: url,
                  descripcion: 'Comprobante del pago',
                  radio: tokens.radioMd,
                  ajuste: BoxFit.contain,
                ),
              ),
            ),
          ),
          SizedBox(height: tokens.espacioXs),
          Align(
            alignment: Alignment.centerLeft,
            child: CfButton(
              key: DialogoRevisarPago.claveVerCompleto,
              label: 'Ver completo',
              icon: Icons.zoom_in_rounded,
              variant: CfButtonVariant.text,
              onPressed: () => VisorComprobante.abrir(context, url),
            ),
          ),
        ],
      );
    }

    return CfCard(
      key: DialogoRevisarPago.claveComprobante,
      title: 'Comprobante',
      subtitle: 'Archivo privado: el enlace es temporal.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          contenido,
          SizedBox(height: tokens.espacioSm),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.espacioSm,
            children: [
              if (enlace?.caducaEn != null && !caducado)
                Text(
                  'El enlace caduca: ${FormatoCotizacion.fecha(enlace!.caducaEn!)}',
                  style: textos.bodySmall,
                ),
              CfButton(
                key: DialogoRevisarPago.claveRecargar,
                label: 'Recargar imagen',
                icon: Icons.refresh_rounded,
                variant: CfButtonVariant.text,
                onPressed: estado.isLoading
                    ? null
                    : () => ref.invalidate(comprobanteProvider(pagoId)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Aviso de la bandeja tras una revisión.
AvisoCatalogo avisoRevision(ResultadoAccion<PagoBandeja> r) => switch (r) {
  AccionRealizada(:final valor) => AvisoCatalogo(
    valor.estado == EstadoPago.confirmado
        ? 'El pago quedó confirmado.'
        : 'El pago quedó rechazado; el cliente verá el motivo.',
    titulo: 'Pago revisado',
  ),
  AccionRechazada(:final mensaje) => AvisoCatalogo(
    '$mensaje Se actualizó la bandeja.',
    titulo: 'No se pudo completar',
    severidad: CfMessageSeverity.error,
  ),
};
