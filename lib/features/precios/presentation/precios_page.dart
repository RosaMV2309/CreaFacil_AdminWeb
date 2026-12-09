import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/network/red.dart';
import '../../catalogo/domain/precio.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../domain/configuracion_precios.dart';
import 'precios_providers.dart';

/// Sección «Precios» del panel [RF-08][RF-22][RNF-05]: versión vigente
/// (costo de mano de obra por hora y factores de complejidad), historial de
/// versiones y formulario para crear una versión nueva.
///
/// Nunca se edita una versión: cada cambio crea otra y las cotizaciones ya
/// guardadas conservan la suya (RN-02).
class PreciosPage extends ConsumerStatefulWidget {
  const PreciosPage({super.key});

  static const claveTarifa = ValueKey('precios-tarifa');
  static const claveBaja = ValueKey('precios-baja');
  static const claveMedia = ValueKey('precios-media');
  static const claveAlta = ValueKey('precios-alta');
  static const claveGuardar = ValueKey('precios-guardar');
  static const claveAviso = ValueKey('precios-aviso');
  static const claveVigente = ValueKey('precios-vigente');
  static const claveHistorial = ValueKey('precios-historial');
  static const claveSinVigente = ValueKey('precios-sin-vigente');

  static const textoConfirmacion =
      'Se creará una versión nueva. Las cotizaciones ya guardadas no cambian.';
  static const textoSinCambios =
      'No hay cambios: la configuración ya tenía esos valores.';
  static const textoCreada =
      'Se guardó la nueva versión de precios. Se aplicará a las cotizaciones '
      'nuevas.';

  static final _formatoFecha = DateFormat('dd/MM/yyyy HH:mm');

  /// Fecha y hora locales: «08/12/2026 10:30».
  static String fecha(DateTime fecha) => _formatoFecha.format(fecha.toLocal());

  /// Decimal sin símbolo de moneda: «1,25».
  static String decimal(Precio valor) => valor.formateado.substring(2);

  /// Factor: «×1,25».
  static String factor(Precio valor) => '×${decimal(valor)}';

  @override
  ConsumerState<PreciosPage> createState() => _PreciosPageState();
}

class _PreciosPageState extends ConsumerState<PreciosPage> {
  static const _campos = {
    'costoManoObraHora',
    'factores.BAJA',
    'factores.MEDIA',
    'factores.ALTA',
  };

  final _formulario = GlobalKey<FormState>();
  final _tarifa = TextEditingController();
  final _baja = TextEditingController();
  final _media = TextEditingController();
  final _alta = TextEditingController();
  String? _cargadaId;
  bool _guardando = false;
  Map<String, String> _errores = const {};
  AvisoCatalogo? _aviso;

