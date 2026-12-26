import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/admin/data/repositories/supabase_admin_repository.dart';
import 'package:legal_link/features/admin/data/sources/supabase_admin_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/supabase_fixture.dart';

void main() {
  test('the admin queue uses the hosted timestamp and keeps partially available documents', () async {
    final fixture = SupabaseFixture((request) async {
      final uri = request.url;
      if (uri.path == '/rest/v1/advocates') {
        expect(uri.queryParameters['select'], contains('created_at'));
        expect(uri.queryParameters['select'], isNot(contains('submitted_at')));
        expect(uri.queryParameters['order'], startsWith('created_at.asc'));
        return [
          {
            'profile_id': 'advocate-id',
            'verification': 'pending',
            'created_at': '2026-12-26T12:00:00Z',
            'nid_url': 'advocate-id/nid.png',
            'sanad_url': 'advocate-id/sanad.png',
            'profiles': {'full_name': 'Test Advocate', 'phone': null},
          },
        ];
      }
      if (uri.path.endsWith('/sanad.png')) {
        return {
          'signedURL': '/object/sign/sanad/advocate-id/sanad.png?token=local',
        };
      }
      if (uri.path.endsWith('/nid.png')) {
        throw const StorageException('Preview temporarily unavailable');
      }
      fail('Unexpected request path: ${uri.path}');
    });
    addTearDown(fixture.client.dispose);
    await fixture.signIn(role: 'admin');
    final repository = SupabaseAdminRepository(
      dataSource: SupabaseAdminDataSource(client: fixture.client),
    );

    final item = (await repository.getAdvocates()).single;

    expect(item.fullName, 'Test Advocate');
    expect(item.status.isPending, isTrue);
    expect(item.submittedAt, DateTime.utc(2026, 12, 26, 12));
    expect(item.sanadSignedUrl, endsWith('sanad.png?token=local'));
    expect(item.nidUrl, 'advocate-id/nid.png');
    expect(item.nidSignedUrl, isNull);
  });
}
