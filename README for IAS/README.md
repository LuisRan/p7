# Arquitectura y estado

## Componentes

```mermaid
flowchart LR
  M[Flutter Android e iOS] <-->|Registro y sesión| A[Firebase Authentication]
  M <-->|Perfil propio e historial| F[(Cloud Firestore)]
  M -->|ID token y HTTPS| B[API Node.js y Firebase Admin SDK]
  B -->|Verifica token y revocación| A
  B -->|Verifica rol y escribe historial y resultados| F
  B -->|ID del aviso y texto genérico| C[FCM]
  C -->|Google Play services| M
  C -->|APNs en iOS| M
```

| Ubicación | Responsabilidad |
| --- | --- |
| `mobile/lib` | UI compartida en Dart, autenticación, perfil, historial, composición, navegación y sincronización del dispositivo. |
| `mobile/android` | Entrada Android, API mínima 24, permisos y configuración nativa de Google Services para modo nube. |
| `mobile/ios` | Entrada Swift, iOS mínimo 15, entitlement de APNs, modo de segundo plano y configuración nativa para Firebase. |
| `backend` | API Express, verificación de ID tokens, directorio mínimo, selección autorizada, intentos idempotentes y adaptador FCM. |
| `firestore.rules` | Aislamiento por UID. Cada usuario puede leer su perfil, crear su perfil con rol `user` y modificar solo `displayName`. El historial se lee por UID y se escribe exclusivamente mediante Admin SDK. |
| `backend/test` | Emuladores de Firebase y Firebase Rules Unit Testing, tokens reales del emulador, pruebas de selección y un doble de FCM. |

Flutter **3.38.9**, Dart **3.10.8**, Firebase Core **4.4.0**, Authentication **6.1.4**, Firestore **6.1.2**, Messaging **16.1.1**, HTTP **1.6.0**, Shared Preferences **2.5.4** y Crypto **3.0.7**. Backend con Node **22** como base reproducible, Express **5.1.0**, Admin SDK **13.10.0** y Firebase CLI **14.27.0**. Las resoluciones exactas están en los archivos de bloqueo de dependencias. Android usa Gradle **8.14**, AGP **8.11.1**, Kotlin **2.2.20** y JDK **21**. iOS se construye con Xcode y CocoaPods.

## Datos y autorización

- `profiles/{uid}` guarda `displayName` y `role`. El correo se toma de la sesión autenticada. El directorio de la API devuelve solo UID y nombre visible.
- `profiles/{uid}/inbox/{id}` contiene título, cuerpo y fecha de servidor. La consulta móvil muestra hasta 100 avisos recientes. El SDK de Firestore conserva su caché local persistente de documentos sincronizados. La app cambia la ruta observada y descarta su vista al cambiar el UID. El detalle abierto mediante push requiere validación en red.
- `dispatches/{id}` contiene autor, huella, fecha y lista de destinatarios. `dispatches/{id}/results/{uid}` guarda el estado de envío y los resultados por dispositivo. Ambos son exclusivos del servidor.
- `devices/{installation}` guarda los tokens de una instalación autenticada. `tokenOwners/{hash}` mantiene una sola vinculación por token. Las transacciones actualizan el vínculo al rotar el token o cambiar de cuenta, y un token definitivamente inválido se elimina si sigue perteneciendo a esa instalación.
- La API valida el ID token con Firebase Authentication y consulta el rol de Firestore en la transacción de envío. Un operador con Admin SDK asigna roles. Las reglas bloquean la autoasignación aunque un cliente llame a Firestore directamente.

## Decisiones de entrega

La primera solicitud con una clave guarda el historial de todas las cuentas seleccionadas y sus trabajos en una sola transacción. El ID se deriva del UID del administrador y la clave de idempotencia. Cada trabajo se reclama mediante transacción antes de llamar a FCM. Si se pierde la respuesta de la API, reutilizar la clave permite consultar el mismo envío sin repetir el intento. Si el proceso cae tras reclamarlo, el estado pasa a indeterminado en las respuestas después de dos minutos. El historial ya existe y es consultable. Así se evita el reenvío automático de un trabajo que FCM quizá aceptó.

Una entrega aceptada por FCM se registra como aceptación del proveedor. La pantalla no presenta confirmaciones de lectura. La vista de detalle no depende de la carga visible del push. La API envía un texto genérico e ID opaco; Firebase y Firestore vuelven a comprobar la cuenta y el historial. Un aviso genérico que ya estaba en tránsito al desvincular un dispositivo puede seguir apareciendo. Abrirlo desde otra cuenta exige que esa cuenta sea destinataria del aviso.

En modo nube, cerrar sesión desvincula el dispositivo en el servidor antes de salir cuando existe un registro local. Si se pierde conexión, la app mantiene la sesión y permite reintentar. El permiso se solicita desde Perfil, y se comprueba al volver a primer plano. Revocarlo deshabilita el registro con FCM y retira la vinculación al recuperar conexión.

[Contrato HTTP](api.md) · [Configuración y reproducción FCM/APNs](cloud.md) · [Estado, backlog y autoría](delivery.md) · [Matriz y capturas](../evidence/README.md)
