# ADR-001 · Toolchain móvil

Estado: selección provisional para desarrollo. Los mínimos de plataforma quedan
pendientes de comprobación en dispositivo.

| Componente | Versión | Licencia |
| --- | --- | --- |
| Flutter y Dart | 3.44.0 y 3.12.0 | BSD-3-Clause |
| Drift | 2.36.0 | MIT |
| sqlite3 (paquete Dart) | 3.5.2 | MIT |
| SQLite (motor) | Binario seleccionado por el hook de sqlite3 | Dominio público |
| path y path_provider | 1.9.1 y 2.1.6 | BSD-3-Clause |
| archive | 4.7.1 | MIT |
| timezone | 0.11.2 | BSD-2-Clause |
| flutter_timezone | 5.1.1 | Apache-2.0 |
| flutter_local_notifications | 22.1.0 | BSD-3-Clause |
| file_picker | 13.6.3 | MIT |
| open_filex | 5.0.0 | BSD-3-Clause |
| crypto | 3.0.8 | BSD-3-Clause |

El tag oficial de Flutter para 3.44.0 apunta a
`559ffa3f75e7402d65a8def9c28389a9b2e6fe42`. Esta instancia usa una imagen
de desarrollo de Cirrus Labs fijada por digest
`sha256:46691e311715845de03a3ba4753a475476936805b29431b1f00f1816981033f8`.
Las dependencias transitivas están en los lockfiles de cada proyecto. sqlite3
3.9.3 requiere una versión de `meta` superior a la fijada por este Flutter.
La versión 3.5.2 satisface el rango requerido por Drift.

Usar SQL explícito a través de Drift permite revisar las restricciones y las
migraciones sin incorporar generación de código ni dependencias adicionales.
El directorio privado de soporte se obtiene a través del plugin path_provider.

La pantalla Apariencia permite abrir los avisos de licencia que Flutter recopila en el artefacto.
