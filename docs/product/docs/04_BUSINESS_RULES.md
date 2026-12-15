# Reglas de negocio y algoritmos
Reglas de referencia para MVP; ejemplos ficticios. No se asumen normas institucionales oficiales. Usar cálculos decimales exactos o racionales (evitar double como autoridad de notas). Persistir valor decimal canónico como texto validado o entero escalado según ADR, sin pérdida; pesos enteros basis points (10000=100%). Redondear solo al mostrar, dos decimales half-up como default visual; ninguna aprobación se deriva de número mostrado redondeado sin regla explícita.

## BR-01 Contexto y onboarding
Inicio sin cuenta. Para programa activo: nombre libre no vacío y período con nombre/tipo/rango válido (inicio<=fin); campos restantes opcionales y editables. Permitir guardar borrador explícito antes de período completo. Para crear inscripción, elegir programa/período compatible y materia válida; título requerido; no exigir créditos ni institución. Período libre no calcula meses por etiqueta. Disponibilidad, modalidad y frecuencia independientes; día de examen excepcional siempre visible. Cambiar programa/régimen no modifica horarios históricos ni notas. Crear nuevo intento conserva previos.

## BR-02 Actividad / fechas / estado
Título e inscripción requeridos; fecha opcional. `overdue = !canceled && latestDelivery != delivered && now > deadline` si fecha válida; fecha civil vence al finalizar ese día en zona elegida (comparar desde inicio del día siguiente); fecha/hora vence tras instante exacto. Devuelta conserva entrega anterior y, si no se define nueva fecha, conserva fecha original y explica estado; nueva fecha modifica plazo con historial. Entrega tardía = instante de entrega posterior al plazo vigente al registrar (snapshot de deadline); no recalcular retroactivamente si se cambia fecha. Registrar entrega manual no envía al docente. Cero nota real no equivale a trabajo terminado. Cancelación excluye de alertas, no altera componentes de nota sin decisión de esquema. Subtarea completada no implica entrega. Actividades sin fecha aparecen en lista, no en vencidas.

## BR-03 Agenda
Eventos con instante/zona o fecha civil. Recurrencia semanal por día/hora local, respetando excepciones, rango definido y cambios de zona; evitar expansión ilimitada (consulta por ventana). Horario recurrente no deriva del régimen. Detectar intervalos solapados `[start,end)`; límites contiguos no conflicto; eventos cancelados excluidos. Al editar recurrencia: solo esta instancia (excepción), o desde esta fecha (dividir serie con fin explícito); no reescribir pasado. Probar DST con otra zona además de Managua. Recordatorio local se recalcula al cambiar fecha/permiso/zona; no garantizar hora exacta si SO limita. Ausencia/asistencia avanzada posterior: elegibles solo sesiones realizadas según regla, excluir canceladas/futuras, no imputar ausencia por defecto.

## BR-04 Motor de notas (0.4)
**Estados**: recorded incluye valor 0; pending y absent sin regla cuentan como no evaluados, no como 0; exempt solo excluye denominador cuando regla explícita y muestra denominador ajustado. Si exención ponderada no tiene regla de redistribución, marcar incompleto (no normalización silenciosa). No aprobar/reprobar ni convertir letras sin tabla/regla explícita. Sin max positivo, rango válido o pesos completos, mostrar cálculo incompleto; no NaN ni 0 inventado. Una regla nueva es una versión, migrar componentes de forma explícita con previsualización y conservar anteriores; no recalcular histórico de intentos cerrados silenciosamente.

**Puntos:** para componentes elegibles, P=sum(max); E=sum(max de recorded); S=sum(obtenido recorded). Acumulado S/P puntos, rendimiento evaluado S/E×100 (null si E=0), cobertura E/P×100 (null si P=0), restantes R=P−E. Meta de puntos M: necesario=max(0,M−S); factible si necesario<=R con todas las evaluaciones restantes disponibles; si alguna ausente sin resolución, aclarar supuestos. Nota final solo cuando P>0 y todas elegibles resueltas con regla válida. No limitar S a 0 si no hay notas: mostrar «sin notas» con cobertura 0 y acumulado 0 registrados, no nota final.

**Ponderaciones planas:** pesos en bps, suma 10000 exigida salvo regla explícita (MVP no normaliza pesos incompletos). Escala numérica por esquema min/max; ejemplo habitual 0–100. Para componente con escala válida, fracción=(valor−min)/(max−min) solo si esquema declara esa conversión lineal; para 0–100 equivale a valor/100. Contribución S=sum(fracción×peso/10000) ×100 en unidades porcentuales; cobertura C=sum(pesos evaluados)/100 en %; rendimiento= S/(C/100) si C>0. Meta porcentual M necesita max(0,M−S) puntos porcentuales de los 100−C restantes; promedio porcentual requerido sobre restantes = necesario/(100−C)×100 si restantes>0. Presentar en escala del curso solo cuando conversión declarada. Si C=100, restante 0 y meta alcanzada/inalcanzable sin dividir. Exempt sin redistribución => incomplete. No permitir categorías anidadas ni extra crédito automático en 0.4.

**Cualitativa:** etiquetas configurables, lista de resultados, cobertura por componentes cuando conteo tiene sentido y etiquetada como conteo, sin promedio ni conversión automática. Recuperación: guardar nuevo registro con `supersedesId` solo para corrección explícita; reglas de sustitución/recuperación institucional avanzada fuera de MVP. Si se registra recuperación informativa, no altera cálculo hasta regla aprobada.

| Caso | Entrada | Oráculo |
|---|---|---|
| T07 | 24/30, 26/30, pendiente 40 | S50/P100, E60, 83.33% evaluado, 60% cobertura, final null, meta70 necesita20/40, meta95 necesita45/40 no factible |
| T08 | último 0/40 recorded | S50/P100, E100, 50% evaluado, 100% cobertura, final50 |
| T09 | 80/100 peso40%, 90/100 peso60% | 86%, cobertura100%, final86 |
| T09b | 80/100 peso40%, pendiente60% | S32%, rendimiento80%, cobertura40%, meta70 necesita38pp, promedio 63.33% restante |
| T10 | pesos40%+50% o max0 | incomplete; no final/normalización |
| T12 | recuperación sin regla | registro histórico informativo; no cambiar original |
| T26 | editar esquema usado | nueva versión, previsualizar; conservar histórica |

## BR-05 PROOF manual / documentos
Fuente original y versión se conservan. Requisito confirmado por persona, obligatorio/opcional/duda, locator/página cuando existe; evidencia enlazada a versión o nota. «Marcado» no implica cumplimiento oficial; nunca nota estimada ni afirmación automática. Documentos binarios deduplicados por hash; nuevo vínculo no duplica archivo. Quitar vínculo, papelera y eliminación definitiva son acciones diferentes; no eliminar binario con referencias vigentes. Borrador/captura clasificable; si falla, conservar fuente.

## BR-06 Cierre y datos
Cerrar período muestra materias, tareas abiertas, notas pendientes, archivos e impacto; permite archivar con pendientes tras confirmación explícita, no los convierte en cero/aprobadas. Historial accesible; reapertura con motivo. No borrar por cambiar carrera. Exportación/backup y restauración según docs 06. Datos de prueba y cálculos verificables en fixtures.
