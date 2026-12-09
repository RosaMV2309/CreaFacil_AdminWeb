import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/network/red.dart';
import '../../domain/entidades_catalogo.dart';
import '../../domain/precio.dart';
import '../../domain/receta.dart';
import '../../domain/servicios.dart';
import '../servicios_providers.dart';
import 'comunes_catalogo.dart';

/// Estado de los estimados del servidor (BAJA, MEDIA y ALTA ×1).
sealed class EstadoEstimados {
  const EstadoEstimados();
}

/// Aún no se pidieron (servicio sin receta al abrir: no se llama a la API).
final class EstimadosSinPedir extends EstadoEstimados {
  const EstimadosSinPedir();
}

final class EstimadosCargando extends EstadoEstimados {
  const EstimadosCargando();
}

final class EstimadosListos extends EstadoEstimados {
  const EstimadosListos(this.valores);
  final Map<Complejidad, Precio> valores;
}

/// 422: el servidor dice que el servicio se cotiza por WhatsApp.
final class EstimadosWhatsapp extends EstadoEstimados {
  const EstimadosWhatsapp(this.mensaje);
  final String mensaje;
}

/// 429: se alcanzó el límite de cálculos por minuto.
final class EstimadosLimite extends EstadoEstimados {
  const EstimadosLimite();
}

final class EstimadosError extends EstadoEstimados {
  const EstimadosError(this.mensaje);
  final String mensaje;
}

/// Pide al servidor los 3 estimados, de uno en uno, y se detiene en el
/// primer error (así un 422 o un 429 no provoca más llamadas). Nunca se
/// repite sola: solo se llama al abrir, al guardar o con «Volver a calcular».
Future<EstadoEstimados> pedirEstimados(
  EstimadorRepository repositorio,
  String servicioId,
) async {
  final valores = <Complejidad, Precio>{};
  for (final complejidad in Complejidad.values) {
    try {
      valores[complejidad] = await repositorio.calcular(
        servicioId,
        complejidad,
      );
    } on ApiException catch (error) {
      return switch (error.estadoHttp) {
        422 => EstimadosWhatsapp(error.mensaje),
        429 => const EstimadosLimite(),
        _ => EstimadosError(error.mensaje),
      };
    }
  }
  return EstimadosListos(valores);
}

/// Receta del servicio en un diálogo [RF-08][RF-07][RNF-05]: horas de mano
/// de obra por unidad y cantidad de referencia de cada material habitual.
///
/// Guardar envía SOLO horas y cantidades con los MISMOS materiales. Después
/// (y al abrir un servicio con receta) muestra el estimado DEL SERVIDOR para
/// 1 unidad en baja, media y alta, la etiqueta «Cotizable» o «Se cotiza por
/// WhatsApp» y un aviso informativo si el estimado en baja se aleja más de
/// un 25 % del precio «Desde».
class RecetaServicio extends ConsumerStatefulWidget {
  const RecetaServicio({required this.servicio, super.key});

  final ServicioDetalle servicio;

  static const claveHoras = ValueKey('receta-horas');
  static const claveGuardar = ValueKey('receta-guardar');
  static const claveAviso = ValueKey('receta-aviso');
  static const claveAvisoDesde = ValueKey('receta-aviso-desde');
  static const claveEstimados = ValueKey('receta-estimados');
  static const claveRecalcular = ValueKey('receta-recalcular');
  static const claveEtiqueta = ValueKey('receta-etiqueta');
  static ValueKey<String> claveCantidad(String materialId) =>
      ValueKey('receta-cantidad-$materialId');
  static ValueKey<String> claveEstimado(Complejidad c) =>
      ValueKey('receta-estimado-${c.api}');

  static const textoCotizable = 'Cotizable';
  static const textoWhatsapp = 'Se cotiza por WhatsApp';
  static const textoAvisoDesde =
      'El estimado se aleja del precio Desde; revisa las horas o las '
      'cantidades.';
  static const textoLimite =
      'Se alcanzó el límite de cálculos por minuto. Espera un momento y '
      'pulsa «Volver a calcular».';
  static const textoGuardada = 'Se guardó la receta.';
  static const textoSinCambios = 'No hay cambios que guardar.';

  /// Abre el diálogo y devuelve el servicio guardado (o `null`).
  static Future<ServicioDetalle?> abrir(
    BuildContext context, {
    required ServicioDetalle servicio,
  }) => CfDialog.mostrar<ServicioDetalle>(
    context,
    builder: (_) => RecetaServicio(servicio: servicio),
  );

