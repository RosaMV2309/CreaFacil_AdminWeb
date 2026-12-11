import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/enlaces/enlaces.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/network/red.dart';
import '../../domain/pedido.dart';

/// Etiqueta del estado del pedido con la paleta: pendiente con acento
/// dorado, en proceso y listo en azul, entregado en azul intenso y
/// cancelado en coral.
CfTag etiquetaEstadoPedido(EstadoPedido estado, {Key? key}) => CfTag(
  key: key,
  label: estado.etiqueta,
  rounded: true,
  severity: switch (estado) {
    EstadoPedido.pendiente => CfTagSeverity.warning,
    EstadoPedido.enProceso => CfTagSeverity.info,
    EstadoPedido.listo => CfTagSeverity.primary,
    EstadoPedido.entregado => CfTagSeverity.success,
    EstadoPedido.cancelado => CfTagSeverity.danger,
  },
  icon: switch (estado) {
    EstadoPedido.pendiente => Icons.schedule_rounded,
    EstadoPedido.enProceso => Icons.construction_rounded,
    EstadoPedido.listo => Icons.inventory_rounded,
    EstadoPedido.entregado => Icons.check_rounded,
    EstadoPedido.cancelado => Icons.close_rounded,
  },
);

/// Resultado de un diálogo que llama a la API.
sealed class ResultadoAccion<T> {
  const ResultadoAccion();
}

/// La API aceptó la acción.
class AccionRealizada<T> extends ResultadoAccion<T> {
  const AccionRealizada(this.valor);

  final T valor;
}

/// 409 (o 404): los datos cambiaron en el servidor; hay que recargar.
class AccionRechazada<T> extends ResultadoAccion<T> {
  const AccionRechazada(this.mensaje);

  final String mensaje;
}

/// Reparte el error de la API de un diálogo: 409/404 cierran el diálogo
/// ([AccionRechazada]); 400 por campo van a [campos]; el resto, a un aviso.
({AccionRechazada<T>? rechazo, Map<String, String> porCampo, String? aviso})
repartirError<T>(ApiException error, Set<String> campos) {
  if (error.estadoHttp == 409 || error.estadoHttp == 404) {
    return (
      rechazo: AccionRechazada<T>(error.mensaje),
      porCampo: const {},
      aviso: null,
    );
  }
  final porCampo = <String, String>{};
  final otros = <String>[];
  if (error.estadoHttp == 400 && error.detalles.isNotEmpty) {
    for (final d in error.detalles) {
      if (d.campo != null && campos.contains(d.campo)) {
        porCampo.putIfAbsent(d.campo!, () => d.mensaje);
      } else {
        otros.add(d.mensaje);
      }
    }
  } else {
    otros.add(error.mensaje);
  }
  return (
    rechazo: null,
    porCampo: porCampo,
    aviso: otros.isEmpty ? null : otros.join('\n'),
  );
}

/// Campo de fecha `dd/mm/aaaa` con botón de calendario.
class CampoFecha extends StatelessWidget {
  const CampoFecha({
    required this.label,
    required this.controller,
    required this.primera,
    this.validator,
    this.errorText,
    this.helper,
    this.enabled = true,
    this.onChanged,
    super.key,
  });

  final String label;
  final TextEditingController controller;

  /// Primer día que ofrece el calendario.
  final DateTime primera;
  final FormFieldValidator<String>? validator;
  final String? errorText;
  final String? helper;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  Future<void> _elegir(BuildContext context) async {
    final actual = Dia.leer(controller.text);
    final ultima = DateTime(primera.year + 3, primera.month, primera.day);
    final inicial = actual == null || actual.isBefore(primera)
        ? primera
        : (actual.isAfter(ultima) ? ultima : actual);
    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: primera,
      lastDate: ultima,
      helpText: label,
    );
    if (elegida != null) {
      controller.text = Dia.formato(elegida);
      onChanged?.call(controller.text);
    }
  }

  @override
  Widget build(BuildContext context) => CfInputText(
    label: label,
    hint: 'dd/mm/aaaa',
    helper: helper,
    controller: controller,
    enabled: enabled,
    keyboardType: TextInputType.datetime,
    maxLength: 10,
    prefixIcon: Icons.event_outlined,
    validator: validator,
    errorText: errorText,
    onChanged: onChanged,
    suffix: IconButton(
      tooltip: 'Elegir en el calendario',
      icon: const Icon(Icons.calendar_month_rounded),
      onPressed: enabled ? () => _elegir(context) : null,
    ),
  );
}

/// Botón «Escribir por WhatsApp» (solo enlace externo, sin chat propio).
/// No se muestra si el cliente no tiene teléfono.
class BotonWhatsAppCliente extends ConsumerWidget {
  const BotonWhatsAppCliente({required this.telefono, super.key});

  final String? telefono;

  static const clave = ValueKey('cliente-whatsapp');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enlace = enlaceWhatsApp(telefono);
    if (enlace == null) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: CfButton(
        key: clave,
        label: 'Escribir por WhatsApp',
        icon: Icons.chat_outlined,
        variant: CfButtonVariant.outlined,
        tooltip: 'Abre WhatsApp en otra pestaña',
        onPressed: () async {
          final abierto = await ref.read(abridorEnlacesProvider).abrir(enlace);
          if (!abierto && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('No se pudo abrir WhatsApp.')),
            );
          }
        },
      ),
    );
  }
}

/// Datos de contacto del cliente con su enlace de WhatsApp.
class TarjetaCliente extends StatelessWidget {
  const TarjetaCliente({required this.cliente, super.key});

  final ClienteContacto cliente;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    return CfCard(
      title: 'Cliente',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            cliente.nombre,
            style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          SizedBox(height: tokens.espacioXs),
          Text('Correo: ${cliente.email}', style: textos.bodyMedium),
          Text(
            'Teléfono: ${cliente.telefono ?? 'No registrado'}',
            style: textos.bodyMedium,
          ),
          if (cliente.telefono != null) ...[
            SizedBox(height: tokens.espacioMd),
            BotonWhatsAppCliente(telefono: cliente.telefono),
          ],
        ],
      ),
    );
  }
}
