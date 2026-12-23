import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/network/red.dart';
import '../../../catalogo/domain/precio.dart';
import '../../../pedidos/presentation/widgets/comunes_pedidos.dart';
import '../../domain/pago.dart';
import '../pagos_providers.dart';

/// «Registrar abono» (4.8b; borrador v1.1 §6, RN-06 ajustada) [RF-13]:
/// efectivo recibido o transferencia ya verificada (nacen CONFIRMADOS).
///
/// El monto es editable y se prellena con lo que falta para el mínimo (si no
/// se alcanzó) o con el máximo que admite el servidor. Aquí solo se valida
/// el formato y se compara con `maximoPermitido`; el servidor manda (400 en
/// `monto`, 409 si ya no queda nada).
class DialogoRegistrarPago extends ConsumerStatefulWidget {
  const DialogoRegistrarPago({required this.pago, super.key});

  final PagoPedido pago;

  static const claveMetodo = ValueKey('registrar-metodo');
  static const claveMonto = ValueKey('registrar-monto');
  static const claveMinimo = ValueKey('registrar-monto-minimo');
  static const claveTotal = ValueKey('registrar-monto-total');
  static const claveParcial = ValueKey('registrar-parcial');
  static const claveMaximo = ValueKey('registrar-maximo');
  static const claveFecha = ValueKey('registrar-fecha');
  static const claveReferencia = ValueKey('registrar-referencia');
  static const claveComentario = ValueKey('registrar-comentario');
  static const claveGuardar = ValueKey('registrar-guardar');
  static const claveVolver = ValueKey('registrar-volver');
  static const claveError = ValueKey('registrar-error');

  /// Aviso de abono parcial (no completa el mínimo).
  static String textoParcial(Precio minimo) =>
      'Se registrará como abono parcial: el pedido se asegura al completar '
      '${minimo.formateado}.';

  static Future<ResultadoAccion<PagoPedido>?> abrir(
    BuildContext context,
    PagoPedido pago,
  ) => CfDialog.mostrar<ResultadoAccion<PagoPedido>>(
    context,
    builder: (_) => DialogoRegistrarPago(pago: pago),
  );

  @override
  ConsumerState<DialogoRegistrarPago> createState() =>
      _DialogoRegistrarPagoState();
}

class _DialogoRegistrarPagoState extends ConsumerState<DialogoRegistrarPago> {
  static const _campos = {'monto', 'fechaPago', 'referencia', 'comentario'};

  final _formulario = GlobalKey<FormState>();
  final _monto = TextEditingController();
  final _fecha = TextEditingController();
  final _referencia = TextEditingController();
  final _comentario = TextEditingController();
  MetodoPago _metodo = MetodoPago.efectivo;
  bool _enviando = false;
  Map<String, String> _errores = const {};
  String? _error;

  ResumenPagos get _resumen => widget.pago.resumen;
  bool get _transferencia => _metodo == MetodoPago.transferencia;

  @override
  void initState() {
    super.initState();
    _monto.text = _resumen.montoSugerido.textoApi;
    _fecha.text = Dia.formato(ref.read(relojProvider)());
  }

  @override
  void dispose() {
    _monto.dispose();
    _fecha.dispose();
    _referencia.dispose();
    _comentario.dispose();
    super.dispose();
  }

  void _rellenar(Precio monto) => setState(() {
    _monto.text = monto.textoApi;
    _errores = {..._errores}..remove('monto');
  });

  Future<void> _guardar() async {
    if (_enviando || !(_formulario.currentState?.validate() ?? false)) {
      return;
    }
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
              metodo: _metodo,
              monto: Precio.intentar(_monto.text)!,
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
    final r = _resumen;
    final escrito = Precio.intentar(_monto.text);
    final parcial =
        escrito != null && escrito.centavos > 0 && r.esParcial(escrito);
    final ofreceMinimo =
        !r.anticipoConfirmado && r.faltaParaMinimo.centavos > 0;
    final separacion = SizedBox(height: tokens.espacioMd);
    return CfDialog(
      titulo: 'Registrar abono',
      subtitulo:
          'Efectivo recibido o transferencia que ya verificaste en el banco. '
          'Queda confirmado.',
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
          label: 'Registrar abono',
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
                title: 'No se pudo registrar el abono',
                text: _error!,
                severity: CfMessageSeverity.error,
              ),
              separacion,
            ],
            CfSelect<MetodoPago>(
              key: DialogoRegistrarPago.claveMetodo,
              label: 'Método',
              valor: _metodo,
              opciones: [
                for (final m in MetodoPago.values) CfOpcion(m, m.etiqueta),
              ],
              onChanged: _enviando ? null : (m) => setState(() => _metodo = m),
            ),
            separacion,
            KeyedSubtree(
              key: DialogoRegistrarPago.claveMaximo,
              child: Text(
                'Máximo que se puede abonar ahora: '
                '${r.maximoPermitido.formateado}',
                style: textos.bodySmall,
              ),
            ),
            SizedBox(height: tokens.espacioXs),
            CfInputText(
              key: DialogoRegistrarPago.claveMonto,
              label: 'Monto del abono',
              helper: 'Usa el punto decimal (por ejemplo, 10.50).',
              controller: _monto,
              enabled: !_enviando,
              prefixIcon: Icons.attach_money_rounded,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (t) =>
                  ValidacionesPagos.monto(t, maximo: r.maximoPermitido),
              errorText: _errores['monto'],
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: tokens.espacioXs),
            Wrap(
              spacing: tokens.espacioSm,
              runSpacing: tokens.espacioXs,
              children: [
                if (ofreceMinimo)
                  CfButton(
                    key: DialogoRegistrarPago.claveMinimo,
                    label: 'Mínimo',
                    icon: Icons.flag_outlined,
                    variant: CfButtonVariant.outlined,
                    onPressed: _enviando
                        ? null
                        : () => _rellenar(
                            r.faltaParaMinimo.compareTo(r.maximoPermitido) < 0
                                ? r.faltaParaMinimo
                                : r.maximoPermitido,
                          ),
                  ),
                CfButton(
                  key: DialogoRegistrarPago.claveTotal,
                  label: 'Total',
                  icon: Icons.done_all_rounded,
                  variant: CfButtonVariant.outlined,
                  onPressed: _enviando
                      ? null
                      : () => _rellenar(r.maximoPermitido),
                ),
              ],
            ),
            if (parcial) ...[
              separacion,
              CfMessage(
                key: DialogoRegistrarPago.claveParcial,
                text: DialogoRegistrarPago.textoParcial(r.minimo),
                severity: CfMessageSeverity.warning,
              ),
            ],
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
