# Evidencias y matriz de resultados

Los emuladores de Firebase ejecutan Authentication y Firestore y aplican las reglas reales. Las pruebas de transporte usan un doble de FCM que registra las solicitudes recibidas y simula la aceptación o el rechazo de tokens. Las capturas de la demo corresponden al historial y la interfaz, con la modalidad identificada en cada imagen.

## Arranque desde un clon

Se clonó la rama publicada desde GitHub y se instalaron las dependencias con `npm ci`. La API local autenticó a Ana, Bruno y Administración. Se verificaron envíos con uno, dos y tres destinatarios y el rechazo HTTP 403 al leer el historial de otra cuenta. [Resultado de la prueba desde el clon](clone-smoke.txt)

La imagen Docker se construyó desde el mismo clon. El primer arranque del contenedor en el equipo de prueba superó el tiempo de espera de Firestore mientras se ejecutaban las compilaciones móviles. El arranque con Node y Java en el host sí completó las pruebas.

## Compilaciones y captura móvil

El APK se compiló para Android con API mínima 24. Xcode compiló para un simulador iOS arm64 con mínimo 15.0. [Android](android-build.txt) · [iOS](ios-build.txt)

La prueba de integración pasó en un AVD Android API 37 con una imagen Google Play y en un iPhone 18 Pro simulado con iOS 27.2 en Xcode 27.2. Ambas ejecuciones utilizaron Authentication y Firestore emulados. Los resultados marcados como **Demo** corresponden a la escritura en historial. [Resultado Android](android/test-result.txt) · [Resultado iOS](ios/test-result.txt)

| Caso | Android · Emulador API 37 | iOS · Simulador 27.2 |
| --- | --- | --- |
| Credenciales incorrectas | <img src="android/01-credenciales.png" alt="Credenciales incorrectas en Android" width="300"> | <img src="ios/01-credenciales.png" alt="Credenciales incorrectas en iOS" width="300"> |
| Perfil editado | <img src="android/02-perfil.png" alt="Perfil editado en Android" width="300"> | <img src="ios/02-perfil.png" alt="Perfil editado en iOS" width="300"> |
| Resultado del aviso general | <img src="android/03-envio.png" alt="Resultado del aviso general en Android" width="300"> | <img src="ios/03-envio.png" alt="Resultado del aviso general en iOS" width="300"> |
| Historial de Bruno | <img src="android/04-bruno.png" alt="Historial de Bruno en Android" width="300"> | <img src="ios/04-bruno.png" alt="Historial de Bruno en iOS" width="300"> |
| Historial sin conexión de Firestore | <img src="android/05-sin-red.png" alt="Historial sin conexión de Firestore en Android" width="300"> | <img src="ios/05-sin-red.png" alt="Historial sin conexión de Firestore en iOS" width="300"> |
| Detalle desde la caché | <img src="android/06-detalle.png" alt="Detalle desde la caché en Android" width="300"> | <img src="ios/06-detalle.png" alt="Detalle desde la caché en iOS" width="300"> |

### Comprobaciones manuales con el APK normal

En el AVD se inició sesión como Ana y se relanzó el proceso. Firebase restauró la cuenta y cargó su historial. Después se denegó el permiso nativo de notificaciones y se comprobó que los avisos seguían disponibles. Se verificó también el tema Azul ESCOM en modo oscuro. [Registro de comprobaciones](android/native-checks.txt)

| Sesión restaurada | Permiso denegado | Azul ESCOM oscuro |
| --- | --- | --- |
| <img src="android/07-restauracion.png" alt="Historial de Ana después de reabrir Android" width="250"> | <img src="android/08-permiso.png" alt="Perfil informa permiso de notificaciones denegado" width="250"> | <img src="android/09-azul-oscuro.png" alt="Historial en Azul ESCOM oscuro" width="250"> |

## Pruebas automatizadas

```sh
npm --prefix backend ci
npm --prefix backend test
```

Se ejecutaron seis pruebas. Incluyen autoasignación como administrador al crear o modificar un perfil, lectura de otro UID, lectura de la colección de perfiles, acceso al historial de otra cuenta, envío por usuario normal y solicitudes sin sesión. Firestore y la API concuerdan en las denegaciones. El conjunto también prueba deduplicación concurrente, resultado parcial, renovación, eliminación de un token inválido y cambio de vínculo a una segunda cuenta. [Salida de las pruebas](backend-tests.txt)

Para repetir la prueba móvil con el backend de demo activo, desde `mobile/` ejecuta el siguiente comando con el ID de cada dispositivo. Usa una sesión de demo recién iniciada para evitar avisos repetidos de corridas anteriores. En Android, si usas ADB para los puertos 8787, 8080 y 9099, agrega `--dart-define=EMULATOR_HOST=127.0.0.1`.

```sh
P7_SCREENSHOTS=/ruta/absoluta/a/capturas flutter drive \
  -d <id> --driver=test_driver/capture.dart --target=integration_test/campus_test.dart
```

## Matriz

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

El despliegue remoto requiere un proyecto Firebase accesible. Para iOS también se requiere Apple Developer Team, credencial APNs e iPhone firmado. En el entorno de entrega no hubo una sesión Firebase autorizada ni un iPhone conectado. [Guía de reproducción remota](<../README for IAS/cloud.md>)
