import 'package:creafacil_admin/core/design_system/cf_components.dart';
import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/cotizaciones/presentation/cotizacion_detalle_page.dart';
import 'package:creafacil_admin/features/pedidos/domain/pedido.dart';
import 'package:creafacil_admin/features/pedidos/presentation/pedido_detalle_page.dart';
import 'package:creafacil_admin/features/pedidos/presentation/pedidos_page.dart';
import 'package:creafacil_admin/features/pedidos/presentation/widgets/dialogo_cambio_estado.dart';
import 'package:creafacil_admin/features/pedidos/presentation/widgets/dialogo_convertir_pedido.dart';
import 'package:creafacil_admin/features/pedidos/presentation/widgets/dialogo_editar_pedido.dart';
import 'package:creafacil_admin/features/solicitudes/presentation/solicitud_detalle_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/app_prueba.dart';
import '../../helpers/cotizaciones_falso.dart';
import '../../helpers/montar_fase4.dart';
import '../../helpers/pedidos_falso.dart';
import '../../helpers/solicitudes_falso.dart';

RepositorioPedidosFalso _variados() => RepositorioPedidosFalso([
  pedidoPrueba(),
  pedidoPrueba(
    id: 'p2',
    estado: EstadoPedido.listo,
    cliente: 'Beto',
    entrega: DateTime(2027, 1, 10),
  ),
  pedidoPrueba(
    id: 'p3',
    estado: EstadoPedido.entregado,
    cliente: 'Carla',
    entrega: DateTime(2027, 2, 1),
  ),
]);

Finder _transicion(EstadoPedido e) =>
    find.byKey(PedidoDetallePage.claveTransicion(e));

