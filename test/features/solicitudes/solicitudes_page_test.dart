import 'package:creafacil_admin/core/design_system/cf_components.dart';
import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/cotizaciones/presentation/cotizacion_detalle_page.dart';
import 'package:creafacil_admin/features/cotizaciones/presentation/widgets/desglose_cotizacion.dart';
import 'package:creafacil_admin/features/pedidos/domain/pedido.dart';
import 'package:creafacil_admin/features/pedidos/presentation/pedido_detalle_page.dart';
import 'package:creafacil_admin/features/pedidos/presentation/widgets/comunes_pedidos.dart';
import 'package:creafacil_admin/features/pedidos/presentation/widgets/dialogo_convertir_pedido.dart';
import 'package:creafacil_admin/features/solicitudes/domain/solicitud.dart';
import 'package:creafacil_admin/features/solicitudes/presentation/solicitud_detalle_page.dart';
import 'package:creafacil_admin/features/solicitudes/presentation/solicitudes_page.dart';
import 'package:creafacil_admin/features/solicitudes/presentation/widgets/dialogo_responder_solicitud.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/app_prueba.dart';
import '../../helpers/cotizaciones_falso.dart';
import '../../helpers/montar_fase4.dart';
import '../../helpers/pedidos_falso.dart';
import '../../helpers/solicitudes_falso.dart';

RepositorioSolicitudesFalso _variadas() => RepositorioSolicitudesFalso([
  solicitudPrueba(),
  solicitudPrueba(
    id: 's2',
    cliente: 'Beto',
    cotizacion: cotizacionPrueba(id: 'c2', estado: EstadoCotizacion.enviada),
  ),
  solicitudPrueba(
    id: 's3',
    cliente: 'Carla',
    origen: OrigenCotizacion.manual,
    cotizacion: cotizacionPrueba(
      id: 'c3',
      estado: EstadoCotizacion.aceptada,
      precioFinal: '120.00',
      observaciones: 'Incluye barniz',
    ),
  ),
]);

