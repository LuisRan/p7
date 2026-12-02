**Instituto Politécnico Nacional** 

**Escuela Superior de Cómputo** 

| Programa académico / Plan de estudios |
| :---: |
| Ingeniería en Sistemas Computacionales / 2020 |

| Unidad de aprendizaje |
| :---: |
| Desarrollo de aplicaciones móviles nativas |

**Práctica 7: Desarrollo de una aplicación que consuma servicios de la nube** Semestre 2027-1 · Grupo 7CV4 · Fecha de entrega: 03 de diciembre de 2026\.   
Objetivo: ampliar una aplicación con autenticación, perfiles, autorización de usuarios y  administradores, datos en la nube y notificaciones push. Se permite continuar la Práctica 2 y/o 5,  conservando sus funciones y separando lo reutilizado de lo nuevo. 

**Tecnología y experiencia móvil** 

• Elegir KMP con Kotlin y UI compartida o nativa, o Flutter con Dart. Separar lógica común de  adaptadores por plataforma y documentar bibliotecas y versiones. Android Views/XML se  conserva como referencia del programa; Compose está permitido. 

• Objetivos móviles del curso: Android API 24+ e iOS 15+, sujetos a los mínimos de las  dependencias elegidas. Demostrar las funciones equivalentes en ambos sistemas y registrar las  diferencias reales de hardware. La compilación y ejecución de iOS requieren macOS y Xcode; no  se exige comprar una Mac, pero sí planificar acceso local, compartido o remoto y documentar lo  que se pudo verificar. 

• Aplicar Tema Guinda IPN y Tema Azul ESCOM, adaptación claro/oscuro y controles accesibles.  Solicitar permisos al necesitar una función y resolver cancelación, rechazo, revocación y recurso  no disponible sin cierres inesperados. 

**Ejercicio 1 Autenticación y autorización** 

• Usar Firebase Authentication para registro, inicio y cierre de sesión, restauración y errores de  credenciales. Puede conservarse Google Sign-In de la Práctica 5\. Identificar el usuario mediante  su UID validado y mantener separados sus datos. 

• Guardar perfil y rol con Firestore o Realtime Database. El usuario normal sólo lee y modifica los  campos de su perfil que estén autorizados. El administrador ve únicamente la información  necesaria para sus funciones. 

• Asignar el rol administrador desde un entorno confiable mediante Admin SDK, custom claims o  autorización equivalente en el servidor. No usar contraseña maestra dentro de la app ni permitir  que el cliente se cambie el rol. 

• Aplicar reglas de acceso y validación en el servidor y la base. Demostrar un intento real de  autoasignación de privilegios y acceso a otro perfil, ambos rechazados. Ocultar botones no  constituye autorización.  
**Ejercicio 2 Envío y recepción de notificaciones** 

• Configurar FCM en Android y la integración FCM/APNs correspondiente en iOS. Registrar  dependencias, identificadores y permisos. El componente móvil puede usar adaptadores nativos  en KMP o plugins compatibles en Flutter. 

• Crear un panel para que el administrador seleccione un destinatario, varios o todos los usuarios  autorizados del entorno de práctica, y redacte título y cuerpo. El envío pasa por un backend  confiable que verifica identidad y rol. 

• Puede usarse el backend dockerizado existente con Admin SDK o una función administrada.  Revisar cuotas y facturación antes de elegir servicios; no es obligatorio contratar un plan de pago.  Las credenciales del servidor y APNs nunca se incrustan en el cliente ni en el repositorio. 

• Guardar una notificación con ID estable en un historial autorizado antes o junto con el  procesamiento del envío. Registrar resultados por destinatario y no confundir aceptación por FCM  con lectura del usuario. Evitar duplicar mensajes al reintentar. 

• Tratar primer plano, segundo plano y apertura desde la notificación. Validar el ID del recurso y la  sesión antes de navegar. Si se rechaza el permiso, conservar el acceso al historial dentro de la  app. 

• Gestionar renovación de tokens, dispositivos por cuenta, cierre de sesión y errores de tokens  inválidos. Verificar que una cuenta nueva en el mismo teléfono no reciba contenido privado de la  anterior. Evitar datos sensibles en la carga visible. 

Los mensajes push requieren infraestructura remota y conectividad. Un aviso local no demuestra  FCM. Documentar diferencias del sistema, la entrega diferida y restricciones de una app detenida;  no prometer recepción inmediata en cualquier estado.  
**Pruebas y evidencias específicas** 

• Demostrar dos cuentas normales y una administradora. Probar registro, ingreso incorrecto,  restauración, cierre, consulta/edición de perfil y denegación de operaciones no autorizadas. 

• Enviar a uno, a varios y al conjunto autorizado. Probar permiso denegado, app en primer/segundo  plano, apertura con sesión inválida, reconexión, duplicado, renovación de token y cambio de  cuenta. Guardar evidencia de Android e iOS; distinguir dispositivo real de simulador y soporte del  entorno. 

• Ejecutar pruebas de reglas/autorización con emuladores Firebase o un entorno aislado y de la  lógica de destinatarios con dobles de prueba. CI debe ejecutar comprobaciones reales sin requerir  credenciales privadas para cada PR. 

Entregar arquitectura móvil/servidor, reglas de acceso, contrato del endpoint de envío, configuración  de ejemplo sin secretos, matriz de resultados y guía de reproducción de mensajes. Conservar  historial local consultable cuando no haya red y explicar la sincronización. 

**Requisitos de Entrega** 

• Entregar el código y la documentación en un repositorio público de GitHub. Classroom recibe la  liga. El README.md y los archivos Markdown sustituyen el informe Word/PDF del estudiante;  incrustar allí las capturas completas y legibles, con un recuadro sobre lo relevante cuando haga  falta. 

• Trabajar en ramas por propósito. Cada entrega entra por un PR con título y descripción en inglés:  problema, cambio, forma de prueba y evidencia visual. Vincular el issue, atender la revisión de  otra persona y conservar los checks de CI en verde antes de integrar. El autor no aprueba su  propio PR. 

• Usar GitHub Projects para el backlog: historias, criterios de aceptación, prioridad, estimación  relativa, estado e iteración. Registrar Objetivo del Sprint, trabajo seleccionado, revisión del  incremento y una mejora de retrospectiva. Los puntos no son horas ni calificación individual. 

• Mantener README en español e inglés, instrucciones reproducibles, matriz de pruebas y carpeta  README for IAS con arquitectura, decisiones, estado y limitaciones. Actualizar la documentación  junto con el cambio que la afecta. Declarar herramientas de IA, tareas asistidas y cómo se verificó  el resultado, incluidos errores detectados. 

• Todos deben ayudar en los proyectos Salones y POW. El docente coordina issues y alcances;  cada estudiante identifica sus contribuciones y revisiones en ambos repositorios. Se respeta la  tecnología existente y no se convierte un proyecto completo a otro framework. Estos aportes  forman parte del proyecto del semestre y se distinguen de las funciones de esta práctica. 

• La autoría y la defensa son individuales, incluso si se usa un repositorio del equipo o se comparte  hardware. Identificar commits, PR, revisiones y resultados propios. El mínimo de tres PR y tres  revisiones por estudiante del curso se acumula durante cada parcial del semestre. 

Fecha de entrega: Jueves 03 de diciembre de 2026\. 

**Referencias de apoyo** 

FCM y servidor: https\://firebase.google.com/docs/cloud-messaging/server-environment Roles seguros: https\://firebase.google.com/docs/auth/admin/custom-claims