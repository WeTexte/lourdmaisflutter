import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'database/database_helper.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialisation SQLite pour les plateformes desktop
  if (Platform.isWindows ||
      Platform.isLinux ||
      Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  try {
    debugPrint('Initialisation SQLite...');

    final db = await DatabaseHelper.instance.database;

    debugPrint('SQLite ouverte : ${db.isOpen}');

    runApp(const NodeDatabaseApp());
  } catch (e, stack) {
    debugPrint('ERREUR SQLITE : $e');
    debugPrint('$stack');

    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text('Erreur SQLite : $e'),
          ),
        ),
      ),
    );
  }
}


class NodeDatabaseApp extends StatelessWidget {
  const NodeDatabaseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Node Database Manager',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
      ),
      home: const DatabaseScreen(),
    );
  }
}

class DatabaseScreen extends StatefulWidget {
  const DatabaseScreen({super.key});

  @override
  State<DatabaseScreen> createState() => _DatabaseScreenState();
}

class _DatabaseScreenState extends State<DatabaseScreen> {
  String selectedTable = 'USER';

  final db = DatabaseHelper.instance;

  final Map<String, List<String>> primaryKeys = {
    'USER': ['user_uuid'],
    'CHANNEL': ['channel_id'],
    'TAG': ['tag_id'],
    'MESSAGE': ['message_id'],
    'USER_TAG': ['user_uuid', 'tag_id'],
    'CHANNEL_TAG': ['channel_id', 'tag_id'],
  };

  late Future<List<Map<String, dynamic>>> recordsFuture;

  @override
  void initState() {
    super.initState();
    recordsFuture = db.getAll(selectedTable);
  }

  void refresh() {
    setState(() {
      recordsFuture = db.getAll(selectedTable);
    });
  }

  Future<void> editRecord(
    Map<String, dynamic>? record,
  ) async {
    final controller = TextEditingController(
      text: record == null
          ? '{\n  \n}'
          : const JsonEncoder.withIndent('  ').convert(record),
    );

    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(record == null ? 'Ajouter' : 'Modifier'),
        content: SizedBox(
          width: 400,
          child: TextField(
            controller: controller,
            maxLines: 14,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'JSON',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context, controller.text);
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );

    if (result == null) return;

    try {
      final data = Map<String, dynamic>.from(
        jsonDecode(result) as Map,
      );

      if (record == null) {
        await db.insert(selectedTable, data);
      } else {
        final keys = primaryKeys[selectedTable]!;

        final where = keys.map((k) => '"$k" = ?').join(' AND ');
        final args = keys.map((k) => record[k]).toList();

        for (final key in keys) {
          if (data[key] != record[key]) {
            throw Exception('Modification de clé primaire interdite');
          }
        }

        await db.update(
          selectedTable,
          data,
          where,
          args,
        );
      }

       refresh();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e')),
      );
    }
  }

  Future<void> deleteRecord(Map<String, dynamic> record) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer'),
        content: const Text('Confirmer la suppression ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final keys = primaryKeys[selectedTable]!;

    final where = keys.map((k) => '"$k" = ?').join(' AND ');
    final args = keys.map((k) => record[k]).toList();

    try {
      await db.delete(selectedTable, where, args);
       refresh();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Node Database Manager'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: refresh,
          ),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: Colors.indigo),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(Icons.storage, color: Colors.white, size: 36),
                  SizedBox(height: 10),
                  Text(
                    'SQLite Manager',
                    style: TextStyle(color: Colors.white, fontSize: 20),
                  ),
                ],
              ),
            ),
            for (final table in DatabaseHelper.tables)
              ListTile(
                leading: const Icon(Icons.table_chart),
                title: Text(table),
                selected: selectedTable == table,
                onTap: () {
  setState(() {
    selectedTable = table;
    recordsFuture = db.getAll(table);
  });
  Navigator.pop(context);
},
              ),
          ],
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: recordsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Erreur : ${snapshot.error}'));
          }

          final rows = snapshot.data ?? [];

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      selectedTable,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Chip(label: Text('${rows.length} lignes')),
                  ],
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? const Center(child: Text('Aucun enregistrement'))
                    : ListView.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, index) {
                          final record = rows[index];

                          return Card(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            child: ListTile(
                              title: Text(
                                record.entries
                                    .take(2)
                                    .map((e) => '${e.key}: ${e.value}')
                                    .join(' | '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                const JsonEncoder.withIndent(' ')
                                    .convert(record),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => editRecord(record),
                              trailing: IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                                onPressed: () => deleteRecord(record),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editRecord(null),
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
    );
  }
}