  @override
  void dispose() {
    for (final c in [_tarifa, _baja, _media, _alta]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Rellena el formulario con la versión vigente (una vez por versión).
  void _rellenar(VersionPrecios? vigente) {
    if (vigente == null || vigente.id == _cargadaId) {
      return;
    }
    _cargadaId = vigente.id;
    _tarifa.text = vigente.costoManoObraHora.textoApi;
    _baja.text = vigente.factorBaja.textoApi;
    _media.text = vigente.factorMedia.textoApi;
    _alta.text = vigente.factorAlta.textoApi;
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
    final datos = DatosPrecios(
      costoManoObraHora: Precio.intentar(_tarifa.text)!,
      factorBaja: Precio.intentar(_baja.text)!,
      factorMedia: Precio.intentar(_media.text)!,
      factorAlta: Precio.intentar(_alta.text)!,
    );
    final orden = ValidacionesPrecios.orden(
      datos.factorBaja,
      datos.factorMedia,
      datos.factorAlta,
    );
    if (orden.isNotEmpty) {
      setState(
        () => _errores = {
          for (final e in orden.entries) 'factores.${e.key}': e.value,
        },
      );
      return;
    }
    final confirmar = await CfConfirmDialog.mostrar(
      context,
      titulo: 'Guardar una versión nueva',
      mensaje: PreciosPage.textoConfirmacion,
      textoConfirmar: 'Guardar versión',
      icono: Icons.history_rounded,
    );
    if (!confirmar || !mounted) {
      return;
    }
    setState(() => _guardando = true);
    try {
      final r = await ref
          .read(preciosControllerProvider.notifier)
          .guardar(datos);
      if (!mounted) {
        return;
      }
      setState(() {
        _guardando = false;
        _aviso = r.creada
            ? const AvisoCatalogo(PreciosPage.textoCreada)
            : const AvisoCatalogo(
                PreciosPage.textoSinCambios,
                severidad: CfMessageSeverity.info,
              );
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
    final estado = ref.watch(preciosControllerProvider);
    final configuracion = estado.value;
    _rellenar(configuracion?.vigente);
    final separacion = SizedBox(height: tokens.espacioXl);

    final List<Widget> cuerpo;
    if (estado.hasError && !estado.isLoading) {
      final error = estado.error;
      cuerpo = [
        CfErrorState(
          title: 'No se pudo cargar la configuración de precios',
          message: error is ApiException ? error.mensaje : null,
          onRetry: ref.read(preciosControllerProvider.notifier).recargar,
        ),
      ];
    } else if (!estado.hasValue) {
      cuerpo = const [
        Center(child: CfSpinner(label: 'Cargando la configuración…')),
      ];
    } else {
      cuerpo = [
        if (configuracion == null)
          const CfMessage(
            key: PreciosPage.claveSinVigente,
            title: 'Sin configuración vigente',
            text:
                'Aún no hay precios configurados. Crea la primera versión '
                'con el formulario.',
          )
        else
          _TarjetaVigente(version: configuracion.vigente),
        separacion,
        _formularioPrecios(context),
        separacion,
        Semantics(
          header: true,
          child: Text('Historial de versiones', style: textos.titleLarge),
        ),
        SizedBox(height: tokens.espacioMd),
        _TablaVersiones(versiones: configuracion?.versiones ?? const []),
      ];
    }

    return PaginaCatalogo(
      children: [
        Semantics(
          header: true,
          child: Text('Precios', style: textos.headlineSmall),
        ),
        SizedBox(height: tokens.espacioXs),
        Text(
          'Costo de la mano de obra por hora y factores de complejidad con '
          'los que el servidor calcula las cotizaciones estimadas (RF-08). '
          'Los precios de los materiales se cambian en Catálogo › '
          'Materiales.',
          style: textos.bodyMedium,
        ),
        SizedBox(height: tokens.espacioLg),
        if (_aviso != null) ...[
          _aviso!.mostrar(
            key: PreciosPage.claveAviso,
            onClose: () => setState(() => _aviso = null),
          ),
          SizedBox(height: tokens.espacioLg),
        ],
        ...cuerpo,
      ],
    );
  }

  Widget _formularioPrecios(BuildContext context) {
    final tokens = CfTokens.of(context);
    CfInputText campo({
      required Key key,
      required String label,
      required TextEditingController controller,
      required String campoApi,
      required FormFieldValidator<String> validator,
      String? helper,
      IconData? icono,
    }) => CfInputText(
      key: key,
      label: label,
      helper: helper,
      controller: controller,
      enabled: !_guardando,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      maxLength: 7,
      prefixIcon: icono,
      validator: validator,
      errorText: _errores[campoApi],
      onChanged: (_) => _limpiarError(campoApi),
    );

    final campos = [
      campo(
        key: PreciosPage.claveTarifa,
        label: r'Mano de obra por hora ($)',
        helper: 'Mayor que 0 y hasta 9999.99.',
        controller: _tarifa,
        campoApi: 'costoManoObraHora',
        validator: ValidacionesPrecios.tarifa,
        icono: Icons.attach_money_rounded,
      ),
      campo(
        key: PreciosPage.claveBaja,
        label: 'Factor complejidad baja',
        helper: 'Entre 0.50 y 5.00.',
        controller: _baja,
        campoApi: 'factores.BAJA',
        validator: ValidacionesPrecios.factor,
      ),
      campo(
        key: PreciosPage.claveMedia,
        label: 'Factor complejidad media',
        helper: 'No puede ser menor que el de baja.',
        controller: _media,
        campoApi: 'factores.MEDIA',
        validator: ValidacionesPrecios.factor,
      ),
      campo(
        key: PreciosPage.claveAlta,
        label: 'Factor complejidad alta',
        helper: 'No puede ser menor que el de media.',
        controller: _alta,
        campoApi: 'factores.ALTA',
        validator: ValidacionesPrecios.factor,
      ),
    ];

    return CfCard(
      title: 'Cambiar los valores',
      subtitle:
          'Con punto decimal y hasta 2 decimales. Al guardar se crea una '
          'versión nueva; las anteriores quedan en el historial.',
      child: Form(
        key: _formulario,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, restricciones) {
                if (restricciones.maxWidth < 600) {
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
                final ancho = (restricciones.maxWidth - tokens.espacioLg) / 2;
                return Wrap(
                  spacing: tokens.espacioLg,
                  runSpacing: tokens.espacioMd,
                  children: [
                    for (final c in campos) SizedBox(width: ancho, child: c),
                  ],
                );
              },
            ),
            SizedBox(height: tokens.espacioLg),
            Align(
              alignment: Alignment.centerRight,
              child: CfButton(
                key: PreciosPage.claveGuardar,
                label: 'Guardar versión nueva',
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

/// Valores de la versión vigente.
class _TarjetaVigente extends StatelessWidget {
  const _TarjetaVigente({required this.version});

  final VersionPrecios version;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    Widget cifra(String titulo, String valor) => ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 150),
      child: CfCard(
        padding: EdgeInsets.all(tokens.espacioMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(titulo, style: textos.bodySmall),
            Text(
              valor,
              style: textos.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
    return CfCard(
      key: PreciosPage.claveVigente,
      variant: CfCardVariant.pastel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: tokens.espacioMd,
            runSpacing: tokens.espacioSm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text('Versión vigente', style: textos.titleLarge),
              ),
              const CfTag(
                label: 'Vigente',
                severity: CfTagSeverity.success,
                icon: Icons.check_rounded,
                rounded: true,
              ),
            ],
          ),
          SizedBox(height: tokens.espacioXs),
          Text(
            'Vigente desde ${PreciosPage.fecha(version.vigenteDesde)}'
            '${version.creadaPor == null ? '' : ' · creada por ${version.creadaPor}'}',
            style: textos.bodyMedium,
          ),
          SizedBox(height: tokens.espacioLg),
          Wrap(
            spacing: tokens.espacioMd,
            runSpacing: tokens.espacioMd,
            children: [
              cifra(
                'Mano de obra por hora',
                version.costoManoObraHora.formateado,
              ),
              cifra('Complejidad baja', PreciosPage.factor(version.factorBaja)),
              cifra(
                'Complejidad media',
                PreciosPage.factor(version.factorMedia),
              ),
              cifra('Complejidad alta', PreciosPage.factor(version.factorAlta)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tabla de versiones: la vigente y las anteriores.
class _TablaVersiones extends StatelessWidget {
  const _TablaVersiones({required this.versiones});

  final List<VersionPrecios> versiones;

  @override
  Widget build(BuildContext context) {
    return CfDataTable<VersionPrecios>(
      key: PreciosPage.claveHistorial,
      etiqueta: 'Historial de versiones de precios',
      filas: versiones,
      tituloVacio: 'Aún no hay versiones',
      mensajeVacio: 'Crea la primera con el formulario.',
      anchoMinimoTabla: 760,
      columnas: [
        CfColumna(
          titulo: 'Desde',
          flex: 3,
          celda: (v) => Text(PreciosPage.fecha(v.vigenteDesde)),
        ),
        CfColumna(
          titulo: 'Hasta',
          flex: 3,
          celda: (v) => v.vigenteHasta == null
              ? const Align(
                  alignment: Alignment.centerLeft,
                  child: CfTag(
                    label: 'Vigente',
                    severity: CfTagSeverity.success,
                    rounded: true,
                  ),
                )
              : Text(PreciosPage.fecha(v.vigenteHasta!)),
        ),
        CfColumna(
          titulo: 'Mano de obra/h',
          flex: 2,
          numerica: true,
          celda: (v) => Text(v.costoManoObraHora.formateado),
        ),
        CfColumna(
          titulo: 'Baja',
          numerica: true,
          celda: (v) => Text(PreciosPage.factor(v.factorBaja)),
        ),
        CfColumna(
          titulo: 'Media',
          numerica: true,
          celda: (v) => Text(PreciosPage.factor(v.factorMedia)),
        ),
        CfColumna(
          titulo: 'Alta',
          numerica: true,
          celda: (v) => Text(PreciosPage.factor(v.factorAlta)),
        ),
        CfColumna(
          titulo: 'Creada por',
          flex: 2,
          celda: (v) => Text(v.creadaPor ?? '—'),
        ),
      ],
    );
  }
}
