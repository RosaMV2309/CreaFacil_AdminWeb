import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/precios/domain/configuracion_precios.dart';
import 'package:creafacil_admin/features/precios/presentation/precios_providers.dart';
import 'package:flutter_riverpod/misc.dart';

Precio p(String texto) => Precio.intentar(texto)!;

VersionPrecios versionPrueba({
  String id = 'v2',
  String tarifa = '5.00',
  String baja = '1.00',
  String media = '1.25',
  String alta = '1.50',
  DateTime? desde,
  DateTime? hasta,
  String? creadaPor = 'Rosa',
}) => VersionPrecios(
  id: id,
  costoManoObraHora: p(tarifa),
  factorBaja: p(baja),
  factorMedia: p(media),
  factorAlta: p(alta),
  vigenteDesde: desde ?? DateTime(2026, 12, 8, 10, 30),
  vigenteHasta: hasta,
  creadaPor: creadaPor,
);

ConfiguracionPrecios configuracionPrueba() => ConfiguracionPrecios(
  vigente: versionPrueba(),
  historial: [
    versionPrueba(
      id: 'v1',
      tarifa: '4.00',
      desde: DateTime(2026, 12, 1, 9),
      hasta: DateTime(2026, 12, 8, 10, 30),
      creadaPor: null,
    ),
  ],
);

/// Repositorio en memoria que imita al servidor: 201 si algo cambia y 200
/// (`creada: false`) si los valores son iguales a los vigentes.
class RepositorioPreciosFalso implements ConfiguracionPreciosRepository {
  RepositorioPreciosFalso([this.configuracion]);

  ConfiguracionPrecios? configuracion;
  ApiException? errorObtener;
  ApiException? errorGuardar;
  final llamadas = <String>[];
  final enviados = <Map<String, Object?>>[];

  @override
  Future<ConfiguracionPrecios?> obtener() async {
    llamadas.add('obtener');
    if (errorObtener != null) throw errorObtener!;
    return configuracion;
  }

  @override
  Future<ResultadoGuardarPrecios> guardar(DatosPrecios datos) async {
    llamadas.add('guardar');
    enviados.add(datos.aJson());
    if (errorGuardar != null) throw errorGuardar!;
    final actual = configuracion;
    final iguales =
        actual != null &&
        actual.vigente.costoManoObraHora == datos.costoManoObraHora &&
        actual.vigente.factorBaja == datos.factorBaja &&
        actual.vigente.factorMedia == datos.factorMedia &&
        actual.vigente.factorAlta == datos.factorAlta;
    if (!iguales) {
      final ahora = DateTime(2026, 12, 9, 11);
      configuracion = ConfiguracionPrecios(
        vigente: VersionPrecios(
          id: 'v${llamadas.length + 10}',
          costoManoObraHora: datos.costoManoObraHora,
          factorBaja: datos.factorBaja,
          factorMedia: datos.factorMedia,
          factorAlta: datos.factorAlta,
          vigenteDesde: ahora,
          creadaPor: 'Rosa',
        ),
        historial: [
          if (actual != null)
            VersionPrecios(
              id: actual.vigente.id,
              costoManoObraHora: actual.vigente.costoManoObraHora,
              factorBaja: actual.vigente.factorBaja,
              factorMedia: actual.vigente.factorMedia,
              factorAlta: actual.vigente.factorAlta,
              vigenteDesde: actual.vigente.vigenteDesde,
              vigenteHasta: ahora,
              creadaPor: actual.vigente.creadaPor,
            ),
          ...?actual?.historial,
        ],
      );
    }
    return ResultadoGuardarPrecios(
      creada: !iguales,
      configuracion: configuracion!,
    );
  }
}

List<Override> preciosSimulados([RepositorioPreciosFalso? repositorio]) => [
  configuracionPreciosRepositoryProvider.overrideWithValue(
    repositorio ?? RepositorioPreciosFalso(configuracionPrueba()),
  ),
];
