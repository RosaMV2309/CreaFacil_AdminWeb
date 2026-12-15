import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/network/red.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../../cotizaciones/presentation/widgets/comunes_cotizaciones.dart';
import '../domain/pago.dart';
import 'pagos_providers.dart';

/// Pestaña «Configuración» [RN-02][RN-05][RNF-01][RNF-05]: la cuenta del
/// negocio (una sola), el porcentaje del anticipo, el plazo y la política de
/// devolución. Los datos viven en la base de datos, nunca en el código.
class ConfiguracionPagosTab extends ConsumerStatefulWidget {
  const ConfiguracionPagosTab({super.key});

  static const claveBanco = ValueKey('config-banco');
  static const claveTipoCuenta = ValueKey('config-tipo-cuenta');
  static const claveNumero = ValueKey('config-numero');
  static const claveTitular = ValueKey('config-titular');
  static const claveCedula = ValueKey('config-cedula');
  static const clavePorcentaje = ValueKey('config-porcentaje');
  static const clavePlazo = ValueKey('config-plazo');
  static const clavePolitica = ValueKey('config-politica');
  static const claveGuardar = ValueKey('config-guardar');
  static const claveAviso = ValueKey('config-aviso');
  static const claveSinConfigurar = ValueKey('config-sin-configurar');
  static const claveActualizada = ValueKey('config-actualizada');

  static const textoPrivacidad =
      'Estos datos se guardan en la base de datos y solo los ve el cliente '
      'con un pago pendiente. Nunca se publican.';
  static const textoConfirmacion =
      'El porcentaje del anticipo nuevo solo se aplica a los pedidos que se '
      'creen desde ahora: los pedidos ya creados conservan su anticipo.';
  static const textoGuardada = 'Se guardó la configuración de pagos.';

  @override
  ConsumerState<ConfiguracionPagosTab> createState() =>
      _ConfiguracionPagosTabState();
}

class _ConfiguracionPagosTabState extends ConsumerState<ConfiguracionPagosTab> {
  static const _campos = {
    'banco',
    'tipoCuenta',
    'numeroCuenta',
    'titular',
    'cedulaTitular',
    'porcentajeAnticipo',
    'plazoAnticipoHoras',
    'politicaDevolucion',
  };

  final _formulario = GlobalKey<FormState>();
  final _banco = TextEditingController();
  final _numero = TextEditingController();
  final _titular = TextEditingController();
  final _cedula = TextEditingController();
  final _porcentaje = TextEditingController();
  final _plazo = TextEditingController();
  final _politica = TextEditingController();
  TipoCuenta? _tipoCuenta;
  ConfiguracionPagos? _cargada;
  bool _guardando = false;
  Map<String, String> _errores = const {};
  AvisoCatalogo? _aviso;

