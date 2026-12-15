# ATLAS

Aplicación móvil de gestión académica y aprendizaje para Android e iOS. La
aplicación está en desarrollo. La base de datos se guarda en el dispositivo.

## Desarrollo

Requisitos de trabajo: Flutter 3.44.0 (Dart 3.12.0), JDK 21 y Android SDK 36.
Android requiere como mínimo API 29. Para compilar iOS se necesita macOS con
Xcode compatible. El mínimo iOS 15 sigue sujeto a pruebas.

```sh
cd app
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter run
```

La prueba técnica aislada está en `tool/preflight/`. El material de producto
v3.0.0, los criterios de aceptación y el prototipo viven en `docs/product/`.
Consulta [PROGRESS.md](PROGRESS.md) para ver los resultados comprobados y
[BACKLOG.md](BACKLOG.md) para continuar el desarrollo.
