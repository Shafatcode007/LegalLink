import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/core/ordered_query.dart';
import 'package:legal_link/features/admin/data/repositories/supabase_admin_workspace.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/supabase_advocate_discovery_repository.dart';
import 'package:legal_link/features/cases/data/repositories/supabase_case_repository.dart';
import 'package:legal_link/features/sos/data/sos_channel_hub.dart';
import 'package:legal_link/features/sos/data/supabase_client_sos_repository.dart';
import 'package:legal_link/features/sos/data/supabase_sos_channel_opener.dart';

import '../support/supabase_fixture.dart';

const _caseId = '33333333-3333-3333-3333-333333333301';

void main() {
  late SupabaseFixture fixture;
  setUp(() async {
    fixture = SupabaseFixture((_) async => <Object>[]);
    await fixture.signIn();
  });
  tearDown(() => fixture.client.dispose());

  String? order() => fixture.requests.last.url.queryParameters['order'];

  test('orderBy sends the terms unchanged', () async {
    await fixture.client.from('t').select().orderBy('a.desc,b.asc').limit(1);
    expect(order(), 'a.desc,b.asc');
    await fixture.client.from('t').select().orderBy('a.asc');
    expect(order(), 'a.asc');
  });

  test('repositories never send a nulls suffix', () async {
    final admin = SupabaseAdminWorkspace(fixture.client);
    await admin.notices(sent: true, page: 0);
    expect(order(), 'created_at.desc,id.desc');

    await SupabaseCaseRepository(fixture.client)
        .listCaseAdvocateHistory(_caseId);
    expect(order(), 'created_at.desc');

    await SupabaseAdvocateDiscoveryRepository(fixture.client)
        .listUnassignedClientCases();
    expect(order(), 'created_at.desc');

    await fixture.signIn(role: 'client');
    final sos = SupabaseClientSosRepository(
      fixture.client,
      hub: SosChannelHub(SupabaseSosChannelOpener(fixture.client)),
    );
    expect(await sos.currentOpen(), isNull);
    expect(order(), 'created_at.desc');
  });
}
