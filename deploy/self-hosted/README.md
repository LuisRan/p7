# Aviso Campus en un servidor propio

El frontend escucha en el loopback del host. La API está conectada únicamente a la red privada de Docker y guarda su base SQLite en `deploy/self-hosted/data`. El modo usa la autenticación del servidor y entrega avisos al historial. La integración Firebase de la práctica se ejecuta mediante el modo separado descrito en su guía.

## Montar el servicio

Desde la raíz del repositorio en un servidor Linux con Docker Compose y un usuario de despliegue con UID 1000:

```sh
install -d -m 700 deploy/self-hosted/data
docker compose -p aviso-campus -f deploy/self-hosted/compose.yaml up --build -d --wait
curl --fail http://127.0.0.1:18787/aviso-campus/health
```

El proceso de Node usa UID 1000 dentro del contenedor y requiere escritura en ese directorio. Ajusta su propietario en instalaciones con otro UID. Puedes cambiar el puerto de loopback con `AVISO_PORT`. Conserva el directorio de datos al actualizar y usa el mecanismo de copia de SQLite para respaldar la base activa. Los datos se guardan en el servidor y se excluyen de Git.

## Usar la app

1. Abre el túnel SSH según el [README principal](../../README.md#backend-autohospedado-por-ssh). Conserva la terminal del túnel durante la prueba.
2. Registra dos cuentas de estudiante y una cuenta para administración. Usa correos de prueba. El servidor crea todas las cuentas con el rol de estudiante.
3. Desde el servidor, promueve la cuenta que administrará los avisos:

```sh
docker compose -p aviso-campus -f deploy/self-hosted/compose.yaml \
  exec -T backend node hosted.js role admin@example.test admin
```

4. Entra como administración y envía avisos a uno, varios y todos. Cada destinatario puede ver los suyos en Historial. Con la cuenta de estudiante, abre una vez el historial antes de desconectar la red. La app conserva la última copia sincronizada para esa cuenta y consulta el servidor de nuevo al recuperar acceso.
5. Para devolver la cuenta de administración al rol de estudiante, ejecuta el comando de roles con `user` al final.

## Prueba aislada del backend

Ejecuta lo siguiente en el servidor después de construir la imagen. La prueba crea una base temporal, verifica autenticación, permisos, destinatarios y persistencia tras reiniciar y elimina sus datos al acabar.

```sh
docker run --rm -i --network none --read-only \
  --tmpfs /tmp:rw,noexec,nosuid,size=8m,mode=1777 \
  aviso-campus-backend node --input-type=module < deploy/self-hosted/smoke.mjs
```

## Prueba móvil y capturas

Para ejecutar la prueba de integración, registra `bruno@example.test` con nombre visible `Bruno` y `admin@example.test` con nombre visible `Administración`. Asigna a la segunda el rol administrador con el comando anterior. Usa la misma contraseña de prueba para ambas y guárdala en la variable de entorno `P7_HOSTED_TEST_PASSWORD` en tu terminal. La prueba registra una tercera cuenta para cada ejecución.

Con el túnel abierto, inicia el dispositivo y ejecuta lo siguiente desde `mobile/`. Para Android, usa `adb reverse tcp:18787 tcp:18787` o reemplaza `127.0.0.1` por `10.0.2.2` en un AVD estándar.

```sh
P7_SCREENSHOTS=/ruta/absoluta/a/capturas flutter drive --debug -d <id> \
  --driver=test_driver/capture.dart --target=integration_test/hosted_test.dart \
  --dart-define=SELF_HOSTED=true \
  --dart-define=BACKEND_URL=http://127.0.0.1:18787/aviso-campus \
  --dart-define=P7_HOSTED_TEST_PASSWORD="$P7_HOSTED_TEST_PASSWORD"
```
