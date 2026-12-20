import 'package:flutter/material.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/theme/app_colors.dart';

/// Comprobante a pantalla completa, entero y con zoom (rueda del ratón,
/// gesto de pellizco o arrastre), para que la administradora pueda leer bien
/// una captura larga de teléfono antes de confirmar el pago.
class VisorComprobante extends StatelessWidget {
  const VisorComprobante({required this.url, super.key});

  final String url;

  static const clave = ValueKey('visor-comprobante');
  static const claveZoom = ValueKey('visor-comprobante-zoom');
  static const claveCerrar = ValueKey('visor-comprobante-cerrar');

  static Future<void> abrir(BuildContext context, String url) =>
      showDialog<void>(
        context: context,
        builder: (_) => VisorComprobante(url: url),
      );

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    return Dialog.fullscreen(
      key: clave,
      backgroundColor: AppColors.fondo,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.all(tokens.espacioMd),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Comprobante del pago',
                          style: textos.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Acerca con la rueda del ratón o con dos dedos y '
                          'arrastra para recorrerlo.',
                          style: textos.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  CfButton(
                    key: claveCerrar,
                    label: 'Cerrar',
                    icon: Icons.close_rounded,
                    variant: CfButtonVariant.text,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.borde),
            Expanded(
              child: InteractiveViewer(
                key: claveZoom,
                maxScale: 6,
                child: SizedBox.expand(
                  child: CfMiniatura(
                    url: url,
                    descripcion: 'Comprobante del pago',
                    radio: 0,
                    ajuste: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
