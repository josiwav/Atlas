# TASK-001 · ATLAS 0.1.0 Foundation
**Autorizar junto a TASK-000 solo después de preflight/PoC conforme a su puerta.** Rama sugerida `feat/foundation`; si repo existente conservar estructura. Alcance: base reversible de producción, no implementar todos los módulos. No merge, release, store, firma, backend, cuenta, IA, analytics, sync, Windows/web ni pagos.

## Entregables
- Inicializar/ajustar proyecto Flutter Android/iOS, reproducible (versiones de SDK, lockfile, package provisional no publicable, minSdk29 y targetSdk reciente, iOS15 candidato). Versionar app `0.1.0` con build inicial coherente. README de setup local y `AGENTS.md` vigente; docs/adr y decisiones.
- Bootstrap, DI/repository contracts, errors tipados, clock, localización español (ARB o equivalente), theme claro/oscuro/sistema con tokens, safe areas y semántica. App arranca en pantalla Foundation real (bienvenida mínima/ajustes de tema o estado vacío), no pantallas futuras clicables ni datos falsos en producción; catálogo de componentes solo en debug/test si útil. Persistir preferencia de tema/idioma en SQLite y mostrar reinicio correcto. Rutas/navegación base preparada; no presentar tabs sin destino funcional. Marca provisional, no publicar.
- SQLite/Drift base con schema version y migración demostrable v1→v2 con fixture, FK ON, transacción y gestión de error. Infraestructura de directorios privados y puertos File/Backup/Notification; PoC no implica funciones de usuario. No crear todas las tablas futuras ni introducir datos personales. Contratos para exportación y recuperación desde docs 06; implementar la parte mínima de integridad necesaria, no interfaz backup completa hasta 0.6.
- Tests unit/widget/repo/migration, README comandos, CI reproducible si autorizado, build debug Android e iOS simulator/no codesign en Mac si acceso. Sin pruebas fake. Documentar T21/T29/T30/T34/T37/T38 aplicables y tests omitidos. En ausencia de Mac, bloquear claim iOS y dejar instrucciones verificables de ejecución; no instalar IPA ni publicar.

## Criterios Dado/Cuando/Entonces
1. Dado checkout limpio y SDK fijado, al ejecutar setup y build se obtiene app que arranca en plataforma disponible; manifest minSdk29 e iOS deployment target15 candidato comprobables. Error de tooling queda registrado, no oculto.
2. Dado modo sistema/claro/oscuro, cambiar y reiniciar conserva preferencia; safe area, texto ampliado, foco y lector se comportan sin overflow crítico en pantalla implementada. Sin red/cuenta app funciona.
3. Dada base fixture previa, migrar preserva valores/IDs, FK y no reset; fallo inducido no destruye datos. No inventar datos de producción.
4. Dado PR/tarea, formato, analyze, tests y builds reales con logs; artefactos solo si generados. No archivos privados/secretos, licencias registradas.
5. No mostrar funciones A01–A16 futuras como controles activos. Entregar capturas reales si ejecución disponible, diferenciar de PNG de propuesta. UX revisión posterior y Josias acepta.

## Informe de salida
Repo/rama/commit/PR (si autorizado y existe), archivos modificados y motivos, decisiones/ADR, toolchain, comandos/resultados, builds/hash, pruebas omitidas, defectos/risks, modo reproducción/rollback, estado y siguiente paso. Solicitar aprobación antes de TASK-002 o merge. No programar módulos siguientes por iniciativa propia.
