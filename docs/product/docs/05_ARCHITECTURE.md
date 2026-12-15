# Arquitectura y compatibilidad (ADR iniciales candidatos)
## ADR-001 · Flutter móvil, un proyecto
Flutter/Dart (candidato línea estable 3.50.x documentada; no fijar patch por suposición). La matriz oficial consultada al 15/12/2026 para Flutter 3.50 declara Android API 24–37 e iOS 15–27. Android 10 es API29. Por tanto el rango del framework permite el requisito; no acredita compatibilidad de cada plugin ni ATLAS. La guía de deployment iOS todavía menciona 13 en la sección consultada: usar matriz específica de versión, Xcode y dependencias como autoridad; no prometer iOS 13. Piso de producto propuesto iOS 15.0, mantenerlo o reportar bloqueo; Josias no especificó mínimo iOS. Ver fuentes en 12.

| Configuración | Contrato inicial |
|---|---|
| Android | `minSdk = 29` (o equivalente en Gradle real); `compileSdk >= targetSdk`, usar valores compatibles del SDK seleccionado; target mínimo 36 para eventual Play a fecha de consulta, revalidar; no confundir target con minSdk |
| iOS | `IPHONEOS_DEPLOYMENT_TARGET = 15.0`, coherente en Runner/targets/plugins/Podfile si existe; Swift para adaptadores si necesario. Verificar Xcode estable compatible; App Store Connect exige Xcode 26+/SDK iOS 26+ desde 28/04/2026; build SDK no equivale al deployment target |
| Herramientas | `flutter --version`, `dart --version`, `flutter doctor -v`, `java -version`, `xcodebuild -version` y lista runtimes; fijar versión estable exacta y lockfile tras PoC, documentar CI image/Xcode, Flutter/Dart/AGP/Gradle/JDK y plugins transitivos |
| Dispositivos | Emulador API29 y reciente + hardware representativo; iOS 15 físico o entorno compatible si runtime no disponible en Xcode actual + simulador reciente; iPhone compacto y grande, iPad ancho exploratorio; sin declarar soporte probado sin ejecución |
| IDs | package y bundle identifier definitivo requieren dominio/propietario autorizado. Para PoC local usar placeholder `com.example.atlas` (no publicar); producción debe ser distinto/confirmado antes de firma |

Alternativas consideradas: Kotlin Multiplatform + UI nativa (más adaptadores/equipo), React Native (JS/nativo y dependencias), .NET MAUI (entorno .NET). No benchmark comparativo ejecutado; Flutter candidato por UI y dominio compartidos, multiplataforma y consistencia. Si PoC demuestra incompatibilidad, presentar alternativas con evidencia y no elevar mínimos silenciosamente. No usar Flutter web/WebView como sustituto. Windows futuro no obliga a implementar escritorio ahora.

## ADR-002 · Monolito modular local-first
Feature-first con UI + aplicación + dominio + infraestructura. MVVM/estado unidireccional; repositorios abstractos, inyección por constructor/proveedores, servicios adaptadores. Separar reglas puras de Flutter y SQLite. Escoger `provider`/ChangeNotifier (simple, conforme a guía Flutter) como default, o Riverpod si PoC justifica y ADR; no usar ambos sin necesidad. `go_router` candidato para rutas y estado de navegación. `flutter_localizations`/intl, Material 3 tokens propios + interacción adaptada a iOS. Sin backend obligatorio, web API, microservicios, telemetría ni cuentas.

```text
lib/
  app/ (bootstrap, router, theme, l10n, app_state)
  core/ (errors, clock, ids, decimal, time, contracts)
  data/ (database, migrations, storage adapters, backup)
  features/
    profile/ {domain, application, data, presentation}
    academic/ ...
    agenda/ ...
    activities/ ...
    grades/ ...
    library/ ...
    proof/ ...
    settings/ ...
  shared/ui/ (componentes y semantica)
test/ (unit, widget, migration, fixtures)
integration_test/
android/ ios/ .github/workflows/ docs/adr/
```
No crear carpetas vacías o abstracciones por módulos no empezados. Domain no depende de infraestructura, widgets no llaman SQL. Clock/ID/file/notification port inyectable. Repositorio devuelve errores tipados y streams/estado persistido. Registrar lógica en ADR si el árbol existente difiere.

## ADR-003 · Datos, archivos, permisos
SQLite con Drift candidato (transacciones, migraciones, tipos), `drift_flutter`/sqlite nativo según compatibilidad. `path_provider` para directorio privado Application Support; `file_selector` para selección nativa (no tiene choose save location en móvil, diseñar exportación vía hoja compartir/selector documento de plataforma compatible), adaptador export/share por verificar. `flutter_local_notifications` candidato + zona horaria IANA; no pedir permiso al inicio, manejar Android 13+ y cambios de permisos iOS; no declarar exact alarm sin necesidad justificada y aprobación. No fijar versión de paquetes sin resolver árbol y comprobar `minSdk`/deployment target, licencia, mantenimiento y build. `uuid`, `crypto`, `archive`, `timezone` candidatos; evaluar límites y streaming. No incorporar paquetes que requieran servicios de pago o suban mínimos.

## ADR-004 · CI y entrega
GitHub Actions con permisos `contents: read` para CI, tokens no impresos, acciones revisadas/pinneadas a commit SHA cuando proceda; lockfile app versionado; format, analyze, tests, Android build debug, iOS build simulator/no codesign en macOS compatible. Usar runner concreto con Xcode/SDK documentado; no activar jobs pagos sin permiso. Comandos base de TASK-000, confirmar variante real. Generar artefactos debug separados; CI no sustituye dispositivos ni firma. Documentar `versionName`, `versionCode`/build number, `CFBundleShortVersionString`/build; no publicar. Android AAB release e IPA archive solo más adelante con firma y autorización; en iOS no se instala IPA sin provisioning válido, no prometer APK para iPhone.

## PoC y decisión de salida
Antes de fijar stack: compilar Android e iOS; probar persistencia/reinicio, migración fixture v1→v2, importación/archivo privado, export/restore roundtrip con hash y fallo controlado, recordatorio/denegación (en dispositivos capaces), tema y semántica básica. Distinguir compilado, ejecutado, instalado, validado. Si solo Android disponible, avanzar en infraestructura reversible de TASK-001 con estado iOS bloqueado solo tras reportar; no declarar compatibilidad plena ni release. Si un mínimo incompatible, detener esa selección; no modificar requisito. Documentar evidencias, límites y decisiones.
