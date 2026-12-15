import 'package:flutter/material.dart';

import '../../../core/design_system/cf_components.dart';
import 'bandeja_pagos_tab.dart';
import 'configuracion_pagos_tab.dart';

/// Sección «Pagos» del panel (borrador DERCAS v1.1) con dos pestañas:
/// «Por revisar» (bandeja) y «Configuración» (cuenta y anticipo).
class PagosPage extends StatelessWidget {
  const PagosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const SafeArea(
      child: CfTabs(
        tabs: [
          CfTab(
            etiqueta: 'Por revisar',
            icono: Icons.fact_check_outlined,
            contenido: BandejaPagosTab(),
          ),
          CfTab(
            etiqueta: 'Configuración',
            icono: Icons.account_balance_outlined,
            contenido: ConfiguracionPagosTab(),
          ),
        ],
      ),
    );
  }
}
