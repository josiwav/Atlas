# Decisiones de ingeniería

- **ADR-001, herramienta de desarrollo.** Flutter 3.44.0 y Dart 3.12.0 son las
  versiones de trabajo inicial. La prueba técnica usa SQLite a través de Drift,
  con `sqlite3` 3.5.2 por compatibilidad con el `meta` fijado por Flutter.
  El SDK oficial queda sujeto al acceso a su servidor de artefactos.
- **ADR-002, almacenamiento local.** Base SQLite en el directorio de soporte
  privado, claves foráneas y migraciones transaccionales. El identificador de
  aplicación es provisional. La verificación de iOS requiere Xcode.
- **ADR-003, copia portable inicial.** El ZIP lógico v1 usa entradas sin
  compresión, con límites de 256 MiB por ZIP, 100 MiB por archivo y 8 MiB para
  JSON de datos. Se valida el directorio ZIP, el manifiesto y SHA-256, y se
  ensaya el conjunto en una SQLite separada. Los blobs se copian antes de
  reemplazar los registros en una transacción con el journal de SQLite.
  Se conserva el ZIP verificado anterior y los blobs previos. La restauración
  solo admite el esquema actual hasta definir migraciones de copias anteriores.
- **ADR-004, notificaciones.** El plugin queda fijado en 22.1.0, compatible
  con compileSdk 36. La versión 23.2.0 requiere compileSdk 37 y AGP 9.1.1.
  Android programa avisos inexactos y no solicita el permiso de alarmas
  exactas. La compilación iOS del candidato usa versión de bundle numérica.
- **Alcance.** La autorización de Josias extiende el trabajo por hitos hasta
  1.0.0. La aceptación, integración a main y publicación se mantienen como
  operaciones independientes.

El [registro del paquete](docs/product/docs/11_DECISIONS.md) conserva las
propuestas y decisiones de producto originales.
