import 'dart:convert';

import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/catalogo/domain/receta.dart';
import 'package:creafacil_admin/features/cotizaciones/data/cotizaciones_repository_impl.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/cotizaciones/presentation/widgets/comunes_cotizaciones.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_falsa.dart';

CotizacionesRepositoryImpl _repo(AdaptadorHttpFalso a) =>
    CotizacionesRepositoryImpl(
      ApiClient(
        baseUrl: 'http://api.test/api/v1',
        proveedorToken: const ProveedorTokenSinSesion(),
        dio: Dio()..httpClientAdapter = a,
      ),
    );

Map<String, Object?> _resumen({
  String id = '9fb05820-0000-4000-8000-000000000001',
  String estado = 'PENDIENTE',
  Object? precioFinal,
}) => {
  'id': id,
  'cliente': {'id': 'u1', 'nombre': 'Ana', 'email': 'ana@correo.test'},
  'servicio': {'id': 's1', 'nombre': 'Piñata personalizada'},
  'complejidad': 'MEDIA',
  'cantidad': 2,
  'estado': estado,
  'esEstimada': precioFinal == null,
  'valorEstimado': '77.25',
  'precioFinal': precioFinal,
  'creadaEn': '2026-12-08T15:30:00.000Z',
  'enviadaEn': null,
  'respondidaEn': null,
};

Map<String, Object?> _detalle({String estado = 'PENDIENTE', Object? precio}) =>
    {
      ..._resumen(estado: estado, precioFinal: precio),
      'anchoCm': '60.00',
      'altoCm': null,
      'detallesDiseno': 'Unicornio en tonos pastel',
      'observacionesAdmin': null,
      'desglose': {
        'materiales': [
          {
            'materialId': 'm1',
            'nombre': 'Silicona',
            'unidad': 'unidad',
            'cantidad': '12.00',
            'precioUnitario': '0.25',
            'subtotal': '3.00',
          },
        ],
        'subtotalMateriales': '3.00',
        'horasManoObra': '5.00',
        'costoManoObraHora': '5.00',
        'costoManoObra': '50.00',
        'factorComplejidad': '1.25',
        'valorEstimado': '77.25',
        'configuracionPrecios': {
          'id': 'v1',
          'vigenteDesde': '2026-12-01T14:00:00.000Z',
        },
      },
    };