  @override
  ConsumerState<RecetaServicio> createState() => _RecetaServicioState();
}

class _RecetaServicioState extends ConsumerState<RecetaServicio> {
  static const _campos = {'horasManoObraReferencia'};

  final _formulario = GlobalKey<FormState>();
  late ServicioDetalle _servicio = widget.servicio;
  late final _horas = TextEditingController(
    text: widget.servicio.horasManoObraReferencia?.textoApi,
  );
  late final _cantidades = {
    for (final m in widget.servicio.materiales)
      m.id: TextEditingController(text: m.cantidadReferencial?.textoApi),
  };

  bool _guardando = false;
  ServicioDetalle? _guardado;
  Map<String, String> _errores = const {};
  AvisoCatalogo? _aviso;
  EstadoEstimados _estimados = const EstimadosSinPedir();

  @override
  void initState() {
    super.initState();
    // Al abrir un servicio con receta se piden los estimados una sola vez.
    if (_servicio.cotizable) {
      _calcular();
    }
  }

  @override
  void dispose() {
    _horas.dispose();
    for (final c in _cantidades.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _calcular() async {
    if (_estimados is EstimadosCargando) {
      return;
    }
    setState(() => _estimados = const EstimadosCargando());
    final estado = await pedirEstimados(
      ref.read(estimadorRepositoryProvider),
      _servicio.id,
    );
    if (mounted) {
      setState(() => _estimados = estado);
    }
  }

  /// Errores del servidor por campo: `materiales.<n>.cantidadReferencial`
  /// se lleva al material de la posición n.
  Map<String, String> _erroresDe(ApiException error) {
    final porCampo = <String, String>{};
    for (final d in error.detalles) {
      final campo = d.campo;
      if (campo == null) {
        continue;
      }
      final partes = campo.split('.');
      if (partes.length >= 2 && partes.first == 'materiales') {
        final i = int.tryParse(partes[1]);
        if (i != null && i < _servicio.materiales.length) {
          porCampo.putIfAbsent(_servicio.materiales[i].id, () => d.mensaje);
        }
      } else if (_campos.contains(campo)) {
        porCampo.putIfAbsent(campo, () => d.mensaje);
      }
    }
    return porCampo;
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
    final datos = DatosReceta(
      horas: ValidacionesReceta.leer(_horas.text),
      cantidades: {
        for (final e in _cantidades.entries)
          e.key: ValidacionesReceta.leer(e.value.text),
      },
    );
    if (datos.igualA(_servicio)) {
      setState(
        () => _aviso = const AvisoCatalogo(
          RecetaServicio.textoSinCambios,
          severidad: CfMessageSeverity.info,
        ),
      );
      return;
    }
    setState(() => _guardando = true);
    try {
      final guardado = await ref
          .read(serviciosControllerProvider.notifier)
          .actualizar(_servicio.id, datos.aJson(_servicio));
      if (!mounted) {
        return;
      }
      setState(() {
        _guardando = false;
        _servicio = guardado;
        _guardado = guardado;
        _aviso = const AvisoCatalogo(RecetaServicio.textoGuardada);
        _estimados = const EstimadosSinPedir();
      });
      // Tras guardar se muestran los estimados del servidor (una vez).
      if (guardado.cotizable) {
        await _calcular();
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      final porCampo = error.estadoHttp == 400
          ? _erroresDe(error)
          : <String, String>{};
      setState(() {
        _guardando = false;
        _errores = porCampo;
        _aviso = porCampo.isNotEmpty && porCampo.length == error.detalles.length
            ? null
            : AvisoCatalogo.desdeError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final separacion = SizedBox(height: tokens.espacioLg);
    final precios = {
      for (final m
          in ref.watch(materialesActivosProvider).value ??
              const <MaterialCatalogo>[])
        m.id: m.precioUnitario,
    };
    final desde = _servicio.precioBaseReferencial;

    return CfDialog(
      titulo: 'Receta del servicio',
      subtitulo: _servicio.nombre,
      cerrable: !_guardando,
      anchoMaximo: 720,
      acciones: [
        CfButton(
          label: 'Cerrar',
          variant: CfButtonVariant.text,
          onPressed: _guardando
              ? null
              : () => Navigator.of(context).pop(_guardado),
        ),
        CfButton(
          key: RecetaServicio.claveGuardar,
          label: 'Guardar receta',
          icon: Icons.save_outlined,
          loading: _guardando,
          onPressed: _guardar,
        ),
      ],
      child: Form(
        key: _formulario,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_aviso != null) ...[
              _aviso!.mostrar(key: RecetaServicio.claveAviso),
              separacion,
            ],
            Text(
              'La receta es para 1 unidad. Con ella el servidor calcula el '
              'estimado (RF-07). Déjala vacía si el servicio se cotiza por '
              'WhatsApp. Cambiarla cambia los estimados futuros, no las '
              'cotizaciones ya guardadas.',
              style: textos.bodyMedium,
            ),
            separacion,
            CfInputText(
              key: RecetaServicio.claveHoras,
              label: 'Horas de mano de obra por unidad (opcional)',
              hint: 'Por ejemplo, 1.10',
              helper: 'Con punto decimal y hasta 2 decimales.',
              controller: _horas,
              enabled: !_guardando,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              maxLength: 6,
              prefixIcon: Icons.schedule_rounded,
              validator: ValidacionesReceta.horas,
              errorText: _errores['horasManoObraReferencia'],
              onChanged: (_) => _limpiarError('horasManoObraReferencia'),
            ),
            separacion,
            Semantics(
              header: true,
              child: Text(
                'Cantidades de referencia',
                style: textos.titleMedium,
              ),
            ),
            SizedBox(height: tokens.espacioSm),
            if (_servicio.materiales.isEmpty)
              const CfMessage(
                text:
                    'Este servicio no tiene materiales habituales. Añádelos '
                    'con «Editar» para poder cotizarlo.',
              )
            else
              for (final m in _servicio.materiales) ...[
                _FilaMaterial(
                  material: m,
                  precio: precios[m.id],
                  controller: _cantidades[m.id]!,
                  enabled: !_guardando,
                  errorText: _errores[m.id],
                  onChanged: () => _limpiarError(m.id),
                ),
                SizedBox(height: tokens.espacioMd),
              ],
            separacion,
            _PanelEstimados(
              estado: _estimados,
              cotizable: _servicio.cotizable,
              desde: desde,
              onRecalcular: _guardando ? null : _calcular,
            ),
          ],
        ),
      ),
    );
  }

  void _limpiarError(String campo) {
    if (_errores.containsKey(campo)) {
      setState(() => _errores = {..._errores}..remove(campo));
    }
  }
}

/// Material de la receta: nombre, unidad, precio unitario (solo referencia,
/// no editable aquí) y la cantidad editable.
class _FilaMaterial extends StatelessWidget {
  const _FilaMaterial({
    required this.material,
    required this.precio,
    required this.controller,
    required this.enabled,
    required this.errorText,
    required this.onChanged,
  });

  final MaterialDeServicio material;
  final Precio? precio;
  final TextEditingController controller;
  final bool enabled;
  final String? errorText;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final referencia = [
      'Unidad: ${material.unidad}',
      if (precio != null) 'Precio unitario: ${precio!.formateado} (referencia)',
    ].join(' · ');
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          material.nombre,
          style: textos.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(referencia, style: textos.bodySmall),
        if (!material.activo) ...[
          SizedBox(height: tokens.espacioXs),
          const CfTag(
            label: 'Inactivo: no cuenta en el estimado',
            severity: CfTagSeverity.warning,
          ),
        ],
      ],
    );
    final campo = CfInputText(
      key: RecetaServicio.claveCantidad(material.id),
      label: 'Cantidad (${material.unidad})',
      controller: controller,
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      maxLength: 8,
      validator: ValidacionesReceta.cantidad,
      errorText: errorText,
      onChanged: (_) => onChanged(),
    );
    return LayoutBuilder(
      builder: (context, restricciones) {
        if (restricciones.maxWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              info,
              SizedBox(height: tokens.espacioSm),
              campo,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: tokens.espacioSm),
                child: info,
              ),
            ),
            SizedBox(width: tokens.espacioMd),
            SizedBox(width: 200, child: campo),
          ],
        );
      },
    );
  }
}

