# Progreso de ATLAS

Rama de trabajo: `feat/atlas-mobile`, basada en el commit `95d23fec` de
`josiwav/Atlas`.

## Estado actual

- TASK-000 con pruebas de persistencia aprobadas en Linux. Fuente del PoC de Flutter, SQLite/Drift y copia local en
  `tool/preflight/`. Los fixtures son ficticios.
- TASK-001 con análisis y pruebas de Foundation aprobados en Linux. Base de aplicación, SQLite con migración de ajustes,
  apariencia del sistema/clara/oscura y pruebas en `app/`.
- La imagen de desarrollo de Cirrus Labs contiene Flutter 3.44.0, Dart 3.12.0,
  JDK 21 y Android SDK 36. El commit Flutter coincide con el tag oficial.
- El proxy de esta instancia devuelve HTTP 403 al host de artefactos
  `storage.googleapis.com`. El borrador del entorno incluye una propuesta de
  acceso para instalar el SDK oficial. Linux carece de Xcode y de `/dev/kvm`.

El PoC aprobó 4 pruebas y Foundation aprobó 2. La compilación Android está
en curso. La aceptación de los mínimos Android e iOS sigue pendiente.

Siguiente paso: verificar la compilación y ampliar el modelo a programas,
períodos y materias con historial de intentos.
