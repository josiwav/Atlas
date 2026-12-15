# ATLAS

Aplicación móvil de gestión académica y aprendizaje para Android e iOS. La
aplicación está en desarrollo. La base de datos se guarda en el dispositivo.

## Desarrollo

Requisitos de trabajo: Flutter 3.44.0 (Dart 3.12.0), JDK 21 y Android SDK 36.
Android requiere como mínimo API 29. Para compilar iOS se necesita macOS con
Xcode compatible. El mínimo iOS 15 sigue sujeto a pruebas.

```sh
cd app
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze --no-pub
flutter test --no-pub
flutter run
```

La prueba técnica aislada está en `tool/preflight/`. El material de producto
v3.0.0, los criterios de aceptación y el prototipo viven en `docs/product/`.
Consulta [PROGRESS.md](PROGRESS.md) para ver los resultados comprobados y
[BACKLOG.md](BACKLOG.md) para continuar el desarrollo.

## Comprobación móvil

El [PR borrador #1](https://github.com/josiwav/Atlas/pull/1) ejecuta las
pruebas en Android e iOS. Puedes descargar el APK de depuración desde
los artefactos del job Android cuando el job finalice correctamente.
Las pruebas de arranque y el flujo de configuración se ejecutan en un
emulador Android 10 y en el simulador de iPhone disponible en el runner.

```sh
cd app
flutter test --no-pub integration_test/atlas_mobile_test.dart -d DEVICE
```

Ejecuta el recorrido integral en una instalación de prueba vacía. El
recorrido crea un programa, una materia y una actividad ficticios.
