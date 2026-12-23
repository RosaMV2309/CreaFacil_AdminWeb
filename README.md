# CreaFacil_AdminWeb

[![CI](https://github.com/RosaMV2309/CreaFacil_AdminWeb/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/RosaMV2309/CreaFacil_AdminWeb/actions/workflows/ci.yml)

Panel administrativo de **CreaFácil** para la administradora: catálogo, precios, cotizaciones,
solicitudes, pedidos, agenda y reportes.

- Tecnología: Flutter Web 3.47 / Dart 3.13
- Estado: Riverpod · Navegación: go_router · HTTP: Dio · Sesión: shared_preferences
- Especificación: DERCAS v1.0 (Rosa Virginia Moreira Vidal, Sexto B)

> Se usa `shared_preferences` para la sesión porque en el navegador los datos terminan
> en el almacenamiento local de todos modos; la protección real la aplica la API (JWT y rol `ADMIN`).

## Requisitos

- Flutter 3.47 (canal stable)
- Google Chrome
- La API de `CreaFacil_Backend` en ejecución

## Ejecutar

```sh
flutter pub get
flutter run -d chrome --web-port 5001 --dart-define=API_URL=http://localhost:3000/api/v1
```

| Variable (`--dart-define`) | Por defecto | Descripción |
|---|---|---|
| `API_URL` | `http://localhost:3000/api/v1` | Dirección de la API |

La API solo admite CORS desde `http://localhost:5000` y `http://localhost:5001`: abre el panel
siempre como `http://localhost:5001` (no `127.0.0.1`). Sin Chrome, también sirve:
`flutter run -d web-server --web-port 5001 --dart-define=API_URL=http://localhost:3000/api/v1`.

## Comandos

| Comando | Qué hace |
|---|---|
| `flutter analyze` | Análisis estático |
| `dart format lib test tool` | Formatea el código |
| `flutter test` | Pruebas |
| `flutter test --coverage` | Pruebas con informe de cobertura en `coverage/lcov.info` |
| `dart run tool/cobertura.dart` | Comprueba el umbral de cobertura (80 %) |
| `flutter build web --release` | Compila el panel en `build/web` |

## Pruebas y cobertura

```sh
flutter test --coverage
dart run tool/cobertura.dart            # falla (código 1) si la cobertura de lib/ es menor del 80 %
dart run tool/cobertura.dart --detalle  # además, la cobertura de cada archivo
```

- `tool/cobertura.dart` (idéntico al de la app móvil) lee `coverage/lcov.info` sin dependencias externas,
  así que funciona igual en Windows y en la CI.
- Cuenta las líneas de `lib/` y solo excluye código generado (`*.g.dart`, `*.freezed.dart`, `generated/`…).
- Opciones: `--minimo=<porcentaje>` y `--lcov=<ruta>`.
- `coverage/` no se sube al repositorio.

## Integración continua (GitHub Actions)

`.github/workflows/ci.yml` se ejecuta en cada push a `develop` y `main` y en cada Pull Request, con
Flutter 3.47.9 (stable):

1. `flutter pub get`
2. `dart format --set-exit-if-changed lib test tool`
3. `flutter analyze`
4. `flutter test --coverage` y el umbral del 80 % (`dart run tool/cobertura.dart`)
5. Paleta oficial: `git grep` de colores fuera de `lib/core/theme/app_colors.dart` (falla si encuentra alguno)
6. `flutter build web --release`

Artefactos de cada ejecución (pestaña **Actions** → la ejecución → **Artifacts**): `cobertura-lcov` y
`creafacil-admin-web` (el contenido de `build/web`). Se guardan 14 días.

## Compilación web

```sh
flutter build web --release --dart-define=API_URL=https://<api>/api/v1
```

El resultado queda en `build/web` y se puede publicar en cualquier alojamiento estático. Para probarlo
en local: `python -m http.server 5001 --directory build/web` y abrir `http://localhost:5001`.

## Estructura

```
lib/
├── main.dart
├── app.dart                    # MaterialApp.router, tema e idioma español
├── core/
│   ├── config/app_config.dart  # configuración por --dart-define
│   ├── router/app_router.dart  # rutas (go_router)
│   ├── theme/                  # paleta oficial (app_colors.dart) y tema
│   ├── network/                # cliente HTTP (subfase 0.8)
│   ├── design_system/          # componentes Cf* al estilo PrimeNG (subfase 0.7)
│   └── widgets/                # diseño adaptable y menú lateral
└── features/<funcionalidad>/
    ├── data/
    ├── domain/
    └── presentation/
tool/
└── cobertura.dart              # umbral de cobertura (CI y local)
```

## Acceso de la administradora (Fase 1 · RF-01, RF-02, RNF-03)

El panel **exige iniciar sesión con el rol `ADMIN`**. Código en `lib/features/autenticacion/`.

**Flujo**

1. Sin sesión, cualquier ruta del panel lleva a `/acceso` (fuera del AdminShell), conservando la
   sección pedida (`/acceso?desde=/agenda`). Solo hay inicio de sesión: **no hay registro** en el panel
   ni «¿Olvidaste tu contraseña?».
2. Con las credenciales de la administradora (`ADMIN_EMAIL` y `ADMIN_PASSWORD` del `.env` del
   backend, creadas por el seed) entra al panel; su nombre aparece en la cabecera (en móvil, en el
   menú desplegable) junto a «Cerrar sesión», que pide confirmación.
3. Si inicia sesión un **CLIENTE**, la sesión **no se guarda** y se muestra
   «Acceso solo para la administradora.».
4. Errores con `CfMessage`: 401 «Correo o contraseña incorrectos.», 403 cuenta desactivada y
   429 demasiados intentos (con el tiempo de espera).

API consumida: `POST /auth/login` y `GET /auth/perfil`.

**Guardia por rol** (`lib/core/router/guardia_sesion.dart`, `proteccionPorRolActiva = true`): el router
se refresca con cada cambio de la sesión (`refreshListenable`). Es solo navegación: el servidor
verifica **siempre** el JWT y el rol (RNF-03, RN-05).

**Sesión**

- JWT de 8 horas **sin renovación**. Al recargar la página se restaura: si `expiraEn` ya pasó se borra;
  si no, se valida con `GET /auth/perfil` (si responde 401, se borra).
- Si caduca o la API responde 401 a una petición autenticada, se vuelve a `/acceso` con el aviso
  «Tu sesión expiró, vuelve a iniciar sesión.».
- Se guarda con `shared_preferences`, que en el navegador usa el **almacenamiento local**.
  **Riesgo de XSS**: un script inyectado podría leer el token. Se acepta en esta etapa porque el
  servidor verifica siempre el JWT y el rol `ADMIN`, el token caduca a las 8 horas, Flutter web no
  inserta HTML de usuarios y el panel no carga contenido de terceros. Una mejora futura sería una
  cookie `HttpOnly` emitida por el backend.

**Código compartido con CreaFacil_Frontend**: `lib/core/` (red, componentes `Cf*`, tema y widgets) y,
en `features/autenticacion/`, el dominio, los modelos, el repositorio, `AlmacenSesion`, el controlador,
los providers y el formulario de acceso son **idénticos**. Solo cambian
`presentation/configuracion_acceso.dart` (rol `ADMIN`, mensaje de rechazo y almacén), el almacén
concreto (`AlmacenSesionPreferencias`) y la pantalla `acceso_page.dart`. Si se cambia un archivo
común, hay que replicarlo en el otro repositorio en su propia rama y PR.

## Gestión del catálogo (categorías y materiales)

Fase 2 · subfase 2.4a (RF-22, RF-05, RF-08). La sección **Catálogo** (`/catalogo`) tiene tres
pestañas: **Categorías**, **Materiales** y **Servicios** (con sus fotos; ver la sección siguiente).

API consumida (todas exigen el token de la administradora):

| Acción | Petición |
|---|---|
| Listar categorías (sin paginar) | `GET /admin/categorias?q=&activa=` |
| Crear / editar categoría | `POST /admin/categorias` · `PATCH /admin/categorias/:id` |
| Listar materiales (paginado, 20 por página) | `GET /admin/materiales?pagina=&porPagina=&q=&activo=` |
| Crear / editar material | `POST /admin/materiales` · `PATCH /admin/materiales/:id` |

- **No se borra nada**: solo se activa o desactiva con `PATCH` (`activa`/`activo`).
- Al **desactivar una categoría con servicios activos** se pide confirmación: «Sus N servicios dejarán
  de verse en el catálogo, pero no se desactivan.».
- La edición envía **solo los campos cambiados**; si no hay cambios, no se envía nada.
- Errores: los 400 (`VALIDACION`) se muestran en su campo; los 409 (nombre repetido) y 404 (no existe),
  en un `CfMessage`. Mientras se guarda, el botón muestra la carga y no admite envíos dobles.
- Tras crear, editar o cambiar el estado se muestra un aviso de éxito y la lista se vuelve a pedir.

**Precio exacto (sin `double`).** La API envía y recibe el precio como texto con dos decimales
(`"0.75"`). La clase `Precio` (`features/catalogo/domain/precio.dart`) lo guarda como un **entero de
céntimos** y lo convierte con operaciones de enteros:

- Entrada: se valida con la misma regla que el servidor, `^\d+(\.\d{1,2})?$`, mayor que 0 y como
  máximo `99999.99` (punto decimal; `4,50` o `1.234` se rechazan con un mensaje claro).
- Envío: `precio.textoApi` → `"4.50"` (siempre texto).
- Pantalla: `precio.formateado` → `$ 4,50` o `$ 1.234,50` (coma decimal, punto de miles; sin redondeos).

Al editar el precio se recuerda que el cambio **no afecta a las cotizaciones ya guardadas** (RN-02).

Arquitectura: `features/catalogo/{domain,data,presentation}` con Riverpod (`filtroCategoriasProvider`,
`categoriasControllerProvider`, `filtroMaterialesProvider`, `materialesControllerProvider`). Componentes
nuevos en `lib/core/design_system/`: `CfDataTable` (estados de carga, vacío y error, paginación y vista
de tarjetas en pantallas estrechas), `CfDialog`, `CfSelect`, `CfTabs` y `CfTextarea`. **Por ahora solo
existen en este repositorio**; se sincronizarán con CreaFacil_Frontend en la subfase 2.5.

## Gestión del catálogo (servicios y fotos)

Fase 2 · subfase 2.4b (RF-22, RF-05, RF-04). Pestaña **Servicios** de la sección **Catálogo**.

API consumida (todas exigen el token de la administradora):

| Acción | Petición |
|---|---|
| Listar (paginado, 20 por página) | `GET /admin/servicios?pagina=&porPagina=&q=&categoriaId=&activo=` |
| Ficha completa (para editar y ver las fotos) | `GET /admin/servicios/:id` |
| Crear / editar / activar o desactivar | `POST /admin/servicios` · `PATCH /admin/servicios/:id` |
| Subir una foto (`multipart/form-data`, campo `foto`) | `POST /admin/servicios/:id/fotos` |
| Cambiar el orden (todos los ids) | `PATCH /admin/servicios/:id/fotos/orden` |
| Borrar una foto | `DELETE /admin/servicios/:id/fotos/:fotoId` |

**Tabla.** Miniatura de la portada, nombre, categoría (con la etiqueta «Categoría inactiva: no se ve en el
catálogo» si su categoría está desactivada), precio referencial («Desde $ 120,50» o «—»), número de fotos
(«2 de 8»), estado y acciones (**Editar**, **Fotos**, **Activar/Desactivar**). Buscador, filtro por categoría
(las inactivas aparecen marcadas) y filtro por estado. En pantallas estrechas, la tabla se ve como tarjetas.

**Formulario** (en un `CfDialog`, como en categorías y materiales, para no perder la tabla de vista):

- Categoría (obligatoria; si se elige una inactiva, se avisa de que el servicio no se verá), nombre (2–120),
  descripción (≤ 2000), dimensiones orientativas (≤ 200), observaciones (≤ 1000) y precio referencial
  **opcional** (mismas reglas que el precio de los materiales; viaja como texto, `"120.50"`; vacío = sin precio).
- **Materiales habituales**: lista de casillas con los materiales activos. Los que el servicio ya tenía y
  ahora están desactivados aparecen marcados con «inactivo» y se conservan (el servidor no deja añadir
  materiales desactivados nuevos). `materialIds` reemplaza la lista completa.
- Al editar se envía **solo lo que cambió** (un campo vaciado se envía como `null`). 400 en su campo; 409
  (nombre repetido **dentro de la categoría**) y 404, en un `CfMessage`. Sin envíos dobles.
- **Activar y desactivar piden confirmación.** No existe el borrado de servicios (RF-05).

**Fotos** (diálogo «Fotos del servicio»):

- **Subir** con el selector de archivos del navegador (`file_picker`). Antes de enviar se comprueban la
  extensión (JPG, PNG o WebP) y el tamaño (**≤ 10 MB**; si se supera, se avisa sin enviar con el mismo texto
  del servidor: «La foto supera el máximo de 10 MB.»). El límite está en una sola constante
  (`ValidacionesServicio.maxMbFoto`) y se puede cambiar con `--dart-define=FOTO_MAX_MB=<n>` (10 por defecto,
  igual que `FOTO_MAX_MB` del backend). El servidor valida además el **contenido real**. Se envía con Dio
  (`FormData`, campo `foto`, nombre del archivo y `contentType` según la extensión) y se muestra una
  **barra de progreso**. Errores del servidor: 400 (no es una imagen válida o supera 50 megapíxeles),
  413 (más de 10 MB) y 409 (máximo de 8 fotos), con su mensaje en un `CfMessage`.
- **Ajuste automático** (requiere el backend de la subfase 2.8b): junto al botón «Subir foto» se avisa de
  que la foto se ajustará sola. El servidor la reduce a 1280 px por el lado más largo (unos 500 KB) y le
  quita los metadatos EXIF y GPS; la url devuelta termina en `.jpg` (o `.webp` si tiene transparencia).
  Las miniaturas usan `Image.network`, que no depende de la extensión.
- **Cuadrícula** de miniaturas; la primera lleva la etiqueta **Portada** (es la que se ve en el catálogo).
- **Ordenar** con los botones **Mover a la izquierda**, **Mover a la derecha** y **Usar como portada**. Se
  eligieron botones en lugar de arrastrar y soltar porque funcionan con teclado y lector de pantalla y
  son más fiables en pantallas táctiles. Se envía el orden completo y se muestra el que devuelve el servidor.
- **Borrar** con confirmación (si es la portada, se avisa de que la siguiente pasa a serlo).
- Con **8 fotos**, «Subir foto» se desactiva y se explica el motivo.
- Las URL de las fotos son absolutas y se cargan sin token (en web, si el navegador no deja leer la
  imagen, se usa un elemento `<img>`).

Arquitectura: `features/catalogo/domain/servicios.dart` (entidades, `DatosServicio.cambiosRespectoA`,
`ValidacionesServicio`, contrato `ServiciosRepository`), `data/` (`ServiciosRepositoryImpl`) y
`presentation/` (`servicios_providers.dart`: `filtroServiciosProvider`, `serviciosControllerProvider`,
`opcionesCategoriasProvider`, `materialesActivosProvider` y `fotosServicioProvider(id)`; `servicios_tab.dart`,
`widgets/formulario_servicio.dart` y `widgets/fotos_servicio.dart`). El selector de archivos está detrás de
la interfaz `SelectorArchivos` (`core/archivos/`) para poder simularlo en las pruebas.

Componentes nuevos en `lib/core/design_system/` (también en `/dev/componentes`): `CfFileUpload` (zona de
carga con ayuda, motivo de deshabilitado y barra de progreso), `CfGalleria` y `CfMiniatura` (cuadrícula
de imágenes con insignia y acciones; imagen con marcador mientras carga o si falla) y `CfMultiSelect`
(selección múltiple con casillas). `CfSelect` admite ahora `hint`, `validator` y `errorText`, y
`ApiClient.post` admite `alEnviar` (progreso del envío). **Pendientes de sincronizar con
CreaFacil_Frontend en la subfase 2.5.**

## Precios y recetas (Fase 3 · 3.3a — RF-08, RF-07, RF-22, RNF-05)

El panel **no calcula precios**: guarda la configuración y las recetas y muestra lo que devuelve el servidor.

### Sección «Precios» (menú lateral)

- `GET /admin/configuracion-precios`: tarjeta con la **versión vigente** (mano de obra por hora y factores
  de complejidad baja, media y alta, con «Vigente desde» y quién la creó) y **historial de versiones** en un
  `CfDataTable` (desde, hasta, valores). Si no hay vigente (404), se avisa y se puede crear la primera.
- Formulario con los valores vigentes y las mismas validaciones que el servidor: tarifa > 0 y ≤ 9999.99;
  factores entre 0.50 y 5.00; orden baja ≤ media ≤ alta; punto decimal y 2 decimales como máximo.
- Antes de enviar se pide confirmación: «Se creará una versión nueva. Las cotizaciones ya guardadas no
  cambian.». `POST /admin/configuracion-precios`:
  - **201** `{creada: true, vigente, historial}` → mensaje de éxito y se muestran la vigente y el historial nuevos.
  - **200** `{creada: false, …}` → `CfMessage` informativo «No hay cambios: la configuración ya tenía esos
    valores.» (no se crea ninguna versión).
  - **400** → cada error en su campo (`costoManoObraHora`, `factores.BAJA|MEDIA|ALTA`) y el resto en un `CfMessage`.

### Receta del servicio (Catálogo › Servicios › «Receta»)

- `GET /admin/servicios/:id` trae `horasManoObraReferencia`, `materiales[].cantidadReferencial` y `cotizable`.
- Se editan las **horas por unidad** y la **cantidad de referencia** de cada material habitual (con su unidad y
  su precio unitario solo como referencia). Vacío = sin valor (el servicio no será cotizable).
- Guardar envía **solo** `PATCH {horasManoObraReferencia, materiales: [{materialId, cantidadReferencial}]}` con
  los **mismos** materiales (qué materiales tiene se sigue cambiando en «Editar»).
- Al abrir un servicio cotizable y tras guardar, se piden **3** estimados al servidor
  (`POST /cotizaciones/calcular` con `cantidad: 1` y complejidad BAJA, MEDIA y ALTA), de uno en uno y sin
  repetirse solos («Volver a calcular» los pide de nuevo). Se muestran junto al precio «Desde» y la etiqueta
  **Cotizable** o **Se cotiza por WhatsApp** (servicio no cotizable o 422). Un **429** (límite de cálculos por
  minuto) detiene las llamadas y muestra un mensaje claro.
- **Aviso solo informativo** (nunca bloquea el guardado) si el estimado en BAJA se aleja **más de un 25 %**
  del «Desde», por arriba o por abajo. Sin «Desde» no hay aviso. La comparación es la función pura
  `estimadoAlejadoDelDesde` (en centésimas, sin `double`).
- Cambiar una receta real cambia los **estimados futuros**; las cotizaciones ya guardadas conservan su copia.

Arquitectura: `features/precios/` (`domain/configuracion_precios.dart`, `data/…_repository_impl.dart`,
`presentation/precios_providers.dart` y `precios_page.dart`) y, en el catálogo, `domain/receta.dart`
(`DatosReceta`, `ValidacionesReceta`, `Complejidad`, `estimadoAlejadoDelDesde`, `EstimadorRepository`),
`data/estimador_repository_impl.dart` y `presentation/widgets/receta_servicio.dart`.

## Cotizaciones (Fase 3 · 3.3b — RF-09, RF-11, RN-01, RN-02, RN-05, RNF-05)

El panel **no calcula ningún precio**: subtotales, mano de obra, valor estimado y precio final llegan del
servidor y aquí solo se les da formato. Las rutas son de la administradora (`/admin/…`, rol ADMIN; RN-05).

### Lista (menú lateral «Cotizaciones», ruta `/cotizaciones`)

- `GET /admin/cotizaciones?pagina&porPagina=20&estado` → `CfDataTable` con fecha, cliente (nombre y correo),
  servicio, complejidad, cantidad, estimado, precio final y estado.
- Estado con `CfTag` de la paleta: **Pendiente** (acento dorado), **Enviada** (azul tenue), **Aceptada** (azul)
  y **Rechazada** (borde coral).
- Filtro por estado (Todas, Pendiente, Enviada, Aceptada, Rechazada; vuelve a la página 1), paginación,
  botón «Actualizar» y estados de carga, vacío y error con «Reintentar». En pantallas estrechas la tabla se
  muestra como tarjetas.

### Detalle (`/cotizaciones/:id`, acción «Ver detalle»)

- `GET /admin/cotizaciones/:id`: cliente; pedido (servicio, complejidad, cantidad, medidas y detalles del
  diseño); desglose con la **tabla de materiales** (cantidad, precio unitario copiado y subtotal), subtotal
  de materiales, **mano de obra** (horas por unidad × costo por hora × unidades = importe del servidor),
  **factor de complejidad**, **total estimado** y, si existe, el precio final confirmado; **versión de
  precios** usada («Vigente desde …») y fechas (creada, enviada y respondida).
- Etiquetas «Estimada» / «Precio confirmado» (RN-01) y nota RN-02: «Los precios quedan guardados al cotizar;
  no cambian si después se modifican materiales o recetas.».

### Enviar con precio final (solo en PENDIENTE)

- `CfDialog` con el **precio final prellenado con el estimado** (decimal > 0, punto decimal, hasta 2 decimales
  y como máximo 99999.99), **observaciones opcionales** (hasta 1000 caracteres, el límite del backend) y la
  explicación «Al enviarla, la cotización deja de ser estimada y el cliente podrá aceptarla o rechazarla.».
- `PATCH /admin/cotizaciones/:id/enviar {precioFinal, observacionesAdmin?}`:
  - **200** → mensaje de éxito y se recargan el detalle y la lista.
  - **409** (ya no está pendiente) → se cierra el diálogo, se muestra el mensaje del servidor y se recarga.
  - **400** → cada error en su campo (`precioFinal`, `observacionesAdmin`) y el resto en un `CfMessage`.
  - Sin conexión u otros errores → `CfMessage` dentro del diálogo, sin perder lo escrito.

Arquitectura: `features/cotizaciones/` (`domain/cotizacion.dart` con entidades, `DatosEnvio` y
`ValidacionesEnvio`; `data/cotizaciones_repository_impl.dart`; `presentation/cotizaciones_providers.dart`,
`cotizaciones_page.dart`, `cotizacion_detalle_page.dart` y `widgets/`). Pruebas con el repositorio simulado
`test/helpers/cotizaciones_falso.dart` (imita el filtro, la paginación y el 409 del servidor).

## Solicitudes (Fase 4 · 4.3b - RF-21, RF-11, RF-12, RN-05, RNF-05)

El panel no calcula precios ni fechas: todo llega del servidor (rutas `/admin/...`, rol ADMIN; RN-05).

### Lista (menú lateral «Solicitudes», ruta `/solicitudes`)

- `GET /admin/solicitudes?pagina&porPagina=20&estado` → `CfDataTable` con fecha, cliente, servicio,
  fecha deseada, estado (`CfTag`), valor y origen de la cotización (calculada o manual).
- Filtro por estado (vuelve a la página 1), paginación, «Actualizar» y estados de carga, vacío y error con
  «Reintentar». En pantallas estrechas la tabla se muestra como tarjetas.

### Detalle (`/solicitudes/:id`)

- `GET /admin/solicitudes/:id`: cliente con enlace externo a **WhatsApp** (`https://wa.me/<número>`, paquete
  `url_launcher`) si tiene teléfono; descripción, fecha deseada y **galería** de imágenes de referencia. Los
  enlaces de las imágenes son temporales: el detalle se recarga antes de que caduquen.
- Cotización con su desglose; si el origen es MANUAL se muestra «Precio fijado por la administradora».
- Si ya hay pedido: botón «Ver pedido». Si la cotización está ACEPTADA sin pedido: «Convertir en pedido».
- **Responder con precio** (solo si no tiene cotización): `CfDialog` con precio final y observaciones
  opcionales → `PATCH /admin/solicitudes/:id/responder`. 400 → error en su campo; 409 → aviso y recarga.

## Pedidos (Fase 4 · 4.3b - RF-12, RF-13, RN-02, RN-05, RNF-05)

### Convertir en pedido (desde el detalle de una cotización o de una solicitud ACEPTADA sin pedido)

- `CfDialog` con fecha de inicio (desde hoy), fecha de entrega prevista (≥ inicio), duración opcional (si se
  deja vacía el servidor usa los días entre inicio y entrega), notas internas y comentario («El cliente verá
  este comentario»). Muestra el precio acordado con la nota RN-02 «Este precio queda fijo en el pedido».
- `POST /admin/pedidos` → 201 navega al pedido; 400 → error en su campo; 409 → mensaje y recarga.

### Lista (menú lateral «Pedidos», ruta `/pedidos`)

- `GET /admin/pedidos?estado&entregaDesde&entregaHasta&pagina&porPagina=20`: filtros por estado y rango de
  fecha de entrega, paginación y tarjetas en móvil.

### Detalle (`/pedidos/:id`)

- Cliente, servicio, **precio acordado (no editable)**, fechas, duración, notas, historial (usuario y
  comentario), desglose de la cotización y solicitud enlazada.
- Solo aparecen los botones de las **transiciones válidas** (`EstadoPedido.siguientes`, único lugar de la
  tabla, igual que el servidor): Pendiente → En proceso | Cancelado; En proceso → Listo | Cancelado;
  Listo → Entregado | Cancelado. Cada cambio pide confirmación y comentario opcional; cancelar exige además
  marcar «Entiendo que el pedido cancelado no se puede reactivar».
- «Editar fechas y notas» (solo si no es final) → `PATCH /admin/pedidos/:id` con lo que cambia.
- `PATCH /admin/pedidos/:id/estado`; 409 → aviso y recarga.

Arquitectura: `features/solicitudes/` y `features/pedidos/` (`data` / `domain` / `presentation`), con
utilidades comunes en `core/datos`, `core/enlaces` y `core/fechas`. Pruebas con los repositorios simulados
`test/helpers/solicitudes_falso.dart` y `test/helpers/pedidos_falso.dart`.

## Pagos (borrador DERCAS v1.1 · 4.6 - RN-02, RN-05, RF-13, RNF-01, RNF-05)

Depende del **Backend PR #20** (pagos, con migración: tras integrarlo, `npm run db:deploy`). El sistema **no cobra**:
solo registra y verifica pagos hechos fuera de la app (transferencia o efectivo). **Ningún monto se calcula en el panel**:
el anticipo, el saldo, el total pagado y los estados los da el servidor; aquí solo se formatean.

### Sección «Pagos» (menú lateral, ruta `/pagos`)

- **Por revisar** (`GET /admin/pagos?estado&tipo&pagina&porPagina`): tabla con fecha del pago, cliente, pedido, tipo,
  método, monto, referencia y estado; filtros por estado (por defecto «Por revisar») y tipo; paginación de 20.
  «Revisar» abre el pago con su **comprobante** (enlace temporal de `GET /admin/pagos/:id/comprobante`; si caducó o no
  carga, «Recargar imagen» pide otro). El comprobante se ve **entero**, sin recortes, aunque sea una captura larga de
  teléfono; «Ver completo» (o tocar la imagen) lo abre a pantalla completa con zoom (rueda del ratón, pellizco o
  arrastre). Luego, los datos y los botones «Confirmar» (`PATCH …/confirmar`) y «Rechazar»
  (`PATCH …/rechazar`, motivo obligatorio de 5 a 500 caracteres). Un 409 (el pago ya no está por revisar) cierra el
  diálogo, muestra el mensaje del servidor y recarga la bandeja. «Ver pedido» abre su detalle.
- **Configuración** (`GET/PUT /admin/configuracion-pagos`): banco (Banco Pichincha por defecto), tipo de cuenta,
  número (6–20 dígitos), titular, cédula del titular (dígito verificador módulo 10 comprobado también en el panel con
  `esCedulaValida`, función pura; el servidor manda), porcentaje del anticipo (1–100, 50 por defecto), plazo en horas
  (vacío = sin plazo; solo avisa) y política de devolución. Aviso fijo: «Estos datos se guardan en la base de datos y
  solo los ve el cliente con un pago pendiente. Nunca se publican.». Antes de guardar se pide confirmación indicando que
  el porcentaje nuevo **no cambia los pedidos ya creados** (RN-02). Los 400 se muestran en su campo.

### Abonos (4.8b · borrador v1.1 §6, RN-06 ajustada) — depende del **Backend PR #24** (ya integrado)

El cliente puede pagar en **varios abonos**; el «anticipo» es ahora el **mínimo para asegurar** el pedido. El panel lee
los campos del resumen `minimo`, `totalEnRevision`, `saldoPendiente`, `maximoPermitido` y `faltaParaMinimo` (si un servidor
anterior no los envía, se toman del anticipo y el saldo). Los pagos nuevos son de tipo `ABONO` (los `ANTICIPO` y `SALDO`
anteriores se siguen mostrando y cuentan como abonos). **El panel no calcula montos**: solo elige entre los del servidor
y compara el monto escrito con `maximoPermitido`.

### Detalle del pedido (`/pedidos/:id`): tarjeta «Pagos»

`GET /admin/pedidos/:id/pago`: **mínimo para asegurar** (con su porcentaje y estado), **total confirmado**, **en
revisión**, **saldo pendiente** (con su estado) y **máximo que se puede abonar ahora**; «Falta confirmar $ X para asegurar
el pedido» mientras no se alcance; «Ocupa agenda» sí/no (RN-06 ajustada: los abonos confirmados alcanzan el mínimo);
fecha de vencimiento del plazo y aviso **solo informativo** si `anticipoVencido`; lista de abonos con monto (declarado si
está por revisar), método, estado, quién lo registró y revisó, referencia, motivo de rechazo y nota interna.

Un solo botón **«Registrar abono»** (`POST /admin/pedidos/:id/pagos/efectivo|transferencia` con `{ monto, fechaPago,
referencia?, comentario? }`, sin `tipo`). Diálogo: método, **monto editable** prellenado con lo que falta para el mínimo
(si no se alcanzó) o con el máximo (si ya se alcanzó), botones rápidos «Mínimo» y «Total», validación local (> 0, punto
decimal, 2 decimales y ≤ máximo; el servidor manda), fecha (no futura ni de hace más de un año), referencia si es
transferencia y comentario interno. Si el monto no completa el mínimo: «Se registrará como abono parcial: el pedido se
asegura al completar $ X». Un 400 en `monto` se muestra en su campo; un 409 («ya está pagado» o «los abonos en revisión ya
cubren todo») cierra el diálogo, muestra el mensaje y recarga; si la respuesta trae `avisoAgenda` (el abono completa el
mínimo y hay cruces), se muestra (RN-04, no bloquea). Sin nada por abonar, el botón no aparece y se indica por qué.

En **Por revisar**, la columna es «Monto declarado», el filtro de tipo incluye «Abono» y el diálogo de revisión muestra
el resumen del pedido (precio, mínimo, confirmado, en revisión, saldo pendiente y si ocupa agenda) para decidir.

### Entregar con el último abono

En el diálogo de «Marcar entregado», si queda saldo pendiente, la sección opcional «Registrar el último abono ahora por
$ X» (X = saldo pendiente del servidor; se indica si hay abonos por revisar, que no se incluyen) pide método, fecha y
referencia si es transferencia y envía `pagoSaldo` en `PATCH /admin/pedidos/:id/estado`: el servidor crea el último abono
por todo lo que falta. Los `avisoPagos` de la respuesta (mínimo no alcanzado, saldo pendiente, abonos en revisión) se
muestran como `CfMessage` informativo: **no bloquean** la entrega (como RN-04).

Las pruebas usan solo datos ficticios (cuenta `0000000000`, cédula `1700000001`, titular «[newman] …»).
## Agenda (Fase 5 · 5.2 - RF-15, RF-17, RF-18, RF-19, RN-03, RN-04, RNF-05)

Sección **Agenda** del menú (`lib/features/agenda/`). Usa `GET /admin/agenda` y `POST /admin/agenda/comprobar`
del backend (PR #21).

- **Calendario mensual** con mes anterior, siguiente y «Hoy». Cada trabajo aparece en los días que ocupa.
  En móvil se muestra como una lista agrupada por día.
- **Confirmados** (RF-15): pedidos con el anticipo confirmado, en color sólido.
- **Tentativos** (RF-19, RN-03): pedidos pendientes de anticipo y solicitudes pendientes, en rosa pastel con
  borde discontinuo, la etiqueta «Tentativo» y su motivo. Se distinguen a simple vista y hay una leyenda.
- **Solicitudes aceptadas sin pedido** (RF-19): también tentativas, pero con etiqueta propia («Aceptada · …»), otro
  icono y borde discontinuo azul, y su entrada en la leyenda («Aceptada, falta crear el pedido»). Usa el campo
  `codigoTentativo` del backend (PR #22); con un backend anterior se ven como tentativos normales. Al convertirlas en
  pedido dejan de salir y solo sale el pedido.
- **Entregados**: atenuados y solo con «Mostrar entregados».
- Los días con varios trabajos confirmados llevan un **indicador de cruce**. Al tocar un trabajo se abre su
  detalle con el enlace al pedido o a la solicitud.
- **Avisos de cruce** (RF-17, RF-18, RN-04): al elegir fechas en «Convertir en pedido» y «Editar fechas» el panel
  consulta al servidor y muestra los trabajos que se cruzan. **Nunca bloquea**: «Puedes registrar el pedido
  igualmente, modificar las fechas o reprogramar.». El aviso también aparece después de guardar y al confirmar
  o registrar un anticipo.
- Que un pedido ocupe la agenda solo con el anticipo confirmado es la **RN-06 propuesta** del borrador v1.1.
- El panel no calcula cruces: los devuelve el servidor. Las consultas piden como máximo 93 días.

## Avisos (Fase 6 · 6.2 - RF-20, RN-05, RNF-05) - depende del **Backend PR #26**

Campana en la barra superior del panel (escritorio, tablet y móvil) que consume
`GET /api/v1/admin/notificaciones?limite=20`. Los avisos los **calcula el servidor** al consultar
(comprobantes en revisión y solicitudes pendientes): no se guardan ni se marcan como leídos.

- **Insignia** dorada con el `total` del servidor (`99+` a partir de 100); sin pendientes no hay insignia.
- **Panel desplegable** con los contadores («N comprobantes por revisar», «N solicitudes por responder»),
  la lista de avisos (título, mensaje y fecha), «Y N avisos más» si no caben y los accesos «Ver pagos» y
  «Ver solicitudes» (esta última filtra por pendientes).
- **Navegación**: `PAGO` → «Pagos › Por revisar» (`/pagos?pago=<id>`) con el filtro por defecto y el pago
  abierto en el diálogo de revisión si sigue en la página; `SOLICITUD` → `/solicitudes/<id>`.
- **Refresco**: al abrir el panel, con «Actualizar avisos», al navegar entre secciones, tras confirmar o rechazar
  un pago o responder una solicitud y cada 60 s (temporizador de un solo disparo por consulta, sin bucles;
  se cancela al cerrar la sesión porque el provider es `autoDispose`).
- **Estados**: carga (indicador), vacío («No hay avisos»), error discreto con «Reintentar». Si la API todavía
  no tiene la ruta (**404**), el panel funciona igual, sin insignia ni error.
- Código: `lib/features/avisos/` (dominio, datos y presentación); pruebas en `test/features/avisos/`.
## Identidad visual

Solo se usan los colores de la paleta oficial, definidos en `lib/core/theme/app_colors.dart`
(idéntico al de la app móvil). La navegación usa el azul artesanal `#244A68`.

## Ramas

- `main`: versiones estables.
- `develop`: integración. Todo cambio entra por Pull Request desde `feature/*`, `fix/*` o `refactor/*`.
