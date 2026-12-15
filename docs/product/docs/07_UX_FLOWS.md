# UX · mapa de pantallas y comportamiento
Diseño recomendado para Android+iOS (sustituye layout Windows previo). Basado en UX-001: N-A refinado; N-C (Actividades como quinto destino) retador a validar. Cartografía editorial candidata. El prototipo `design/PROTOTIPO.html` contiene navegación demostrativa y datos ficticios; no está conectado a BD, no es código Flutter ni prueba de usabilidad. Capturas en `design/screens/`. El orden de desarrollo no es el orden de la galería.

## Navegación
Barra inferior etiquetada Inicio / Agenda / Materias / Biblioteca; Agenda tiene Calendario y Actividades, incluidas sin fecha. Selector de programa/período persistente donde relevante, filtros explícitos. Buscar, perfil/ajustes y captura global cuando se implementen. Trayectoria desde Materias; PROOF desde detalle de actividad; notas desde materia y enlace contextual. En ancho >=600 dp (hipótesis, probar texto/landscape) considerar rail y lista/detalle; no solo ampliar fuente. SafeArea, teclado, barras de sistema, gestos atrás de Android e iOS; preservar filtro/scroll/borrador y no bloquear back sin motivo. En iOS usar pickers/diálogos nativos cuando corresponda. No imitar status bar de mockups como UI de app.

| Pantalla ID / imagen | Entrada/acciones principales | Datos/estados / hito |
|---|---|---|
| S00 Bienvenida | Empezar → S01; recuperar borrador | 0.2; sin cuenta ni permiso inicial |
| S01 Configuración | Nombre libre, período/rango, guardar borrador, continuar a crear materia o Inicio | 0.2; error de rango y campos opcionales, fechas no inventadas |
| S02 Inicio | Contexto, hoy, próximas entregas, tareas sin fecha, pendientes de nota, crear | 0.3/0.4; vacío horario vs no hay clase, vencidas prioritarias |
| S03 Agenda | Tabs Calendario/Actividades; semana/lista; evento y filtros | 0.3; conflicto, fecha real, sin fecha fuera de calendario |
| S04 Actividades | Todas/abiertas/entregadas/sin fecha; abrir/editor | 0.3; estados de trabajo/entrega separados, filtro sin resultado |
| S05 Materias | Lista inscripciones, añadir, contexto/Trayectoria | 0.2; historial, estados, no nota inventada |
| S06 Detalle materia | Horarios, actividades, notas, archivos, editar | 0.2–0.5; mostrar solo secciones implementadas |
| S07 Actividad | Instrucciones, estados, guía/versiones, checklist si PROOF, registrar entrega | 0.3/0.5; devuelta, cancelada, vencida derivada |
| S08 Editor | Título/materia, fecha opcional, instrucciones, adjunto cuando disponible, opciones | 0.3/0.5; validación, conservar borrador y confirmar salida si cambios |
| S09 Calificaciones | Acumulado, rendimiento, cobertura, filas de evaluación, registro, simulación | 0.4; T07/08/09/10, incomplete, cero |
| S10 Biblioteca | Buscar nombre/etiqueta, abrir archivo, importar, detalle y vínculos | 0.5; permiso, falta app compatible, papelera, error espacio |
| S11 PROOF | Desde actividad; confirmar requisito/fuente, evidencia y revisión manual | 0.5 piloto; obligatorio/opcional/duda, no garantía |
| S12 Bandeja | Capturar texto/archivo, clasificar en actividad/evento/documento | 0.3/0.5; sin materia válida, preserve original |
| S13 Datos y ajustes | Apariencia/idioma, copia, restauración, exportación, contexto | 0.1 tema; 0.6 datos; estados de copia real, permiso y error |
| S14 Trayectoria | Períodos, intentos, cierre y archivados | 0.2/0.6; revisión de pendientes y confirmación |
| S15 Búsqueda | Resultados por tipo y contexto, abrir detalle | 0.5/0.7; vacío, datos parciales, archivo archivado |

## Flujos principales
1. Onboarding: S00→S01 (nombre/período válido o borrador)→ añadir inscripción mínima→ S02. Métodos/turno/modalidad/disponibilidad se editan en perfil sin imponer siete etapas. Si no hay inscripción, ofrecer crearla antes de guardar actividad; captura en Bandeja si está disponible. No obligar notificaciones al primer uso.
2. Captura: acción Crear (sheet con actividad/evento/captura según hito)→ S08→ validar título/inscripción→ guardar→ volver conservando contexto. Desde archivo compartido si adaptador disponible o selector, copiar a staging → Bandeja → clasificar/vincular → S07. Fallo conserva texto/original. Sin fecha no aparece como vencida. Entrega: confirmar registro manual, timestamp, adjunto/nota opcionales, no envío real; devolución/reentrega preservan historial.
3. Agenda: S03→ semana/lista→ evento→ editar fecha/recurrencia, confirmar alcance de excepción; conflicto explicado. S04 lista sin fecha. Selección de otro programa no altera datos ni filtros silenciosamente.
4. Notas: S06→S09→ configurar esquema→ registrar nota o pendiente→ guardar/desglose; simulación separada, no muta datos. Mostrar S50/P100, rendimiento83.33%, cobertura60%; no «nota final» hasta completo. Registro cero es válido. Cambio de regla versionado con confirmación.
5. Biblioteca/PROOF: S10→ documento/versión→ vincular/quitar vínculo→ S07→ S11→ requisito y locator→ confirmar interpretación→ asociar evidencia→ marcar revisión. Sin PROOF disponible no mostrar tab vacío; instrucciones y adjuntos siguen útiles. Marcar checklist no califica trabajo.
6. Cierre: Materias→S14→ seleccionar período→ revisar notas/tareas/archivos→ confirmación archivado; permitir cancelar, acceso histórico. Datos: S13→ crear copia→ selector/compartir→ estado; restaurar→ previsualizar→ copia previa→ confirmar→ validar/reemplazar→ resultado; falla no destruye datos previos.

## Estados obligatorios
Vacío (sin datos vs filtro), carga (progreso real o indeterminado), error accionable con reintento, offline sin alerta molesta para funciones locales, datos incompletos, permiso denegado con alternativa, archivo archivado, confirmación destructiva/undo si reversible, fallo de guardado conserva borrador. No usar color solo, no mostrar éxito sin persistencia. Texto español claro, no culpabilizante. Tareas futuras no visibles como botones muertos. A11/A12/A13/A14 no se colocan en navegación hasta hito autorizado.

## Evaluación y handoff
UX-001 AC-UX01–09 como criterios, docs 10 mapea pruebas. Probar N-A vs N-C con localizar actividad sin fecha, notas, archivos y contexto. Probar flujo básico frente a PROOF manual, onboarding progresivo frente a completo. No declarar preferencia/eficacia sin usuarios. Revisar capturas reales por plataforma antes de release. PNG es referencia de jerarquía y composición; no calcar coordenadas, adaptar a ancho/escala/safe area. Los controles de demo pueden navegar o simular estado, no representan funciones implementadas. Ver tokens y design system.
