# Entrega, sprint y autoría

## Sprint de la Práctica 7

**Objetivo.** Entregar un flujo reproducible donde dos usuarios reciban avisos según su UID y una cuenta administradora pueda publicar desde Android o iOS. El inicio de la demo debe funcionar con el código y las dependencias declaradas en el repositorio.

| Historia seleccionada | Criterios de aceptación | Prioridad | Puntos | Iteración | Estado |
| --- | --- | --- | ---: | --- | --- |
| [#2 Perfil privado](https://github.com/LuisRan/p7/issues/2) | Dos cuentas separadas. Lectura y edición propias. Reglas deniegan lectura ajena y cambio de rol. | Alta | 3 | Práctica 7 | Implementada. Pruebas de reglas ejecutadas. |
| [#3 Aviso dirigido](https://github.com/LuisRan/p7/issues/3) | Administrador autenticado. Envío a uno, varios y todos. Un ID por operación y registro de resultados. | Alta | 5 | Práctica 7 | Implementada. API probada con emuladores y doble de FCM. |
| [#4 Demostración móvil](https://github.com/LuisRan/p7/issues/4) | Dos plataformas, tres cuentas, instrucciones de clonación, evidencias y comprobaciones sin secretos. | Alta | 5 | Práctica 7 | Consultar resultados en la matriz. |

Los puntos expresan esfuerzo relativo. En la revisión técnica del incremento se verificó que las reglas rechazan la autoasignación de administrador y la lectura de perfiles ajenos y que el servicio conserva un único ID al repetir un envío. La revisión con el docente y las pruebas remotas de FCM/APNs requieren el acceso externo documentado. La mejora para el siguiente sprint es preparar al inicio una cuenta Firebase y la firma de un iPhone de pruebas para validar push real antes de empezar con las capturas.

El backlog se publicó en Issues. El intento de crear GitHub Projects se bloqueó por permisos de la credencial disponible. La tabla conserva prioridad, estimación, iteración, estado y criterios de aceptación.

## Repositorio y revisión

- El repositorio público publica la entrega en `main` para que la portada muestre el README con las capturas y la clonación predeterminada incluya la app. El trabajo se realizó en `feature/cloud-notifications`. [Repositorio de entrega](https://github.com/LuisRan/p7)
- La credencial permitió publicar la rama y crear Issues. GitHub rechazó la escritura de Pull Requests y de archivos en `.github/workflows/`. La publicación en `main` se realizó mediante un avance directo y conserva los commits de la rama de implementación. Se incluyen [el borrador del PR en inglés](pull-request.md) y [la plantilla de CI](../.github/practice-checks.template.yml). Una cuenta autorizada puede activar el flujo publicando la plantilla como `.github/workflows/checks.yml`.
- La revisión independiente, el estado de CI hospedada y la entrega en Classroom quedan pendientes de las cuentas correspondientes. La cuenta autora se identifica como `LuisRan`. [Issue de la entrega](https://github.com/LuisRan/p7/issues/1) · [Historial de commits](https://github.com/LuisRan/p7/commits/feature/cloud-notifications/)
- Salones y POW son proyectos semestrales coordinados por el docente. Los repositorios e issues individuales asignados deben registrarse con sus enlaces y revisiones cuando estén identificados. La práctica no aporta evidencia de esas contribuciones ni del mínimo acumulado de PR y revisiones.

## Uso de IA

Se usó OpenAI Codex para implementar la aplicación y el backend, redactar la documentación, automatizar pruebas y preparar la entrega. Se ejecutaron las pruebas de reglas y API en emuladores, análisis estático y compilaciones móviles. La [matriz de evidencias](../evidence/README.md) registra los entornos y los resultados observados.

Durante la verificación se corrigió un conflicto de Kotlin DSL con el nombre `java` al resolver Base64 en Gradle. Xcode 27 requirió alinear los targets de CocoaPods con iOS 15 y declarar tanto iPhone como iPhone Simulator en el proyecto. La prueba con un simulador Apple Silicon verificó la arquitectura arm64 del ejecutable. Se migró la app a UIScene para arrancar con el SDK de iOS 27 y se usó la firma local del simulador para probar la persistencia segura de Firebase Auth. [Migración UIScene de Flutter](https://docs.flutter.dev/release/breaking-changes/uiscenedelegate) En Android, el gateway del AVD falló al conectar con Authentication y se añadió el reenvío ADB a la ruta de inicio de la demo. Durante el arranque en Docker se detectó una espera agotada de Firestore y se agregó un reintento acotado para sembrar perfiles de demo. El repositorio registra la configuración de dependencias y la herramienta de pruebas de integración para que la autoría y la defensa puedan apoyarse en resultados reproducibles. Se desarrolló un proyecto nuevo en Flutter para la práctica. No se incorporó código de Práctica 2 o 5.
