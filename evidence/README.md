# Evidencias y matriz de resultados

Los emuladores de Firebase ejecutan Authentication y Firestore y aplican las reglas reales. Las pruebas de transporte usan un doble de FCM que registra las solicitudes recibidas y simula la aceptación o el rechazo de tokens. Las capturas de la demo corresponden al historial y la interfaz, con la modalidad identificada en cada imagen.

## Arranque desde un clon

Se clonó la rama publicada desde GitHub y se instalaron las dependencias con `npm ci`. La API local autenticó a Ana, Bruno y Administración. Se verificaron envíos con uno, dos y tres destinatarios y el rechazo HTTP 403 al leer el historial de otra cuenta. [Resultado de la prueba desde el clon](clone-smoke.txt)

La imagen Docker se construyó desde el mismo clon. El primer arranque del contenedor en el equipo de prueba superó el tiempo de espera de Firestore mientras se ejecutaban las compilaciones móviles. El arranque con Node y Java en el host sí completó las pruebas.

## Compilaciones y captura móvil

El APK se compiló para Android con API mínima 24. Xcode compiló para un simulador iOS arm64 con mínimo 15.0. [Android](android-build.txt) · [iOS](ios-build.txt)

El perfil individual se registró y editó en un AVD Android API 37 usando Firebase emulado. La interfaz confirmó el nombre guardado y mostró el rol Estudiante.

<img src="android/perfil-editado.png" alt="Perfil de estudiante editado en un Android emulado" width="330">

## Pruebas automatizadas

```sh
npm --prefix backend ci
npm --prefix backend test
```

Se ejecutaron seis pruebas. Incluyen autoasignación como administrador al crear o modificar un perfil, lectura de otro UID, lectura de la colección de perfiles, acceso al historial de otra cuenta, envío por usuario normal y solicitudes sin sesión. Firestore y la API concuerdan en las denegaciones. El conjunto también prueba deduplicación concurrente, resultado parcial, renovación, eliminación de un token inválido y cambio de vínculo a una segunda cuenta. [Salida de las pruebas](backend-tests.txt)

Para repetir la prueba móvil con el backend de demo activo, desde `mobile/` ejecuta el siguiente comando con el ID de cada dispositivo. Usa una sesión de demo recién iniciada para evitar avisos repetidos de corridas anteriores.

```sh
P7_SCREENSHOTS=/ruta/absoluta/a/capturas flutter drive \
  -d <id> --driver=test_driver/capture.dart --target=integration_test/campus_test.dart
```

## Matriz

| Caso | Emuladores de Firebase y API | Android | iOS |
| --- | --- | --- | --- |
| Registro, credenciales incorrectas, restauración y cierre | Sign-in con token real del emulador para las pruebas de API | En verificación | En verificación |
| Consultar y editar perfil propio | Pasó | En verificación | En verificación |
| Autoasignar administrador y acceder a otro perfil | Ambos accesos rechazados | En verificación | En verificación |
| Enviar a uno, varios y todos | Pasó la selección con la API y el doble de entrega | En verificación | En verificación |
| Intentos concurrentes con la misma clave | Pasó. Mismo ID y un intento al dispositivo | API común probada | API común probada |
| Permiso denegado e historial conservado | La escritura al historial es independiente de los tokens | En verificación | En verificación |
| Caché sin red y reconexión | Firestore y API emulados | En verificación | En verificación |
| Renovación, token inválido y cambio de cuenta | Pasó con emuladores y doble de FCM | Pendiente con FCM | Pendiente con FCM/APNs |
| Push en primer plano, segundo plano y apertura con sesión inválida | Requiere transporte remoto | Pendiente con Firebase real | Pendiente con Firebase real y dispositivo firmado |

El despliegue remoto requiere un proyecto Firebase accesible. Para iOS también se requiere Apple Developer Team, credencial APNs e iPhone firmado. En el entorno de entrega no hubo una sesión Firebase autorizada ni un iPhone conectado. [Guía de reproducción remota](<../README for IAS/cloud.md>)
