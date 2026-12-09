import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/network/red.dart';
import '../../../catalogo/domain/precio.dart';
import '../../domain/cotizacion.dart';
import '../cotizaciones_providers.dart';

/// Resultado del diálogo de envío.
sealed class ResultadoEnvio {
  const ResultadoEnvio();
}

/// 200: la cotización se envió con el precio final.
class EnvioRealizado extends ResultadoEnvio {
  const EnvioRealizado(this.cotizacion);

  final CotizacionDetalle cotizacion;
}

/// 409 (o 404): la cotización ya no se podía enviar; hay que recargar.
class EnvioRechazado extends ResultadoEnvio {
  const EnvioRechazado(this.mensaje);

  final String mensaje;
}

/// Diálogo «Enviar con precio final» [RF-11][RN-01].
///
/// El precio final empieza con el estimado del servidor; la administradora
/// puede ajustarlo (decimal > 0 con 2 decimales como máximo) y añadir
/// observaciones. Al enviarla deja de ser estimada.
class DialogoEnviarCotizacion extends ConsumerStatefulWidget {
  const DialogoEnviarCotizacion({required this.cotizacion, super.key});

  final CotizacionDetalle cotizacion;

  static const clavePrecio = ValueKey('enviar-precio-final');
  static const claveObservaciones = ValueKey('enviar-observaciones');
  static const claveEnviar = ValueKey('enviar-confirmar');
  static const claveCancelar = ValueKey('enviar-cancelar');
  static const claveError = ValueKey('enviar-error');

  static const textoExplicacion =
      'Al enviarla, la cotización deja de ser estimada y el cliente podrá '
      'aceptarla o rechazarla.';

  /// Abre el diálogo; `null` si se cancela.
  static Future<ResultadoEnvio?> abrir(
    BuildContext context,
    CotizacionDetalle cotizacion,
  ) => CfDialog.mostrar<ResultadoEnvio>(
    context,
    builder: (_) => DialogoEnviarCotizacion(cotizacion: cotizacion),
  );

  @override
  ConsumerState<DialogoEnviarCotizacion> createState() =>
      _DialogoEnviarCotizacionState();
}

class _DialogoEnviarCotizacionState
    extends ConsumerState<DialogoEnviarCotizacion> {
  static const _campoPrecio = 'precioFinal';
  static const _campoObservaciones = 'observacionesAdmin';

  final _formulario = GlobalKey<FormState>();
  late final _precio = TextEditingController(
    text: widget.cotizacion.valorEstimado.textoApi,
  );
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
    final habiaErrores = _errores.isNotEmpty;
    setState(() {
      _errores = const {};
      _error = null;
    });
    if (habiaErrores) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted || !(_formulario.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _enviando = true);
    final datos = DatosEnvio(
      precioFinal: Precio.intentar(_precio.text)!,
      observaciones: _observaciones.text,
    );
    try {
      final enviada = await ref
          .read(cotizacionesRepositoryProvider)
          .enviar(widget.cotizacion.id, datos);
      if (mounted) {
        Navigator.of(context).pop(EnvioRealizado(enviada));
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      if (error.estadoHttp == 409 || error.estadoHttp == 404) {
        Navigator.of(context).pop(EnvioRechazado(error.mensaje));
        return;
      }
      final porCampo = <String, String>{};
      final otros = <String>[];
      if (error.estadoHttp == 400 && error.detalles.isNotEmpty) {
        for (final d in error.detalles) {
          if (d.campo == _campoPrecio || d.campo == _campoObservaciones) {
            porCampo.putIfAbsent(d.campo!, () => d.mensaje);
          } else {
            otros.add(d.mensaje);
          }
        }
      } else {
        otros.add(error.mensaje);
      }
      setState(() {
        _enviando = false;
        _errores = porCampo;
        _error = otros.isEmpty ? null : otros.join('\n');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final c = widget.cotizacion;
    return CfDialog(
      titulo: 'Enviar con precio final',
      subtitulo: '${c.servicioNombre} · ${c.cliente.nombre}',
      cerrable: !_enviando,
      acciones: [
        CfButton(
          key: DialogoEnviarCotizacion.claveCancelar,
          label: 'Cancelar',
          variant: CfButtonVariant.text,
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
        ),
        CfButton(
          key: DialogoEnviarCotizacion.claveEnviar,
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
            const CfMessage(text: DialogoEnviarCotizacion.textoExplicacion),
            SizedBox(height: tokens.espacioLg),
            if (_error != null) ...[
              CfMessage(
                key: DialogoEnviarCotizacion.claveError,
                title: 'No se pudo enviar',
                text: _error!,
                severity: CfMessageSeverity.error,
              ),
              SizedBox(height: tokens.espacioLg),
            ],
            CfInputText(
              key: DialogoEnviarCotizacion.clavePrecio,
              label: r'Precio final ($)',
              helper:
                  'Estimado del servidor: ${c.valorEstimado.formateado}. '
                  'Mayor que 0, con punto decimal y hasta 2 decimales.',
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
              key: DialogoEnviarCotizacion.claveObservaciones,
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
