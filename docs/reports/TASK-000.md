# TASK-000 · Preflight y prueba técnica

- Checkout de `josiwav/Atlas` correspondiente a `main` en `95d23fec`.
  Rama local `feat/atlas-mobile`.
- Flutter 3.44.0, Dart 3.12.0, JDK 21.0.9 y SDK Android 36.0.0 en la imagen de
  desarrollo. Linux x86_64, sin Xcode ni dispositivo móvil conectado.
- `flutter pub get`, `dart format lib test`, `flutter analyze` y
  `flutter test --reporter expanded` en `tool/preflight`.
  Análisis sin incidencias y 4 pruebas aprobadas.
- T34 comprobado en Linux: migración v1→v2, reapertura, clave foránea
  activada y rollback tras fallo.
- T35 parcial en Linux: importación privada de fixture, cancelación, copia ZIP
  interna y detección de modificación del contenido mediante SHA-256.
  La prueba no evalúa la descompresión limitada de archivos externos ni
  la recuperación de un reemplazo de datos interrumpido.
- T29 y T30 pendientes de ejecución en sus plataformas mínimas. T31, T32, T33
  y T36 quedan pendientes de las funciones y dispositivos correspondientes.
