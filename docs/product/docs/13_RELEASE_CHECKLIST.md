# CI, distribución y checklist de release
## Preflight
- Repositorio correcto y autorización; ramas y permisos mínimos; no secretos; no costos sin consentimiento.
- Toolchain estable reproducible, lockfile y licencias documentadas; minSdk29 y iOS15 candidato, targetSdk/compileSdk actual, Xcode/SDK compatible. No elevar mínimos en silencio.
- Configuración de package/bundle definitiva aprobada antes de firma. PoC usa placeholder no publicable.

## Verificación por PR/tarea
`dart format --output=none --set-exit-if-changed .`; `flutter analyze`; `flutter test`; integración/migraciones según tarea; `flutter build apk --debug`; `flutter build ios --simulator` en macOS con entorno capaz (o `flutter build ios --no-codesign` para chequeo dispositivo sin firma); conservar logs/artifacts, versión+commit, SHA-256. Especificar tests no ejecutados. Runner exacto y acciones pinneadas; no activar gastos ni usar secretos de publicación en PR. No prometer instalación iOS con build no firmado. Artefacto Android debug sólo prueba interna. Revisar rutas/permissions y ausencia de datos personales; reproducir desde checkout limpio.

## Antes de beta/estable
- [ ] Pruebas T aplicables y ambos mínimos/dispositivos, permisos, offline, cambios de zona, migraciones, recuperación/rollback y seguridad.
- [ ] Revisión UX real, contrastes/VoiceOver/TalkBack, texto ampliado, errores, tema y pantallas compactas.
- [ ] Criterios PRD y casos de cálculo, cero vs pendiente, historial, data exports. No defectos críticos conocidos.
- [ ] Políticas de privacidad y datos, backups del SO, licencias de terceros y recursos, marca y nombre verificados, consentimiento/edad si procede. No declarar cumplimiento legal universal.
- [ ] Versiones y build numbers, changelog, hashes, instrucciones de instalación, rollback, riesgos/limitaciones.
- [ ] Cuenta/credenciales de firma autorizadas por dueño; para Android APK interno/AAB Play según distribución; iOS físico mediante firma/provisioning/test autorizado (TestFlight/App Store requieren flujo Apple); confirmar requisitos vigentes al publicar. No intentar App Store ni Play sin autorización explícita.
- [ ] Josias aprueba aceptación, merge y release por separado; Codex no se autoriza a sí mismo. Si no hay evidencia para mínimo/plataforma, no anunciar compatibilidad demostrada.
