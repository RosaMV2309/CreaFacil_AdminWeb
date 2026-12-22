import 'package:creafacil_admin/core/design_system/cf_components.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/features/pagos/domain/pago.dart';
import 'package:creafacil_admin/features/pagos/presentation/bandeja_pagos_tab.dart';
import 'package:creafacil_admin/features/pagos/presentation/configuracion_pagos_tab.dart';
import 'package:creafacil_admin/features/pagos/presentation/widgets/dialogo_registrar_pago.dart';
import 'package:creafacil_admin/features/pagos/presentation/widgets/dialogo_revisar_pago.dart';
import 'package:creafacil_admin/features/pagos/presentation/widgets/tarjeta_pagos_pedido.dart';
import 'package:creafacil_admin/features/pagos/presentation/widgets/visor_comprobante.dart';
import 'package:creafacil_admin/features/pedidos/domain/pedido.dart';
import 'package:creafacil_admin/features/pedidos/presentation/pedido_detalle_page.dart';
import 'package:creafacil_admin/features/pedidos/presentation/widgets/dialogo_cambio_estado.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/montar_fase4.dart';
import '../../helpers/pagos_falso.dart';
import '../../helpers/pedidos_falso.dart';

Future<void> _elegir(WidgetTester tester, Key select, String opcion) async {
  await pulsar(tester, find.byKey(select));
  await pulsar(tester, find.text(opcion).last);
}

Finder _tarjeta(String texto) => dentroDe(TarjetaPagosPedido.clave, texto);

/// Simula que `GET /admin/pedidos/:id/pago` falla.
class _RepoSinResumen extends RepositorioPagosFalso {
  _RepoSinResumen({super.bandeja});

  @override
  Future<PagoPedido> pagoDePedido(String pedidoId) async =>
      throw conflicto('Sin conexión.');
}

