# Aviso Campus

Práctica 7 de Desarrollo de Aplicaciones Móviles Nativas · ESCOM / IPN · grupo 7CV4. Aviso Campus permite recibir comunicados académicos y enviar avisos a cuentas de la práctica desde un panel de administración.

[English](README.en.md) · [Enunciado](<Práctica 07 - Desarrollo de una aplicación que consuma servicios de la nube - 2027-1.md>) · [Capturas del servidor](#capturas-con-el-servidor-por-ssh) · [Capturas de la demo](#capturas-de-la-app) · [Matriz de pruebas](#matriz-de-pruebas) · [Entrega](#entrega-sprint-y-autoría) · [Arquitectura y decisiones](<README for IAS/README.md>)

**Resultado de la verificación.** La demo arrancó desde un clon limpio, se compiló para Android e iOS y pasó las pruebas de integración en ambos entornos. Las seis pruebas automatizadas de backend y reglas pasaron. La entrega remota por FCM/APNs sigue pendiente de verificación.

## Ejecutar desde un clon

Instala Flutter **3.38.9** con su SDK de Android, o Xcode con CocoaPods para iOS. Para Android usa JDK 21. Si Flutter selecciona otro JDK, configura `flutter config --jdk-dir="$JAVA_HOME"`. Acepta las licencias con `flutter doctor --android-licenses` y abre un AVD. Para iOS usa macOS, instala un runtime de simulador desde Xcode y arranca un iPhone simulado. `flutter doctor -v` valida las herramientas y `flutter devices` indica el ID de cada equipo.

Con Flutter en el PATH, Node 22 y Java 21, clona el repositorio y ejecuta la demo:

```sh
git clone https://github.com/LuisRan/p7.git
cd p7
./scripts/demo
```

Este comando levanta Firebase Authentication y Cloud Firestore emulados, inicia la API, crea tres cuentas y abre la app. Con varios dispositivos conectados puedes pasar su ID, por ejemplo `./scripts/demo emulator-5554`. La primera ejecución descarga herramientas y dependencias. Para usar Docker Compose ejecuta `P7_DEMO_BACKEND=docker ./scripts/demo` y detén ese stack con `docker compose down`. También puedes iniciar los servicios por separado.

```sh
docker compose up --build --wait
cd mobile
flutter run -d <id-de-flutter-devices>
```

La ruta comprobada desde un clon usa Node y Java en el host. Para dejar el backend levantado por separado usa `npm --prefix backend ci` y `npm --prefix backend run demo`. Deja esa terminal abierta y ejecuta `./scripts/mobile <id>` en otra. El lanzador reenvía los puertos del emulador Android mediante ADB cuando está disponible. En una ejecución directa de Flutter, la demo usa `10.0.2.2` en Android y `127.0.0.1` en iOS. Si usas un dispositivo físico, configura `--dart-define=EMULATOR_HOST=<host-alcanzable>` y habilita acceso a los puertos de la demo en una red privada. Para Android con USB, puedes usar `adb reverse` para los puertos 8787, 8080 y 9099 y pasar `EMULATOR_HOST=127.0.0.1`.

### Cuentas de la demostración

| Cuenta | Correo | Rol |
| --- | --- | --- |
| Ana | `ana@example.test` | Estudiante |
| Bruno | `bruno@example.test` | Estudiante |
| Administración | `admin@example.test` | Administrador |

La contraseña de emulador es `AvisoDemo2026!` para las tres cuentas. La pantalla de acceso incluye botones para seleccionarlas. También puedes registrar una cuenta y editar su nombre en **Perfil**.

1. Entra como Administración y abre **Enviar**. Redacta un aviso para Ana, otro para Ana y Bruno y un tercero con **Todas las cuentas autorizadas**.
2. Cierra sesión y abre el **Historial** de Bruno. Ahí se muestran los avisos para dos cuentas y el general. En la cuenta de Ana también se muestra el individual.
3. Abre una vez el historial de Ana con conexión, desconecta la red y vuelve al historial o al detalle. Firestore utiliza los documentos almacenados localmente. Los avisos posteriores aparecen al restablecer la sincronización.
4. Usa el menú **Tema y apariencia** para elegir Guinda IPN o Azul ESCOM y cambiar entre claro, oscuro o la configuración del sistema.

La demo escribe el historial mediante Firebase emulado y permite probar el permiso nativo desde **Perfil**. La entrega remota requiere el proyecto Firebase, el backend HTTPS y los registros de cada plataforma descritos en la [guía de FCM/APNs](<README for IAS/cloud.md>).

## Backend autohospedado por SSH

El modo `SELF_HOSTED` usa una API HTTPS o un túnel SSH hacia un servidor externo. Los contenedores de Aviso Campus usan un frontend en loopback, una red Docker privada para la API y almacenamiento SQLite persistente. La API crea cuentas, valida contraseñas con scrypt, emite sesiones revocables, limita los datos por UID y asigna el rol administrador desde el servidor. Los avisos quedan en el historial con ID y resultado por destinatario. La app consulta los nuevos avisos en la vista Historial y conserva una copia por cuenta para cuando se pierde la conexión.

**Evidencia del servidor.** Se comprobó `/aviso-campus/health` desde la Mac a través de SSH y se obtuvo HTTP 401 al consultar sin sesión. En un contenedor aislado del mismo backend pasaron el registro, las credenciales incorrectas, la edición de perfil, los rechazos de privilegios y acceso ajeno, los envíos a uno, dos y tres destinatarios, la deduplicación concurrente, la revocación de sesión y la persistencia tras reiniciar. La prueba móvil de extremo a extremo pasó en Android API 37 y en un iPhone 18 Pro Max simulado con iOS 27.2. Las apps accedieron a la misma API y base SQLite alojadas en el servidor por un túnel SSH.

**Alcance.** El servidor autohospedado sustituye autenticación y almacenamiento por su propia API. La especificación pide Firebase Authentication y FCM/APNs de forma explícita. El modo Firebase de la app conserva esas integraciones. Para verificar push remoto todavía hacen falta las credenciales y el proyecto de Firebase, más la firma de iOS y APNs. En modo autohospedado la entrega es al historial y no hay notificaciones del sistema en segundo plano. [Guía de Firebase y APNs](<README for IAS/cloud.md>)

Desde la máquina que ejecuta el simulador, abre el túnel en una terminal con un usuario SSH autorizado:

```sh
ssh -N -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:18787:127.0.0.1:18787 <usuario@servidor>
curl --fail http://127.0.0.1:18787/aviso-campus/health  # en otra terminal
```

Para un simulador iOS, ejecuta lo siguiente desde la raíz del clon. En el emulador Android de Google, cambia `127.0.0.1` por `10.0.2.2`. Otra opción en Android es `adb reverse tcp:18787 tcp:18787` y mantener `127.0.0.1`. La ruta HTTP del túnel requiere la variante Android de depuración.

```sh
./scripts/mobile <id> --dart-define=SELF_HOSTED=true \
  --dart-define=BACKEND_URL=http://127.0.0.1:18787/aviso-campus
```

El modo autohospedado registra las cuentas desde la app. El operador del servidor promueve a la cuenta administradora después de registrarla. Para montar una instancia propia y repetir las pruebas, consulta la [guía de despliegue](deploy/self-hosted/README.md).

## Capturas con el servidor por SSH

Las dos pruebas registraron una cuenta, rechazaron la contraseña incorrecta, validaron la restauración de sesión desde el almacenamiento seguro y guardaron el nombre del perfil. La API rechazó los intentos de elevar el rol (HTTP 403) y de abrir un aviso ajeno (HTTP 404). Se enviaron avisos individuales, para dos personas y generales. El historial de Bruno mostró los dos que le correspondían y el detalle individual se abrió desde la cuenta destinataria.

| Caso | Android · AVD API 37 | iOS · iPhone 18 Pro Max simulado |
| --- | --- | --- |
| Credenciales incorrectas | <img src="evidence/hosted/android/01-credenciales.png" alt="Credenciales incorrectas en Android" width="300"> | <img src="evidence/hosted/ios/01-credenciales.png" alt="Credenciales incorrectas en iOS" width="300"> |
| Perfil actualizado | <img src="evidence/hosted/android/02-perfil.png" alt="Perfil actualizado en Android" width="300"> | <img src="evidence/hosted/ios/02-perfil.png" alt="Perfil actualizado en iOS" width="300"> |
| Resultado del envío general | <img src="evidence/hosted/android/03-envio.png" alt="Resultado del envío general en Android" width="300"> | <img src="evidence/hosted/ios/03-envio.png" alt="Resultado del envío general en iOS" width="300"> |
| Historial de Bruno | <img src="evidence/hosted/android/04-bruno.png" alt="Historial de Bruno en Android" width="300"> | <img src="evidence/hosted/ios/04-bruno.png" alt="Historial de Bruno en iOS" width="300"> |
| Detalle del aviso individual | <img src="evidence/hosted/android/05-detalle.png" alt="Detalle del aviso individual en Android" width="300"> | <img src="evidence/hosted/ios/05-detalle.png" alt="Detalle del aviso individual en iOS" width="300"> |

El backend real guardó los avisos en el historial. La entrega push por FCM/APNs sigue pendiente. El despliegue temporal se retiró al finalizar. [Registro de la verificación](evidence/hosted/verification.txt)

## Capturas de la app

La prueba de integración pasó en un AVD Android API 37 con una imagen Google Play y en un iPhone 18 Pro simulado con iOS 27.2 en Xcode 27.2. Ambas ejecuciones utilizaron Authentication y Firestore emulados. Los resultados marcados como **Demo** corresponden a la escritura en historial. [Resultado Android](evidence/android/test-result.txt) · [Resultado iOS](evidence/ios/test-result.txt)

| Caso | Android · Emulador API 37 | iOS · Simulador 27.2 |
| --- | --- | --- |
| Credenciales incorrectas | <img src="evidence/android/01-credenciales.png" alt="Credenciales incorrectas en Android" width="300"> | <img src="evidence/ios/01-credenciales.png" alt="Credenciales incorrectas en iOS" width="300"> |
| Perfil editado | <img src="evidence/android/02-perfil.png" alt="Perfil editado en Android" width="300"> | <img src="evidence/ios/02-perfil.png" alt="Perfil editado en iOS" width="300"> |
| Resultado del aviso general | <img src="evidence/android/03-envio.png" alt="Resultado del aviso general en Android" width="300"> | <img src="evidence/ios/03-envio.png" alt="Resultado del aviso general en iOS" width="300"> |
| Historial de Bruno | <img src="evidence/android/04-bruno.png" alt="Historial de Bruno en Android" width="300"> | <img src="evidence/ios/04-bruno.png" alt="Historial de Bruno en iOS" width="300"> |
| Historial sin conexión de Firestore | <img src="evidence/android/05-sin-red.png" alt="Historial sin conexión de Firestore en Android" width="300"> | <img src="evidence/ios/05-sin-red.png" alt="Historial sin conexión de Firestore en iOS" width="300"> |
| Detalle desde la caché | <img src="evidence/android/06-detalle.png" alt="Detalle desde la caché en Android" width="300"> | <img src="evidence/ios/06-detalle.png" alt="Detalle desde la caché en iOS" width="300"> |

### Comprobaciones manuales con el APK normal

En el AVD se inició sesión como Ana y se relanzó el proceso. Firebase restauró la cuenta y cargó su historial. Después se denegó el permiso nativo de notificaciones y se comprobó que los avisos seguían disponibles. Se verificó también el tema Azul ESCOM en modo oscuro. [Registro de comprobaciones](evidence/android/native-checks.txt)

| Sesión restaurada | Permiso denegado | Azul ESCOM oscuro |
| --- | --- | --- |
| <img src="evidence/android/07-restauracion.png" alt="Historial de Ana después de reabrir Android" width="250"> | <img src="evidence/android/08-permiso.png" alt="Perfil informa permiso de notificaciones denegado" width="250"> | <img src="evidence/android/09-azul-oscuro.png" alt="Historial en Azul ESCOM oscuro" width="250"> |

## Resultados de compilación y pruebas

### Clon limpio y compilaciones

Se clonó la rama publicada desde GitHub y se instalaron las dependencias con `npm ci`. La API local autenticó a Ana, Bruno y Administración. Se verificaron envíos con uno, dos y tres destinatarios y el rechazo HTTP 403 al leer el historial de otra cuenta. [Resultado de la prueba desde el clon](evidence/clone-smoke.txt)

La imagen Docker se construyó desde el mismo clon. El primer arranque del contenedor en el equipo de prueba superó el tiempo de espera de Firestore mientras se ejecutaban las compilaciones móviles. El arranque con Node y Java en el host sí completó las pruebas.

El APK se compiló para Android con API mínima 24. Xcode compiló para un simulador iOS arm64 con mínimo 15.0. [Android](evidence/android-build.txt) · [iOS](evidence/ios-build.txt)

### Backend, reglas y reproducción

Authentication y Firestore se ejecutaron en Firebase Emulator Suite con las reglas de la práctica. Los casos de transporte usaron un doble de FCM que registra solicitudes y simula respuestas de tokens.

```sh
npm --prefix backend ci
npm --prefix backend test

cd mobile
flutter pub get --enforce-lockfile
flutter analyze
flutter build apk --debug
flutter build ios --debug --simulator  # macOS con Xcode
```

Ejecuta las pruebas de backend con los puertos 8080 y 9099 libres.

Se ejecutaron seis pruebas. Incluyen autoasignación como administrador al crear o modificar un perfil, lectura de otro UID, lectura de la colección de perfiles, acceso al historial de otra cuenta, envío por usuario normal y solicitudes sin sesión. Firestore y la API concuerdan en las denegaciones. El conjunto también prueba deduplicación concurrente, resultado parcial, renovación, eliminación de un token inválido y cambio de vínculo a una segunda cuenta. [Salida de las pruebas](evidence/backend-tests.txt)

Para repetir la prueba móvil con el backend de demo activo, desde `mobile/` ejecuta el siguiente comando con el ID de cada dispositivo. Usa una sesión de demo recién iniciada para evitar avisos repetidos de corridas anteriores. En Android, si usas ADB para los puertos 8787, 8080 y 9099, agrega `--dart-define=EMULATOR_HOST=127.0.0.1`.

```sh
P7_SCREENSHOTS=/ruta/absoluta/a/capturas flutter drive \
  -d <id> --driver=test_driver/capture.dart --target=integration_test/campus_test.dart
```

### Salidas de las pruebas

<details>
<summary>Prueba desde un clon limpio</summary>

```text
PASS clean GitHub clone → isolated startup → Firebase demo sign-in for all three accounts
PASS one, several and all produce 1, 2 and 3 inbox registrations
PASS owner can read, other account gets HTTP 403, absent notice gets HTTP 404
PASS /health reports push=false for the emulated environment
```

</details>

<details>
<summary>Compilación Android</summary>

```text
$ flutter build apk --debug --no-pub --target-platform=android-arm64 --dart-define=EMULATOR_HOST=127.0.0.1
✓ Built build/app/outputs/flutter-apk/app-debug.apk
package: name='mx.ipn.escom.aviso_campus' versionCode='1' versionName='1.0.0' platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36' compileSdkVersionCodename='16'
sdkVersion:'24'
targetSdkVersion:'36'
native-code: 'arm64-v8a' 'armeabi-v7a' 'x86_64'
```

</details>

<details>
<summary>Compilación iOS</summary>

```text
$ xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug -sdk iphonesimulator -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- ARCHS=arm64 EXCLUDED_ARCHS=i386 FLUTTER_TARGET=lib/main.dart
** BUILD SUCCEEDED **
CFBundleIdentifier = mx.ipn.escom.avisoCampus
MinimumOSVersion = 15.0
CFBundleSupportedPlatforms = iPhoneSimulator
Architectures = arm64
```

</details>

<details>
<summary>Integración Android</summary>

```text
Flutter integration test · Android Emulator API 37 · Firebase Authentication and Firestore emulated
All tests passed.
```

</details>

<details>
<summary>Integración iOS</summary>

```text
Flutter integration test · iPhone 18 Pro simulated · iOS 27.2 · Firebase Authentication and Firestore emulated
All tests passed.
```

</details>

<details>
<summary>Comprobaciones manuales de Android</summary>

```text
Android Emulator API 37 · standalone debug build · Firebase emulators
PASS Firebase Auth session and inbox restored after force-stop and relaunch.
PASS Android denied the native notification permission and the inbox remained available.
PASS Azul ESCOM in dark mode.
```

</details>

<details>
<summary>Pruebas de backend y reglas</summary>

```text
$ npm --prefix backend test
✔ recipient resolution handles one, several, all and unknown accounts (29267.654875ms)
✔ API authenticates real emulator tokens, checks roles and minimizes directory fields (4049.734625ms)
✔ push double verifies private payload, idempotency, device renewal and account change (9692.96175ms)
✔ an authenticated user creates and edits only permitted profile fields (38752.913167ms)
✔ cross-account profile access and directory enumeration are denied (462.210708ms)
✔ history belongs to its recipient; clients cannot write history or devices (347.5785ms)
ℹ tests 6
ℹ suites 0
ℹ pass 6
ℹ fail 0
ℹ cancelled 0
ℹ skipped 0
ℹ todo 0
ℹ duration_ms 54647.340041
✔  Script exited successfully (code 0)
```

</details>

## Matriz de pruebas

| Caso | Emuladores de Firebase y API | Android | iOS |
| --- | --- | --- | --- |
| Registro, credenciales incorrectas y cierre | Sign-in con token real del emulador para las pruebas de API | Pasó en el AVD | Pasó en el simulador |
| Restaurar sesión al relanzar la app | Sesión persistente con Firebase Authentication | Pasó tras detener y relanzar el proceso | Pendiente relanzamiento manual |
| Consultar y editar perfil propio | Pasó | Pasó | Pasó |
| Autoasignar administrador y acceder a otro perfil | Ambos accesos rechazados | Pasó. Ambos intentos rechazados | Pasó. Ambos intentos rechazados |
| Enviar a uno, varios y todos | Pasó la selección con la API y el doble de entrega | Pasó. Alcance e historial verificados desde la app | Pasó. Alcance e historial verificados desde la app |
| Intentos concurrentes con la misma clave | Pasó. Mismo ID y un intento al dispositivo | API común probada | API común probada |
| Permiso denegado e historial conservado | La escritura al historial es independiente de los tokens | Pasó con el diálogo nativo y el historial visible | Pendiente interacción con el diálogo nativo |
| Caché sin red y reconexión | Firestore y API emulados | Pasó. Detalle en caché y consulta al servidor tras reconectar | Pasó. Detalle en caché y consulta al servidor tras reconectar |
| Renovación, token inválido y cambio de cuenta | Pasó con emuladores y doble de FCM | Pendiente con FCM | Pendiente con FCM/APNs |
| Push en primer plano, segundo plano y apertura con sesión inválida | Requiere transporte remoto | Pendiente con Firebase real | Pendiente con Firebase real y dispositivo firmado |


Las capturas muestran el historial del servidor autohospedado y el de la demo con Firebase Emulator Suite, cada uno identificado en su galería. Para comprobar envío remoto se necesita un proyecto Firebase y la API en HTTPS. En iOS se requieren además un equipo Apple Developer, una credencial APNs configurada en Firebase y un iPhone firmado. La entrega en segundo plano depende de permisos, conectividad y restricciones del sistema al detener la app. [Configuración y pasos para reproducir FCM/APNs](<README for IAS/cloud.md>)

## Arquitectura y control de acceso

- **App móvil.** Flutter 3.38.9 y Dart 3.10.8 comparten interfaz y lógica para Android API 24+ e iOS 15+. La app usa Firebase Core 4.4.0, Auth 6.1.4, Firestore 6.1.2 y Messaging 16.1.1. Los adaptadores de plataforma integran Google Play services o APNs. Los identificadores son `mx.ipn.escom.aviso_campus` en Android y `mx.ipn.escom.avisoCampus` en iOS.
- **Identidad e historial.** Firebase Auth valida el UID. Las reglas de Firestore limitan la lectura a los datos propios, la creación de perfil al rol `user` y la edición a `displayName`. El backend escribe el historial por destinatario. El SDK conserva los documentos sincronizados para consultarlos sin red y actualiza la vista al reconectar. La app cambia la consulta al cambiar de cuenta.
- **Envío.** La API de Node 22, Express 5.1.0 y Firebase Admin SDK 13.10.0 valida el token y el rol. `POST /v1/notifications` recibe título, cuerpo, audiencia y destinatarios con `Authorization: Bearer <ID token>` e `Idempotency-Key`. Devuelve un ID estable y un estado por destinatario. Con la misma clave y contenido conserva el aviso, incluso al reintentar. El push lleva un texto genérico y un ID. El detalle se valida con la sesión y el historial autorizado.
- **Dispositivos.** La API asocia tokens con una instalación y una cuenta. Actualiza la asociación al renovar el token o cambiar de cuenta y retira los tokens inválidos. La app solicita permiso desde Perfil y conserva el historial si se deniega.

[Arquitectura y dependencias](<README for IAS/README.md>) · [Reglas de Firestore](firestore.rules) · [Contrato HTTP](<README for IAS/api.md>) · [Configuración de ejemplo](mobile/firebase.release.example.json)

## Entrega, sprint y autoría

**Objetivo.** Entregar un flujo reproducible donde dos usuarios reciban avisos según su UID y una cuenta administradora pueda publicar desde Android o iOS. El inicio de la demo debe funcionar con el código y las dependencias declaradas en el repositorio.

| Historia seleccionada | Criterios de aceptación | Prioridad | Puntos | Iteración | Estado |
| --- | --- | --- | ---: | --- | --- |
| [#2 Perfil privado](https://github.com/LuisRan/p7/issues/2) | Dos cuentas separadas. Lectura y edición propias. Reglas deniegan lectura ajena y cambio de rol. | Alta | 3 | Práctica 7 | Implementada. Pruebas de reglas ejecutadas. |
| [#3 Aviso dirigido](https://github.com/LuisRan/p7/issues/3) | Administrador autenticado. Envío a uno, varios y todos. Un ID por operación y registro de resultados. | Alta | 5 | Práctica 7 | Implementada. API probada con emuladores y doble de FCM. |
| [#4 Demostración móvil](https://github.com/LuisRan/p7/issues/4) | Dos plataformas, tres cuentas, instrucciones de clonación, evidencias y comprobaciones sin secretos. | Alta | 5 | Práctica 7 | Consultar resultados en la matriz. |

Los puntos expresan esfuerzo relativo. En la revisión técnica del incremento se verificó que las reglas rechazan la autoasignación de administrador y la lectura de perfiles ajenos y que el servicio conserva un único ID al repetir un envío. La revisión con el docente y las pruebas remotas de FCM/APNs requieren el acceso externo documentado. La mejora para el siguiente sprint es preparar al inicio una cuenta Firebase y la firma de un iPhone de pruebas para validar push real antes de empezar con las capturas.

El backlog se publicó en Issues. El intento de crear GitHub Projects se bloqueó por permisos de la credencial disponible. La tabla conserva prioridad, estimación, iteración, estado y criterios de aceptación.

- **GitHub.** La app se publicó en `main` con los commits de `feature/cloud-notifications`. La integración original fue directa. Siguen pendientes el PR con revisión independiente, las comprobaciones alojadas de Actions y el tablero de Projects. GitHub rechazó publicar el workflow con la credencial actual. [Issue de entrega](https://github.com/LuisRan/p7/issues/1) · [Historial de commits](https://github.com/LuisRan/p7/commits/main/) · [Borrador del PR en inglés](<README for IAS/pull-request.md>) · [Plantilla de CI](.github/practice-checks.template.yml)
- **Autoría e IA.** La cuenta autora es `LuisRan`. Se usó OpenAI Codex para implementar código, automatizar pruebas y preparar documentación. Se verificó el resultado con las pruebas, compilaciones y capturas de este README. Durante la verificación se corrigieron la resolución de Base64 en Gradle, los mínimos de iOS en CocoaPods, el arranque con UIScene y el acceso a los emuladores mediante ADB. Se desarrolló una app nueva para esta práctica. [Registro de autoría y correcciones](<README for IAS/delivery.md>)
- **Entrega académica.** La liga de GitHub se entrega en Classroom. Las aportaciones y revisiones de Salones y POW se registran en sus repositorios cuando el docente asigna los issues. Esta práctica no aporta evidencia de esas contribuciones ni del mínimo acumulado del parcial.

## Confirmaciones desde Wear OS (Práctica 9)

En el modo autohospedado, la app complementaria de [Práctica 9](https://github.com/LuisRan/p9)
puede enviar al reloj un aviso de la cuenta activa. Al sincronizar la confirmación, el teléfono hace
`PUT /v1/inbox/:id/wear-ack` con un token de P7 y `{"version":1,"eventId":"<uuid-v4>"}`.
La API comprueba la sesión y que el aviso se haya entregado a esa cuenta. Guarda la primera
confirmación con hora del servidor. Los reintentos conservan ese resultado. El detalle de Aviso
Campus muestra la confirmación como parte del historial. Esta integración usa la API autohospedada.

Prueba específica del contrato con Node 22 o posterior y las dependencias instaladas:

```sh
node --test backend/test/hosted-wear.test.js
```
