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
- La imagen de desarrollo de Cirrus Labs contiene Flutter 3.44.0, Dart 3.12.0,
  JDK 21 y Android SDK 36. El commit Flutter coincide con el tag oficial.
- El proxy de esta instancia devuelve HTTP 403 al host de artefactos
  `storage.googleapis.com`. El borrador del entorno incluye una propuesta de
  acceso para instalar el SDK oficial. Linux carece de Xcode y de `/dev/kvm`.

El PoC aprobó 4 pruebas y la aplicación aprobó 5. Análisis estático sin
incidencias. Gradle resolvió el proxy y empezó a instalar NDK 28.2 para
compilar Android. La aceptación de los mínimos sigue pendiente.

Siguiente paso: verificar el APK e integrar las vistas de agenda, actividades
y bandeja de TASK-003.
