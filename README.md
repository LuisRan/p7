# Aviso Campus

Práctica 7 de Desarrollo de Aplicaciones Móviles Nativas · ESCOM / IPN · grupo 7CV4. Aviso Campus permite recibir comunicados académicos y enviar avisos a cuentas de la práctica desde un panel de administración.

[English](README.en.md) · [Enunciado](<Práctica 07 - Desarrollo de una aplicación que consuma servicios de la nube - 2027-1.md>) · [Evidencias y matriz](evidence/README.md) · [Arquitectura y decisiones](<README for IAS/README.md>)

## Ejecutar desde un clon

Instala Flutter **3.38.9** con su SDK de Android, o Xcode con CocoaPods para iOS. Para Android usa JDK 21. Si Flutter selecciona otro JDK, configura `flutter config --jdk-dir="$JAVA_HOME"`. Acepta las licencias con `flutter doctor --android-licenses` y abre un AVD. Para iOS usa macOS, instala un runtime de simulador desde Xcode y arranca un iPhone simulado. `flutter doctor -v` valida las herramientas y `flutter devices` indica el ID de cada equipo.

Con Flutter en el PATH, Node 22 y Java 21, clona la rama publicada y ejecuta la demo:

```sh
git clone -b feature/cloud-notifications https://github.com/LuisRan/p7.git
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

## Capturas de la app

La prueba de integración capturó estas pantallas con Firebase emulado. El panel muestra los avisos guardados en el historial de cada destinatario.

| Flujo | Android · Emulador API 37 | iOS · Simulador 27.2 |
| --- | --- | --- |
| Resultado del envío | <img src="evidence/android/03-envio.png" alt="Resultado del envío en Android" width="280"> | <img src="evidence/ios/03-envio.png" alt="Resultado del envío en iOS" width="280"> |
| Historial sin conexión | <img src="evidence/android/05-sin-red.png" alt="Historial de avisos desde la caché en Android" width="280"> | <img src="evidence/ios/05-sin-red.png" alt="Historial de avisos desde la caché en iOS" width="280"> |

[Galería completa y matriz de pruebas](evidence/README.md).

## Comprobaciones

```sh
npm --prefix backend ci
npm --prefix backend test

cd mobile
flutter pub get --enforce-lockfile
flutter analyze
flutter build apk --debug
flutter build ios --debug --simulator  # macOS con Xcode
```

Ejecuta las pruebas de backend con los puertos 8080 y 9099 libres. La [plantilla de CI](.github/practice-checks.template.yml) está preparada para ejecutar las reglas y la API sobre Firebase Emulator Suite y compila ambas plataformas. La [matriz de pruebas](evidence/README.md) registra los resultados y sus entornos.

La aplicación se desarrolló para esta práctica. La contribución, el flujo del PR, el sprint y el uso de IA se registran en [entrega y autoría](<README for IAS/delivery.md>).
