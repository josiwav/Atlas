# Progreso de ATLAS

Rama de trabajo: `feat/atlas-mobile`, basada en el commit `95d23fec` de
`josiwav/Atlas`.

## Estado actual

- TASK-000 con pruebas de persistencia aprobadas en Linux. Fuente del PoC de Flutter, SQLite/Drift y copia local en
  `tool/preflight/`. Los fixtures son ficticios.
- TASK-001 con análisis y pruebas de Foundation aprobados en Linux. Base de aplicación, SQLite con migración de ajustes,
  apariencia del sistema/clara/oscura y pruebas en `app/`.
- TASK-002 con pruebas aprobadas en Linux. Perfil, programas y períodos
  editables, borrador de configuración, historial de intentos y preferencias
  de estudio. El cambio de contexto conserva los datos y separa los programas.
- TASK-003 parcial. Inicio, calendario semanal con excepciones, actividades,
  subtareas, historial de entrega y bandeja de texto funcionan con SQLite.
  Quedan por validar recordatorios, edición de series desde una fecha y
  el comportamiento móvil.
- TASK-004 parcial. Esquemas por puntos, pesos y etiquetas, nota exacta,
  simulación de metas y correcciones anexadas al historial. Se verificaron
  T07, T08, T09, T09b, T10, T10b y la retención al versionar. Queda revisar
  recuperación informativa y la vinculación evaluación–actividad.
- La imagen de desarrollo de Cirrus Labs contiene Flutter 3.44.0, Dart 3.12.0,
  JDK 21 y Android SDK 36. El commit Flutter coincide con el tag oficial.
- El proxy de esta instancia devuelve HTTP 403 al host de artefactos
  `storage.googleapis.com`. El borrador del entorno incluye una propuesta de
  acceso para instalar el SDK oficial. Linux carece de Xcode y de `/dev/kvm`.

El PoC aprobó 4 pruebas y la aplicación aprobó 15. Análisis estático sin
incidencias. Gradle instaló NDK 28.2 y Android SDK 35, pero el acceso a las
dependencias Maven del motor de Flutter en `storage.googleapis.com` devuelve
403. El PR borrador #1 permite comprobar la compilación en GitHub Actions.
La aceptación de los mínimos sigue pendiente.

Siguiente paso: verificar el APK en CI y desarrollar biblioteca local,
vínculos a fuentes y PROOF manual de TASK-005.
