# Sistema de diseño · Cartografía editorial (propuesta v0.1)
**Estado:** propuesta visual de Dirección basada en UX-001, no diseño validado por usuarios ni identidad comercial aprobada. Recursos SVG originales incluidos, nombre provisional. Codex usa tokens como baseline interna, no publica marca sin revisión.

## Identidad
ATLAS: monograma A abstracto con trayectoria y punto de orientación. Sin brújula literal/GPS. Wordmark de texto en peso alto y tracking moderado, título «Tu aprendizaje, tu recorrido». Logotipo candidato en `design/assets/atlas_mark.svg`, variantes claras/oscuras y app icon conceptual. Evitar brillos, gradientes ornamentales, sombras innecesarias, colores por materia como único indicador. Alternativas de marca I-B Cuaderno contemporáneo e I-C Instrumento académico siguen en UX-001; esta entrega materializa I-A, no afirma haber probado las tres.

## Tokens y componentes
`design/tokens.json` es fuente de valores exactos exploratorios, adaptados de UX-001 (contrastes recalculables). Claro canvas #F7F8FA, panel #FFFFFF, texto #202A35, secundario #526477, acción #243B53, foco alto contraste; oscuro canvas #111820, panel #1B2632, texto #F7F8FA, secundario #ABB9C8, acción #B3D8FF. Ámbar #D9A441 decorativo o fondo con texto azul (nunca texto esencial sobre fondo claro). Estados warning/success/error semánticos con icono+texto. El contraste de texto normal objetivo >=4.5:1 y elementos esenciales no textuales >=3:1 según aplicabilidad; no declarar conformidad por paleta.

Tipografía: sistema (Android Roboto, iOS SF del SO), no distribuir fuentes. Pesos 400/500/600/700, números tabulares si disponible. Display 30/36, h1 26/32, h2 19/26, body 16/24, label 14/20, caption 12/18 (usar texto ampliable). No truncar datos críticos; tamaños adaptables a 200% objetivo. Espaciado 4/8/12/16/24/32 dp, márgenes 20 compacto, 24 ancho. Radio panel 16, control 12, pill 999; borde 1 dp, separación y jerarquía sin sombra pesada. Área táctil >=48 dp como objetivo común Android/iOS, no reducir por icono 24 dp. SafeArea dinámica. Altura barra inferior contenido >=64 + inset, no hardcode alto de dispositivo. Grid de una columna compacto, rail/lista detalle ancho según contenido. Foco visible con contorno doble si superficie primaria.

| Componente | Uso, variantes, interacción |
|---|---|
| ContextSelector | Programa/período, selector modal, etiqueta visible; sin selección estado vacío; no cambiar sin anunciar |
| PrimaryButton | Fondo action, onPrimary; min48, normal/pressed/focus/loading/disabled; deshabilitado solo con razón, spinner con label |
| Secondary / danger | Borde/acción textual; danger usa error con texto; confirmación para irreversible, focus claro |
| BottomNav / Rail | Cuatro destinos icono+label; seleccionado fondo tonal y texto, no solo color; conservar pila/scroll, back plataforma |
| SegmentControl | Calendario/Actividades; estado seleccionado semántico; ancho flexible, desplazamiento si necesario |
| ActivityRow | Título, materia, fecha/sin fecha, badge de trabajo/entrega relevante; abre detalle; estado no editable por tocar badge |
| EventRow | Hora/fecha, título y tipo, conflicto indicado; no ocultar excepciones |
| GradeSummary | Acumulado, rendimiento y cobertura independientes, tabla por componente; null/incomplete explícito; simulación separada |
| FileRow | Tipo/nombre/tamaño/versión, origen y vínculos; abrir/menú; estado no disponible, papelera |
| Field | Label persistente, valor, ayuda/error, teclado apropiado; no usar placeholder como label único; preserve borrador |
| Banner / Empty | Mensaje accionable, severidad con texto/icono, una acción principal; sin métricas inventadas |
| Modal / sheet | Título, consecuencia, cancelar, acción explícita; safe area, scroll, focus return, keyboard |
| Progress | Determinado si se conoce, indeterminado honesto, texto de fase, cancelar seguro |
| Checkbox/requirement | Estado accesible, obligatorio/opcional/duda, fuente, evidencia; marca manual no equivalencia oficial |

## Comportamiento y QA
ThemeData/ColorScheme + ThemeExtension para tokens semánticos; usar `MediaQuery` text scale y SafeArea, evitar tamaño fijo de texto. Iconos Material/Cupertino apropiados o SVG originales, respetar licencia; etiqueta para lector de pantalla (TalkBack/VoiceOver), foco lógico y no depender de gesto. Verificar texto y controles en fondo claro/oscuro, estados pressed/focus/error, tamaños compactos/landscape, contraste en composiciones reales. No usar status bar ficticia dibujada en producción; adaptar system overlay. Revisar icono a 48/64/1024 y generar formatos nativos tras aprobación (sin usar SVG como app icon de tienda directamente). Variantes de pantalla, tokens y rutas están en prototipo/PNG; muestras ficticias, datos reales provienen de repositorios. No usar este HTML como WebView.
