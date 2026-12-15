# PRD · Requisitos y alcance inicial
**Objetivo de 1.0.0:** ciclo académico personal completo, básico y confiable, sin IA, nube, cuenta o integración institucional. Implementar por hitos, no todo a la vez. Baseline propuesta por Dirección a partir de contexto 2.0.0 e INV/UX-001. P0 aquí es alcance inicial propuesto; no autoriza todas las tareas.

## Requisitos confirmados y nuevos
R-01 independencia; R-02 cualquier carrera; R-03 período/régimen/modalidad/métodos editables; R-04 desarrollo incremental y honesto; R-05 definir antes de programar; R-06 roles separados; R-07 Codex implementa en GitHub; R-08 contexto autocontenido; R-09 Josias aprueba; R-10 Android 10+ e iOS. Ver docs 11.

## Catálogo A01–A16 (se conserva inventario)
| Módulo | Núcleo 1.0 (propuesto) | Diferido / no-objetivos iniciales | Hito |
|---|---|---|---|
| A01 Perfil/configuración | Perfil local, varios programas, institución opcional, tipo/rango de período libre, modalidad/frecuencia/turno separados, disponibilidad y métodos multi/ libres editables, onboarding mínimo | Importación masiva pensum, plantillas institucionales verificadas | 0.2 |
| A02 Trayectoria | Períodos e inscripciones, historial por intento, créditos opcionales, archivo/cierre con pendientes visibles | Prerrequisitos, equivalencias, progreso de graduación oficial, reglas de créditos avanzadas | 0.2/0.6 |
| A03 Agenda/asistencia | Lista y semana, eventos únicos/recurrentes semanales, excepciones, conflictos no bloqueantes, recordatorios locales configurables si permitidos | Asistencia avanzada y cómputo, ICS, calendario mensual expandido | 0.3 / 1.1 |
| A04 Materias | Crear/reutilizar definición, inscripción por período, docente/contacto opcional, color, actividades, evaluación, documentos | Unidades y bibliografía extensas, importación de planes | 0.2 |
| A05 Actividades | Título, inscripción, fecha opcional, tipo, prioridad, duración, instrucciones, subtareas simples, registros de entrega/devolución, filtros; captura rápida sin clasificar | Dependencias entre tareas, envío docente, automatización | 0.3/0.5 |
| A06 Calificaciones | Puntos, pesos planos, escala numérica configurable, cualitativa sin conversión inventada, cobertura, desglose y simulación; revisión de reglas versionadas | Categorías anidadas, descarte/sustitución, recuperaciones automáticas, extra crédito y promedio por créditos salvo ADR/hito posterior | 0.4 |
| A07 Biblioteca | Importar por selector, adjuntar archivos/fotos, metadatos, etiquetas, búsqueda por nombre, vínculos múltiples, versiones, papelera y exportación; apertura con SO si disponible | OCR, editor enriquecido, texto completo, visor propio universal | 0.5 |
| A08 Planificador | Disponibilidad y métodos en A01; bloques de estudio manuales como evento de agenda | Replanificación inteligente, planificación inversa/radar | 0.2/0.3 / 1.2 |
| A09 Estudio activo | No incluido | Tarjetas, cuestionarios, temporizador, repetición espaciada, mapas/glosario | 1.3 |
| A10 PROOF | Piloto manual contextual: fuente, checklist, obligatorio/opcional/duda, confirmación y evidencia vinculada | OCR, extracción, comparación automática y afirmación de cumplimiento | 0.5 condicionado a prueba; 1.4 avanzado |
| A11 Proyectos | No incluido | Roles, dependencias, colaboración online y permisos | 1.5+ |
| A12 Herramientas | No incluido | Calculadoras verificadas y herramientas por disciplina | 1.5 |
| A13 Portafolio | Histórico básico de A02 | Certificados, competencias, CV, modo egresado, finanzas | 1.6 |
| A14 IA | No incluido, sin llamadas externas | IA opt-in, explicaciones, automatización con consentimiento | 1.7+ |
| A15 Datos | Exportación selectiva CSV/archivos, backup íntegro ZIP, restauración por reemplazo con validación y copia previa; sin cuenta | Sync, ICS/LMS y colaboración | 0.1 base, 0.6 interfaz / 1.8+ |
| A16 Ajustes | Español, tema claro/oscuro/sistema, zona horaria, formatos, accesibilidad, notificaciones, almacenamiento y datos | Personalización avanzada y otros idiomas | 0.1/0.7 |