void main() {
  group('Lista', () {
    testWidgets('columnas, valor y origen', (tester) async {
      await montarFase4(
        tester,
        ruta: Rutas.solicitudes,
        solicitudes: _variadas(),
      );
      for (final t in [
        'Fecha deseada',
        'Cliente',
        'Servicio',
        'Estado',
        'Valor',
        'Origen',
      ]) {
        expect(
          dentroDe(SolicitudesPage.claveTabla, t),
          findsWidgets,
          reason: t,
        );
      }
      final f1 = SolicitudesPage.claveFila('s1');
      expect(dentroDe(f1, 'Sin cotización'), findsOneWidget);
      expect(dentroDe(f1, '15/01/2027'), findsOneWidget);
      expect(dentroDe(f1, '—'), findsOneWidget);
      expect(
        dentroDe(SolicitudesPage.claveFila('s2'), 'Calculada'),
        findsOneWidget,
      );
      expect(
        dentroDe(SolicitudesPage.claveFila('s2'), '38,63'),
        findsOneWidget,
      );
      expect(
        dentroDe(SolicitudesPage.claveFila('s3'), 'Manual'),
        findsOneWidget,
      );
      expect(
        dentroDe(SolicitudesPage.claveFila('s3'), '120,00'),
        findsOneWidget,
      );
    });

    testWidgets('filtro por estado, vacío filtrado y vuelta a todas', (
      tester,
    ) async {
      final repo = _variadas();
      await montarFase4(tester, ruta: Rutas.solicitudes, solicitudes: repo);

      await pulsar(tester, find.byKey(SolicitudesPage.claveFiltro));
      await pulsar(tester, find.text('Aceptada').last);
      expect(repo.llamadas.last, 'listar:1:ACEPTADA');
      expect(find.byKey(SolicitudesPage.claveFila('s3')), findsOneWidget);
      expect(find.byKey(SolicitudesPage.claveFila('s1')), findsNothing);

      await pulsar(tester, find.byKey(SolicitudesPage.claveFiltro));
      await pulsar(tester, find.text('Rechazada').last);
      expect(find.text('No hay solicitudes rechazadas'), findsOneWidget);

      await pulsar(tester, find.byKey(SolicitudesPage.claveFiltro));
      await pulsar(tester, find.text('Todas').last);
      expect(repo.llamadas.last, 'listar:1:todas');
    });

    testWidgets('paginación de 20 en 20', (tester) async {
      final repo = RepositorioSolicitudesFalso([
        for (var i = 1; i <= 23; i++) solicitudPrueba(id: 'x$i'),
      ]);
      await montarFase4(tester, ruta: Rutas.solicitudes, solicitudes: repo);
      await pulsar(tester, find.byKey(CfDataTable.claveSiguiente));
      expect(repo.llamadas.last, 'listar:2:todas');
      expect(find.byKey(SolicitudesPage.claveFila('x21')), findsOneWidget);
    });

    testWidgets('vacía, error y reintentar', (tester) async {
      final repo = RepositorioSolicitudesFalso()
        ..errorListar = const ApiException(
          tipo: TipoErrorApi.sinConexion,
          codigo: 'SIN_CONEXION',
          mensaje: 'No hay conexión con el servidor.',
        );
      await montarFase4(tester, ruta: Rutas.solicitudes, solicitudes: repo);
      expect(find.text('No hay conexión con el servidor.'), findsOneWidget);

      repo.errorListar = null;
      await pulsar(tester, find.text('Reintentar'));
      expect(find.text('Aún no hay solicitudes'), findsOneWidget);
    });

    testWidgets('móvil (375 px): tarjetas sin desbordes y ver detalle', (
      tester,
    ) async {
      final c = await montarFase4(
        tester,
        ruta: Rutas.solicitudes,
        solicitudes: _variadas(),
        ancho: 375,
      );
      expect(tester.takeException(), isNull);
      await pulsar(tester, find.byKey(SolicitudesPage.claveVer('s3')));
      expect(rutaActual(c), '/solicitudes/s3');
      expect(tester.takeException(), isNull);
      expect(find.text(SolicitudDetallePage.textoManual), findsOneWidget);
    });
  });

  group('Detalle', () {
    testWidgets('cliente con WhatsApp, descripción e imágenes', (tester) async {
      final abridor = AbridorFalso();
      await montarFase4(
        tester,
        ruta: Rutas.solicitud('s1'),
        solicitudes: RepositorioSolicitudesFalso([
          solicitudPrueba(
            imagenes: [
              ImagenSolicitud(
                id: 'i1',
                orden: 0,
                url: 'https://img.test/1.jpg',
                caducaEn: DateTime(2100),
              ),
              const ImagenSolicitud(id: 'i2', orden: 1),
            ],
          ),
        ]),
        abridor: abridor,
      );

      expect(find.text('Ana Cliente'), findsOneWidget);
      expect(find.textContaining('Mural de la selva'), findsOneWidget);
      expect(find.text('15/01/2027'), findsOneWidget);
      expect(find.byKey(const ValueKey('solicitud-imagen-i1')), findsOneWidget);
      expect(
        find.textContaining('1 imagen(es) no están disponibles'),
        findsOneWidget,
      );
      expect(
        find.byKey(SolicitudDetallePage.claveSinCotizacion),
        findsOneWidget,
      );
      expect(find.byKey(SolicitudDetallePage.claveConvertir), findsNothing);

      await pulsar(tester, find.byKey(BotonWhatsAppCliente.clave));
      expect(abridor.abiertos.single.toString(), 'https://wa.me/593991234567');
    });

    testWidgets('sin teléfono no hay enlace de WhatsApp', (tester) async {
      await montarFase4(
        tester,
        ruta: Rutas.solicitud('s1'),
        solicitudes: RepositorioSolicitudesFalso([
          solicitudPrueba(telefono: null, imagenes: const []),
        ]),
      );
      expect(find.byKey(BotonWhatsAppCliente.clave), findsNothing);
      expect(find.text('Teléfono: No registrado'), findsOneWidget);
      expect(find.text('El cliente no adjuntó imágenes'), findsOneWidget);
    });

    testWidgets('MANUAL: precio fijado sin desglose en ceros', (tester) async {
      final c = await montarFase4(
        tester,
        ruta: Rutas.solicitud('s3'),
        solicitudes: _variadas(),
        cotizaciones: RepositorioCotizacionesFalso([
          cotizacionPrueba(id: 'c3', estado: EstadoCotizacion.aceptada),
        ]),
      );
      expect(find.byKey(SolicitudDetallePage.claveManual), findsOneWidget);
      expect(find.text('Incluye barniz'), findsOneWidget);
      expect(
        find.byKey(DesgloseCotizacionTarjeta.claveMateriales),
        findsNothing,
      );
      expect(find.byKey(SolicitudDetallePage.claveResponder), findsNothing);

      await pulsar(tester, find.byKey(SolicitudDetallePage.claveVerCotizacion));
      expect(rutaActual(c), '/cotizaciones/c3');
      expect(find.byType(CotizacionDetallePage), findsOneWidget);
    });

    testWidgets('CALCULADA: muestra el desglose', (tester) async {
      await montarFase4(
        tester,
        ruta: Rutas.solicitud('s2'),
        solicitudes: _variadas(),
      );
      expect(
        find.byKey(DesgloseCotizacionTarjeta.claveMateriales),
        findsOneWidget,
      );
      expect(find.text('Silicona en barra'), findsOneWidget);
    });

    testWidgets('con pedido: «Ver pedido» y sin «Convertir»', (tester) async {
      final c = await montarFase4(
        tester,
        ruta: Rutas.solicitud('s9'),
        solicitudes: RepositorioSolicitudesFalso([
          solicitudPrueba(
            id: 's9',
            cotizacion: cotizacionPrueba(estado: EstadoCotizacion.aceptada),
            pedido: const PedidoVinculado(
              id: 'p1',
              estado: EstadoPedido.enProceso,
            ),
          ),
        ]),
        pedidos: RepositorioPedidosFalso([pedidoPrueba()]),
      );
      expect(find.byKey(SolicitudDetallePage.claveConvertir), findsNothing);
      expect(find.text('Ver pedido (en proceso)'), findsOneWidget);
      await pulsar(tester, find.byKey(SolicitudDetallePage.claveVerPedido));
      expect(rutaActual(c), '/pedidos/p1');
    });

    testWidgets('recarga el detalle antes de que caduquen los enlaces', (
      tester,
    ) async {
      final repo = RepositorioSolicitudesFalso([
        solicitudPrueba(
          imagenes: [
            ImagenSolicitud(
              id: 'i1',
              orden: 0,
              url: 'https://img.test/1.jpg',
              caducaEn: hoyPrueba.add(const Duration(seconds: 30)),
            ),
          ],
        ),
      ]);
      await montarFase4(tester, ruta: Rutas.solicitud('s1'), solicitudes: repo);
      expect(repo.llamadas.where((l) => l == 'obtener:s1'), hasLength(1));

      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(repo.llamadas.where((l) => l == 'obtener:s1'), hasLength(2));

      await pulsar(
        tester,
        find.byKey(SolicitudDetallePage.claveRecargarImagenes),
      );
      expect(repo.llamadas.where((l) => l == 'obtener:s1'), hasLength(3));
    });

    testWidgets('error al cargar y reintentar', (tester) async {
      final repo = RepositorioSolicitudesFalso([solicitudPrueba()])
        ..errorObtener = const ApiException(
          tipo: TipoErrorApi.servidor,
          codigo: 'ERROR_INTERNO',
          mensaje: 'Error del servidor.',
          estadoHttp: 500,
        );
      await montarFase4(tester, ruta: Rutas.solicitud('s1'), solicitudes: repo);
      expect(find.text('No se pudo cargar la solicitud'), findsOneWidget);
      repo.errorObtener = null;
      await pulsar(tester, find.text('Reintentar'));
      expect(find.text('Ana Cliente'), findsOneWidget);
    });
  });

  group('Responder con precio (RF-11)', () {
    testWidgets('valida, envía y muestra el precio fijado', (tester) async {
      final repo = RepositorioSolicitudesFalso([solicitudPrueba()]);
      await montarFase4(tester, ruta: Rutas.solicitud('s1'), solicitudes: repo);

      await pulsar(tester, find.byKey(SolicitudDetallePage.claveResponder));
      await pulsar(tester, find.byKey(DialogoResponderSolicitud.claveEnviar));
      expect(find.text('Escribe el precio final.'), findsOneWidget);

      await escribir(tester, DialogoResponderSolicitud.clavePrecio, '0');
      await pulsar(tester, find.byKey(DialogoResponderSolicitud.claveEnviar));
      expect(repo.cuerpos, isEmpty);

      await escribir(tester, DialogoResponderSolicitud.clavePrecio, '85.5');
      await escribir(
        tester,
        DialogoResponderSolicitud.claveObservaciones,
        'Incluye instalación',
      );
      await pulsar(tester, find.byKey(DialogoResponderSolicitud.claveEnviar));

      expect(repo.cuerpos.single, {
        'precioFinal': '85.50',
        'observacionesAdmin': 'Incluye instalación',
      });
      expect(find.byType(DialogoResponderSolicitud), findsNothing);
      expect(
        dentroDe(SolicitudDetallePage.claveAviso, 'Respuesta enviada'),
        findsOneWidget,
      );
      expect(find.byKey(SolicitudDetallePage.claveManual), findsOneWidget);
      expect(find.byKey(SolicitudDetallePage.claveResponder), findsNothing);
    });

    testWidgets('409: cierra, avisa y recarga', (tester) async {
      final repo = RepositorioSolicitudesFalso([solicitudPrueba()])
        ..cotizacionAntesDeResponder = cotizacionPrueba(id: 'cx');
      await montarFase4(tester, ruta: Rutas.solicitud('s1'), solicitudes: repo);

      await pulsar(tester, find.byKey(SolicitudDetallePage.claveResponder));
      await escribir(tester, DialogoResponderSolicitud.clavePrecio, '20');
      await pulsar(tester, find.byKey(DialogoResponderSolicitud.claveEnviar));

      expect(find.byType(DialogoResponderSolicitud), findsNothing);
      expect(
        dentroDe(SolicitudDetallePage.claveAviso, 'ya tiene una cotización'),
        findsOneWidget,
      );
      expect(repo.llamadas.where((l) => l == 'obtener:s1'), hasLength(2));
      expect(find.byKey(SolicitudDetallePage.claveResponder), findsNothing);
    });

    testWidgets('400: el error queda en su campo y el diálogo abierto', (
      tester,
    ) async {
      final repo = RepositorioSolicitudesFalso([solicitudPrueba()])
        ..errorResponder = validacion(
          'precioFinal',
          'El precio final es demasiado alto.',
        );
      await montarFase4(tester, ruta: Rutas.solicitud('s1'), solicitudes: repo);
      await pulsar(tester, find.byKey(SolicitudDetallePage.claveResponder));
      await escribir(tester, DialogoResponderSolicitud.clavePrecio, '99999');
      await pulsar(tester, find.byKey(DialogoResponderSolicitud.claveEnviar));
      expect(find.byType(DialogoResponderSolicitud), findsOneWidget);
      expect(find.text('El precio final es demasiado alto.'), findsOneWidget);

      repo.errorResponder = const ApiException(
        tipo: TipoErrorApi.validacion,
        codigo: 'SIN_CONFIGURACION',
        mensaje: 'Configura primero los precios.',
        estadoHttp: 422,
      );
      await escribir(tester, DialogoResponderSolicitud.clavePrecio, '20');
      await pulsar(tester, find.byKey(DialogoResponderSolicitud.claveEnviar));
      expect(
        dentroDe(DialogoResponderSolicitud.claveError, 'Configura primero'),
        findsOneWidget,
      );
      await pulsar(tester, find.byKey(DialogoResponderSolicitud.claveCancelar));
      expect(find.byType(DialogoResponderSolicitud), findsNothing);
    });
  });

  group('Convertir en pedido desde la solicitud (RF-12)', () {
    SolicitudDetalle aceptada() => solicitudPrueba(
      cotizacion: cotizacionPrueba(
        estado: EstadoCotizacion.aceptada,
        precioFinal: '45.00',
      ),
    );

    testWidgets('valida fechas, muestra el precio fijo y navega al pedido', (
      tester,
    ) async {
      final pedidos = RepositorioPedidosFalso();
      final c = await montarFase4(
        tester,
        ruta: Rutas.solicitud('s1'),
        solicitudes: RepositorioSolicitudesFalso([aceptada()]),
        pedidos: pedidos,
      );

      await pulsar(tester, find.byKey(SolicitudDetallePage.claveConvertir));
      expect(
        dentroDe(DialogoConvertirPedido.clavePrecio, r'$ 45,00'),
        findsOneWidget,
      );
      expect(find.text(DialogoConvertirPedido.textoPrecioFijo), findsOneWidget);
      expect(find.text(DialogoConvertirPedido.textoComentario), findsOneWidget);
      expect(find.text(DialogoConvertirPedido.textoDuracion), findsOneWidget);

      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));
      expect(
        find.text('Escribe la fecha de inicio (dd/mm/aaaa).'),
        findsOneWidget,
      );
      expect(
        find.text('Escribe la fecha de entrega (dd/mm/aaaa).'),
        findsOneWidget,
      );

      await escribir(tester, DialogoConvertirPedido.claveInicio, '09/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '32/12/2026');
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));
      expect(
        find.text('La fecha de inicio debe ser a partir de hoy (10/12/2026).'),
        findsOneWidget,
      );
      expect(
        find.text('La fecha debe tener el formato dd/mm/aaaa.'),
        findsOneWidget,
      );

      await escribir(tester, DialogoConvertirPedido.claveInicio, '15/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '14/12/2026');
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));
      expect(
        find.text(
          'La fecha de entrega no puede ser anterior a la fecha de inicio.',
        ),
        findsOneWidget,
      );
      expect(pedidos.cuerpos, isEmpty);

      await escribir(tester, DialogoConvertirPedido.claveEntrega, '20/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveDuracion, '4');
      await escribir(
        tester,
        DialogoConvertirPedido.claveNotas,
        'Comprar pintura',
      );
      await escribir(
        tester,
        DialogoConvertirPedido.claveComentario,
        '¡Gracias!',
      );
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));

      expect(pedidos.cuerpos.single, {
        'cotizacionId': 'c1',
        'fechaInicio': '2026-12-15',
        'fechaEntregaPrevista': '2026-12-20',
        'duracionEstimadaDias': 4,
        'notas': 'Comprar pintura',
        'comentario': '¡Gracias!',
      });
      expect(rutaActual(c), '/pedidos/p1');
      expect(find.byType(PedidoDetallePage), findsOneWidget);
    });

    testWidgets('409 y 400 del servidor', (tester) async {
      final pedidos = RepositorioPedidosFalso()
        ..errorCrear = validacion(
          'duracionEstimadaDias',
          'La duración estimada no puede superar los 6 día(s).',
        );
      final solicitudes = RepositorioSolicitudesFalso([aceptada()]);
      await montarFase4(
        tester,
        ruta: Rutas.solicitud('s1'),
        solicitudes: solicitudes,
        pedidos: pedidos,
      );
      await pulsar(tester, find.byKey(SolicitudDetallePage.claveConvertir));
      await escribir(tester, DialogoConvertirPedido.claveInicio, '15/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '20/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveDuracion, '9');
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));
      expect(
        find.text('La duración estimada no puede superar los 6 día(s).'),
        findsOneWidget,
      );

      pedidos.errorCrear = conflicto(
        'Esta cotización ya se convirtió en un pedido.',
      );
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));
      expect(find.byType(DialogoConvertirPedido), findsNothing);
      expect(
        dentroDe(SolicitudDetallePage.claveAviso, 'ya se convirtió'),
        findsOneWidget,
      );
      expect(
        solicitudes.llamadas.where((l) => l == 'obtener:s1'),
        hasLength(2),
      );
    });
  });
}
