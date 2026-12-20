import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/agenda/data/agenda_repository_impl.dart';
import 'package:creafacil_admin/features/agenda/domain/agenda.dart';
import 'package:creafacil_admin/features/pagos/data/pagos_repository_impl.dart';
import 'package:creafacil_admin/features/pedidos/data/pedidos_repository_impl.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agenda_falso.dart';
import '../../helpers/api_falsa.dart';

/// Contrato de la agenda (Backend PR #21) [RF-15][RF-17][RN-04].
void main() {
  Map<String, Object?> eventoJson({
    String tipo = 'CONFIRMADO',
    String origen = 'PEDIDO',
    Object? servicio = const {'id': 's1', 'nombre': 'Mural infantil'},
  }) => {
    'tipo': tipo,
    'origen': origen,
    'motivoTentativo': tipo == 'TENTATIVO' ? 'Pendiente de anticipo' : null,
    'pedidoId': origen == 'PEDIDO' ? 'p1' : null,
    'solicitudId': origen == 'SOLICITUD' ? 's1' : null,
    'cotizacionId': 'c1',
    'servicio': servicio,
    'cliente': {'id': 'u1', 'nombre': 'Ana'},
    'estado': origen == 'PEDIDO' ? 'PENDIENTE' : 'PENDIENTE',
    'fechaInicio': '2027-01-10',
    'fechaFin': '2027-01-12',
    'duracionEstimadaDias': origen == 'PEDIDO' ? 3 : null,
    'anticipoConfirmado': origen == 'PEDIDO' ? false : null,
  };

  final avisoJson = {
    'hayConflicto': true,
    'confirmados': [
      {
        ...eventoJson(),
        'cruceDesde': '2027-01-12',
        'cruceHasta': '2027-01-12',
        'diasCruzados': 1,
      },
    ],
    'tentativos': <Object>[],
    'mensaje': 'Las fechas se cruzan con 1 trabajo confirmado.',
  };

  group('Modelos', () {
    test('agenda con resumen y eventos', () {
      final a = AgendaModelos.agenda({
        'desde': '2027-01-01',
        'hasta': '2027-01-31',
        'exigeAnticipo': false,
        'resumen': {'confirmados': 1, 'tentativos': 1, 'entregados': 0},
        'eventos': [
          eventoJson(),
          eventoJson(tipo: 'TENTATIVO', origen: 'SOLICITUD', servicio: null),
        ],
      });
      expect(a.desde, DateTime(2027));
      expect(a.exigeAnticipo, isFalse);
      expect(a.resumen.confirmados, 1);
      expect(a.eventos.first.tipo, TipoEventoAgenda.confirmado);
      expect(a.eventos.first.duracionEstimadaDias, 3);
      expect(a.eventos.first.anticipoConfirmado, isFalse);
      expect(a.eventos.first.estadoLegible, 'Pendiente');
      final s = a.eventos.last;
      expect(s.origen, OrigenEventoAgenda.solicitud);
      expect(s.nombreServicio, 'Sin servicio');
      expect(s.motivoTentativo, 'Pendiente de anticipo');
      expect(s.duracionEstimadaDias, isNull);
      expect(a.delDia(DateTime(2027, 1, 11)), hasLength(2));
      expect(a.delDia(DateTime(2027, 1, 13)), isEmpty);
    });

    test('codigoTentativo: aceptada sin pedido, otros códigos y ausente', () {
      final aceptada = AgendaModelos.evento({
        ...eventoJson(tipo: 'TENTATIVO', origen: 'SOLICITUD'),
        'estado': 'ACEPTADA',
        'motivoTentativo': 'Aceptada, falta crear el pedido',
        'codigoTentativo': 'ACEPTADA_SIN_PEDIDO',
      });
      expect(aceptada.codigoTentativo, CodigoTentativo.aceptadaSinPedido);
      expect(aceptada.esAceptadaSinPedido, isTrue);
      expect(aceptada.estadoLegible, 'Aceptada');
      expect(
        AgendaModelos.evento({
          ...eventoJson(tipo: 'TENTATIVO'),
          'codigoTentativo': 'PENDIENTE_ANTICIPO',
        }).codigoTentativo,
        CodigoTentativo.pendienteAnticipo,
      );
      // Backend antiguo o código nuevo desconocido: no rompe la agenda.
      final sinCodigo = AgendaModelos.evento(eventoJson(tipo: 'TENTATIVO'));
      expect(sinCodigo.codigoTentativo, isNull);
      expect(sinCodigo.esAceptadaSinPedido, isFalse);
      expect(CodigoTentativo.desdeApi('OTRO'), isNull);
      expect(
        CodigoTentativo.desdeApi('SOLICITUD_PENDIENTE'),
        CodigoTentativo.solicitudPendiente,
      );
    });

    test('aviso con cruces y opcional', () {
      final a = AgendaModelos.aviso(avisoJson);
      expect(a.hayConflicto, isTrue);
      expect(a.tieneCruces, isTrue);
      expect(a.confirmados.single.diasCruzados, 1);
      expect(a.confirmados.single.cruceDesde, DateTime(2027, 1, 12));
      expect(a.confirmados.single.evento.clienteNombre, 'Ana');
      expect(AgendaModelos.avisoOpcional(null), isNull);
      expect(AvisoAgenda.sinCruces.tieneCruces, isFalse);
    });

    test('tipos y orígenes desconocidos → FormatException', () {
      expect(
        () => TipoEventoAgenda.desdeApi('OTRO'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => OrigenEventoAgenda.desdeApi('OTRO'),
        throwsA(isA<FormatException>()),
      );
    });

    test('estado legible de solicitudes y desconocidos', () {
      String legible(String e) => eventoPrueba(estado: e).estadoLegible;
      expect(legible('EN_PROCESO'), 'En proceso');
      expect(legible('ENVIADA'), 'Enviada');
      expect(legible('ACEPTADA'), 'Aceptada');
      expect(legible('RECHAZADA'), 'Rechazada');
      expect(legible('RARO'), 'RARO');
    });

    test('avisoAgenda en pedidos y pagos', () {
      final pedido = PedidosModelos.detalle({
        'id': 'p1',
        'estado': 'PENDIENTE',
        'cliente': {'id': 'u1', 'nombre': 'Ana', 'email': 'a@b.c'},
        'servicio': null,
        'precioAcordado': '10.00',
        'fechaInicio': '2027-01-10',
        'fechaEntregaPrevista': '2027-01-12',
        'duracionEstimadaDias': 3,
        'creadoEn': '2026-12-10T10:00:00.000Z',
        'actualizadoEn': '2026-12-10T10:00:00.000Z',
        'historial': <Object>[],
        'avisoAgenda': avisoJson,
      });
      expect(pedido.avisoAgenda?.hayConflicto, isTrue);
      final bandeja = PagosModelos.bandeja({
        'id': 'g1',
        'tipo': 'ANTICIPO',
        'metodo': 'EFECTIVO',
        'monto': '5.00',
        'estado': 'CONFIRMADO',
        'fechaPago': '2026-12-10',
        'tieneComprobante': false,
        'creadoEn': '2026-12-10T10:00:00.000Z',
        'registradoPor': {'id': 'a', 'nombre': 'Rosa'},
        'pedido': {
          'id': 'p1',
          'estado': 'PENDIENTE',
          'precioAcordado': '10.00',
        },
        'cliente': {'id': 'u1', 'nombre': 'Ana', 'email': 'a@b.c'},
        'avisoAgenda': null,
      });
      expect(bandeja.avisoAgenda, isNull);
    });
  });

  group('ConsultaAgenda (rango ≤ 93 días)', () {
    test('semanas completas de lunes a domingo para cualquier mes', () {
      for (var m = 0; m < 36; m++) {
        final mes = DateTime(2026, 1 + m);
        final c = ConsultaAgenda.mes(mes);
        expect(c.desde.weekday, DateTime.monday);
        expect(c.hasta.weekday, DateTime.sunday);
        expect(c.dias % 7, 0);
        expect(c.dias, lessThanOrEqualTo(ConsultaAgenda.rangoMaximoDias));
        expect(c.diasDelRango, hasLength(c.dias));
        expect(c.desde.isAfter(DateTime(mes.year, mes.month)), isFalse);
      }
      final dic = ConsultaAgenda.mes(DateTime(2026, 12));
      expect(dic.desde, DateTime(2026, 11, 30));
      expect(dic.hasta, DateTime(2027, 1, 3));
      expect(dic.dias, 35);
    });

    test('igualdad (clave del provider)', () {
      final a = ConsultaAgenda.mes(DateTime(2026, 12));
      expect(a, ConsultaAgenda.mes(DateTime(2026, 12, 20)));
      expect(a.hashCode, ConsultaAgenda.mes(DateTime(2026, 12)).hashCode);
      expect(
        a == ConsultaAgenda.mes(DateTime(2026, 12), incluirEntregados: true),
        isFalse,
      );
    });
  });

  group('Repositorio HTTP', () {
    late AdaptadorHttpFalso adaptador;
    ApiClient cliente(int estado, Object cuerpo) {
      final dio = Dio();
      adaptador = AdaptadorHttpFalso(
        (_) async => respuestaJson(estado, cuerpo),
      );
      dio.httpClientAdapter = adaptador;
      return ApiClient(
        baseUrl: 'http://api.test/api/v1',
        proveedorToken: const ProveedorTokenSinSesion(),
        dio: dio,
      );
    }

    test('GET /admin/agenda con rango e incluirEntregados', () async {
      final repo = AgendaRepositoryImpl(
        cliente(200, {
          'desde': '2026-11-30',
          'hasta': '2027-01-03',
          'exigeAnticipo': true,
          'resumen': {'confirmados': 0, 'tentativos': 0, 'entregados': 0},
          'eventos': <Object>[],
        }),
      );
      final a = await repo.obtener(
        ConsultaAgenda.mes(DateTime(2026, 12), incluirEntregados: true),
      );
      expect(a.eventos, isEmpty);
      final p = adaptador.peticiones.single;
      expect(p.method, 'GET');
      expect(p.path, endsWith('/admin/agenda'));
      expect(p.queryParameters, {
        'desde': '2026-11-30',
        'hasta': '2027-01-03',
        'incluirEntregados': 'true',
      });

      await repo.obtener(ConsultaAgenda.mes(DateTime(2026, 12)));
      expect(
        adaptador.peticiones.last.queryParameters.containsKey(
          'incluirEntregados',
        ),
        isFalse,
      );
    });

    test('POST /admin/agenda/comprobar con y sin pedido excluido', () async {
      final repo = AgendaRepositoryImpl(cliente(200, avisoJson));
      final a = await repo.comprobar(
        fechaInicio: DateTime(2027, 1, 12),
        fechaEntregaPrevista: DateTime(2027, 1, 14),
        pedidoIdExcluir: 'p9',
      );
      expect(a.hayConflicto, isTrue);
      final p = adaptador.peticiones.single;
      expect(p.method, 'POST');
      expect(p.path, endsWith('/admin/agenda/comprobar'));
      expect(p.data, {
        'fechaInicio': '2027-01-12',
        'fechaEntregaPrevista': '2027-01-14',
        'pedidoIdExcluir': 'p9',
      });
      await repo.comprobar(
        fechaInicio: DateTime(2027, 1, 12),
        fechaEntregaPrevista: DateTime(2027, 1, 14),
      );
      expect(adaptador.peticiones.last.data, {
        'fechaInicio': '2027-01-12',
        'fechaEntregaPrevista': '2027-01-14',
      });
    });

    test('400 por rango y JSON inesperado', () async {
      final repo = AgendaRepositoryImpl(
        cliente(400, {
          'error': {
            'codigo': 'VALIDACION',
            'mensaje': 'El rango de la agenda no puede superar 93 días.',
          },
        }),
      );
      await expectLater(
        repo.obtener(ConsultaAgenda.mes(DateTime(2026, 12))),
        throwsA(isA<ApiException>().having((e) => e.estadoHttp, 'estado', 400)),
      );
      final roto = AgendaRepositoryImpl(cliente(200, {'desde': 'x'}));
      await expectLater(
        roto.obtener(ConsultaAgenda.mes(DateTime(2026, 12))),
        throwsA(isA<ApiException>()),
      );
    });
  });
}