## Mejoras P-MJ de 09
P-MJ01 bandeja de texto/archivo, clasificar explícitamente (0.3 texto/0.5 archivo); P-MJ04 cierre revisado (0.6); P-MJ05 centro de datos (0.6); P-MJ07 búsqueda global de metadatos (0.5/0.7); P-MJ08 PROOF manual piloto (0.5); P-MJ09 onboarding progresivo (0.2); P-MJ10 estados independientes (0.3). Radar P-MJ02, planificación inversa P-MJ03 y plantillas P-MJ06 se difieren a 1.1/1.2. PROOF manual se incluye como candidato de piloto reversible: si agrega fricción sin beneficio según UX, desactivar antes de 1.0 por decisión documentada, conservar guías y datos.

## Historias y aceptación
| ID original | Historia / criterio mínimo Dado–Cuando–Entonces | Caso |
|---|---|---|
| A-M01 | Dado usuario sin perfil, al introducir programa libre y período válido, puede empezar sin cuenta; cambia métodos/régimen luego sin borrar historial | T01–06 |
| A-M02 | Dado programa activo, al añadir materia, horario y excepción, se conservan contexto e intento, y la agenda usa fecha real | T01–06 |
| A-M03 | Dada inscripción, al guardar actividad sin fecha con guía, queda persistida; registrar entrega no registra nota; cancelar no borra original | T13/14/18/23 |
| A-M04 | Dadas notas 24/30 y 26/30 y una de 40 pendiente, al consultar muestra 50/100, 83,33% evaluado, 60% cobertura; cero cambia cobertura, no es pendiente | T07–10/12/26 |
| A-M05 | Dadas próximas clases/tareas y examen fuera del régimen, al abrir Inicio/Agenda ve eventos, tareas sin fecha en lista; si permiso denegado se explica | T01–05/18 |
| A-M06 | Dados dos vínculos al mismo archivo, al quitar uno no se pierde otro; exportar/restaurar reproduce relaciones y hashes; archivo inválido no altera datos | T13/19/20/25 |
| A-M07 | Dado tema oscuro, texto ampliado o lector, al operar flujos principales los controles siguen utilizables, sin dependencia de color | T21 |
| A-M08 | Dada base de una versión previa, al migrar conserva datos; al cerrar período con pendientes avisa y permite cancelar | T06/22/24 |

## Requisitos no funcionales
Offline sin permisos de red obligatorios; local data source; integridad referencial, errores recuperables, importación streaming, almacenamiento bajo control, migraciones probadas, compatibilidad API29/iOS15 provisional; medir latencia/volumen en dispositivos objetivo antes de fijar SLA. Sin ads, analytics, tracking, backend, IA ni solicitud de cuenta en MVP. Formularios no pierden datos al volver/error. Confirmaciones claras para destrucción, historial legible, español y formatos regionales. Accesibilidad A/AA aplicable como objetivo, no certificación.

## Límites de esta entrega
No se programa aún A01–16 en su totalidad. No inventar notas oficiales, reglas de universidad, eventos, contenidos ni disponibilidad de archivos. No botones ficticios para funcionalidades futuras. Una pantalla no está completa si solo tiene UI. Prototipo visual es diseño candidato y muestra también módulos de hitos siguientes: en Foundation no exponer rutas sin implementación, salvo catálogo interno de componentes claramente de desarrollo.
