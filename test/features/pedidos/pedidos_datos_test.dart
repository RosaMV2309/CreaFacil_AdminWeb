import 'dart:convert';

import 'package:creafacil_admin/core/enlaces/enlaces.dart';
import 'package:creafacil_admin/core/fechas/dia.dart';
import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/pedidos/data/pedidos_repository_impl.dart';
import 'package:creafacil_admin/features/pedidos/domain/pedido.dart';
import 'package:creafacil_admin/features/solicitudes/data/solicitudes_repository_impl.dart';
import 'package:creafacil_admin/features/solicitudes/domain/solicitud.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_falsa.dart';
import '../../helpers/cotizaciones_falso.dart';

ApiClient _api(AdaptadorHttpFalso a) => ApiClient(
  baseUrl: 'http://api.test/api/v1',
  proveedorToken: const ProveedorTokenSinSesion(),
  dio: Dio()..httpClientAdapter = a,
);

Map<String, Object?> _cotizacionJson({
  String estado = 'ACEPTADA',
  String horas = '5.00',
  Object? pedido,
}) => {
  'id': 'c1',
  'cliente': {'id': 'u1', 'nombre': 'Ana', 'email': 'ana@correo.test'},
  'servicio': {'id': 's1', 'nombre': 'Piñata'},
  'complejidad': 'MEDIA',
  'cantidad': 1,
  'estado': estado,
  'esEstimada': false,
  'valorEstimado': '38.63',
  'precioFinal': '40.00',
  'creadaEn': '2026-12-08T15:30:00.000Z',
  'enviadaEn': '2026-12-08T16:00:00.000Z',
  'respondidaEn': null,
  'pedido': pedido,
  'anchoCm': null,
  'altoCm': null,
  'detallesDiseno': 'Piñata de unicornio',
  'observacionesAdmin': 'Incluye dulces',
  'desglose': {
    'materiales': <Object?>[],
    'subtotalMateriales': '0.00',
    'horasManoObra': horas,
    'costoManoObraHora': '5.00',
    'costoManoObra': '25.00',
    'factorComplejidad': '1.25',
    'valorEstimado': '38.63',
    'configuracionPrecios': {
      'id': 'v1',
      'vigenteDesde': '2026-12-01T14:00:00.000Z',
    },
  },
};

final _cliente = {
  'id': 'u1',
  'nombre': 'Ana',
  'email': 'ana@correo.test',
  'telefono': '0991234567',
};

Map<String, Object?> _pedidoJson({bool detalle = true}) => {
  'id': 'p1',
  'estado': 'EN_PROCESO',
  'servicio': {'id': 's1', 'nombre': 'Piñata'},
  'precioAcordado': '40.00',
  'fechaInicio': '2026-12-15',
  'fechaEntregaPrevista': '2026-12-20',
  'duracionEstimadaDias': 6,
  'cotizacionId': 'c1',
  'solicitudId': 'sol1',
  'entregadoEn': null,
  'creadoEn': '2026-12-10T14:00:00.000Z',
  'actualizadoEn': '2026-12-10T15:00:00.000Z',
  'cliente': _cliente,
  if (detalle) ...{
    'notas': 'Papel metalizado',
    'historial': [
      {
        'id': 'h1',
        'estadoAnterior': null,
        'estadoNuevo': 'PENDIENTE',
        'comentario': null,
        'fecha': '2026-12-10T14:00:00.000Z',
        'usuario': {'id': 'a1', 'nombre': 'Rosa'},
      },
      {
        'id': 'h2',
        'estadoAnterior': 'PENDIENTE',
        'estadoNuevo': 'EN_PROCESO',
        'comentario': 'Ya empezamos',
        'fecha': '2026-12-10T15:00:00.000Z',
        'usuario': {'id': 'a1', 'nombre': 'Rosa'},
      },
    ],
    'cotizacion': _cotizacionJson(pedido: {'id': 'p1', 'estado': 'EN_PROCESO'}),
    'solicitud': {
      'id': 'sol1',
      'descripcion': 'Piñata para cumpleaños',
      'fechaDeseada': '2026-12-22',
      'estado': 'ACEPTADA',
      'totalImagenes': 2,
    },
  },
};

