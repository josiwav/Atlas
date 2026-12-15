# Roadmap y backlog · versión candidata
La numeración es de app (no revisión documental). SemVer si se define contrato público; 0.x desarrollo, 1.0 primera estable. Build number independiente; MAJOR por ruptura de compatibilidad relevante. No fechas ni porcentajes inventados. Android/iOS paridad del núcleo, bloqueos de plataforma se registran. MVP limitado, no incorporar todos los P0 originales sin granularidad.

| Hito | Tarea(s) | Dependencia / salida verificable |
|---|---|---|
| Preflight y PoC | TASK-000 | Entorno y compatibilidad, ADR toolchain, persistencia y permisos/archivos/backup PoC, evidencia por plataforma |
| 0.1.0 Foundation | TASK-001 | Base Flutter, theme, l10n, repositorios/settings, migración, CI; Android/iOS build verificable o bloqueo explícito; sin módulos falsos |
| 0.2.0 Academic Core | TASK-002 | A01/A02/A04, S00/01/05/06/14; alta/cambio contexto, persistencia, intentos, métodos y disponibilidad |
| 0.3.0 Organization | TASK-003 | A03/A05, S02/03/04/07/08/12; captura texto, eventos, entrega/fecha, recordatorios, offline |
| 0.4.0 Performance | TASK-004 | A06, S09; puntos/pesos/cobertura/simulación, reglas versionadas |
| 0.5.0 Knowledge | TASK-005 | A07/A10 piloto, S10/11/12/15; adjuntos, hashes, requisitos manuales y búsqueda |
| 0.6.0 Continuity | TASK-006 | A15, cierre A02, S13/14; export/restore seguro, historial, migración desde versiones previas |
| 0.7.0 Experience | TASK-007 | A16, refinamiento navegación/estados, accesibilidad y regresión iOS/Android |
| 1.0.0-beta.1 / rc.1 | TASK-008 | Piloto, corrección defectos, evidencia API29/iOS mínimo, builds, integridad, QA y revisión de UX |
| 1.0.0 | TASK-009 | Primera estable, autorización de release separada, sin defectos críticos, rollback y release notes |
| 1.1.0 | futuro | A02/A03 avanzado, asistencia, plantilla/importaciones |
| 1.2.0 | futuro | A08 planificador, radar, planificación inversa |
| 1.3.0 | futuro | A09 práctica, tarjetas, preguntas |
| 1.4.0 | futuro | PROOF avanzado, comparación documental y OCR tras investigación |
| 1.5.0 | futuro | Proyectos y herramientas por disciplina |
| 1.6.0 | futuro | Portafolio, egreso y formación continua |
| 1.7+ / 1.8+ | futuro | IA opcional / sync y colaboración si aprobados; requisitos específicos de privacidad, costos y conflictos |

## Backlog operativo
Cada tarea futura se refina en una instrucción separada, con diseños/criterios por ID. Dependencias: A01 antes A02/A04; A04 antes A05/A06; persistencia y archivos antes A07/A10; agenda antes A08; no backend/nube/IA/OCR hasta integridad de datos probada. Las tareas de `tasks/` posteriores a 001 son briefs no autorización. La primera entrega no debe diseñar todo el producto ni implementar pantallas ficticias. En cada versión: actualizar docs, schema/migrations, tests/CI, CHANGELOG, evidencia, limitaciones y aprobación. Los requisitos originales R y T se preservan aunque su ejecución se difiera.

## Investigación y UX pendientes en paralelo
INV-002 descubrimiento (entrevistas voluntarias o piloto personal, no inventar datos), INV-003 reglas institucionales de evaluación, INV-004 plugins/PoC y licencias (revisión técnica focalizada iniciada en docs 12, completar con build), INV-005 marca/accesibilidad/distribución, INV-006 pedagogía (antes A08/A09), INV-007 IA/sync antes de inversión. UX-002/003 comparar navegación y flujo con usuarios, UX-004 marca original y UX-005 especificación detallada, UX-006 handoff y UX-REV implementación real. No bloquear Foundation por estudios de módulos futuros; sí bloquear claims de compatibilidad, seguridad, identidad final y release sin evidencia. Josias aprueba cambios de alcance.
