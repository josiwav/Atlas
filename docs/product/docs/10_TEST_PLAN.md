# Plan de pruebas y criterios de aceptación
**No ejecutado contra ATLAS.** Criterios de ingeniería; los archivos `fixtures/` contienen datos sintéticos, no resultados de ejecución. Todo test tiene evidencia con comando, entorno, resultado real, esperado/observado y límites.

## Matriz de plataformas
| Nivel | Android | iOS |
|---|---|---|
| CI | Linux runner, flutter format/analyze/test, build APK debug, emulador si disponible | macOS + Xcode compatible, flutter test, build ios --simulator/no codesign según tarea; no implica instalado en iPhone |
| Mínimo | Android 10/API29 emulador y preferible físico | iOS 15.0 físico o runtime compatible; si no disponible, estado no verificado |
| Reciente | API target/latest soportado, permisos actuales, hardware real | Simulador y hardware con iOS reciente, safe areas y VoiceOver |
| Variación | 360 dp / ancho grande, 200% texto, landscape, modo sistema/claro/oscuro | iPhone compacto/grande, ancho tablet exploratorio, Dynamic Type/text scale, teclado, VoiceOver |

## Niveles
Unit: reglas puras, decimal/fechas/zonas/estados. Repo/DB: constraints, transacciones, migraciones y errores. Widget: rutas, formularios, estados, escalado, semántica. Integration: flujo completo, offline, reinicio, archivos, permisos, import/restore. Dispositivo: OS real, memoria/espacio, notificaciones, sistema back y picker. Seguridad: corpus ZIP inválido, manipulación hash, logs, permisos. UX: tareas sin ayuda y revisión de capturas. CI reproduce tests, no simula evidencia de hardware.

## Casos originales preservados
| ID | Escenario y resultado esperado | Hito |
|---|---|---|
| T01 | Sabatino Mercadotecnia: examen miércoles aparece; no obliga diario | 0.3 |
| T02 | Dominical carrera distinta/cuatrimestre híbrido: horario independiente | 0.2/0.3 |
| T03 | Diario Ingeniería trimestre, excepción laboratorio: no rompe serie | 0.3 |
| T04 | Curso intensivo 19 días sin créditos/nota numérica: válido | 0.2/0.4 |
| T05 | Dos programas/períodos superpuestos: filtros y datos no mezclados | 0.2/0.3 |
| T06 | Archivar y cambiar período: historial/archivos intactos | 0.6 |
| T07 | 24/30+26/30+pendiente40: 50/100, 83.33%, cobertura60% | 0.4 |
| T08 | 0/40 real: cobertura100%, final50, no pendiente | 0.4 |
| T09 | pesos 40/60, notas 80/90: 86 | 0.4 |
| T10 | pesos incompletos/denominador0: incomplete, no NaN/final | 0.4 |
| T11 | asistencia 3 presentes,1 ausente,1 cancelada,1 futura:75% según regla | 1.1 |
| T12 | recuperación sin regla: conservar original, no sustituir automáticamente | 0.4/1.1 |
| T13 | mismo PDF dos materias, quitar vínculo no borra otro | 0.5 |
| T14 | guía cinco requisitos dos opcionales: fuente y revisión manual | 0.5 |
| T15 | comparar DOCX con un nombre cambiado: diferencia y límites | 1.4 |
| T16 | disponibilidad mar/jue y métodos: bloques sugeridos solo en rango | 1.2 |
| T17 | trabajo grupal, cambio fecha: responsables/historial | 1.5 |
| T18 | sin red: crear tareas, consultar notas, abrir adjuntos locales | 0.3–0.5 |
| T19 | exportar/restaurar: entidades, archivos, relaciones y hashes coinciden | 0.6 |
| T20 | corrupto/espacio insuficiente: error accionable, no pérdida | 0.5/0.6 |
| T21 | tema oscuro/texto aumentado/lector: flujos accesibles | 0.1–0.7 |
| T22 | cancelar eliminar programa: nada borrado; opción archivar/exportar | 0.6 |
| T23 | capturar sin materia, clasificar: fuente preservada, no duplicar | 0.3/0.5 |
| T24 | cerrar con pendientes: advertir/cancelar/archivar sin imputar nota | 0.6 |
| T25 | interrumpir import/restore: error seguro, recuperar anterior | 0.5/0.6 |
| T26 | editar regla/recuperación: versionar, no reescribir intentos | 0.4 |
| T27 | planificación inversa insuficiente: advertencia/alternativas | 1.2 |
| T28 | conflicto sync: resolución consentida, sin pérdida | 1.8+ |

## Casos añadidos de plataforma e integridad
| ID | Verificación |
|---|---|
| T29 | manifest/merged manifest APK minSdk29, instalación y arranque API29; targetSdk reciente comprobado |
| T30 | iOS deployment target15 en Runner/plugins; build y arranque mínimo/reciente cuando acceso; no confundir simulador con dispositivo |
| T31 | permiso notificación denegado/revocado, reprogramar sin crash ni falsa entrega; Android 13+ e iOS |
| T32 | selector de archivos cancelar, URI/URL temporal, app reinicia y copia sigue disponible; exportación mediante SO |
| T33 | hora zona/DST, all-day, sin fecha y límite exacto; conflicto [start,end) correcto |
| T34 | migración base anterior y fallo inducido, sin reset; FK/índices; recuentos y valores coinciden |
| T35 | ZIP traversal/duplicado/symlink/size/hash inválido, futuro schema, poco espacio, cancelar; rechazo sin cambios |
| T36 | matar app en staging/commit/swap, journal recupera dataset consistente; no pérdida silenciosa |
| T37 | pantalla estrecha/200%, tema sistema/oscuro, lector, foco, safe area/back; sin overflow crítico |
| T38 | inspección manifiestos permisos/backup OS, sin tráfico externo del núcleo, logs sin datos privados |
| T39 | fórmula CSV, nombres Unicode, coma/nueva línea, hash dedup y referencias múltiples |

AC-UX01–09 de UX-001 mapean T01–06/18/20, T07–10, T13/19/25, T21/22/24 y T14/23. Conservar estados sin falsas métricas. Tests de notas usan fixtures; añadir property tests (cobertura 0..100 cuando válido, pendiente no altera S, orden no afecta suma, cero incrementa cobertura), casos límite y precisión. Medir rendimiento con volumen sintético, registrar dispositivo, tamaño, tiempos y picos; definir objetivos tras baseline, no inventar SLA.

## Definition of Done por tarea
Criterios de aceptación ejecutados o explícitamente bloqueados; formato/análisis/tests de alcance, datos y migraciones comprobados, UI con estados reales y accesibilidad, sin secretos ni regresiones conocidas, documentación/CHANGELOG/ADR actualizados, evidencia y revisión. No merge/release automático. Para 1.0: cero defectos críticos conocidos de seguridad, pérdida de datos, cálculo o bloqueo; restauración/migración probadas, ambas plataformas y mínimos verificados, revisión visual real, release notes y rollback, autorización. Si falta iOS 15 runtime/hardware, declarar mínimo no verificado y bloquear claim/release hasta evidencia o decisión del propietario.