Map<String, Object?> _paginado(List<Object?> datos) => {
  'datos': datos,
  'paginacion': {
    'pagina': 1,
    'porPagina': 20,
    'total': datos.length,
    'totalPaginas': 1,
  },
};

void main() {
  group('EstadoPedido (RF-13)', () {
    test('la tabla de transiciones es la del servidor', () {
      expect(
        {for (final e in EstadoPedido.values) e: e.siguientes},
        {
          EstadoPedido.pendiente: [
            EstadoPedido.enProceso,
            EstadoPedido.cancelado,
          ],
          EstadoPedido.enProceso: [EstadoPedido.listo, EstadoPedido.cancelado],
          EstadoPedido.listo: [EstadoPedido.entregado, EstadoPedido.cancelado],
          EstadoPedido.entregado: <EstadoPedido>[],
          EstadoPedido.cancelado: <EstadoPedido>[],
        },
      );
      expect(EstadoPedido.values.where((e) => e.esFinal), [
        EstadoPedido.entregado,
        EstadoPedido.cancelado,
      ]);
    });

    test('textos de las acciones y lectura del contrato', () {
      expect(EstadoPedido.enProceso.accion, 'Iniciar');
      expect(EstadoPedido.listo.accion, 'Marcar como listo');
      expect(EstadoPedido.entregado.accion, 'Marcar como entregado');
      expect(EstadoPedido.cancelado.accion, 'Cancelar pedido');
      expect(EstadoPedido.pendiente.accion, 'Volver a pendiente');
      expect(EstadoPedido.desdeApi('EN_PROCESO'), EstadoPedido.enProceso);
      expect(() => EstadoPedido.desdeApi('OTRO'), throwsFormatException);
      expect(PedidoVinculado.desdeJson(null), isNull);
      expect(() => PedidoVinculado.desdeJson('p1'), throwsFormatException);
    });
  });

  group('Dia', () {
    test('convierte entre la API, la pantalla y el texto escrito', () {
      final d = Dia.desdeApi('2027-01-05');
      expect(d, DateTime(2027, 1, 5));
      expect(Dia.aApi(d), '2027-01-05');
      expect(Dia.formato(d), '05/01/2027');
      expect(Dia.leer(' 5/1/2027 '), DateTime(2027, 1, 5));
      expect(Dia.leer('31/02/2027'), isNull);
      expect(Dia.leer('2027-01-05'), isNull);
      expect(() => Dia.desdeApi('2027-02-30'), throwsFormatException);
      expect(() => Dia.desdeApi(5), throwsFormatException);
      expect(Dia.de(DateTime(2026, 12, 10, 18, 30)), DateTime(2026, 12, 10));
    });
  });

  group('Enlace de WhatsApp', () {
    test('añade el prefijo de Ecuador a los números locales', () {
      expect(
        enlaceWhatsApp('0991234567').toString(),
        'https://wa.me/593991234567',
      );
      expect(
        enlaceWhatsApp('+593 99 123 4567').toString(),
        'https://wa.me/593991234567',
      );
      expect(enlaceWhatsApp('042345678').toString(), 'https://wa.me/042345678');
      expect(enlaceWhatsApp(null), isNull);
      expect(enlaceWhatsApp(' - '), isNull);
    });
  });

  group('ValidacionesPedido', () {
    final hoy = DateTime(2026, 12, 10);

    test('fechas', () {
      expect(
        ValidacionesPedido.fechaInicio(null, hoy: hoy),
        contains('Escribe'),
      );
      expect(
        ValidacionesPedido.fechaInicio(DateTime(2026, 12, 9), hoy: hoy),
        'La fecha de inicio debe ser a partir de hoy (10/12/2026).',
      );
      expect(
        ValidacionesPedido.fechaInicio(
          DateTime(2026, 12, 9),
          hoy: hoy,
          exigirDesdeHoy: false,
        ),
        isNull,
      );
      expect(ValidacionesPedido.fechaInicio(hoy, hoy: hoy), isNull);
      expect(
        ValidacionesPedido.fechaInicio(DateTime(2028, 12, 10), hoy: hoy),
        // 730 días, como `sumarDias` del servidor (2028 es bisiesto).
        contains('no puede ser posterior al 09/12/2028'),
      );
      expect(
        ValidacionesPedido.fechaEntrega(null, inicio: hoy, hoy: hoy),
        contains('Escribe'),
      );
      expect(
        ValidacionesPedido.fechaEntrega(
          DateTime(2026, 12, 9),
          inicio: hoy,
          hoy: hoy,
        ),
        contains('anterior a la fecha de inicio'),
      );
      expect(
        ValidacionesPedido.fechaEntrega(hoy, inicio: hoy, hoy: hoy),
        isNull,
      );
    });

    test('duración, notas y comentario', () {
      expect(ValidacionesPedido.duracion(''), isNull);
      expect(ValidacionesPedido.duracion('5'), isNull);
      expect(ValidacionesPedido.duracion('0'), isNotNull);
      expect(ValidacionesPedido.duracion('1.5'), isNotNull);
      expect(ValidacionesPedido.duracion('732'), isNotNull);
      expect(ValidacionesPedido.notas('a' * 2001), isNotNull);
      expect(ValidacionesPedido.notas('ok'), isNull);
      expect(ValidacionesPedido.comentario('a' * 501), isNotNull);
      expect(ValidacionesPedido.comentario(null), isNull);
    });
  });

  group('Cuerpos de las peticiones', () {
    test('nuevo pedido: sin precio (RN-02) y sin opcionales vacíos', () {
      final base = DatosNuevoPedido(
        cotizacionId: 'c1',
        fechaInicio: DateTime(2026, 12, 15),
        fechaEntregaPrevista: DateTime(2026, 12, 20),
        notas: '  ',
        comentario: '',
      );
      expect(base.aJson(), {
        'cotizacionId': 'c1',
        'fechaInicio': '2026-12-15',
        'fechaEntregaPrevista': '2026-12-20',
      });
      final completo = DatosNuevoPedido(
        cotizacionId: 'c1',
        fechaInicio: DateTime(2026, 12, 15),
        fechaEntregaPrevista: DateTime(2026, 12, 20),
        duracionEstimadaDias: 4,
        notas: ' Notas ',
        comentario: ' Hola ',
      ).aJson();
      expect(completo['duracionEstimadaDias'], 4);
      expect(completo['notas'], 'Notas');
      expect(completo['comentario'], 'Hola');
      expect(completo.containsKey('precioAcordado'), isFalse);
    });

    test('cambio de estado y edición', () {
      expect(const DatosCambioEstado(estado: EstadoPedido.listo).aJson(), {
        'estado': 'LISTO',
      });
      expect(
        const DatosCambioEstado(
          estado: EstadoPedido.cancelado,
          comentario: ' Sin material ',
        ).aJson(),
        {'estado': 'CANCELADO', 'comentario': 'Sin material'},
      );
      expect(const DatosEdicionPedido().vacio, isTrue);
      expect(const DatosEdicionPedido(cambiaNotas: true, notas: ' ').aJson(), {
        'notas': null,
      });
      expect(
        DatosEdicionPedido(
          fechaInicio: DateTime(2026, 12, 16),
          fechaEntregaPrevista: DateTime(2026, 12, 21),
          duracionEstimadaDias: 2,
        ).aJson(),
        {
          'fechaInicio': '2026-12-16',
          'fechaEntregaPrevista': '2026-12-21',
          'duracionEstimadaDias': 2,
        },
      );
      expect(
        DatosRespuesta(
          precioFinal: Precio.intentar('25')!,
          observaciones: ' ',
        ).aJson(),
        {'precioFinal': '25.00'},
      );
    });

    test('cotización: convertir y precio acordado', () {
      final aceptada = cotizacionPrueba(
        estado: EstadoCotizacion.aceptada,
        precioFinal: '45.00',
      );
      expect(aceptada.sePuedeConvertir, isTrue);
      expect(aceptada.precioAcordado, Precio.intentar('45.00'));
      final sinFinal = cotizacionPrueba(estado: EstadoCotizacion.aceptada);
      expect(sinFinal.precioAcordado, Precio.intentar('38.63'));
      final convertida = cotizacionPrueba(
        estado: EstadoCotizacion.aceptada,
        pedido: const PedidoVinculado(id: 'p1', estado: EstadoPedido.listo),
      );
      expect(convertida.sePuedeConvertir, isFalse);
      expect(cotizacionPrueba().sePuedeConvertir, isFalse);
    });
  });

  group('PedidosRepositoryImpl', () {
    test('listar envía filtros de estado y entrega y lee el resumen', () async {
      final a = AdaptadorHttpFalso(
        (_) async =>
            respuestaJson(200, _paginado([_pedidoJson(detalle: false)])),
      );
      final r = await PedidosRepositoryImpl(_api(a)).listar(
        pagina: 2,
        estado: EstadoPedido.listo,
        entregaDesde: DateTime(2026, 12, 1),
        entregaHasta: DateTime(2026, 12, 31),
      );
      final q = a.peticiones.single.uri;
      expect(q.path, '/api/v1/admin/pedidos');
      expect(q.queryParameters, {
        'pagina': '2',
        'porPagina': '20',
        'estado': 'LISTO',
        'entregaDesde': '2026-12-01',
        'entregaHasta': '2026-12-31',
      });
      final p = r.datos.single;
      expect(p.estado, EstadoPedido.enProceso);
      expect(p.cliente.telefono, '0991234567');
      expect(p.precioAcordado, Precio.intentar('40.00'));
      expect(p.fechaEntregaPrevista, DateTime(2026, 12, 20));
      expect(p.nombreServicio, 'Piñata');
    });

    test('obtener lee notas, historial, desglose y solicitud', () async {
      final a = AdaptadorHttpFalso(
        (_) async => respuestaJson(200, _pedidoJson()),
      );
      final p = await PedidosRepositoryImpl(_api(a)).obtener('p1');
      expect(a.peticiones.single.uri.path, '/api/v1/admin/pedidos/p1');
      expect(p.notas, 'Papel metalizado');
      expect(p.historial, hasLength(2));
      expect(p.historial.first.estadoAnterior, isNull);
      expect(p.historial.last.estadoAnterior, EstadoPedido.pendiente);
      expect(p.historial.last.comentario, 'Ya empezamos');
      expect(p.historial.last.usuario, 'Rosa');
      expect(p.cotizacion!.pedido!.id, 'p1');
      expect(p.solicitud!.totalImagenes, 2);
      expect(p.solicitud!.fechaDeseada, DateTime(2026, 12, 22));
    });

    test('crear, cambiar estado y editar usan el método y la ruta del '
        'contrato', () async {
      final a = AdaptadorHttpFalso(
        (_) async => respuestaJson(200, _pedidoJson()),
      );
      final repo = PedidosRepositoryImpl(_api(a));
      await repo.crear(
        DatosNuevoPedido(
          cotizacionId: 'c1',
          fechaInicio: DateTime(2026, 12, 15),
          fechaEntregaPrevista: DateTime(2026, 12, 20),
        ),
      );
      await repo.cambiarEstado(
        'p1',
        const DatosCambioEstado(estado: EstadoPedido.listo),
      );
      await repo.editar('p1', const DatosEdicionPedido(cambiaNotas: true));
      expect(
        [for (final p in a.peticiones) '${p.method} ${p.uri.path}'],
        [
          'POST /api/v1/admin/pedidos',
          'PATCH /api/v1/admin/pedidos/p1/estado',
          'PATCH /api/v1/admin/pedidos/p1',
        ],
      );
      expect(jsonDecode(jsonEncode(a.peticiones[1].data)), {'estado': 'LISTO'});
    });

    test('JSON inesperado → error claro', () async {
      final a = AdaptadorHttpFalso((_) async => respuestaJson(200, {'id': 1}));
      await expectLater(
        PedidosRepositoryImpl(_api(a)).obtener('p1'),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('SolicitudesRepositoryImpl', () {
    Map<String, Object?> solicitud({Object? cotizacion, String? origen}) => {
      'id': 'sol1',
      'servicio': null,
      'descripcion': 'Mural de la selva',
      'fechaDeseada': '2027-01-15',
      'estado': 'ENVIADA',
      'totalImagenes': 2,
      'origenCotizacion': origen,
      'creadaEn': '2026-12-09T16:45:00.000Z',
      'actualizadaEn': '2026-12-09T16:45:00.000Z',
      'pedido': null,
      'cliente': {..._cliente, 'telefono': null},
      'cotizacion': cotizacion,
    };

    test('listar lee la cotización resumida y el origen', () async {
      final a = AdaptadorHttpFalso(
        (_) async => respuestaJson(
          200,
          _paginado([
            solicitud(
              origen: 'CALCULADA',
              cotizacion: {
                'id': 'c1',
                'estado': 'ENVIADA',
                'esEstimada': true,
                'valorEstimado': '38.63',
                'precioFinal': null,
              },
            ),
          ]),
        ),
      );
      final r = await SolicitudesRepositoryImpl(_api(a))
          .listar(estado: EstadoCotizacion.enviada);
      expect(a.peticiones.single.uri.queryParameters['estado'], 'ENVIADA');
      final s = r.datos.single;
      expect(s.nombreServicio, 'Sin servicio');
      expect(s.origen, OrigenCotizacion.calculada);
      expect(s.cotizacion!.valorMostrado, Precio.intentar('38.63'));
      expect(s.cliente.telefono, isNull);
    });

    test(
      'obtener ordena las imágenes y calcula la primera caducidad',
      () async {
        final a = AdaptadorHttpFalso(
          (_) async => respuestaJson(200, {
            ...solicitud(
              origen: 'MANUAL',
              cotizacion: _cotizacionJson(estado: 'ENVIADA', horas: '0.00'),
            ),
            'imagenes': [
              {
                'id': 'i2',
                'orden': 1,
                'url': 'https://img.test/2.jpg',
                'caducaEn': '2026-12-10T15:05:00.000Z',
              },
              {'id': 'i1', 'orden': 0, 'url': null, 'caducaEn': null},
            ],
          }),
        );
        final s = await SolicitudesRepositoryImpl(_api(a)).obtener('sol1');
        expect(s.imagenes.map((i) => i.id), ['i1', 'i2']);
        expect(s.primeraCaducidad, DateTime.utc(2026, 12, 10, 15, 5));
        expect(s.origen, OrigenCotizacion.manual);
        expect(s.sePuedeResponder, isFalse);
        expect(s.sePuedeConvertir, isFalse);
        expect(s.cotizacion!.valorMostrado, Precio.intentar('40.00'));
      },
    );

    test('responder hace PATCH a /responder', () async {
      final a = AdaptadorHttpFalso(
        (_) async =>
            respuestaJson(200, {...solicitud(), 'imagenes': <Object?>[]}),
      );
      final s = await SolicitudesRepositoryImpl(_api(a)).responder(
        'sol1',
        DatosRespuesta(precioFinal: Precio.intentar('80.5')!),
      );
      final p = a.peticiones.single;
      expect(
        '${p.method} ${p.uri.path}',
        'PATCH /api/v1/admin/solicitudes/sol1/responder',
      );
      expect(jsonDecode(jsonEncode(p.data)), {'precioFinal': '80.50'});
      expect(s.sePuedeResponder, isTrue);
      expect(s.primeraCaducidad, isNull);
      expect(() => OrigenCotizacion.desdeApi('X'), throwsFormatException);
    });
  });
}