/// Estimados del servidor para 1 unidad, etiqueta de cotizable y aviso
/// informativo del 25 %.
class _PanelEstimados extends StatelessWidget {
  const _PanelEstimados({
    required this.estado,
    required this.cotizable,
    required this.desde,
    required this.onRecalcular,
  });

  final EstadoEstimados estado;
  final bool cotizable;
  final Precio? desde;
  final VoidCallback? onRecalcular;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final esWhatsapp =
        estado is EstimadosWhatsapp ||
        (!cotizable && estado is EstimadosSinPedir);
    final etiqueta = switch (estado) {
      EstimadosListos() => const CfTag(
        key: RecetaServicio.claveEtiqueta,
        label: RecetaServicio.textoCotizable,
        severity: CfTagSeverity.success,
        icon: Icons.check_rounded,
        rounded: true,
      ),
      _ when esWhatsapp => const CfTag(
        key: RecetaServicio.claveEtiqueta,
        label: RecetaServicio.textoWhatsapp,
        severity: CfTagSeverity.warning,
        icon: Icons.chat_outlined,
        rounded: true,
      ),
      _ => null,
    };

    final List<Widget> contenido = switch (estado) {
      EstimadosCargando() => const [
        CfSpinner(label: 'Calculando el estimado en el servidor…'),
      ],
      EstimadosListos(:final valores) => [
        Wrap(
          spacing: tokens.espacioMd,
          runSpacing: tokens.espacioMd,
          children: [
            for (final c in Complejidad.values)
              _Cifra(
                key: RecetaServicio.claveEstimado(c),
                titulo: 'Complejidad ${c.etiqueta.toLowerCase()}',
                valor: valores[c]!.formateado,
              ),
            _Cifra(
              titulo: 'Precio «Desde»',
              valor: desde?.formateado ?? 'Sin precio',
            ),
          ],
        ),
        if (estimadoAlejadoDelDesde(
          estimadoBaja: valores[Complejidad.baja]!,
          desde: desde,
        )) ...[
          SizedBox(height: tokens.espacioMd),
          const CfMessage(
            key: RecetaServicio.claveAvisoDesde,
            severity: CfMessageSeverity.warning,
            text: RecetaServicio.textoAvisoDesde,
          ),
        ],
      ],
      EstimadosWhatsapp(:final mensaje) => [
        CfMessage(text: '$mensaje Completa las horas y las cantidades.'),
      ],
      EstimadosLimite() => const [
        CfMessage(
          severity: CfMessageSeverity.warning,
          title: 'Demasiados cálculos',
          text: RecetaServicio.textoLimite,
        ),
      ],
      EstimadosError(:final mensaje) => [
        CfMessage(
          severity: CfMessageSeverity.error,
          title: 'No se pudo calcular el estimado',
          text: mensaje,
        ),
      ],
      EstimadosSinPedir() => [
        Text(
          cotizable
              ? 'Pulsa «Volver a calcular» para ver el estimado.'
              : 'Sin receta completa (horas y al menos un material activo '
                    'con cantidad) el cliente verá «Se cotiza por WhatsApp».',
          style: textos.bodyMedium,
        ),
      ],
    };