  @override
  void dispose() {
    for (final c in [
      _banco,
      _numero,
      _titular,
      _cedula,
      _porcentaje,
      _plazo,
      _politica,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Rellena el formulario con lo que dio el servidor (una vez por carga).
  void _rellenar(ConfiguracionPagos? c) {
    if (c == null || identical(c, _cargada)) {
      return;
    }
    _cargada = c;
    _banco.text = c.banco;
    _tipoCuenta = c.tipoCuenta;
    _numero.text = c.numeroCuenta ?? '';
    _titular.text = c.titular ?? '';
    _cedula.text = c.cedulaTitular ?? '';
    _porcentaje.text = '${c.porcentajeAnticipo}';
    _plazo.text = c.plazoAnticipoHoras?.toString() ?? '';
    _politica.text = c.politicaDevolucion ?? '';
  }

  void _limpiarError(String campo) {
    if (_errores.containsKey(campo)) {
      setState(() => _errores = {..._errores}..remove(campo));
    }
  }

  Future<void> _guardar() async {
    if (_guardando) {
      return;
    }
    final habiaErrores = _errores.isNotEmpty;
    setState(() {
      _errores = const {};
      _aviso = null;
    });
    if (habiaErrores) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted || !(_formulario.currentState?.validate() ?? false)) {
      return;
    }
    final plazo = _plazo.text.trim();
    final datos = DatosConfiguracionPagos(
      banco: _banco.text,
      tipoCuenta: _tipoCuenta!,
      numeroCuenta: _numero.text,
      titular: _titular.text,
      cedulaTitular: _cedula.text,
      porcentajeAnticipo: int.parse(_porcentaje.text.trim()),
      plazoAnticipoHoras: plazo.isEmpty ? null : int.parse(plazo),
      politicaDevolucion: _politica.text,
    );
    final confirmar = await CfConfirmDialog.mostrar(
      context,
      titulo: 'Guardar la configuración de pagos',
      mensaje: ConfiguracionPagosTab.textoConfirmacion,
      textoConfirmar: 'Guardar',
      icono: Icons.account_balance_outlined,
    );
    if (!confirmar || !mounted) {
      return;
    }
    setState(() => _guardando = true);
    try {
      await ref.read(configuracionPagosProvider.notifier).guardar(datos);
      if (!mounted) {
        return;
      }
      setState(() {
        _guardando = false;
        _aviso = const AvisoCatalogo(ConfiguracionPagosTab.textoGuardada);
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      final errores = ErroresFormulario.desde(error, _campos);
      setState(() {
        _guardando = false;
        _errores = errores.porCampo;
        _aviso = errores.aviso;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final estado = ref.watch(configuracionPagosProvider);
    final config = estado.value;
    _rellenar(config);

    final List<Widget> cuerpo;
    if (estado.hasError && !estado.isLoading) {
      final error = estado.error;
      cuerpo = [
        CfErrorState(
          title: 'No se pudo cargar la configuración de pagos',
          message: error is ApiException ? error.mensaje : null,
          onRetry: ref.read(configuracionPagosProvider.notifier).recargar,
        ),
      ];
    } else if (config == null) {
      cuerpo = const [
        Center(child: CfSpinner(label: 'Cargando la configuración…')),
      ];
    } else {
      cuerpo = [
        if (!config.configurada) ...[
          const CfMessage(
            key: ConfiguracionPagosTab.claveSinConfigurar,
            title: 'Sin configurar',
            text:
                'Aún no hay cuenta para los pagos: los clientes verán que '
                'deben contactar por WhatsApp. Completa el formulario.',
            severity: CfMessageSeverity.warning,
          ),
          SizedBox(height: tokens.espacioLg),
        ] else if (config.actualizadaEn != null) ...[
          Text(
            'Última actualización: '
            '${FormatoCotizacion.fecha(config.actualizadaEn!)}'
            '${config.actualizadaPor == null ? '' : ' · ${config.actualizadaPor}'}',
            key: ConfiguracionPagosTab.claveActualizada,
            style: textos.bodySmall,
          ),
          SizedBox(height: tokens.espacioLg),
        ],
        _formularioConfiguracion(context),
      ];
    }

    return PaginaCatalogo(
      children: [
        Semantics(
          header: true,
          child: Text('Configuración de pagos', style: textos.headlineSmall),
        ),
        SizedBox(height: tokens.espacioXs),
        Text(
          'Una sola cuenta del negocio, el porcentaje del anticipo, el plazo '
          'para pagarlo y la política de devolución.',
          style: textos.bodyMedium,
        ),
        SizedBox(height: tokens.espacioLg),
        const CfMessage(
          title: 'Datos privados',
          text: ConfiguracionPagosTab.textoPrivacidad,
        ),
        SizedBox(height: tokens.espacioLg),
        if (_aviso != null) ...[
          _aviso!.mostrar(
            key: ConfiguracionPagosTab.claveAviso,
            onClose: () => setState(() => _aviso = null),
          ),
          SizedBox(height: tokens.espacioLg),
        ],
        ...cuerpo,
      ],
    );
  }

  Widget _formularioConfiguracion(BuildContext context) {
    final tokens = CfTokens.of(context);
    final soloDigitos = [FilteringTextInputFormatter.digitsOnly];
    CfInputText campo({
      required Key key,
      required String label,
      required TextEditingController controller,
      required String campoApi,
      required FormFieldValidator<String> validator,
      String? helper,
      IconData? icono,
      int? maxLength,
      bool numerico = false,
    }) => CfInputText(
      key: key,
      label: label,
      helper: helper,
      controller: controller,
      enabled: !_guardando,
      keyboardType: numerico ? TextInputType.number : null,
      inputFormatters: numerico ? soloDigitos : null,
      maxLength: maxLength,
      prefixIcon: icono,
      validator: validator,
      errorText: _errores[campoApi],
      onChanged: (_) => _limpiarError(campoApi),
    );

    final campos = <Widget>[
      campo(
        key: ConfiguracionPagosTab.claveBanco,
        label: 'Banco',
        controller: _banco,
        campoApi: 'banco',
        validator: ValidacionesPagos.banco,
        icono: Icons.account_balance_outlined,
        maxLength: 80,
      ),
      CfSelect<TipoCuenta?>(
        key: ConfiguracionPagosTab.claveTipoCuenta,
        label: 'Tipo de cuenta',
        valor: _tipoCuenta,
        hint: 'Elige el tipo',
        errorText: _errores['tipoCuenta'],
        validator: ValidacionesPagos.tipoCuenta,
        opciones: [for (final t in TipoCuenta.values) CfOpcion(t, t.etiqueta)],
        onChanged: _guardando
            ? null
            : (t) {
                setState(() => _tipoCuenta = t);
                _limpiarError('tipoCuenta');
              },
      ),
      campo(
        key: ConfiguracionPagosTab.claveNumero,
        label: 'Número de cuenta',
        helper: 'Solo dígitos, entre 6 y 20.',
        controller: _numero,
        campoApi: 'numeroCuenta',
        validator: ValidacionesPagos.numeroCuenta,
        icono: Icons.numbers_rounded,
        maxLength: 20,
        numerico: true,
      ),
      campo(
        key: ConfiguracionPagosTab.claveTitular,
        label: 'Titular',
        controller: _titular,
        campoApi: 'titular',
        validator: ValidacionesPagos.titular,
        icono: Icons.person_outline_rounded,
        maxLength: 120,
      ),
      campo(
        key: ConfiguracionPagosTab.claveCedula,
        label: 'Cédula del titular',
        helper: 'Se comprueba el dígito verificador.',
        controller: _cedula,
        campoApi: 'cedulaTitular',
        validator: ValidacionesPagos.cedula,
        icono: Icons.badge_outlined,
        maxLength: 10,
        numerico: true,
      ),
      campo(
        key: ConfiguracionPagosTab.clavePorcentaje,
        label: 'Porcentaje del anticipo (%)',
        helper: 'Entero entre 1 y 100. Por defecto, 50.',
        controller: _porcentaje,
        campoApi: 'porcentajeAnticipo',
        validator: ValidacionesPagos.porcentaje,
        icono: Icons.percent_rounded,
        maxLength: 3,
        numerico: true,
      ),
      campo(
        key: ConfiguracionPagosTab.clavePlazo,
        label: 'Plazo para pagar el anticipo (horas)',
        helper: 'Vacío = sin plazo. Solo avisa: no cancela pedidos.',
        controller: _plazo,
        campoApi: 'plazoAnticipoHoras',
        validator: ValidacionesPagos.plazo,
        icono: Icons.timer_outlined,
        maxLength: 4,
        numerico: true,
      ),
    ];

    return CfCard(
      title: 'Cuenta y anticipo',
      child: Form(
        key: _formulario,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, r) {
                if (r.maxWidth < 600) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final c in campos) ...[
                        c,
                        SizedBox(height: tokens.espacioMd),
                      ],
                    ],
                  );
                }
                final ancho = (r.maxWidth - tokens.espacioLg) / 2;
                return Wrap(
                  spacing: tokens.espacioLg,
                  runSpacing: tokens.espacioMd,
                  children: [
                    for (final c in campos) SizedBox(width: ancho, child: c),
                  ],
                );
              },
            ),
            SizedBox(height: tokens.espacioMd),
            CfTextarea(
              key: ConfiguracionPagosTab.clavePolitica,
              label: 'Política de devolución (opcional)',
              helper: 'La verá el cliente junto a los datos de pago.',
              controller: _politica,
              enabled: !_guardando,
              maxLength: ValidacionesPagos.maximoPolitica,
              validator: ValidacionesPagos.politica,
              errorText: _errores['politicaDevolucion'],
              onChanged: (_) => _limpiarError('politicaDevolucion'),
            ),
            SizedBox(height: tokens.espacioLg),
            Align(
              alignment: Alignment.centerRight,
              child: CfButton(
                key: ConfiguracionPagosTab.claveGuardar,
                label: 'Guardar configuración',
                icon: Icons.save_outlined,
                loading: _guardando,
                onPressed: _guardar,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
