import 'package:legal_link/shared/widgets/loading_metaphor.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:legal_link/core/ordered_query.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CasePicker extends StatefulWidget {
  const CasePicker({super.key, this.checklist = false, this.target});
  final bool checklist;
  final String? target;

  @override
  State<CasePicker> createState() => _CasePickerState();
}

class _CasePickerState extends State<CasePicker> {
  late Future<List> _cases = _load();
  bool _offline = false;

  Future<List> _load() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser!.id;
    final box = Hive.box<dynamic>('cache_box');
    final key = 'case-list:$user';
    try {
      final rows = await client
          .from('cases')
          .select('id, case_number, case_type')
          .or('client_id.eq.$user,advocate_id.eq.$user')
          .orderBy('updated_at.desc')
          .timeout(const Duration(seconds: 12));
      await box.put(key, rows);
      _offline = false;
      return rows;
    } catch (error) {
      if (error is! TimeoutException && error is! http.ClientException) rethrow;
      final cached = box.get(key);
      if (cached == null) rethrow;
      _offline = true;
      return cached as List;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('মামলা নির্বাচন করুন')),
    body: FutureBuilder<List>(
      future: _cases,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: GavelBreathingRingLoader());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {
                _cases = _load();
              }),
              child: const Text('মামলা লোড হয়নি। আবার চেষ্টা করুন'),
            ),
          );
        }
        final cases = snapshot.requireData;
        if (cases.isEmpty) return const Center(child: Text('কোনো মামলা নেই'));
        return ListView(
          children: [
            if (_offline)
              const ListTile(title: Text('সংরক্ষিত তথ্য দেখানো হচ্ছে')),
            for (final row in cases)
              ListTile(
                title: Text(row['case_number'] ?? row['case_type']),
                subtitle: Text(row['id']),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(_destinationFor(row['id'] as String)),
              ),
          ],
        );
      },
    ),
  );

  String _destinationFor(String id) {
    final encoded = Uri.encodeComponent(id);
    return switch (widget.target) {
      'invoices' => '/invoices?caseId=$encoded',
      'hearing-log' => '/cases/$encoded/hearings/new',
      'checklist' => '/cases/$encoded/checklist',
      _ => '/cases/$encoded${widget.checklist ? "/checklist" : ""}',
    };
  }
}