    final reintentar =
        estado is EstimadosLimite ||
        estado is EstimadosError ||
        (estado is EstimadosSinPedir && cotizable) ||
        estado is EstimadosListos;

    return CfCard(
      key: RecetaServicio.claveEstimados,
      variant: CfCardVariant.pastel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: tokens.espacioMd,
            runSpacing: tokens.espacioSm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Estimado del servidor (1 unidad)',
                  style: textos.titleMedium,
                ),
              ),
              ?etiqueta,
            ],
          ),
          SizedBox(height: tokens.espacioXs),
          Text(
            'Es un valor estimado (RN-01): el precio final lo confirma la '
            'administradora.',
            style: textos.bodySmall,
          ),
          SizedBox(height: tokens.espacioMd),
          ...contenido,
          if (reintentar) ...[
            SizedBox(height: tokens.espacioMd),
            Align(
              alignment: Alignment.centerLeft,
              child: CfButton(
                key: RecetaServicio.claveRecalcular,
                label: 'Volver a calcular',
                icon: Icons.refresh_rounded,
                variant: CfButtonVariant.outlined,
                onPressed: onRecalcular,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Cifra extends StatelessWidget {
  const _Cifra({required this.titulo, required this.valor, super.key});

  final String titulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 140),
      child: CfCard(
        padding: EdgeInsets.all(tokens.espacioMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(titulo, style: textos.bodySmall),
            Text(
              valor,
              style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
