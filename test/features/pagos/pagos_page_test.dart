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
      expect(repo.llamadas.last, 'listar:1:PENDIENTE_REVISION:-');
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

  group('Tarjeta «Pagos» del pedido', () {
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

    testWidgets('estados, no ocupa agenda, anticipo vencido y lista', (
      tester,
    ) async {
      await abrir(
        tester,
        pagoPedidoPrueba(
          resumen: resumenPrueba(estadoAnticipo: EstadoAnticipo.enRevision),
          vencido: true,
          venceEn: DateTime(2026, 12, 9, 9),
          pagos: [
            pagoPrueba(),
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
        dentroDe(TarjetaPagosPedido.claveAnticipo, '19,32'),
        findsOneWidget,
      );
      expect(
        dentroDe(TarjetaPagosPedido.claveAnticipo, 'En revisión'),
        findsOneWidget,
      );
      expect(dentroDe(TarjetaPagosPedido.claveSaldo, '19,31'), findsOneWidget);
      expect(
        dentroDe(TarjetaPagosPedido.claveSaldo, 'Pendiente'),
        findsOneWidget,
      );
      expect(dentroDe(TarjetaPagosPedido.claveTotal, '0,00'), findsOneWidget);
      expect(
        dentroDe(TarjetaPagosPedido.claveOcupaAgenda, 'no (tentativo)'),
        findsOneWidget,
      );
      expect(find.byKey(TarjetaPagosPedido.claveVencido), findsOneWidget);
      expect(_tarjeta('El plazo del anticipo vence'), findsOneWidget);
      expect(find.byKey(TarjetaPagosPedido.clavePago('g1')), findsOneWidget);
      expect(_tarjeta('Motivo: «Ilegible»'), findsOneWidget);
      expect(_tarjeta('Ref. OLD123'), findsOneWidget);
      // Anticipo en revisión: solo se ofrece registrar el saldo.
      await pulsar(tester, find.byKey(TarjetaPagosPedido.claveEfectivo));
      final select = tester.widget<CfSelect<TipoPago>>(
        find.byKey(DialogoRegistrarPago.claveTipo),
      );
      expect(select.opciones.map((o) => o.valor), [TipoPago.saldo]);
    });

    testWidgets('ocupa agenda y sin nada pendiente: sin botones', (
      tester,
    ) async {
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
      expect(find.byKey(TarjetaPagosPedido.claveEfectivo), findsNothing);
      expect(find.byKey(TarjetaPagosPedido.claveTransferencia), findsNothing);
    });

    testWidgets('registrar efectivo: monto exacto del servidor (no editable)', (
      tester,
    ) async {
      final repo = await abrir(tester, pagoPedidoPrueba());
      await pulsar(tester, find.byKey(TarjetaPagosPedido.claveEfectivo));
      expect(find.text('Registrar efectivo recibido'), findsOneWidget);
      expect(
        dentroDe(DialogoRegistrarPago.claveMonto, '19,32'),
        findsOneWidget,
      );
      expect(find.byKey(DialogoRegistrarPago.claveReferencia), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(DialogoRegistrarPago.claveMonto),
          matching: find.byType(TextField),
        ),
        findsNothing,
      );

      // Cambiar a saldo muestra su pendiente exacto.
      await _elegir(tester, DialogoRegistrarPago.claveTipo, 'Saldo');
      expect(
        dentroDe(DialogoRegistrarPago.claveMonto, '19,31'),
        findsOneWidget,
      );
      await _elegir(tester, DialogoRegistrarPago.claveTipo, 'Anticipo');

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
      expect(repo.llamadas, contains('registrar:p1:EFECTIVO:ANTICIPO'));
      expect(repo.cuerpos.last, {
        'tipo': 'ANTICIPO',
        'monto': '19.32',
        'fechaPago': '2026-12-10',
        'comentario': 'Pagó en el local',
      });
      expect(find.text('Se registró el efectivo recibido.'), findsOneWidget);
      expect(
        dentroDe(TarjetaPagosPedido.claveOcupaAgenda, 'Ocupa agenda: sí'),
        findsOneWidget,
      );
      expect(_tarjeta('Nota interna: Pagó en el local'), findsOneWidget);
    });

    testWidgets('registrar transferencia: referencia obligatoria', (
      tester,
    ) async {
      final repo = await abrir(tester, pagoPedidoPrueba());
      await pulsar(tester, find.byKey(TarjetaPagosPedido.claveTransferencia));
      expect(find.text('Registrar transferencia'), findsWidgets);
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
      expect(
        find.text('Escribe la referencia de la transferencia.'),
        findsOneWidget,
      );
      await escribir(tester, DialogoRegistrarPago.claveReferencia, 'ab-12 34');
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
      expect(repo.llamadas, contains('registrar:p1:TRANSFERENCIA:ANTICIPO'));
      expect(repo.cuerpos.last['referencia'], 'ab-12 34');
      expect(find.text('Se registró la transferencia.'), findsOneWidget);
    });

    testWidgets('400 en monto se muestra; 409 cierra y avisa', (tester) async {
      final repo = await abrir(tester, pagoPedidoPrueba());
      repo.errorRegistrar = validacion(
        'monto',
        r'El monto debe ser exactamente $ 19.32 (el anticipo pendiente del pedido).',
      );
      await pulsar(tester, find.byKey(TarjetaPagosPedido.claveEfectivo));
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
      expect(
        dentroDe(DialogoRegistrarPago.claveMonto, 'exactamente'),
        findsOneWidget,
      );

      repo.errorRegistrar = validacion('otro', 'Error general');
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
      expect(
        dentroDe(DialogoRegistrarPago.claveError, 'Error general'),
        findsOneWidget,
      );

      repo.errorRegistrar = conflicto(
        'Hay un comprobante del anticipo en revisión.',
      );
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
      expect(find.byType(DialogoRegistrarPago), findsNothing);
      expect(
        dentroDe(TarjetaPagosPedido.claveAviso, 'en revisión. Se actualizaron'),
        findsOneWidget,
      );

      // «Volver» cierra sin registrar.
      final antes = repo.llamadas.length;
      await pulsar(tester, find.byKey(TarjetaPagosPedido.claveEfectivo));
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveVolver));
      expect(repo.llamadas.length, antes);
    });

    testWidgets('pedido cancelado: sin botones de registro', (tester) async {
      await abrir(
        tester,
        pagoPedidoPrueba(estadoPedido: EstadoPedido.cancelado),
      );
      expect(find.byKey(TarjetaPagosPedido.claveEfectivo), findsNothing);
    });
  });

  group('Entrega con pago final (pagoSaldo) y avisoPagos', () {
    Future<RepositorioPedidosFalso> abrir(
      WidgetTester tester, {
      EstadoSaldo saldo = EstadoSaldo.pendiente,
      List<String> avisos = const [],
    }) async {
      final pedidos = RepositorioPedidosFalso([
        pedidoPrueba(
          estado: EstadoPedido.listo,
          pagos: resumenPrueba(estadoSaldo: saldo),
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
      expect(find.textContaining('Saldo pendiente: \$ 19,31'), findsOneWidget);
      await pulsar(tester, find.text('Registrar el pago final ahora'));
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
      await pulsar(tester, find.text('Registrar el pago final ahora'));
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

    testWidgets('saldo ya pagado: no ofrece el pago final', (tester) async {
      await abrir(tester, saldo: EstadoSaldo.pagado);
      expect(find.byKey(DialogoCambioEstado.clavePagoFinal), findsNothing);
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
