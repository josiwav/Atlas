# Decisiones de ingeniería

- **ADR-001, herramienta de desarrollo.** Flutter 3.44.0 y Dart 3.12.0 son las
  versiones de trabajo inicial. La prueba técnica usa SQLite a través de Drift,
  con `sqlite3` 3.5.2 por compatibilidad con el `meta` fijado por Flutter.
  El SDK oficial queda sujeto al acceso a su servidor de artefactos.
- **ADR-002, almacenamiento local.** Base SQLite en el directorio de soporte
  privado, claves foráneas y migraciones transaccionales. El identificador de
  aplicación es provisional. La verificación de iOS requiere Xcode.
- **Alcance.** La autorización de Josias extiende el trabajo por hitos hasta
  1.0.0. La aceptación, integración a main y publicación se mantienen como
  operaciones independientes.

El [registro del paquete](docs/product/docs/11_DECISIONS.md) conserva las
propuestas y decisiones de producto originales.
