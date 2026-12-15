# Progreso de ATLAS

Rama de trabajo: `feat/atlas-mobile`, basada en el commit `95d23fec` de
`josiwav/Atlas`.

## Estado actual

- TASK-000 con pruebas de persistencia aprobadas en Linux. Fuente del PoC de Flutter, SQLite/Drift y copia local en
  `tool/preflight/`. Los fixtures son ficticios.
- TASK-001 con análisis y pruebas de Foundation aprobados en Linux. Base de aplicación, SQLite con migración de ajustes,
  apariencia del sistema/clara/oscura y pruebas en `app/`.
- TASK-002 con pruebas aprobadas en Linux. Perfil, programas y períodos
  editables, borrador de configuración, historial de intentos y preferencias
  de estudio. El cambio de contexto conserva los datos y separa los programas.
- TASK-003 parcial. Inicio, calendario semanal con excepciones, actividades,
  subtareas, historial de entrega, borradores, series divididas y bandeja de
  texto/documentos funcionan con SQLite. Los recordatorios de actividades y eventos
  pasan pruebas de permiso y reprogramación con un adaptador de pruebas.
  Quedan por validar permiso, aviso y cancelación en un móvil real.
- TASK-004 con pruebas en Linux. Esquemas por puntos, pesos y etiquetas, nota exacta,
  simulación de metas y correcciones anexadas al historial. Se verificaron
  T07, T08, T09, T09b, T10, T10b, la recuperación informativa, el vínculo
  evaluación–actividad y la retención al versionar.
- TASK-005 parcial. Biblioteca con importación local, deduplicación por
  SHA-256, versiones, búsqueda, vínculos y papelera recuperable. PROOF exige
  fuente, interpretación y evidencia antes de marcar. Queda validar
  los selectores y el visor nativos en dispositivo.
- TASK-006 parcial. ZIP lógico con manifiesto SHA-256, previsualización,
  ensayo en SQLite separada y reemplazo transaccional con copia anterior.
  Cierre/reapertura conservan el historial y CSV protege celdas de texto.
  Se comprobó interrupción forzada de una restauración en un proceso Linux.
  Falta reproducir cierre forzado y falta de espacio en móvil.
- TASK-007 parcial. Búsqueda global con acentos y filtro por tipo, apertura
  de resultados entre períodos sin cambiar el contexto activo y navegación
  adaptable a ancho de pantalla. Falta revisión visual y con lector de pantalla
  en los dispositivos de referencia.
- TASK-008 en curso. El candidato 1.0.0-beta.1 incorpora el flujo integral
  de configuración, materia, actividad, apariencia y búsqueda. La prueba
  pasó con widgets en Linux. Ejecución nativa en CI en validación.
- La imagen de desarrollo de Cirrus Labs contiene Flutter 3.44.0, Dart 3.12.0,
  JDK 21 y Android SDK 36. El commit Flutter coincide con el tag oficial.
- El proxy de esta instancia devuelve HTTP 403 al host de artefactos
  `storage.googleapis.com`. El borrador del entorno incluye una propuesta de
  acceso para instalar el SDK oficial. Linux carece de Xcode y de `/dev/kvm`.

El PoC aprobó 4 pruebas y la aplicación aprobó 27. Análisis estático sin
incidencias. Gradle instaló NDK 28.2 y Android SDK 35, pero el acceso a las
dependencias Maven del motor de Flutter en `storage.googleapis.com` devuelve
403. GitHub Actions generó el APK de 0.4.0 desde `7eb290c` (run
49592441880, artefacto 16904379144). El PR borrador #1 incorpora ejecución
en Android API 29 y un build/arranque de iOS en el simulador de macOS.
El corte 0.6.0 (run 49595146561) compiló y mostró la pantalla inicial en
Android API 29. El mismo corte compiló para simulador iOS e informó destino
mínimo 15.0. La beta en `f7f6fdd` pasó la inspección del manifiesto, el arranque y el
recorrido integral en API 29. Se generó el APK de depuración en la
[ejecución 49599841642](https://github.com/josiwav/Atlas/actions/runs/49599841642).
La aceptación mediante ejecución en iOS 15 sigue pendiente.

El siguiente paso es confirmar la compilación y el recorrido integral de beta en
Android API 29 e iOS, resolver cualquier fallo y registrar la evidencia.
