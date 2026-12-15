# TASK-008 · Evidencia de la beta 1.0.0-beta.1

La rama `feat/atlas-mobile` de `josiwav/Atlas` concentra el desarrollo. El
[PR borrador #1](https://github.com/josiwav/Atlas/pull/1) permite revisar los
cambios y sus comprobaciones sin integrar a la rama principal.

## Pruebas locales

En Linux con Flutter 3.44.0 y Dart 3.12.0 se completaron la verificación de los
lockfiles, el formato y el análisis estático. Los resultados fueron 27 pruebas
de aplicación y 4 del banco técnico. El ejercicio de widgets compartido con
la prueba móvil recorre configuración inicial, inscripción, actividad sin
fecha, apariencia y búsqueda. La prueba de interrupción termina un proceso
independiente después de borrados transaccionales y verifica al reabrir SQLite
que se conservaron los registros vigentes y el ZIP previo.

| Criterio | Evidencia | Pendiente |
| --- | --- | --- |
| T02/T04/T05 | Programas y períodos superpuestos, créditos opcionales, contexto e intentos | Revisión con datos de piloto |
| T06/T19/T20/T24/T25 | Cierre y reapertura, restauración, rechazos de ZIP y límites de importación | Repetir cierre forzado y falta de espacio en móvil |
| T07–T10/T12/T26 | Oráculos de notas, cero, pendientes, recuperación informativa y conservación de la versión anterior | Revisión del flujo con usuario |
| T13/T14/T23 | Deduplicación, vínculo múltiple, adjunto de bandeja y fuente PROOF versionada | Selector y visor en ambos sistemas |
| T21/T37 | Tema oscuro persistente y prueba de pantalla estrecha con texto al doble | Lectores de pantalla y revisión visual en ambas plataformas |
| T29 | Manifiesto mínimo 29, arranque y recorrido integral de beta `f7f6fdd` en API 29 | Prueba en dispositivo físico |
| T30 | Build de simulador y deployment target 15.0 en 0.6.0 | Resultado del candidato y ejecución en iOS 15 |
| T31/T33 | Adaptador de prueba de permisos, cancelación, reprogramación, recurrencias y DST | Notificación efectiva, denegación y revocación en móvil |
| T34/T35/T36 | Migración, rollback, ZIP válido y corrupto, interrupción del proceso de restauración en Linux | Corpus ampliado y repetición en móvil con almacenamiento limitado |
| T39 | CSV con escaping y mitigación de fórmulas, archivos con nombres Unicode | Abrir la exportación con aplicaciones móviles |

El job Android de `f7f6fdd` creó el artefacto `atlas-android-debug`
y aprobó el recorrido integral en Android 10. El artefacto incluye
el APK comprobado y la captura de arranque.
[GitHub Actions](https://github.com/josiwav/Atlas/actions/runs/49599841642)

## Comandos reproducibles

```sh
cd app
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze --no-pub
flutter test --no-pub
flutter test --no-pub integration_test/atlas_mobile_test.dart -d DEVICE
```

La compilación Android en esta instancia necesita acceso a
`storage.googleapis.com` para las dependencias Maven del motor. Los runners
de GitHub tienen una salida de red distinta. El mínimo de Android se prueba
en el emulador API 29. iOS requiere un runner Apple y una instalación en iOS
15 para validar el mínimo. Un simulador reciente no sustituye esa prueba.

## Puerta de versión

La etiqueta de versión en `pubspec.yaml` identifica un candidato de pruebas.
Para pasar a RC están pendientes la aceptación de plataforma del candidato,
la validación nativa de notificaciones y archivos, y la revisión de
accesibilidad. La primera estable requiere pasar esas pruebas y los criterios
de [liberación](../product/docs/13_RELEASE_CHECKLIST.md).
