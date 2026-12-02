# Contrato de la API

Base HTTPS en nube y `http://127.0.0.1:8787` sobre el host de la demo. `GET /health` responde `{"status":"ok","push":false}` en emulación. Todas las rutas `/v1/` requieren `Authorization: Bearer <Firebase ID token>` y responden con `Cache-Control: no-store`.

| Ruta | Cuerpo o entrada | Respuesta |
| --- | --- | --- |
| `GET /v1/recipients` | Rol administrador | `200` con `recipients`, lista de `{uid, displayName}`. |
| `POST /v1/notifications` | Rol administrador e `Idempotency-Key` de 32 caracteres hexadecimales minúsculos | `200` con ID de 64 caracteres y mapa de estados por UID. |
| `PUT /v1/devices/{installation}` | ID aleatorio de instalación de 32 hex, `{token, platform}` con `android` o `ios`; requiere perfil | `204` tras actualizar el vínculo para la cuenta autenticada. |
| `DELETE /v1/devices/{installation}` | ID de instalación | `204`, operación repetible que elimina únicamente el vínculo de la cuenta autenticada. |

## Enviar un aviso

```http
POST /v1/notifications HTTP/1.1
Authorization: Bearer <ID_TOKEN>
Content-Type: application/json
Idempotency-Key: 0123456789abcdef0123456789abcdef

{"title":"Horario de laboratorio","body":"Consulta el calendario de esta semana.","audience":"selected","recipients":["demo-ana","demo-bruno"]}
```

`selected` acepta de uno a 100 UIDs válidos de perfiles elegibles. Se eliminan duplicados de la lista. Con `all`, manda `"recipients":[]`. El backend enumera los perfiles con rol `user` o `admin` en el proyecto dedicado a la práctica, con un límite de 100 por envío. El título debe tener de 1 a 80 caracteres y el cuerpo de 1 a 500 después de quitar espacios alrededor.

Resultado de ejemplo:

```json
{
  "id": "b5abf26cf2b11d8e2ba115b3e41457fedc5ff1838a224b7aabc91de8cd773214",
  "results": { "demo-ana": "demo_history_only", "demo-bruno": "demo_history_only" }
}
```

| Estado | Significado |
| --- | --- |
| `demo_history_only` | El aviso se guardó y aparece en el historial emulado. |
| `processing` | Una solicitud concurrente reclamó el envío. Consulta con el mismo cuerpo y clave. |
| `outcome_unknown` | El envío se reclamó pero no se pudo confirmar el resultado. Se conserva el historial. |
| `no_device` | La cuenta no tiene un token vigente vinculable para este intento. |
| `fcm_accepted` | FCM aceptó todos los intentos para la cuenta. |
| `partial` | FCM aceptó algunos dispositivos y reportó error en otros. |
| `fcm_error` | FCM reportó error para cada dispositivo; los códigos se guardan en el resultado interno. |

Códigos HTTP de error con `{"error":"..."}`. `400` para parámetros o destinatarios inválidos, `401` para sesión ausente, inválida o revocada, `403` para falta de rol o perfil, `409` para una clave repetida con un contenido distinto, `413` para un cuerpo demasiado grande y `500` para errores internos. Ante un corte de conexión o un estado en proceso, enviar nuevamente el mismo cuerpo y la misma clave conserva la identidad del aviso.