void main() {
  group('CotizacionesRepositoryImpl', () {
    test('listar envía pagina, porPagina y estado y lee el resumen', () async {
      final a = AdaptadorHttpFalso(
        (_) async => respuestaJson(200, {
          'datos': [_resumen(precioFinal: '80.00', estado: 'ENVIADA')],
          'paginacion': {
            'pagina': 2,
            'porPagina': 20,
            'total': 21,
            'totalPaginas': 2,
          },
        }),
      );
      final r = await _repo(a)
          .listar(pagina: 2, estado: EstadoCotizacion.enviada);

      final q = a.peticiones.single.uri;
      expect(q.path, '/api/v1/admin/cotizaciones');
      expect(q.queryParameters, {
        'pagina': '2',
        'porPagina': '20',
        'estado': 'ENVIADA',
      });
      expect(r.total, 21);
      expect(r.totalPaginas, 2);
      final c = r.datos.single;
      expect(c.cliente.nombre, 'Ana');
      expect(c.cliente.email, 'ana@correo.test');
      expect(c.servicioNombre, 'Piñata personalizada');
      expect(c.complejidad, Complejidad.media);
      expect(c.cantidad, 2);
      expect(c.estado, EstadoCotizacion.enviada);
      expect(c.valorEstimado, Precio.intentar('77.25'));
      expect(c.precioFinal, Precio.intentar('80.00'));
      expect(c.esEstimada, isFalse);
      expect(c.sePuedeEnviar, isFalse);
      expect(c.creadaEn, DateTime.utc(2026, 12, 8, 15, 30));
    });

    test('listar sin estado no envía el parámetro', () async {
      final a = AdaptadorHttpFalso(
        (_) async => respuestaJson(200, {
          'datos': <Object>[],
          'paginacion': {
            'pagina': 1,
            'porPagina': 20,
            'total': 0,
            'totalPaginas': 0,
          },
        }),
      );
      await _repo(a).listar();
      expect(
        a.peticiones.single.uri.queryParameters.containsKey('estado'),
        isFalse,
      );
    });

    test('obtener lee el desglose completo', () async {
      final a = AdaptadorHttpFalso((_) async => respuestaJson(200, _detalle()));
      final d = await _repo(a).obtener('c1');

      expect(a.peticiones.single.uri.path, '/api/v1/admin/cotizaciones/c1');
      expect(d.anchoCm, '60.00');
      expect(d.altoCm, isNull);
      expect(d.detallesDiseno, 'Unicornio en tonos pastel');
      expect(d.observacionesAdmin, isNull);
      expect(d.sePuedeEnviar, isTrue);
      final l = d.desglose.materiales.single;
      expect(l.nombre, 'Silicona');
      expect(l.unidad, 'unidad');
      expect(l.cantidad, '12.00');
      expect(l.precioUnitario, Precio.intentar('0.25'));
      expect(l.subtotal, Precio.intentar('3.00'));
      expect(d.desglose.horasManoObra, '5.00');
      expect(d.desglose.costoManoObraHora, Precio.intentar('5.00'));
      expect(d.desglose.costoManoObra, Precio.intentar('50.00'));
      expect(d.desglose.factorComplejidad, '1.25');
      expect(d.desglose.subtotalMateriales, Precio.intentar('3.00'));
      expect(d.desglose.configuracionPreciosId, 'v1');
      expect(d.desglose.vigenteDesde, DateTime.utc(2026, 12, 1, 14));
    });

    test(
      'enviar hace PATCH /:id/enviar con precioFinal y observaciones',
      () async {
        final a = AdaptadorHttpFalso(
          (_) async => respuestaJson(
            200,
            _detalle(estado: 'ENVIADA', precio: '80.00')
              ..['observacionesAdmin'] = 'Incluye entrega',
          ),
        );
        final d = await _repo(a).enviar(
          'c1',
          DatosEnvio(
            precioFinal: Precio.intentar('80')!,
            observaciones: '  Incluye entrega ',
          ),
        );
        final p = a.peticiones.single;
        expect(p.method, 'PATCH');
        expect(p.uri.path, '/api/v1/admin/cotizaciones/c1/enviar');
        expect(jsonDecode(jsonEncode(p.data)), {
          'precioFinal': '80.00',
          'observacionesAdmin': 'Incluye entrega',
        });
        expect(d.estado, EstadoCotizacion.enviada);
        expect(d.esEstimada, isFalse);
        expect(d.observacionesAdmin, 'Incluye entrega');
      },
    );

    test('409 se propaga con el mensaje del servidor', () async {
      final a = AdaptadorHttpFalso(
        (_) async => respuestaJson(409, {
          'error': {
            'codigo': 'CONFLICTO',
            'mensaje':
                'Solo se puede enviar una cotización pendiente. Esta '
                'cotización está enviada.',
          },
        }),
      );
      await expectLater(
        _repo(a).enviar('c1', DatosEnvio(precioFinal: Precio.intentar('1')!)),
        throwsA(isA<ApiException>().having((e) => e.estadoHttp, 'estado', 409)),
      );
    });

    for (final (nombre, cuerpo) in <(String, Object)>[
      ('sin desglose', _resumen()),
      ('estado desconocido', _detalle(estado: 'OTRO')),
      ('complejidad desconocida', {..._detalle(), 'complejidad': 'X'}),
      ('cantidad no entera', {..._detalle(), 'cantidad': '2'}),
      ('esEstimada no booleano', {..._detalle(), 'esEstimada': 'si'}),
      ('ancho no texto', {..._detalle(), 'anchoCm': 60}),
      ('fecha no texto', {..._detalle(), 'enviadaEn': 5}),
      (
        'cliente sin email',
        {
          ..._detalle(),
          'cliente': {'id': 'u1', 'nombre': 'Ana'},
        },
      ),
      (
        'materiales no lista',
        {
          ..._detalle(),
          'desglose': {'materiales': 'x'},
        },
      ),
      ('no es objeto', <Object>[]),
    ]) {
      test('respuesta inválida ($nombre) → RESPUESTA_INVALIDA', () async {
        final a = AdaptadorHttpFalso((_) async => respuestaJson(200, cuerpo));
        await expectLater(
          _repo(a).obtener('c1'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.codigo,
              'codigo',
              'RESPUESTA_INVALIDA',
            ),
          ),
        );
      });
    }
  });

  group('DatosEnvio y ValidacionesEnvio', () {
    test('sin observaciones no envía la clave', () {
      expect(
        DatosEnvio(
          precioFinal: Precio.intentar('12.5')!,
          observaciones: '   ',
        ).aJson(),
        {'precioFinal': '12.50'},
      );
      expect(DatosEnvio(precioFinal: Precio.intentar('3')!).aJson(), {
        'precioFinal': '3.00',
      });
    });

    test('precio final: obligatorio, > 0, punto y 2 decimales', () {
      expect(ValidacionesEnvio.precioFinal(''), 'Escribe el precio final.');
      expect(ValidacionesEnvio.precioFinal(null), 'Escribe el precio final.');
      expect(
        ValidacionesEnvio.precioFinal('0'),
        'El precio final debe ser mayor que 0.',
      );
      expect(
        ValidacionesEnvio.precioFinal('1.234'),
        'El precio final admite como máximo 2 decimales.',
      );
      expect(
        ValidacionesEnvio.precioFinal('100000'),
        'El precio final no puede superar 99999.99.',
      );
      expect(
        ValidacionesEnvio.precioFinal('4,50'),
        contains('punto como separador'),
      );
      expect(ValidacionesEnvio.precioFinal('abc'), contains('número válido'));
      expect(ValidacionesEnvio.precioFinal(' 38.63 '), isNull);
    });

    test('observaciones: hasta 1000 caracteres', () {
      expect(ValidacionesEnvio.observaciones(null), isNull);
      expect(ValidacionesEnvio.observaciones('a' * 1000), isNull);
      expect(
        ValidacionesEnvio.observaciones('a' * 1001),
        'Las observaciones no pueden superar 1000 caracteres.',
      );
    });

    test('estados del contrato', () {
      expect(EstadoCotizacion.desdeApi('ACEPTADA'), EstadoCotizacion.aceptada);
      expect(() => EstadoCotizacion.desdeApi('X'), throwsFormatException);
      expect(complejidadDesdeApi('ALTA'), Complejidad.alta);
    });
  });

  group('FormatoCotizacion', () {
    test('solo da formato, sin calcular', () {
      expect(FormatoCotizacion.decimal('1.25'), '1,25');
      expect(FormatoCotizacion.decimal('1234.50'), '1.234,50');
      expect(FormatoCotizacion.decimal('raro'), 'raro');
      expect(FormatoCotizacion.precio(null), '—');
      expect(FormatoCotizacion.precio(Precio.intentar('9.9')), r'$ 9,90');
      expect(FormatoCotizacion.medidas(null, null), 'Sin medidas');
      expect(FormatoCotizacion.medidas('60.00', '40.00'), '60,00 × 40,00 cm');
      expect(FormatoCotizacion.medidas('60.00', null), 'Ancho 60,00 cm');
      expect(FormatoCotizacion.medidas(null, '40.00'), 'Alto 40,00 cm');
      expect(FormatoCotizacion.unidades(1), '1 unidad');
      expect(FormatoCotizacion.unidades(20), '20 unidades');
      expect(FormatoCotizacion.fechaOpcional(null), '—');
      expect(
        FormatoCotizacion.fecha(DateTime(2026, 12, 8, 10, 30)),
        '08/12/2026 10:30',
      );
    });
  });
}
