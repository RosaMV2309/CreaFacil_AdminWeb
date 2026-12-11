import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/network/red.dart';
import '../../../catalogo/domain/precio.dart';
import '../../../cotizaciones/domain/cotizacion.dart';
import '../../../pedidos/presentation/widgets/comunes_pedidos.dart';
import '../../domain/solicitud.dart';
import '../solicitudes_providers.dart';

/// Diálogo «Responder con precio» de una solicitud sin cotización [RF-11].
///
/// Crea en el servidor una cotización con el precio confirmado (sin
/// desglose) y se la envía al cliente para que la acepte o la rechace.
class DialogoResponderSolicitud extends ConsumerStatefulWidget {
  const DialogoResponderSolicitud({required this.solicitud, super.key});

  final SolicitudDetalle solicitud;

  static const clavePrecio = ValueKey('responder-precio');
  static const claveObservaciones = ValueKey('responder-observaciones');
  static const claveEnviar = ValueKey('responder-enviar');
  static const claveCancelar = ValueKey('responder-cancelar');
  static const claveError = ValueKey('responder-error');

  static const textoExplicacion =
      'Se enviará al cliente un precio confirmado (no estimado). Después '
      'podrá aceptarlo o rechazarlo desde la app.';

  static Future<ResultadoAccion<SolicitudDetalle>?> abrir(
    BuildContext context,
    SolicitudDetalle solicitud,
  ) => CfDialog.mostrar<ResultadoAccion<SolicitudDetalle>>(
    context,
    builder: (_) => DialogoResponderSolicitud(solicitud: solicitud),
  );

  @override
  ConsumerState<DialogoResponderSolicitud> createState() =>
      _DialogoResponderSolicitudState();
}

class _DialogoResponderSolicitudState
    extends ConsumerState<DialogoResponderSolicitud> {
  static const _campoPrecio = 'precioFinal';
  static const _campoObservaciones = 'observacionesAdmin';

  final _formulario = GlobalKey<FormState>();
  final _precio = TextEditingController();
  final _observaciones = TextEditingController();
  bool _enviando = false;
  Map<String, String> _errores = const {};
  String? _error;

  @override
  void dispose() {
    _precio.dispose();
    _observaciones.dispose();
    super.dispose();
  }

  void _limpiar(String campo) {
    if (_errores.containsKey(campo)) {
      setState(() => _errores = {..._errores}..remove(campo));
    }
  }

  Future<void> _enviar() async {
    if (_enviando) {
      return;
    }
    setState(() {
      _errores = const {};
      _error = null;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !(_formulario.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _enviando = true);
    try {
      final solicitud = await ref
          .read(solicitudesRepositoryProvider)
          .responder(
            widget.solicitud.id,
            DatosRespuesta(
              precioFinal: Precio.intentar(_precio.text)!,
              observaciones: _observaciones.text,
            ),
          );
      if (mounted) {
        Navigator.of(context).pop(AccionRealizada(solicitud));
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      final r = repartirError<SolicitudDetalle>(error, const {
        _campoPrecio,
        _campoObservaciones,
      });
      if (r.rechazo != null) {
        Navigator.of(context).pop(r.rechazo);
        return;
      }
      setState(() {
        _enviando = false;
        _errores = r.porCampo;
        _error = r.aviso;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final s = widget.solicitud;
    return CfDialog(
      titulo: 'Responder con precio',
      subtitulo: '${s.nombreServicio} · ${s.cliente.nombre}',
      cerrable: !_enviando,
      acciones: [
        CfButton(
          key: DialogoResponderSolicitud.claveCancelar,
          label: 'Cancelar',
          variant: CfButtonVariant.text,
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
        ),
        CfButton(
          key: DialogoResponderSolicitud.claveEnviar,
          label: 'Enviar al cliente',
          icon: Icons.send_rounded,
          loading: _enviando,
          onPressed: _enviar,
        ),
      ],
      child: Form(
        key: _formulario,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const CfMessage(text: DialogoResponderSolicitud.textoExplicacion),
            SizedBox(height: tokens.espacioLg),
            if (_error != null) ...[
              CfMessage(
                key: DialogoResponderSolicitud.claveError,
                title: 'No se pudo responder',
                text: _error!,
                severity: CfMessageSeverity.error,
              ),
              SizedBox(height: tokens.espacioLg),
            ],
            CfInputText(
              key: DialogoResponderSolicitud.clavePrecio,
              label: r'Precio final ($)',
              helper: 'Mayor que 0, con punto decimal y hasta 2 decimales.',
              controller: _precio,
              enabled: !_enviando,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              maxLength: 8,
              prefixIcon: Icons.attach_money_rounded,
              validator: ValidacionesEnvio.precioFinal,
              errorText: _errores[_campoPrecio],
              onChanged: (_) => _limpiar(_campoPrecio),
            ),
            SizedBox(height: tokens.espacioMd),
            CfTextarea(
              key: DialogoResponderSolicitud.claveObservaciones,
              label: 'Observaciones para el cliente (opcional)',
              helper:
                  'Hasta ${ValidacionesEnvio.maximoObservaciones} '
                  'caracteres.',
              controller: _observaciones,
              enabled: !_enviando,
              maxLength: ValidacionesEnvio.maximoObservaciones,
              validator: ValidacionesEnvio.observaciones,
              errorText: _errores[_campoObservaciones],
              onChanged: (_) => _limpiar(_campoObservaciones),
            ),
          ],
        ),
      ),
    );
  }
}
