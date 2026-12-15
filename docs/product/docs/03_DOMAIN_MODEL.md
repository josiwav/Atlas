# Dominio y persistencia · contrato lógico v0.1
Baseline de diseño, no DDL definitivo. Codex implementa por hito en Drift, con migrations, tests y ADR si cambia relaciones. PK UUID (opaque), timestamps UTC en ISO-8601 en intercambio; fechas civiles YYYY-MM-DD sin convertir a medianoche UTC. Todas las entidades exportables con IDs estables. `createdAt`, `updatedAt`; archivado/soft-delete donde procede; FK e índices. IDs de referencia deben existir, no crear objetos con IDs de fixture en producción.

## Entidades y cardinalidades
| Entidad | Campos principales / relaciones / restricciones |
|---|---|
| Profile | id, displayName opcional, locale, timezone IANA; 1:N Program; una persona local en MVP, sin login |
| Program | profileId, name requerido, institution?, level?, startDate?, modality?, regime?, shift?, archivedAt?; campos libres y preferencias; varios programas simultáneos |
| StudyPreference | programId, methodCode/customLabel, availability weekly windows; métodos múltiples, intervalos sin solape dentro de misma disponibilidad |
| Period | programId, name, kind, startDate, endDate, status active/archived; end>=start; pueden solaparse en distintos programas; no prohibir solapamiento en mismo programa sin evidencia institucional |
| Course | programId, code?, title, credits? (decimal no negativo), color?; definición reusable, no nota |
| Enrollment | courseId, periodId, attemptIndex>=1, teacher/contact?, state planned/in_progress/passed/failed/withdrawn/archived/unclassified según regla y cierre; unique (courseId, periodId, attemptIndex), course/program coincide con period/program; no sobrescribir intento previo |
| Event | programId? / enrollmentId?, title, kind class/exam/study/personal, start/end instant o civil all-day, zone, recurrence semanal opcional; fin>inicio; excepciones por occurrenceKey |
| EventException | eventId, originalOccurrenceKey, canceled o replacement instant, zone; no editar las otras instancias |
| Activity | enrollmentId requerido, title, instructions?, dueInstant? + dueZone? o dueDate?, type, priority, estimateMinutes?, workState, canceledAt?, createdAt; exactamente un tipo de fecha o ninguna |
| ActivitySubtask | activityId, title, isDone; no equivale a entrega |
| Submission | activityId, submittedAt, notes?, revisionNumber, kind delivered/returned, previousId?; append-only historial; devolución referencia entrega previa; archivos por AssetLink |
| AssessmentScheme | enrollmentId, activeVersionId; 1:N versiones; sin esquema = cálculo incompleto |
| SchemeVersion | schemeId, version, mode points/weights/qualitative, scaleMin/Max?, target?, rounding policy, effectiveAt; immutable tras uso |
| AssessmentComponent | schemeVersionId, activityId?, label, maxPoints o weightBasisPoints, evaluationType, unique actividad por versión cuando vinculada; no borrar componente evaluado sin revisión explícita |
| GradeRecord | componentId, gradeState pending/recorded/absent/exempt, numericValue? o qualitativeLabel?, source?, recordedAt, supersedesId?; historial append-only, último vigente por componente; recorded exige valor válido; pending no equivale a cero |
| FileAsset | sha256 unique, bytes, MIME, managedRelativePath, originalName, createdAt, trashAt?; bytes verificados; nombre no es ruta de almacenamiento |
| FileVersion | logicalDocumentId, assetId, revision, label, createdAt; historial sin reescribir binario |
| Document | profileId, title, tags, createdAt; 1:N versiones; un mismo asset puede aparecer en distintas versiones/documentos |
| AssetLink | documentVersionId, relación tipada a Enrollment/Activity/Submission/InboxItem/Requirement/Evidence; FK por tablas de vínculo o constraints verificables; no cascada que borre binario referenciado |
| InboxItem | profileId, rawText?, capturedAt, state unclassified/classified/archived, classifiedToActivityId?/eventId?/documentId?; texto o adjunto requerido; no actividad huérfana |
| Requirement | activityId, sourceDocumentVersionId?, sourcePage?/locator?, text, obligation required/optional/uncertain, interpretation pending/confirmed, checkState unchecked/checked, notes?; manual, no extracción automática |
| Evidence | requirementId, documentVersionId? o note?, locator?, createdAt; no promesa de conformidad |
| Reminder | activityId/eventId, offsetMinutes o instant, platformId?, state scheduled/denied/error/canceled/pending, lastCheckedAt; plataforma como adaptador |
| Settings | profileId, theme system/light/dark, language, date format, timezone, notification preferences, active context; app version no es schema version |
| ChangeRecord | kind, entityId, changedAt, reason, prior/snapshot mínimo para reglas, notas, entregas y cierre; no registrar archivos privados completos en logs |
| BackupRecord | exportCreatedAt, status created/validated/restored/error, schemaVersion, bytes?, digest?; no afirmar verificado por mero archivo |

## Invariantes de estado
Trabajo: pending/in_progress/ready; Entrega derivada: none/delivered/returned de última Submission; Evaluación de componente: pending/recorded/absent/exempt. Cancelación de actividad transversal; vencimiento calculado no editable; conservar entregas tardías e historial. La UI no permite marcar calificado por estado de trabajo. Archivar período marca histórico de solo lectura salvo reapertura explícita con motivo y confirmación; nunca cambia notas automáticamente. Cancelar/desvincular no borra archivos referenciados. Un InboxItem puede existir sin materia; Activity no. Crear desde contexto múltiple exige elegir inscripción.

## Persistencia por incrementos
0.1: tabla settings/profile mínima y pruebas de migración (sin pantallas de módulos); 0.2: Program/Period/Course/Enrollment/StudyPreference; 0.3: Event/Exception/Activity/Subtask/Submission/Inbox/Reminder; 0.4: esquema/componentes/notas; 0.5: archivos/versiones/vínculos/PROOF; 0.6: backup e historial integrado. El versionado del esquema sube con migraciones, no por cada versión de app. FK ON, transacciones, índices por contexto/fecha/estado, unique y validación de dominio. Sin borrar base al fallar migración. Probar upgrade desde snapshots previos; preservar original y registrar error recuperable. Definir contratos repository y DTO separados de modelos de dominio; pruebas de roundtrip.