void main() {
  group('Lista', () {
    testWidgets('columnas y valores', (tester) async {
      await montarFase4(tester, ruta: Rutas.pedidos, pedidos: _variados());
      for (final t in [
        'Entrega prevista',
        'Cliente',
        'Servicio',
        'Inicio',
        'Precio acordado',
        'Estado',
      ]) {
        expect(dentroDe(PedidosPage.claveTabla, t), findsWidgets, reason: t);
      }
      final f = PedidosPage.claveFila('p1');
      expect(dentroDe(f, '20/12/2026'), findsOneWidget);
      expect(dentroDe(f, '15/12/2026'), findsOneWidget);
      expect(dentroDe(f, '38,63'), findsOneWidget);
      expect(dentroDe(f, 'Pendiente'), findsOneWidget);
      expect(dentroDe(PedidosPage.claveFila('p2'), 'Listo'), findsOneWidget);
    });

    testWidgets('filtros por estado y rango de entrega', (tester) async {
      final repo = _variados();
      await montarFase4(tester, ruta: Rutas.pedidos, pedidos: repo);

      await pulsar(tester, find.byKey(PedidosPage.claveFiltro));
      await pulsar(tester, find.text('Listo').last);
      expect(repo.llamadas.last, 'listar:1:LISTO:-:-');
      expect(find.byKey(PedidosPage.claveFila('p2')), findsOneWidget);
      expect(find.byKey(PedidosPage.claveFila('p1')), findsNothing);

      await pulsar(tester, find.byKey(PedidosPage.claveFiltro));
      await pulsar(tester, find.text('Todos').last);

      await escribir(tester, PedidosPage.claveDesde, '01/01/2027');
      await escribir(tester, PedidosPage.claveHasta, '31/12/2026');
      await pulsar(tester, find.byKey(PedidosPage.claveAplicar));
      expect(
        find.text('«Hasta» no puede ser anterior a «desde».'),
        findsOneWidget,
      );

      await escribir(tester, PedidosPage.claveHasta, '15/01/2027');
      await pulsar(tester, find.byKey(PedidosPage.claveAplicar));
      expect(repo.llamadas.last, 'listar:1:todos:2027-01-01:2027-01-15');
      expect(find.byKey(PedidosPage.claveFila('p2')), findsOneWidget);
      expect(find.byKey(PedidosPage.claveFila('p3')), findsNothing);

      await escribir(tester, PedidosPage.claveDesde, '01/02/2028');
      await escribir(tester, PedidosPage.claveHasta, '02/02/2028');
      await pulsar(tester, find.byKey(PedidosPage.claveAplicar));
      expect(find.text('No hay pedidos con estos filtros'), findsOneWidget);

      await pulsar(tester, find.byKey(PedidosPage.claveLimpiar));
      expect(repo.llamadas.last, 'listar:1:todos:-:-');

      await escribir(tester, PedidosPage.claveDesde, '1-1-2027');
      await pulsar(tester, find.byKey(PedidosPage.claveAplicar));
      expect(find.text('Usa el formato dd/mm/aaaa.'), findsOneWidget);
    });

    testWidgets('paginación, error y reintentar', (tester) async {
      final repo = RepositorioPedidosFalso([
        for (var i = 1; i <= 21; i++) pedidoPrueba(id: 'x$i'),
      ]);
      await montarFase4(tester, ruta: Rutas.pedidos, pedidos: repo);
      await pulsar(tester, find.byKey(CfDataTable.claveSiguiente));
      expect(repo.llamadas.last, 'listar:2:todos:-:-');
      expect(find.byKey(PedidosPage.claveFila('x21')), findsOneWidget);

      repo.errorListar = const ApiException(
        tipo: TipoErrorApi.sinConexion,
        codigo: 'SIN_CONEXION',
        mensaje: 'No hay conexión con el servidor.',
      );
      await pulsar(tester, find.byKey(PedidosPage.claveActualizar));
      expect(find.text('No hay conexión con el servidor.'), findsOneWidget);
      repo.errorListar = null;
      await pulsar(tester, find.text('Reintentar'));
      expect(find.byKey(PedidosPage.claveFila('x21')), findsOneWidget);
    });

    testWidgets('móvil (375 px): tarjetas, filtros y detalle sin desbordes', (
      tester,
    ) async {
      final c = await montarFase4(
        tester,
        ruta: Rutas.pedidos,
        pedidos: _variados(),
        ancho: 375,
      );
      expect(tester.takeException(), isNull);
      await pulsar(tester, find.byKey(PedidosPage.claveVer('p1')));
      expect(rutaActual(c), '/pedidos/p1');
      expect(tester.takeException(), isNull);
      expect(_transicion(EstadoPedido.enProceso), findsOneWidget);
    });
  });

  group('Detalle', () {
    testWidgets('datos, precio fijo, historial, desglose y solicitud', (
      tester,
    ) async {
      final c = await montarFase4(
        tester,
        ruta: Rutas.pedido('p1'),
        pedidos: RepositorioPedidosFalso([
          pedidoPrueba(
            cotizacion: cotizacionPrueba(estado: EstadoCotizacion.aceptada),
            solicitud: SolicitudDelPedido(
              id: 's1',
              descripcion: 'Piñata para el cumpleaños',
              fechaDeseada: DateTime(2026, 12, 22),
              estado: EstadoCotizacion.aceptada,
              totalImagenes: 2,
            ),
          ),
        ]),
        solicitudes: RepositorioSolicitudesFalso([solicitudPrueba()]),
      );
      expect(find.text(r'$ 38,63'), findsWidgets);
      expect(find.byKey(PedidoDetallePage.claveNotaPrecio), findsOneWidget);
      expect(find.text('Usar papel metalizado'), findsOneWidget);
      expect(find.text('5 días'), findsOneWidget);
      expect(
        dentroDe(PedidoDetallePage.claveHistorial, 'Rosa Admin'),
        findsOneWidget,
      );
      expect(
        dentroDe(PedidoDetallePage.claveHistorial, '«Empezamos el lunes»'),
        findsOneWidget,
      );
      expect(find.text('Silicona en barra'), findsOneWidget);
      expect(find.text('Piñata para el cumpleaños'), findsOneWidget);
      // El precio no se puede editar en ningún sitio.
      expect(find.widgetWithText(TextField, '38.63'), findsNothing);

      await pulsar(tester, find.byKey(PedidoDetallePage.claveVerSolicitud));
      expect(rutaActual(c), '/solicitudes/s1');
      expect(find.byType(SolicitudDetallePage), findsOneWidget);
    });

    testWidgets('ver la cotización y volver', (tester) async {
      final c = await montarFase4(
        tester,
        ruta: Rutas.pedido('p1'),
        pedidos: RepositorioPedidosFalso([
          pedidoPrueba(cotizacion: cotizacionPrueba()),
        ]),
        cotizaciones: RepositorioCotizacionesFalso([cotizacionPrueba()]),
      );
      await pulsar(tester, find.byKey(PedidoDetallePage.claveVerCotizacion));
      expect(rutaActual(c), '/cotizaciones/c1');
      c.read(appRouterProvider).go(Rutas.pedido('p1'));
      await tester.pumpAndSettle();
      await pulsar(tester, find.byKey(PedidoDetallePage.claveVolver));
      expect(rutaActual(c), '/pedidos');
    });

    for (final (estado, botones) in [
      (
        EstadoPedido.pendiente,
        [EstadoPedido.enProceso, EstadoPedido.cancelado],
      ),
      (EstadoPedido.enProceso, [EstadoPedido.listo, EstadoPedido.cancelado]),
      (EstadoPedido.listo, [EstadoPedido.entregado, EstadoPedido.cancelado]),
      (EstadoPedido.entregado, <EstadoPedido>[]),
      (EstadoPedido.cancelado, <EstadoPedido>[]),
    ]) {
      testWidgets('${estado.etiqueta}: solo sus transiciones', (tester) async {
        await montarFase4(
          tester,
          ruta: Rutas.pedido('p1'),
          pedidos: RepositorioPedidosFalso([pedidoPrueba(estado: estado)]),
        );
        for (final e in EstadoPedido.values) {
          expect(
            _transicion(e),
            botones.contains(e) ? findsOneWidget : findsNothing,
            reason: '${estado.api} → ${e.api}',
          );
        }
        expect(
          find.byKey(PedidoDetallePage.claveEditar),
          estado.esFinal ? findsNothing : findsOneWidget,
        );
      });
    }

    testWidgets('error al cargar y reintentar', (tester) async {
      final repo = RepositorioPedidosFalso([pedidoPrueba()])
        ..errorObtener = const ApiException(
          tipo: TipoErrorApi.servidor,
          codigo: 'ERROR',
          mensaje: 'Error del servidor.',
          estadoHttp: 500,
        );
      await montarFase4(tester, ruta: Rutas.pedido('p1'), pedidos: repo);
      expect(find.text('No se pudo cargar el pedido'), findsOneWidget);
      repo.errorObtener = null;
      await pulsar(tester, find.text('Reintentar'));
      expect(find.byKey(PedidoDetallePage.claveEstado), findsOneWidget);
    });
  });

  group('Cambios de estado (RF-13)', () {
    testWidgets('Iniciar con comentario: confirma y añade al historial', (
      tester,
    ) async {
      final repo = RepositorioPedidosFalso([pedidoPrueba()]);
      await montarFase4(tester, ruta: Rutas.pedido('p1'), pedidos: repo);

      await pulsar(tester, _transicion(EstadoPedido.enProceso));
      expect(find.text(DialogoCambioEstado.textoComentario), findsOneWidget);
      await pulsar(tester, find.byKey(DialogoCambioEstado.claveCancelar));
      expect(repo.cuerpos, isEmpty);

      await pulsar(tester, _transicion(EstadoPedido.enProceso));
      await escribir(
        tester,
        DialogoCambioEstado.claveComentario,
        'Ya empezamos a pintar',
      );
      await pulsar(tester, find.byKey(DialogoCambioEstado.claveConfirmar));

      expect(repo.cuerpos.single, {
        'estado': 'EN_PROCESO',
        'comentario': 'Ya empezamos a pintar',
      });
      expect(
        dentroDe(PedidoDetallePage.claveAviso, '«En proceso»'),
        findsOneWidget,
      );
      expect(
        dentroDe(PedidoDetallePage.claveHistorial, '«Ya empezamos a pintar»'),
        findsOneWidget,
      );
      expect(_transicion(EstadoPedido.listo), findsOneWidget);
      expect(_transicion(EstadoPedido.enProceso), findsNothing);
    });

    testWidgets('Cancelar exige confirmación reforzada', (tester) async {
      final repo = RepositorioPedidosFalso([pedidoPrueba()]);
      await montarFase4(tester, ruta: Rutas.pedido('p1'), pedidos: repo);

      await pulsar(tester, _transicion(EstadoPedido.cancelado));
      expect(find.text(DialogoCambioEstado.textoCancelacion), findsOneWidget);
      final confirmar = find.byKey(DialogoCambioEstado.claveConfirmar);
      expect(tester.widget<CfButton>(confirmar).onPressed, isNull);

      await pulsar(tester, find.byKey(DialogoCambioEstado.claveCasilla));
      expect(tester.widget<CfButton>(confirmar).onPressed, isNotNull);
      await pulsar(tester, confirmar);

      expect(repo.cuerpos.single, {'estado': 'CANCELADO'});
      expect(
        find.descendant(
          of: find.byKey(PedidoDetallePage.claveEstado),
          matching: find.text('Cancelado'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(PedidoDetallePage.claveEditar), findsNothing);
    });

    testWidgets('409: cierra, avisa y recarga', (tester) async {
      final repo = RepositorioPedidosFalso([pedidoPrueba()])
        ..estadoAntesDeCambiar = EstadoPedido.listo;
      await montarFase4(tester, ruta: Rutas.pedido('p1'), pedidos: repo);

      await pulsar(tester, _transicion(EstadoPedido.enProceso));
      await pulsar(tester, find.byKey(DialogoCambioEstado.claveConfirmar));

      expect(find.byType(DialogoCambioEstado), findsNothing);
      expect(
        dentroDe(PedidoDetallePage.claveAviso, 'no puede pasar'),
        findsOneWidget,
      );
      expect(repo.llamadas.where((l) => l == 'obtener:p1'), hasLength(2));
      expect(_transicion(EstadoPedido.entregado), findsOneWidget);
    });
  });

  group('Editar fechas y notas', () {
    testWidgets('solo envía lo que cambia; sin cambios avisa', (tester) async {
      final repo = RepositorioPedidosFalso([pedidoPrueba()]);
      await montarFase4(tester, ruta: Rutas.pedido('p1'), pedidos: repo);

      await pulsar(tester, find.byKey(PedidoDetallePage.claveEditar));
      expect(find.textContaining('no se puede cambiar'), findsOneWidget);
      await pulsar(tester, find.byKey(DialogoEditarPedido.claveGuardar));
      expect(
        dentroDe(DialogoEditarPedido.claveError, 'No has cambiado'),
        findsOneWidget,
      );

      await escribir(tester, DialogoEditarPedido.claveEntrega, '22/12/2026');
      await escribir(tester, DialogoEditarPedido.claveNotas, '');
      await pulsar(tester, find.byKey(DialogoEditarPedido.claveGuardar));

      expect(repo.cuerpos.single, {
        'fechaEntregaPrevista': '2026-12-22',
        'notas': null,
      });
      expect(
        dentroDe(PedidoDetallePage.claveAviso, 'Pedido actualizado'),
        findsOneWidget,
      );
      expect(find.text('22/12/2026'), findsOneWidget);
      expect(find.text('Sin notas.'), findsOneWidget);
    });

    testWidgets('validaciones, 400 por campo y 409', (tester) async {
      final repo = RepositorioPedidosFalso([pedidoPrueba()])
        ..errorEditar = validacion(
          'duracionEstimadaDias',
          'La duración estimada no puede superar los 6 día(s).',
        );
      await montarFase4(tester, ruta: Rutas.pedido('p1'), pedidos: repo);
      await pulsar(tester, find.byKey(PedidoDetallePage.claveEditar));

      await escribir(tester, DialogoEditarPedido.claveInicio, '01/12/2026');
      await escribir(tester, DialogoEditarPedido.claveDuracion, '');
      await pulsar(tester, find.byKey(DialogoEditarPedido.claveGuardar));
      expect(find.textContaining('a partir de hoy'), findsOneWidget);
      expect(find.text('Escribe la duración en días.'), findsOneWidget);

      await escribir(tester, DialogoEditarPedido.claveInicio, '15/12/2026');
      await escribir(tester, DialogoEditarPedido.claveDuracion, '9');
      await pulsar(tester, find.byKey(DialogoEditarPedido.claveGuardar));
      expect(
        find.text('La duración estimada no puede superar los 6 día(s).'),
        findsOneWidget,
      );

      repo.errorEditar = conflicto(
        'El pedido está entregado y ya no se puede modificar.',
      );
      await escribir(tester, DialogoEditarPedido.claveDuracion, '4');
      await pulsar(tester, find.byKey(DialogoEditarPedido.claveGuardar));
      expect(find.byType(DialogoEditarPedido), findsNothing);
      expect(
        dentroDe(PedidoDetallePage.claveAviso, 'ya no se puede modificar'),
        findsOneWidget,
      );
    });

    testWidgets('un inicio guardado en el pasado se puede conservar', (
      tester,
    ) async {
      final repo = RepositorioPedidosFalso([
        pedidoPrueba(
          estado: EstadoPedido.enProceso,
          inicio: DateTime(2026, 12, 1),
        ),
      ]);
      await montarFase4(tester, ruta: Rutas.pedido('p1'), pedidos: repo);
      await pulsar(tester, find.byKey(PedidoDetallePage.claveEditar));
      await escribir(tester, DialogoEditarPedido.claveNotas, 'Nuevas notas');
      await pulsar(tester, find.byKey(DialogoEditarPedido.claveGuardar));
      expect(repo.cuerpos.single, {'notas': 'Nuevas notas'});
    });
  });

  group('Convertir desde la cotización (3.3b)', () {
    testWidgets('ACEPTADA sin pedido: convierte y navega al pedido', (
      tester,
    ) async {
      final cotizaciones = RepositorioCotizacionesFalso([
        cotizacionPrueba(estado: EstadoCotizacion.aceptada),
      ]);
      final pedidos = RepositorioPedidosFalso(null, cotizaciones);
      final c = await montarFase4(
        tester,
        ruta: Rutas.cotizacion('c1'),
        cotizaciones: cotizaciones,
        pedidos: pedidos,
      );
      expect(find.byKey(CotizacionDetallePage.claveEnviar), findsNothing);
      await pulsar(tester, find.byKey(CotizacionDetallePage.claveConvertir));
      expect(
        dentroDe(DialogoConvertirPedido.clavePrecio, 'Valor estimado'),
        findsOneWidget,
      );
      await escribir(tester, DialogoConvertirPedido.claveInicio, '10/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '10/12/2026');
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));

      expect(rutaActual(c), '/pedidos/p1');
      expect(find.text(r'$ 38,63'), findsWidgets);

      c.read(appRouterProvider).go(Rutas.cotizacion('c1'));
      await tester.pumpAndSettle();
      expect(find.byKey(CotizacionDetallePage.claveConvertir), findsNothing);
      expect(find.text('Ver pedido (pendiente)'), findsOneWidget);
      await pulsar(tester, find.byKey(CotizacionDetallePage.claveVerPedido));
      expect(rutaActual(c), '/pedidos/p1');
    });

    testWidgets('409: avisa y recarga la cotización', (tester) async {
      final cotizaciones = RepositorioCotizacionesFalso([
        cotizacionPrueba(estado: EstadoCotizacion.aceptada),
      ]);
      final pedidos = RepositorioPedidosFalso(null, cotizaciones);
      await montarFase4(
        tester,
        ruta: Rutas.cotizacion('c1'),
        cotizaciones: cotizaciones,
        pedidos: pedidos,
      );
      await pulsar(tester, find.byKey(CotizacionDetallePage.claveConvertir));
      // Otra sesión la convirtió mientras tanto.
      cotizaciones.cotizaciones[0] = RepositorioCotizacionesFalso.copia(
        cotizaciones.cotizaciones[0],
        pedido: const PedidoVinculado(id: 'p9', estado: EstadoPedido.listo),
      );
      await escribir(tester, DialogoConvertirPedido.claveInicio, '11/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '12/12/2026');
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));

      expect(find.byType(DialogoConvertirPedido), findsNothing);
      expect(
        dentroDe(CotizacionDetallePage.claveAviso, 'ya se convirtió'),
        findsOneWidget,
      );
      expect(find.text('Ver pedido (listo)'), findsOneWidget);
      await pulsar(tester, find.byKey(CotizacionDetallePage.claveVerPedido));
    });
  });
}
