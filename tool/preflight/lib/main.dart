import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'probe_store.dart';

void main() {
  runApp(const ProbeApp());
}

Future<String> runProbe() async {
  final root = await getApplicationSupportDirectory();
  final directory = await root.createTemp('atlas-probe-');
  try {
    final file = File(p.join(directory.path, 'probe.sqlite'));
    final writer = ProbeStore(file);
    try {
      await writer.record(1, 'Seminario de ejemplo');
    } finally {
      await writer.close();
    }
    final reader = ProbeStore(file);
    late final String title;
    try {
      title = await reader.titleOf(1);
    } finally {
      await reader.close();
    }
    final files = ProbeFiles(directory);
    final data = utf8.encode(jsonEncode({'title': title}));
    final hash = await files.importFixture(Stream.value(data));
    final restored = files.readFixture(files.backupFixture(data));
    if (hash == null || utf8.decode(restored) != utf8.decode(data)) {
      throw StateError('La copia no conserva el fixture');
    }
    return '$title\nSQLite reabierta y copia verificada por SHA-256.';
  } finally {
    await directory.delete(recursive: true);
  }
}

class ProbeApp extends StatefulWidget {
  const ProbeApp({super.key});

  @override
  State<ProbeApp> createState() => _ProbeAppState();
}

class _ProbeAppState extends State<ProbeApp> {
  late final Future<String> result = runProbe();
  bool dark = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(colorSchemeSeed: const Color(0xff243b53)),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xffb3d8ff),
        brightness: Brightness.dark,
      ),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        appBar: AppBar(
          title: const Text('ATLAS · Prueba técnica'),
          actions: [
            IconButton(
              tooltip: dark ? 'Tema claro' : 'Tema oscuro',
              onPressed: () => setState(() => dark = !dark),
              icon: Icon(dark ? Icons.light_mode : Icons.dark_mode),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: FutureBuilder(
              future: result,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text('Falló la prueba técnica.');
                }
                return snapshot.hasData
                    ? Text(snapshot.requireData)
                    : const CircularProgressIndicator();
              },
            ),
          ),
        ),
      ),
    );
  }
}