void main() {
  group('Bandeja «Por revisar»', () {
    testWidgets('lista con columnas, vacía y filtros por estado y tipo', (
      tester,
    ) async {
      final repo = RepositorioPagosFalso(
        bandeja: [
          bandejaPrueba(),
          bandejaPrueba(
            id: 'g2',
            cliente: 'Beto',
            tipo: TipoPago.saldo,
            estado: EstadoPago.confirmado,
            monto: '19.31',
            referencia: null,
            comprobante: false,
          ),
        ],
      );
      await montarFase4(tester, ruta: Rutas.pagos, pagos: repo);
      expect(repo.llamadas.last, 'listar:1:PENDIENTE_REVISION:-');
      for (final t in [
        'Fecha del pago',
        'Cliente',
        'Pedido',
        'Tipo',
        'Método',
        'Monto',
        'Referencia',
        'Estado',
      ]) {
        expect(dentroDe(BandejaPagosTab.claveTabla, t), findsWidgets);
      }
      final f = BandejaPagosTab.claveFila('g1');
      expect(dentroDe(f, '09/12/2026'), findsOneWidget);
      expect(dentroDe(f, 'Ana Cliente'), findsOneWidget);
      expect(dentroDe(f, '19,32'), findsOneWidget);
      expect(dentroDe(f, 'ABC123'), findsOneWidget);
      expect(dentroDe(f, 'Por revisar'), findsOneWidget);
      expect(find.byKey(BandejaPagosTab.claveFila('g2')), findsNothing);

      await _elegir(tester, BandejaPagosTab.claveEstado, 'Todos');
      expect(repo.llamadas.last, 'listar:1:todos:-');
      expect(find.byKey(BandejaPagosTab.claveFila('g2')), findsOneWidget);

      await _elegir(tester, BandejaPagosTab.claveTipo, 'Saldo');
      expect(repo.llamadas.last, 'listar:1:todos:SALDO');
      expect(find.byKey(BandejaPagosTab.claveFila('g1')), findsNothing);

      await _elegir(tester, BandejaPagosTab.claveEstado, 'Rechazado');
      expect(find.text('No hay pagos con estos filtros'), findsOneWidget);
    });

    testWidgets('filtro «Abono» y resumen del pedido al revisar', (
      tester,
    ) async {
      final repo = RepositorioPagosFalso(
        bandeja: [
          bandejaPrueba(),
          bandejaPrueba(id: 'g3', tipo: TipoPago.abono, monto: '7.50'),
        ],
        pagosPedido: {
          'p1': pagoPedidoPrueba(
            resumen: resumenPrueba(total: '5.00', enRevision: '7.50'),
          ),
        },
      );
      await montarFase4(tester, ruta: Rutas.pagos, pagos: repo);
      expect(
        dentroDe(BandejaPagosTab.claveTabla, 'Monto declarado'),
        findsOneWidget,
      );
      await _elegir(tester, BandejaPagosTab.claveTipo, 'Abono');
      expect(repo.llamadas.last, 'listar:1:PENDIENTE_REVISION:ABONO');
      expect(find.byKey(BandejaPagosTab.claveFila('g1')), findsNothing);
      expect(dentroDe(BandejaPagosTab.claveFila('g3'), '7,50'), findsOneWidget);
      await _elegir(tester, BandejaPagosTab.claveTipo, 'Todos los tipos');
      expect(repo.llamadas.last, 'listar:1:PENDIENTE_REVISION:-');

      await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g3')));
      expect(find.text('Pago · Abono · Transferencia'), findsOneWidget);
      const resumen = ResumenPedidoRevision.clave;
      expect(dentroDe(resumen, 'Precio acordado'), findsOneWidget);
      expect(dentroDe(resumen, '38,63'), findsOneWidget);
      expect(dentroDe(resumen, '5,00'), findsOneWidget);
      expect(dentroDe(resumen, '7,50'), findsOneWidget);
      expect(dentroDe(resumen, '33,63'), findsOneWidget);
      expect(dentroDe(resumen, 'No (tentativo)'), findsOneWidget);
    });

    testWidgets('resumen del pedido no disponible al revisar', (tester) async {
      final repo = _RepoSinResumen(bandeja: [bandejaPrueba()]);
      await montarFase4(tester, ruta: Rutas.pagos, pagos: repo);
      await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
      expect(
        dentroDe(ResumenPedidoRevision.clave, 'No se pudo cargar'),
        findsOneWidget,
      );
    });

    testWidgets('vacía, paginación, error y reintentar', (tester) async {
      final repo = RepositorioPagosFalso();
      await montarFase4(tester, ruta: Rutas.pagos, pagos: repo);
      expect(find.text('No hay pagos por revisar'), findsOneWidget);

      repo.bandeja.addAll([
        for (var i = 1; i <= 21; i++) bandejaPrueba(id: 'x$i'),
      ]);
      await pulsar(tester, find.byKey(BandejaPagosTab.claveActualizar));
      await pulsar(tester, find.byKey(CfDataTable.claveSiguiente));
      expect(repo.llamadas.last, 'listar:2:PENDIENTE_REVISION:-');
      expect(find.byKey(BandejaPagosTab.claveFila('x21')), findsOneWidget);

      repo.errorListar = conflicto('No hay conexión con el servidor.');
      await pulsar(tester, find.byKey(BandejaPagosTab.claveActualizar));
      expect(find.text('No hay conexión con el servidor.'), findsOneWidget);
      repo.errorListar = null;
      await pulsar(tester, find.text('Reintentar'));
      expect(find.byKey(BandejaPagosTab.claveFila('x21')), findsOneWidget);
    });

    testWidgets(
      'revisar: comprobante con enlace temporal y recarga si caduca',
      (tester) async {
        final repo = RepositorioPagosFalso(bandeja: [bandejaPrueba()])
          ..enlaces = [
            // Ya caducado respecto a «hoy» (10/12/2026 10:00).
            EnlaceComprobante(
              url: 'https://api.test/viejo.png',
              caducaEn: DateTime(2026, 12, 10, 9),
            ),
            EnlaceComprobante(
              url: 'https://api.test/nuevo.png',
              caducaEn: DateTime(2026, 12, 10, 11),
            ),
          ];
        await montarFase4(tester, ruta: Rutas.pagos, pagos: repo);
        await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
        expect(find.text('Pago · Anticipo · Transferencia'), findsOneWidget);
        expect(
          find.text('Ana Cliente (cliente-g1@correo.test)'),
          findsOneWidget,
        );
        expect(find.byKey(DialogoRevisarPago.claveCaducado), findsOneWidget);
        expect(find.byType(CfMiniatura), findsNothing);

        await pulsar(tester, find.byKey(DialogoRevisarPago.claveRecargar));
        expect(repo.llamadas.where((l) => l == 'comprobante:g1'), hasLength(2));
        expect(find.byKey(DialogoRevisarPago.claveCaducado), findsNothing);
        final img = tester.widget<CfMiniatura>(find.byType(CfMiniatura));
        expect(img.url, 'https://api.test/nuevo.png');
        // Se ve ENTERA (sin recortar) aunque sea una captura larga.
        expect(img.ajuste, BoxFit.contain);
        expect(find.textContaining('El enlace caduca'), findsOneWidget);

        // «Ver completo» la abre a pantalla completa con zoom.
        await pulsar(tester, find.byKey(DialogoRevisarPago.claveVerCompleto));
        expect(find.byKey(VisorComprobante.clave), findsOneWidget);
        expect(find.byKey(VisorComprobante.claveZoom), findsOneWidget);
        final enVisor = tester.widget<CfMiniatura>(
          find.descendant(
            of: find.byKey(VisorComprobante.clave),
            matching: find.byType(CfMiniatura),
          ),
        );
        expect(
          [enVisor.url, enVisor.ajuste],
          ['https://api.test/nuevo.png', BoxFit.contain],
        );
        await pulsar(tester, find.byKey(VisorComprobante.claveCerrar));
        expect(find.byKey(VisorComprobante.clave), findsNothing);

        // Tocar la imagen también abre el visor.
        await pulsar(tester, find.byKey(DialogoRevisarPago.claveImagen));
        expect(find.byKey(VisorComprobante.clave), findsOneWidget);
        await pulsar(tester, find.byKey(VisorComprobante.claveCerrar));

        await pulsar(tester, find.byKey(DialogoRevisarPago.claveCerrar));
        expect(find.byType(DialogoRevisarPago), findsNothing);
      },
    );

    testWidgets('comprobante no disponible', (tester) async {
      final repo = RepositorioPagosFalso(bandeja: [bandejaPrueba()])
        ..errorComprobante = conflicto('El comprobante no existe.');
      await montarFase4(tester, ruta: Rutas.pagos, pagos: repo);
      await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
      expect(find.text('Comprobante no disponible'), findsOneWidget);
      expect(find.text('El comprobante no existe.'), findsOneWidget);

      repo
        ..errorComprobante = null
        ..enlaces = [const EnlaceComprobante()];
      await pulsar(tester, find.byKey(DialogoRevisarPago.claveRecargar));
      expect(
        find.text('No se pudo obtener el enlace del comprobante.'),
        findsOneWidget,
      );
    });

    testWidgets('confirmar: avisa y recarga la bandeja', (tester) async {
      final repo = RepositorioPagosFalso(bandeja: [bandejaPrueba()]);
      await montarFase4(tester, ruta: Rutas.pagos, pagos: repo);
      await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
      await pulsar(tester, find.byKey(DialogoRevisarPago.claveConfirmar));
      expect(repo.llamadas, contains('confirmar:g1'));
      expect(find.text('El pago quedó confirmado.'), findsOneWidget);
      // Recarga la bandeja (y el resumen del pedido que se mostró).
      final tras = repo.llamadas.skip(repo.llamadas.indexOf('confirmar:g1'));
      expect(tras, contains('listar:1:PENDIENTE_REVISION:-'));
      expect(find.text('No hay pagos por revisar'), findsOneWidget);
    });

    testWidgets('rechazar exige motivo y envía el motivo', (tester) async {
      final repo = RepositorioPagosFalso(bandeja: [bandejaPrueba()]);
      await montarFase4(tester, ruta: Rutas.pagos, pagos: repo);
      await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
      await pulsar(tester, find.byKey(DialogoRevisarPago.claveRechazar));
      expect(find.byKey(DialogoRevisarPago.claveConfirmar), findsNothing);

      // «Volver» regresa a la revisión sin rechazar.
      await pulsar(tester, find.byKey(DialogoRevisarPago.claveCerrar));
      expect(find.byKey(DialogoRevisarPago.claveConfirmar), findsOneWidget);
      await pulsar(tester, find.byKey(DialogoRevisarPago.claveRechazar));

      await pulsar(tester, find.byKey(DialogoRevisarPago.claveEnviarRechazo));
      expect(find.textContaining('al menos 5'), findsOneWidget);
      expect(repo.llamadas.where((l) => l.startsWith('rechazar')), isEmpty);

      await escribir(tester, DialogoRevisarPago.claveMotivo, 'Imagen ilegible');
      await pulsar(tester, find.byKey(DialogoRevisarPago.claveEnviarRechazo));
      expect(repo.llamadas, contains('rechazar:g1:Imagen ilegible'));
      expect(
        find.text('El pago quedó rechazado; el cliente verá el motivo.'),
        findsOneWidget,
      );

      // Un pago ya revisado se ve sin botones de revisión.
      await _elegir(tester, BandejaPagosTab.claveEstado, 'Todos');
      await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
      expect(find.text('Imagen ilegible'), findsOneWidget);
      expect(find.byKey(DialogoRevisarPago.claveConfirmar), findsNothing);
      expect(find.byKey(DialogoRevisarPago.claveRechazar), findsNothing);
    });

    testWidgets('409: cierra, avisa y recarga', (tester) async {
      final repo = RepositorioPagosFalso(bandeja: [bandejaPrueba()])
        ..estadoAntesDeRevisar = EstadoPago.confirmado;
      await montarFase4(tester, ruta: Rutas.pagos, pagos: repo);
      await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
      await pulsar(tester, find.byKey(DialogoRevisarPago.claveConfirmar));
      expect(find.byType(DialogoRevisarPago), findsNothing);
      expect(
        dentroDe(BandejaPagosTab.claveAviso, 'Este pago está confirmado.'),
        findsOneWidget,
      );
      expect(
        dentroDe(BandejaPagosTab.claveAviso, 'Se actualizó la bandeja.'),
        findsOneWidget,
      );
      expect(find.text('No hay pagos por revisar'), findsOneWidget);
    });

    testWidgets('«Ver pedido» abre el detalle del pedido', (tester) async {
      final repo = RepositorioPagosFalso(bandeja: [bandejaPrueba()]);
      await montarFase4(
        tester,
        ruta: Rutas.pagos,
        pagos: repo,
        pedidos: RepositorioPedidosFalso([pedidoPrueba()]),
      );
      await pulsar(tester, find.byKey(BandejaPagosTab.claveVerPedido('g1')));
      expect(find.byType(PedidoDetallePage), findsOneWidget);
      expect(find.byKey(TarjetaPagosPedido.clave), findsOneWidget);
    });
  });

  group('Configuración', () {
    Future<RepositorioPagosFalso> abrir(
      WidgetTester tester, {
      ConfiguracionPagos configuracion = configuracionVacia,
      double ancho = 1280,
    }) async {
      final repo = RepositorioPagosFalso(configuracion: configuracion);
      await montarFase4(tester, ruta: Rutas.pagos, pagos: repo, ancho: ancho);
      await pulsar(tester, find.text('Configuración'));
      return repo;
    }

    Future<void> rellenar(
      WidgetTester tester, {
      String cedula = '1700000001',
    }) async {
      await _elegir(tester, ConfiguracionPagosTab.claveTipoCuenta, 'Ahorros');
      await escribir(tester, ConfiguracionPagosTab.claveNumero, '0000000000');
      await escribir(
        tester,
        ConfiguracionPagosTab.claveTitular,
        '[newman] Titular de prueba',
      );
      await escribir(tester, ConfiguracionPagosTab.claveCedula, cedula);
    }

    testWidgets('vacía: aviso de privacidad, valores por defecto', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text(ConfiguracionPagosTab.textoPrivacidad), findsOneWidget);
      expect(
        find.byKey(ConfiguracionPagosTab.claveSinConfigurar),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextField>(campoDe(ConfiguracionPagosTab.claveBanco))
            .controller!
            .text,
        'Banco Pichincha',
      );
      expect(
        tester
            .widget<TextField>(campoDe(ConfiguracionPagosTab.clavePorcentaje))
            .controller!
            .text,
        '50',
      );
    });

    testWidgets('validación en el cliente (cédula y obligatorios)', (
      tester,
    ) async {
      final repo = await abrir(tester);
      await pulsar(tester, find.byKey(ConfiguracionPagosTab.claveGuardar));
      expect(find.text('Elige el tipo de cuenta.'), findsOneWidget);
      expect(find.text('Escribe la cédula del titular.'), findsOneWidget);

      await rellenar(tester, cedula: '1700000002');
      await escribir(tester, ConfiguracionPagosTab.clavePlazo, '0');
      await pulsar(tester, find.byKey(ConfiguracionPagosTab.claveGuardar));
      expect(find.textContaining('dígito verificador).'), findsOneWidget);
      expect(find.textContaining('entre 1 y 8760'), findsOneWidget);
      expect(find.byType(CfConfirmDialog), findsNothing);
      expect(repo.llamadas, isNot(contains('guardarConfiguracion')));
    });

    testWidgets('confirmación: cancelar no guarda; aceptar guarda', (
      tester,
    ) async {
      final repo = await abrir(tester);
      await rellenar(tester);
      await escribir(tester, ConfiguracionPagosTab.clavePorcentaje, '40');
      await escribir(tester, ConfiguracionPagosTab.clavePlazo, '48');
      await escribir(
        tester,
        ConfiguracionPagosTab.clavePolitica,
        'Se devuelve el anticipo si se cancela con 3 días.',
      );

      await pulsar(tester, find.byKey(ConfiguracionPagosTab.claveGuardar));
      expect(
        find.text(ConfiguracionPagosTab.textoConfirmacion),
        findsOneWidget,
      );
      await pulsar(tester, find.byKey(CfConfirmDialog.claveCancelar));
      expect(repo.llamadas, isNot(contains('guardarConfiguracion')));

      await pulsar(tester, find.byKey(ConfiguracionPagosTab.claveGuardar));
      await pulsar(tester, find.byKey(CfConfirmDialog.claveConfirmar));
      expect(repo.cuerpos.last, {
        'banco': 'Banco Pichincha',
        'tipoCuenta': 'AHORROS',
        'numeroCuenta': '0000000000',
        'titular': '[newman] Titular de prueba',
        'cedulaTitular': '1700000001',
        'porcentajeAnticipo': 40,
        'plazoAnticipoHoras': 48,
        'politicaDevolucion':
            'Se devuelve el anticipo si se cancela con 3 días.',
      });
      expect(find.text(ConfiguracionPagosTab.textoGuardada), findsOneWidget);
      expect(
        find.byKey(ConfiguracionPagosTab.claveSinConfigurar),
        findsNothing,
      );
      expect(
        find.byKey(ConfiguracionPagosTab.claveActualizada),
        findsOneWidget,
      );
    });

    testWidgets('400 por campo del servidor', (tester) async {
      final repo = await abrir(tester, configuracion: configuracionFicticia);
      expect(
        tester
            .widget<TextField>(campoDe(ConfiguracionPagosTab.claveNumero))
            .controller!
            .text,
        '0000000000',
      );
      repo.errorGuardar = validacion(
        'cedulaTitular',
        'La cédula del titular no es válida (servidor)',
      );
      await pulsar(tester, find.byKey(ConfiguracionPagosTab.claveGuardar));
      await pulsar(tester, find.byKey(CfConfirmDialog.claveConfirmar));
      expect(
        find.text('La cédula del titular no es válida (servidor)'),
        findsOneWidget,
      );
      // Al escribir, el error del servidor desaparece.
      await escribir(tester, ConfiguracionPagosTab.claveCedula, '1100000007');
      expect(
        find.text('La cédula del titular no es válida (servidor)'),
        findsNothing,
      );

      repo.errorGuardar = conflicto('Otro error');
      await pulsar(tester, find.byKey(ConfiguracionPagosTab.claveGuardar));
      await pulsar(tester, find.byKey(CfConfirmDialog.claveConfirmar));
      expect(
        dentroDe(ConfiguracionPagosTab.claveAviso, 'Otro error'),
        findsOneWidget,
      );
    });
  });

  group('Tarjeta «Pagos» del pedido (abonos 4.8b)', () {
    Future<RepositorioPagosFalso> abrir(
      WidgetTester tester,
      PagoPedido pago, {
      double ancho = 1280,
    }) async {
      final repo = RepositorioPagosFalso(pagosPedido: {'p1': pago});
      await montarFase4(
        tester,
        ruta: Rutas.pedido('p1'),
        pagos: repo,
        pedidos: RepositorioPedidosFalso([pedidoPrueba()]),
        ancho: ancho,
      );
      return repo;
    }

    String montoEscrito(WidgetTester tester) => tester
        .widget<TextField>(campoDe(DialogoRegistrarPago.claveMonto))
        .controller!
        .text;

    testWidgets('mínimo, confirmado, en revisión, saldo, máximo y lista', (
      tester,
    ) async {
      await abrir(
        tester,
        pagoPedidoPrueba(
          resumen: resumenPrueba(
            estadoAnticipo: EstadoAnticipo.enRevision,
            total: '5.00',
            enRevision: '10.00',
          ),
          vencido: true,
          venceEn: DateTime(2026, 12, 9, 9),
          pagos: [
            pagoPrueba(tipo: TipoPago.abono, monto: '10.00'),
            pagoPrueba(
              id: 'g0',
              estado: EstadoPago.rechazado,
              motivo: 'Ilegible',
              referencia: 'OLD123',
            ),
          ],
        ),
      );
      expect(
        dentroDe(TarjetaPagosPedido.claveAnticipo, 'Mínimo para asegurar'),
        findsOneWidget,
      );
      expect(
        dentroDe(TarjetaPagosPedido.claveAnticipo, '19,32'),
        findsOneWidget,
      );
      expect(
        dentroDe(TarjetaPagosPedido.claveAnticipo, 'En revisión'),
        findsOneWidget,
      );
      expect(dentroDe(TarjetaPagosPedido.claveTotal, '5,00'), findsOneWidget);
      expect(
        dentroDe(TarjetaPagosPedido.claveEnRevision, '10,00'),
        findsOneWidget,
      );
      expect(dentroDe(TarjetaPagosPedido.claveSaldo, '33,63'), findsOneWidget);
      expect(dentroDe(TarjetaPagosPedido.claveMaximo, '23,63'), findsOneWidget);
      expect(_tarjeta('Falta confirmar \$ 14,32'), findsOneWidget);
      expect(
        dentroDe(TarjetaPagosPedido.claveOcupaAgenda, 'no (tentativo)'),
        findsOneWidget,
      );
      expect(find.byKey(TarjetaPagosPedido.claveVencido), findsOneWidget);
      expect(_tarjeta('El plazo del anticipo vence'), findsOneWidget);
      expect(
        _tarjeta('Abono · Transferencia · \$ 10,00 (declarado)'),
        findsOneWidget,
      );
      expect(_tarjeta('Registró Ana Cliente'), findsWidgets);
      expect(_tarjeta('Revisó Rosa Admin'), findsOneWidget);
      expect(_tarjeta('Motivo: «Ilegible»'), findsOneWidget);
      expect(_tarjeta('Ref. OLD123'), findsOneWidget);
      // Un solo botón.
      expect(find.byKey(TarjetaPagosPedido.claveRegistrar), findsOneWidget);
      expect(find.text('Registrar efectivo'), findsNothing);
      expect(find.text('Registrar transferencia'), findsNothing);
    });

    testWidgets('pagado por completo: sin botón y con mensaje', (tester) async {
      await abrir(
        tester,
        pagoPedidoPrueba(
          ocupaAgenda: true,
          resumen: resumenPrueba(
            estadoAnticipo: EstadoAnticipo.confirmado,
            estadoSaldo: EstadoSaldo.pagado,
            total: '38.63',
          ),
        ),
      );
      expect(
        dentroDe(TarjetaPagosPedido.claveOcupaAgenda, 'Ocupa agenda: sí'),
        findsOneWidget,
      );
      expect(find.byKey(TarjetaPagosPedido.claveVencido), findsNothing);
      expect(_tarjeta('Aún no hay pagos registrados.'), findsOneWidget);
      expect(find.byKey(TarjetaPagosPedido.claveRegistrar), findsNothing);
      expect(
        dentroDe(TarjetaPagosPedido.claveSinAbono, 'pagado por completo'),
        findsOneWidget,
      );
    });

    testWidgets('lo en revisión cubre todo: sin botón y con aviso', (
      tester,
    ) async {
      await abrir(
        tester,
        pagoPedidoPrueba(resumen: resumenPrueba(enRevision: '38.63')),
      );
      expect(find.byKey(TarjetaPagosPedido.claveRegistrar), findsNothing);
      expect(
        dentroDe(TarjetaPagosPedido.claveSinAbono, 'abonos en revisión'),
        findsOneWidget,
      );
    });

    testWidgets('pedido cancelado: sin botón ni mensaje', (tester) async {
      await abrir(
        tester,
        pagoPedidoPrueba(estadoPedido: EstadoPedido.cancelado),
      );
      expect(find.byKey(TarjetaPagosPedido.claveRegistrar), findsNothing);
      expect(find.byKey(TarjetaPagosPedido.claveSinAbono), findsNothing);
    });

    testWidgets('diálogo: prellenado, Mínimo, Total, parcial y tope local', (
      tester,
    ) async {
      final repo = await abrir(tester, pagoPedidoPrueba());
      await pulsar(tester, find.byKey(TarjetaPagosPedido.claveRegistrar));
      expect(find.text('Registrar abono'), findsWidgets);
      // Sin mínimo alcanzado: lo que falta para el mínimo.
      expect(montoEscrito(tester), '19.32');
      expect(
        dentroDe(DialogoRegistrarPago.claveMaximo, '38,63'),
        findsOneWidget,
      );
      expect(find.byKey(DialogoRegistrarPago.claveParcial), findsNothing);

      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveTotal));
      expect(montoEscrito(tester), '38.63');
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveMinimo));
      expect(montoEscrito(tester), '19.32');

      await escribir(tester, DialogoRegistrarPago.claveMonto, '10');
      expect(
        dentroDe(
          DialogoRegistrarPago.claveParcial,
          'Se registrará como abono parcial: el pedido se asegura al '
          'completar \$ 19,32',
        ),
        findsOneWidget,
      );

      for (final (texto, error) in [
        ('', 'Escribe el monto del abono.'),
        ('1,5', 'Usa el punto'),
        ('1.234', 'máximo 2 decimales'),
        ('0', 'mayor que 0'),
        ('38.64', 'no puede superar \$ 38,63'),
      ]) {
        await escribir(tester, DialogoRegistrarPago.claveMonto, texto);
        await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
        expect(find.textContaining(error), findsOneWidget, reason: texto);
      }
      expect(repo.llamadas.where((l) => l.startsWith('registrar')), isEmpty);

      // «Volver» cierra sin registrar.
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveVolver));
      expect(find.byType(DialogoRegistrarPago), findsNothing);
    });

    testWidgets(
      'abono parcial en efectivo y luego el resto por transferencia',
      (tester) async {
        final repo = await abrir(tester, pagoPedidoPrueba());
        await pulsar(tester, find.byKey(TarjetaPagosPedido.claveRegistrar));
        await escribir(tester, DialogoRegistrarPago.claveMonto, '10.00');
        expect(find.byKey(DialogoRegistrarPago.claveReferencia), findsNothing);
        await escribir(tester, DialogoRegistrarPago.claveFecha, '11/12/2026');
        await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
        expect(
          find.text('La fecha del pago no puede ser posterior a hoy.'),
          findsOneWidget,
        );
        await escribir(tester, DialogoRegistrarPago.claveFecha, '9-12-2026');
        await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
        expect(find.text('Usa el formato dd/mm/aaaa.'), findsOneWidget);
        await escribir(tester, DialogoRegistrarPago.claveFecha, '10/12/2026');
        await escribir(
          tester,
          DialogoRegistrarPago.claveComentario,
          'Pagó en el local',
        );
        await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
        expect(repo.llamadas, contains('registrar:p1:EFECTIVO:10.00'));
        expect(repo.cuerpos.last, {
          'monto': '10.00',
          'fechaPago': '2026-12-10',
          'comentario': 'Pagó en el local',
        });
        expect(
          dentroDe(TarjetaPagosPedido.claveAviso, 'Se registró el abono.'),
          findsOneWidget,
        );
        expect(
          dentroDe(TarjetaPagosPedido.claveTotal, '10,00'),
          findsOneWidget,
        );
        expect(
          dentroDe(TarjetaPagosPedido.claveOcupaAgenda, 'no (tentativo)'),
          findsOneWidget,
        );
        expect(_tarjeta('Nota interna: Pagó en el local'), findsOneWidget);

        // Segundo abono: prellenado con lo que falta para el mínimo.
        await pulsar(tester, find.byKey(TarjetaPagosPedido.claveRegistrar));
        expect(montoEscrito(tester), '9.32');
        await _elegir(
          tester,
          DialogoRegistrarPago.claveMetodo,
          'Transferencia',
        );
        await pulsar(tester, find.byKey(DialogoRegistrarPago.claveTotal));
        await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
        expect(
          find.text('Escribe la referencia de la transferencia.'),
          findsOneWidget,
        );
        await escribir(
          tester,
          DialogoRegistrarPago.claveReferencia,
          'ab-12 34',
        );
        await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
        expect(repo.llamadas, contains('registrar:p1:TRANSFERENCIA:28.63'));
        expect(repo.cuerpos.last['referencia'], 'ab-12 34');
        expect(
          dentroDe(TarjetaPagosPedido.claveOcupaAgenda, 'Ocupa agenda: sí'),
          findsOneWidget,
        );
        expect(
          dentroDe(TarjetaPagosPedido.claveSinAbono, 'pagado por completo'),
          findsOneWidget,
        );
      },
    );

    testWidgets('mínimo alcanzado: prellena el máximo y sin «Mínimo»', (
      tester,
    ) async {
      await abrir(
        tester,
        pagoPedidoPrueba(
          ocupaAgenda: true,
          resumen: resumenPrueba(
            estadoAnticipo: EstadoAnticipo.confirmado,
            total: '19.32',
          ),
        ),
      );
      await pulsar(tester, find.byKey(TarjetaPagosPedido.claveRegistrar));
      expect(montoEscrito(tester), '19.31');
      expect(find.byKey(DialogoRegistrarPago.claveMinimo), findsNothing);
      await escribir(tester, DialogoRegistrarPago.claveMonto, '1.00');
      expect(find.byKey(DialogoRegistrarPago.claveParcial), findsNothing);
    });

    testWidgets('400 del servidor en monto; 409 cierra, avisa y recarga', (
      tester,
    ) async {
      final repo = await abrir(tester, pagoPedidoPrueba());
      repo.errorRegistrar = validacion(
        'monto',
        r'El abono no puede superar $ 8.63: es lo que falta por pagar, '
            'contando los abonos en revisión.',
      );
      await pulsar(tester, find.byKey(TarjetaPagosPedido.claveRegistrar));
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
      expect(
        dentroDe(DialogoRegistrarPago.claveMonto, r'superar $ 8.63'),
        findsOneWidget,
      );
      // Al pulsar «Total» el error del servidor se quita.
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveTotal));
      expect(
        dentroDe(DialogoRegistrarPago.claveMonto, r'superar $ 8.63'),
        findsNothing,
      );

      repo.errorRegistrar = validacion('otro', 'Error general');
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
      expect(
        dentroDe(DialogoRegistrarPago.claveError, 'Error general'),
        findsOneWidget,
      );

      repo.errorRegistrar = conflicto(
        'Los abonos en revisión ya cubren todo lo que falta. Espera la '
        'verificación de la encargada.',
      );
      final antes = repo.llamadas.where((l) => l == 'pago:p1').length;
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
      expect(find.byType(DialogoRegistrarPago), findsNothing);
      expect(
        dentroDe(TarjetaPagosPedido.claveAviso, 'ya cubren todo lo que falta'),
        findsOneWidget,
      );
      expect(
        dentroDe(TarjetaPagosPedido.claveAviso, 'Se actualizaron los datos.'),
        findsOneWidget,
      );
      expect(
        repo.llamadas.where((l) => l == 'pago:p1').length,
        greaterThan(antes),
      );
    });
  });
  group('Entrega con pago final (pagoSaldo) y avisoPagos', () {
    const ultimoAbono = r'Registrar el último abono ahora por $ 38,63';

    Future<RepositorioPedidosFalso> abrir(
      WidgetTester tester, {
      ResumenPagos? resumen,
      List<String> avisos = const [],
    }) async {
      final pedidos = RepositorioPedidosFalso([
        pedidoPrueba(
          estado: EstadoPedido.listo,
          pagos: resumen ?? resumenPrueba(),
        ),
      ])..avisoPagos = avisos;
      await montarFase4(tester, ruta: Rutas.pedido('p1'), pedidos: pedidos);
      await pulsar(
        tester,
        find.byKey(PedidoDetallePage.claveTransicion(EstadoPedido.entregado)),
      );
      return pedidos;
    }

    testWidgets('transferencia: exige referencia y envía pagoSaldo', (
      tester,
    ) async {
      final pedidos = await abrir(tester);
      expect(find.byKey(DialogoCambioEstado.clavePagoFinal), findsOneWidget);
      expect(find.textContaining('Saldo pendiente: \$ 38,63'), findsOneWidget);
      expect(find.textContaining('abonos por revisar'), findsNothing);
      await pulsar(tester, find.text(ultimoAbono));
      await _elegir(tester, DialogoCambioEstado.claveMetodo, 'Transferencia');
      await pulsar(tester, find.byKey(DialogoCambioEstado.claveConfirmar));
      expect(
        find.text('Escribe la referencia de la transferencia.'),
        findsOneWidget,
      );
      await escribir(tester, DialogoCambioEstado.claveReferencia, '123456');
      await escribir(tester, DialogoCambioEstado.claveFechaPago, '09/12/2026');
      await pulsar(tester, find.byKey(DialogoCambioEstado.claveConfirmar));
      expect(pedidos.cuerpos.last, {
        'estado': 'ENTREGADO',
        'pagoSaldo': {
          'metodo': 'TRANSFERENCIA',
          'fechaPago': '2026-12-09',
          'referencia': '123456',
        },
      });
      expect(find.text('El pedido ahora está «Entregado».'), findsOneWidget);
      expect(find.byKey(PedidoDetallePage.claveAvisoPagos), findsNothing);
    });

    testWidgets('sin pago final: avisoPagos informativo (no bloquea)', (
      tester,
    ) async {
      final pedidos = await abrir(
        tester,
        avisos: [
          r'El anticipo de $ 19.32 no está confirmado.',
          r'El saldo de $ 19.31 queda pendiente: regístralo cuando lo recibas.',
        ],
      );
      await pulsar(tester, find.byKey(DialogoCambioEstado.claveConfirmar));
      expect(pedidos.cuerpos.last, {'estado': 'ENTREGADO'});
      final aviso = find.byKey(PedidoDetallePage.claveAvisoPagos);
      expect(aviso, findsOneWidget);
      expect(tester.widget<CfMessage>(aviso).severity, CfMessageSeverity.info);
      expect(
        dentroDe(PedidoDetallePage.claveAvisoPagos, 'no está confirmado'),
        findsOneWidget,
      );
      expect(
        dentroDe(PedidoDetallePage.claveAvisoPagos, 'queda pendiente'),
        findsOneWidget,
      );
      expect(find.text('El pedido ahora está «Entregado».'), findsOneWidget);
    });

    testWidgets('efectivo sin referencia y 400 en pagoSaldo', (tester) async {
      final pedidos = await abrir(tester);
      pedidos.errorCambiar = validacion(
        'pagoSaldo.fechaPago',
        'La fecha del pago no es válida (servidor)',
      );
      await pulsar(tester, find.text(ultimoAbono));
      expect(find.byKey(DialogoCambioEstado.claveReferencia), findsNothing);
      await pulsar(tester, find.byKey(DialogoCambioEstado.claveConfirmar));
      expect(pedidos.cuerpos.last['pagoSaldo'], {
        'metodo': 'EFECTIVO',
        'fechaPago': '2026-12-10',
      });
      expect(
        find.text('La fecha del pago no es válida (servidor)'),
        findsOneWidget,
      );
      expect(find.byType(DialogoCambioEstado), findsOneWidget);
    });

    testWidgets('saldo ya pagado: no ofrece el último abono', (tester) async {
      await abrir(
        tester,
        resumen: resumenPrueba(
          estadoAnticipo: EstadoAnticipo.confirmado,
          estadoSaldo: EstadoSaldo.pagado,
          total: '38.63',
        ),
      );
      expect(find.byKey(DialogoCambioEstado.clavePagoFinal), findsNothing);
    });

    testWidgets('con abonos en revisión: el monto es lo que falta confirmar', (
      tester,
    ) async {
      await abrir(
        tester,
        resumen: resumenPrueba(total: '10.00', enRevision: '5.00'),
      );
      expect(
        find.text(r'Registrar el último abono ahora por $ 28,63'),
        findsOneWidget,
      );
      expect(
        find.textContaining(r'Hay $ 5,00 en abonos por revisar'),
        findsOneWidget,
      );
    });

    test('título sin resumen de pagos', () {
      expect(
        DialogoCambioEstado.tituloPagoFinal(null),
        'Registrar el último abono ahora',
      );
    });
  });

  group('Adaptable (RNF-05)', () {
    for (final ancho in [375.0, 768.0]) {
      testWidgets('bandeja, configuración y tarjeta a ${ancho.toInt()} px', (
        tester,
      ) async {
        final repo = RepositorioPagosFalso(
          bandeja: [bandejaPrueba()],
          configuracion: configuracionFicticia,
          pagosPedido: {
            'p1': pagoPedidoPrueba(vencido: true, pagos: [pagoPrueba()]),
          },
        );
        final contenedor = await montarFase4(
          tester,
          ruta: Rutas.pagos,
          pagos: repo,
          pedidos: RepositorioPedidosFalso([pedidoPrueba()]),
          ancho: ancho,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(BandejaPagosTab.claveFila('g1')), findsOneWidget);
        await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
        expect(tester.takeException(), isNull);
        await pulsar(tester, find.byKey(DialogoRevisarPago.claveCerrar));
        await pulsar(tester, find.text('Configuración'));
        expect(tester.takeException(), isNull);
        expect(find.byKey(ConfiguracionPagosTab.claveCedula), findsOneWidget);
        contenedor.read(appRouterProvider).go(Rutas.pedido('p1'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(TarjetaPagosPedido.clave), findsOneWidget);
      });
    }
  });
}
