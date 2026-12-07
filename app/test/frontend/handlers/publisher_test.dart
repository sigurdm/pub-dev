// Copyright (c) 2019, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:clock/clock.dart';
import 'package:pub_dev/account/auth_provider.dart';
import 'package:pub_dev/fake/backend/fake_auth_provider.dart';
import 'package:pub_dev/package/backend.dart';
import 'package:pub_dev/package/models.dart';
import 'package:pub_dev/publisher/backend.dart';
import 'package:pub_dev/shared/datastore.dart';
import 'package:pub_dev/tool/test_profile/models.dart';
import 'package:test/test.dart';

import '../../shared/handlers_test_utils.dart';
import '../../shared/test_models.dart';
import '../../shared/test_services.dart';
import '_utils.dart';

void main() {
  group('account handlers tests', () {
    // TODO: add test for /create-publisher page
    // TODO: add test for POST /api/publisher/<publisherId> API calls
    // TODO: add test for GET /api/publisher/<publisherId> API calls
    // TODO: add test for PUT /api/publisher/<publisherId> API calls
    // TODO: add test for POST /api/publisher/<publisherId>/invite-member API calls
    // TODO: add test for GET /api/publisher/<publisherId>/members API calls
    // TODO: add test for GET /api/publisher/<publisherId>/members/<userId> API calls
    // TODO: add test for PUT /api/publisher/<publisherId>/members/<userId> API calls
    // TODO: add test for DELETE /api/publisher/<publisherId>/members/<userId> API calls

    testWithProfile(
      'publisher redirect',
      fn: () async {
        await expectRedirectResponse(
          await issueGet('/publishers/example.com'),
          '/publishers/example.com/packages',
        );
      },
    );

    testWithProfile(
      'publisher does not exists',
      fn: () async {
        await expectHtmlResponse(
          await issueGet('/publishers/no-such-publisher.com/packages'),
          status: 404,
        );
      },
    );

    testWithProfile(
      'publisher is moderated',
      fn: () async {
        await publisherBackend.setPublisherModerated(
          'example.com',
          isModerated: true,
        );
        await purgePublisherCache('example.com');
        await expectHtmlResponse(
          await issueGet('/publishers/example.com/packages'),
          status: 404,
        );
        await expectHtmlResponse(
          await issueGet('/publishers'),
          absent: ['example.com'],
        );
      },
    );

    testWithProfile(
      'publisher package with text search',
      fn: () async {
        await expectRedirectResponse(
          await issueGet('/publishers/example.com/packages?q=n'),
          '/packages?q=publisher%3Aexample.com+n',
        );
      },
    );

    testWithProfile(
      'publisher package with tag search',
      fn: () async {
        await expectRedirectResponse(
          await issueGet('/publishers/example.com/packages?q=sdk:dart'),
          '/packages?q=sdk%3Adart+publisher%3Aexample.com',
        );
      },
    );

    testWithProfile(
      'publisher packages with pagination',
      fn: () async {
        await expectRedirectResponse(
          await issueGet('/publishers/example.com/packages?page=2'),
          '/packages?q=publisher%3Aexample.com&page=2',
        );
      },
    );

    testWithProfile(
      'publisher packages with sort order',
      fn: () async {
        await expectRedirectResponse(
          await issueGet('/publishers/example.com/packages?sort=updated'),
          '/packages?q=publisher%3Aexample.com&sort=updated',
        );
      },
    );

    testWithProfile(
      'simple publisher packages',
      fn: () async {
        await expectHtmlResponse(
          await issueGet('/publishers/example.com/packages'),
          present: ['/packages/neon'],
          absent: ['/packages/oxygen'],
        );
      },
    );

    testWithProfile(
      'unlisted packages',
      testProfile: TestProfile(
        generatedPackages: [
          GeneratedTestPackage(name: 'pkg_a', publisher: 'example.com'),
          GeneratedTestPackage(
            name: 'pkg_b',
            publisher: 'example.com',
            isUnlisted: true,
          ),
        ],
        defaultUser: 'admin@pub.dev',
      ),
      fn: () async {
        await expectHtmlResponse(
          await issueGet('/publishers/example.com/packages'),
          present: ['/packages/pkg_a'],
          absent: ['/packages/pkg_b'],
        );

        await expectHtmlResponse(
          await issueGet('/publishers/example.com/unlisted-packages'),
          present: ['/packages/pkg_b'],
          absent: ['/packages/pkg_a'],
        );
      },
    );

    testWithProfile(
      'publisher admin page delete button disabled when publisher has packages',
      fn: () async {
        final cookies = await acquireSessionCookies('admin@pub.dev');
        await expectHtmlResponse(
          await issueGet(
            '/publishers/example.com/admin',
            headers: {'cookie': cookies},
          ),
          present: [
            '<h2>Delete publisher</h2>',
            'This publisher cannot be deleted because it owns packages.',
            'To transfer a package out of this publisher',
            'href="/create-publisher"',
            'Packages currently owned by this publisher:',
            'href="/packages/neon"',
            'href="/packages/neon/admin"',
            'id="-publisher-delete-button"',
            'disabled="disabled"',
          ],
          absent: [
            'And more packages.',
            'Moderated or deleted packages cannot be transferred',
          ],
        );
      },
    );

    testWithProfile(
      'publisher admin page lists unlisted, discontinued, and moderated packages',
      testProfile: TestProfile(
        generatedPackages: [
          GeneratedTestPackage(name: 'pkg_active', publisher: 'example.com'),
          GeneratedTestPackage(
            name: 'pkg_discontinued',
            publisher: 'example.com',
            isDiscontinued: true,
          ),
          GeneratedTestPackage(
            name: 'pkg_unlisted',
            publisher: 'example.com',
            isUnlisted: true,
          ),
          GeneratedTestPackage(name: 'pkg_moderated', publisher: 'example.com'),
        ],
        defaultUser: 'admin@pub.dev',
      ),
      fn: () async {
        final moderated = await dbService.lookupValue<Package>(
          dbService.emptyKey.append(Package, id: 'pkg_moderated'),
        );
        moderated.updateIsModerated(isModerated: true);
        await dbService.commit(inserts: [moderated]);
        await packageBackend.mirrorPackageToSql(moderated);

        final cookies = await acquireSessionCookies('admin@pub.dev');
        await expectHtmlResponse(
          await issueGet(
            '/publishers/example.com/admin',
            headers: {'cookie': cookies},
          ),
          present: [
            '<li><a href="/packages/pkg_active">pkg_active</a> — <a href="/packages/pkg_active/admin">Admin</a></li>',
            '<li><a href="/packages/pkg_discontinued">pkg_discontinued</a> (discontinued) — <a href="/packages/pkg_discontinued/admin">Admin</a></li>',
            '<li><code>pkg_moderated</code> (moderated)</li>',
            '<li><a href="/packages/pkg_unlisted">pkg_unlisted</a> (unlisted) — <a href="/packages/pkg_unlisted/admin">Admin</a></li>',
            'Moderated packages cannot be transferred by publisher members. Appeal the moderation decision or contact pub.dev support if you need assistance.',
          ],
          absent: [
            'href="/packages/pkg_moderated/admin"',
            'Wait for moderation or deletion to complete',
          ],
        );
      },
    );

    testWithProfile(
      'publisher admin page caps listed packages and shows view all link',
      testProfile: TestProfile(
        generatedPackages: [
          for (var i = 1; i <= 21; i++)
            GeneratedTestPackage(
              name: 'pkg_${i.toString().padLeft(2, '0')}',
              publisher: 'example.com',
            ),
        ],
        defaultUser: 'admin@pub.dev',
      ),
      fn: () async {
        final cookies = await acquireSessionCookies('admin@pub.dev');
        final body = await expectHtmlResponse(
          await issueGet(
            '/publishers/example.com/admin',
            headers: {'cookie': cookies},
          ),
          present: [
            'And more packages.',
            'href="/packages?q=publisher%3Aexample.com+show%3Ahidden"',
          ],
        );
        final listedPackages = RegExp(
          r'href="/packages/pkg_\d\d/admin"',
        ).allMatches(body);
        expect(listedPackages.length, 20);
      },
    );

    testWithProfile(
      'publisher admin page delete button enabled when publisher is empty',
      testProfile: TestProfile(
        generatedPackages: [],
        publishers: [
          TestPublisher(
            name: 'verified.com',
            members: [TestMember(email: 'admin@pub.dev', role: 'admin')],
          ),
        ],
        defaultUser: 'admin@pub.dev',
      ),
      fn: () async {
        final cookies = await acquireSessionCookies('admin@pub.dev');
        await expectHtmlResponse(
          await issueGet(
            '/publishers/verified.com/admin',
            headers: {'cookie': cookies},
          ),
          present: [
            '<h2>Delete publisher</h2>',
            'Deleting this publisher will permanently remove it and all its member associations.',
            'id="-publisher-delete-button"',
          ],
          absent: [
            'This publisher cannot be deleted because it owns packages.',
            'To transfer a package out of this publisher',
            'Packages currently owned by this publisher:',
            'disabled="disabled"',
          ],
        );
      },
    );

    testWithProfile(
      'publisher admin page note for admin-deleted packages',
      testProfile: TestProfile(
        generatedPackages: [
          GeneratedTestPackage(name: 'pkg_deleted', publisher: 'example.com'),
        ],
        defaultUser: 'admin@pub.dev',
      ),
      fn: () async {
        final deleted = await dbService.lookupValue<Package>(
          dbService.emptyKey.append(Package, id: 'pkg_deleted'),
        );
        deleted.isAdminDeleted = true;
        deleted.adminDeletedAt = clock.now().toUtc();
        deleted.updated = clock.now().toUtc();
        await dbService.commit(inserts: [deleted]);
        await packageBackend.mirrorPackageToSql(deleted);

        final cookies = await acquireSessionCookies('admin@pub.dev');
        await expectHtmlResponse(
          await issueGet(
            '/publishers/example.com/admin',
            headers: {'cookie': cookies},
          ),
          present: [
            '<li><code>pkg_deleted</code> (deleted)</li>',
            'Deleted packages cannot be transferred by publisher members and are permanently purged after about two months. Contact pub.dev support if you need assistance.',
          ],
          absent: ['href="/packages/pkg_deleted/admin"'],
        );
      },
    );

    testWithProfile(
      'publisher activity log hides records from before re-registration',
      testProfile: TestProfile(
        generatedPackages: [],
        publishers: [
          TestPublisher(
            name: 'verified.com',
            members: [TestMember(email: 'admin@pub.dev', role: 'admin')],
          ),
        ],
        defaultUser: 'admin@pub.dev',
      ),
      fn: () async {
        final adminClient = await createFakeAuthPubApiClient(
          email: adminAtPubDevEmail,
        );
        await adminClient.deletePublisher('verified.com');

        final newOwnerClient = await createFakeAuthPubApiClient(
          email: userAtPubDevEmail,
          scopes: [webmasterScope],
        );
        await newOwnerClient.createPublisher('verified.com');

        final cookies = await acquireSessionCookies('user@pub.dev');
        await expectHtmlResponse(
          await issueGet(
            '/publishers/verified.com/activity-log',
            headers: {'cookie': cookies},
          ),
          present: ['<code>user@pub.dev</code> created publisher'],
          absent: ['admin@pub.dev', 'deleted publisher'],
        );
      },
    );
  });
}
