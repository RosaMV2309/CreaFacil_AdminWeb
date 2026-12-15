import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/network/red.dart';
import '../../../pedidos/presentation/widgets/comunes_pedidos.dart';
import '../../domain/pago.dart';
import '../pagos_providers.dart';

/// Registrar un pago recibido por la administradora: efectivo o
/// transferencia ya verificada (nacen CONFIRMADOS) [RF-13].
///
/// El monto es el pendiente EXACTO que da el servidor y no se edita; si el
/// servidor lo rechaza (400 en `monto`), se muestra su mensaje.
class DialogoRegistrarPago extends ConsumerStatefulWidget {
  const DialogoRegistrarPago({
    required this.pago,
    required this.metodo,
    super.key,
  });

  final PagoPedido pago;
  final MetodoPago metodo;

  static const claveTipo = ValueKey('registrar-tipo');
  static const claveMonto = ValueKey('registrar-monto');
  static const claveFecha = ValueKey('registrar-fecha');
  static const claveReferencia = ValueKey('registrar-referencia');
  static const claveComentario = ValueKey('registrar-comentario');
  static const claveGuardar = ValueKey('registrar-guardar');
  static const claveVolver = ValueKey('registrar-volver');
  static const claveError = ValueKey('registrar-error');

  static Future<ResultadoAccion<PagoPedido>?> abrir(
    BuildContext context,
    PagoPedido pago,
    MetodoPago metodo,
  ) => CfDialog.mostrar<ResultadoAccion<PagoPedido>>(
    context,
    builder: (_) => DialogoRegistrarPago(pago: pago, metodo: metodo),
  );

  @override
  ConsumerState<DialogoRegistrarPago> createState() =>
      _DialogoRegistrarPagoState();
}

class _DialogoRegistrarPagoState extends ConsumerState<DialogoRegistrarPago> {
  static const _campos = {
    'tipo',
    'monto',
    'fechaPago',
    'referencia',
    'comentario',
  };

  final _formulario = GlobalKey<FormState>();
  final _fecha = TextEditingController();
  final _referencia = TextEditingController();
  final _comentario = TextEditingController();
  late TipoPago _tipo = widget.pago.tiposRegistrables.first;
  bool _enviando = false;
  Map<String, String> _errores = const {};
  String? _error;

  bool get _transferencia => widget.metodo == MetodoPago.transferencia;

  @override
  void initState() {
    super.initState();
    _fecha.text = Dia.formato(ref.read(relojProvider)());
  }

  @override
  void dispose() {
    _fecha.dispose();
    _referencia.dispose();
    _comentario.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_enviando || !(_formulario.currentState?.validate() ?? false)) {
      return;
    }
    final monto = widget.pago.resumen.pendiente(_tipo)!;
    setState(() {
      _enviando = true;
      _errores = const {};
      _error = null;
    });
    try {
      final r = await ref
          .read(pagosRepositoryProvider)
          .registrar(
            widget.pago.pedidoId,
            DatosPagoAdmin(
              metodo: widget.metodo,
              tipo: _tipo,
              monto: monto,
              fechaPago: Dia.leer(_fecha.text)!,
              referencia: _transferencia ? _referencia.text : null,
              comentario: _comentario.text,
            ),
          );
      if (mounted) {
        Navigator.of(context).pop(AccionRealizada(r));
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      final r = repartirError<PagoPedido>(error, _campos);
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
    final textos = Theme.of(context).textTheme;
    final hoy = ref.read(relojProvider)();
    final monto = widget.pago.resumen.pendiente(_tipo);
    final separacion = SizedBox(height: tokens.espacioMd);
    return CfDialog(
      titulo: _transferencia
          ? 'Registrar transferencia'
          : 'Registrar efectivo recibido',
      subtitulo: _transferencia
          ? 'Transferencia que ya verificaste en el banco. Queda confirmada.'
          : 'Dinero en efectivo que ya recibiste. Queda confirmado.',
      cerrable: !_enviando,
      acciones: [
        CfButton(
          key: DialogoRegistrarPago.claveVolver,
          label: 'Volver',
          variant: CfButtonVariant.text,
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
        ),
        CfButton(
          key: DialogoRegistrarPago.claveGuardar,
          label: 'Registrar pago',
          icon: Icons.check_rounded,
          loading: _enviando,
          onPressed: _guardar,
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
                key: DialogoRegistrarPago.claveError,
                title: 'No se pudo registrar el pago',
                text: _error!,
                severity: CfMessageSeverity.error,
              ),
              separacion,
            ],
            CfSelect<TipoPago>(
              key: DialogoRegistrarPago.claveTipo,
              label: 'Qué se paga',
              valor: _tipo,
              errorText: _errores['tipo'],
              opciones: [
                for (final t in widget.pago.tiposRegistrables)
                  CfOpcion(t, t.etiqueta),
              ],
              onChanged: _enviando ? null : (t) => setState(() => _tipo = t),
            ),
            separacion,
            Semantics(
              key: DialogoRegistrarPago.claveMonto,
              container: true,
              child: CfCard(
                variant: CfCardVariant.pastel,
                padding: EdgeInsets.all(tokens.espacioMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Monto exacto pendiente', style: textos.labelLarge),
                    Text(monto?.formateado ?? '—', style: textos.headlineSmall),
                    Text(
                      'Lo calcula el servidor; no se puede cambiar.',
                      style: textos.bodySmall,
                    ),
                    if (_errores['monto'] != null) ...[
                      SizedBox(height: tokens.espacioXs),
                      CfMessage(
                        text: _errores['monto']!,
                        severity: CfMessageSeverity.error,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            separacion,
            CampoFecha(
              key: DialogoRegistrarPago.claveFecha,
              label: 'Fecha del pago',
              controller: _fecha,
              enabled: !_enviando,
              primera: DateTime(hoy.year, hoy.month, hoy.day - 365),
              errorText: _errores['fechaPago'],
              validator: (t) {
                final d = Dia.leer(t ?? '');
                if ((t ?? '').trim().isNotEmpty && d == null) {
                  return 'Usa el formato dd/mm/aaaa.';
                }
                return ValidacionesPagos.fechaPago(d, hoy: hoy);
              },
            ),
            if (_transferencia) ...[
              separacion,
              CfInputText(
                key: DialogoRegistrarPago.claveReferencia,
                label: 'Referencia de la transferencia',
                helper: 'Número de comprobante del banco.',
                controller: _referencia,
                enabled: !_enviando,
                maxLength: 40,
                prefixIcon: Icons.tag_rounded,
                validator: ValidacionesPagos.referencia,
                errorText: _errores['referencia'],
              ),
            ],
            separacion,
            CfTextarea(
              key: DialogoRegistrarPago.claveComentario,
              label: 'Comentario interno (opcional)',
              helper: 'El cliente no lo ve.',
              controller: _comentario,
              enabled: !_enviando,
              minLines: 2,
              maxLength: ValidacionesPagos.maximoComentario,
              validator: ValidacionesPagos.comentario,
              errorText: _errores['comentario'],
            ),
          ],
        ),
      ),
    );
  }
}
