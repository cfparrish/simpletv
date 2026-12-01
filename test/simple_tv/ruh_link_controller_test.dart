// WHAT: the link screen's state machine over a scripted client: a code is
// shown and polled on the server's interval; approval hands the secret and
// name over once; an expired code (server-side or by lifetime) is replaced;
// a throttled start waits exactly retry_after; failures are recoverable.
// WHY: the viewer sees only a code and a spinner; everything that can go
// wrong between the TV and the phone has to resolve itself here.
// USED BY: lib/simple_tv/ruh/ruh_link_controller.dart,
// lib/simple_tv/presentation/settings_screen.dart (RuhLinkPage).

import 'package:simple_tv_launcher/simple_tv/ruh/ruh_client.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_link_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ruh_test_support.dart';

void main() {
  // testWidgets gives the controller's timers a fake clock that tester.pump
  // advances; no widget is built.
  testWidgets('pending then approved stores the secret and the name',
      (tester) async {
    final client = FakeRuhClient()
      ..pollAnswers.addAll([
        () => const LinkPending(),
        () => const LinkApproved('Living room'),
      ]);
    final approvals = <(String, String)>[];
    final controller = RuhLinkController(
      client: client,
      onApproved: (secret, name) async => approvals.add((secret, name)),
    );

    await controller.start();
    expect(controller.phase, RuhLinkPhase.waitingForApproval);
    expect(controller.userCode, 'ABCD-EFGH');
    expect(client.calls, ['start']);

    await tester.pump(const Duration(seconds: 5));
    expect(client.calls, ['start', 'poll:secret-1']);
    expect(controller.phase, RuhLinkPhase.waitingForApproval);
    expect(approvals, isEmpty);

    await tester.pump(const Duration(seconds: 5));
    expect(approvals, [('secret-1', 'Living room')]);
    expect(controller.phase, RuhLinkPhase.approved);
    expect(controller.tvName, 'Living room');

    await tester.pump(const Duration(seconds: 30));
    expect(client.calls, hasLength(3), reason: 'polling stops once approved');
    controller.dispose();
  });

  testWidgets('an expired code asks for a new one', (tester) async {
    final client = FakeRuhClient()
      ..startAnswers.addAll([
        () => const LinkCodeIssued(
              secret: 'secret-1',
              userCode: 'AAAABBBB',
              expiresIn: Duration(seconds: 600),
              interval: Duration(seconds: 5),
            ),
        () => const LinkCodeIssued(
              secret: 'secret-2',
              userCode: 'CCCCDDDD',
              expiresIn: Duration(seconds: 600),
              interval: Duration(seconds: 5),
            ),
      ])
      ..pollAnswers.add(() => const LinkExpired());
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    expect(controller.userCode, 'AAAA-BBBB');
    await tester.pump(const Duration(seconds: 5));
    expect(client.calls, ['start', 'poll:secret-1', 'start']);
    expect(controller.userCode, 'CCCC-DDDD');
    expect(controller.phase, RuhLinkPhase.waitingForApproval);

    await tester.pump(const Duration(seconds: 5));
    expect(client.calls.last, 'poll:secret-2',
        reason: 'the old secret is never polled again');
    controller.dispose();
  });

  testWidgets('a code past its lifetime is replaced without a server answer',
      (tester) async {
    final client = FakeRuhClient()
      ..startAnswers.add(
        () => const LinkCodeIssued(
          secret: 'short',
          userCode: 'AAAABBBB',
          expiresIn: Duration(seconds: 40),
          interval: Duration(seconds: 10),
        ),
      );
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    await tester.pump(const Duration(seconds: 30));
    expect(client.startCount, 1);
    await tester.pump(const Duration(seconds: 10));
    expect(client.startCount, 2, reason: 'forty seconds of polling are up');
    expect(controller.userCode, 'ABCD-EFGH');
    controller.dispose();
  });

  testWidgets('a lifetime under thirty seconds is stretched to thirty',
      (tester) async {
    final client = FakeRuhClient()
      ..startAnswers.add(
        () => const LinkCodeIssued(
          secret: 'short',
          userCode: 'AAAABBBB',
          expiresIn: Duration(seconds: 2),
          interval: Duration(seconds: 5),
        ),
      );
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    await tester.pump(const Duration(seconds: 25));
    expect(client.startCount, 1,
        reason: 'a two-second code would be replaced before it is typed');
    await tester.pump(const Duration(seconds: 5));
    expect(client.startCount, 2);
    controller.dispose();
  });

  testWidgets('a throttle under five seconds waits five', (tester) async {
    final client = FakeRuhClient()
      ..startAnswers.add(() => const LinkThrottled(Duration.zero));
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    expect(controller.retryAfter, const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 4));
    expect(client.startCount, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(client.startCount, 2);
    controller.dispose();
  });

  testWidgets('suspend parks the polling and resume polls at once',
      (tester) async {
    final client = FakeRuhClient();
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    await tester.pump(const Duration(seconds: 5));
    expect(client.calls, ['start', 'poll:secret-1']);

    controller.suspend();
    await tester.pump(const Duration(minutes: 2));
    expect(client.calls, hasLength(2), reason: 'nothing while suspended');
    expect(controller.phase, RuhLinkPhase.waitingForApproval);
    expect(controller.userCode, 'ABCD-EFGH', reason: 'the code stays up');

    controller.resume();
    await tester.pump();
    expect(client.calls, hasLength(3), reason: 'resume polls at once');
    await tester.pump(const Duration(seconds: 5));
    expect(client.calls, hasLength(4), reason: 'then on the interval again');
    controller.dispose();
  });

  testWidgets('a throttle that runs out while suspended starts on resume',
      (tester) async {
    final client = FakeRuhClient()
      ..startAnswers.add(() => const LinkThrottled(Duration(seconds: 30)));
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    expect(controller.phase, RuhLinkPhase.throttled);
    controller.suspend();
    await tester.pump(const Duration(minutes: 1));
    expect(client.startCount, 1, reason: 'no code is minted in the background');

    controller.resume();
    await tester.pump();
    expect(client.startCount, 2);
    expect(controller.phase, RuhLinkPhase.waitingForApproval);
    controller.dispose();
  });

  testWidgets('an expiry that lands while suspended starts on resume',
      (tester) async {
    final client = FakeRuhClient()..pollAnswers.add(() => const LinkExpired());
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    // A poll already in flight when the launcher leaves the front answers
    // "expired"; the new code is asked for only once the launcher is back.
    final inFlight = controller.pollNow();
    controller.suspend();
    await inFlight;
    expect(client.calls, ['start', 'poll:secret-1']);
    await tester.pump(const Duration(seconds: 30));
    expect(client.startCount, 1);

    controller.resume();
    await tester.pump();
    expect(client.startCount, 2);
    controller.dispose();
  });

  testWidgets('a throttled start waits retry_after before trying again',
      (tester) async {
    final client = FakeRuhClient()
      ..startAnswers.add(
        () => const LinkThrottled(Duration(seconds: 30)),
      );
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    expect(controller.phase, RuhLinkPhase.throttled);
    expect(controller.retryAfter, const Duration(seconds: 30));
    expect(controller.userCode, isNull);

    await tester.pump(const Duration(seconds: 29));
    expect(client.startCount, 1, reason: 'nothing is asked before the wait');
    await tester.pump(const Duration(seconds: 2));
    expect(client.startCount, 2);
    expect(controller.phase, RuhLinkPhase.waitingForApproval);
    expect(controller.userCode, 'ABCD-EFGH');
    controller.dispose();
  });

  testWidgets('a failed start can be retried and a failed poll keeps polling',
      (tester) async {
    final client = FakeRuhClient()
      ..startAnswers.add(() => throw const RuhClientException('No connection'))
      ..pollAnswers.addAll([
        () => throw const RuhClientException('Timed out'),
        () => const LinkPending(),
      ]);
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    expect(controller.phase, RuhLinkPhase.failed);
    await tester.pump(const Duration(seconds: 60));
    expect(client.startCount, 1, reason: 'a failure waits for the viewer');

    await controller.start();
    expect(controller.phase, RuhLinkPhase.waitingForApproval);
    await tester.pump(const Duration(seconds: 5));
    expect(controller.unreachable, isTrue);
    expect(controller.phase, RuhLinkPhase.waitingForApproval);
    await tester.pump(const Duration(seconds: 5));
    expect(controller.unreachable, isFalse);
    expect(client.calls.where((call) => call.startsWith('poll')), hasLength(2));
    controller.dispose();
  });

  testWidgets('a store failure after approval shows as failed, not approved',
      (tester) async {
    final client = FakeRuhClient()
      ..pollAnswers.add(() => const LinkApproved('Den'));
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async => throw StateError('disk'),
    );

    await controller.start();
    await tester.pump(const Duration(seconds: 5));
    expect(controller.phase, RuhLinkPhase.failed);
    controller.dispose();
  });

  testWidgets('cancel stops the polling', (tester) async {
    final client = FakeRuhClient();
    final controller = RuhLinkController(
      client: client,
      onApproved: (_, __) async {},
    );

    await controller.start();
    controller.cancel();
    await tester.pump(const Duration(seconds: 30));
    expect(client.calls, ['start']);
    controller.dispose();
  });

  test('codes are shown in two groups of four', () {
    expect(RuhLinkController.formatUserCode('ABCDEFGH'), 'ABCD-EFGH');
    expect(RuhLinkController.formatUserCode('abcd-efgh'), 'ABCD-EFGH');
    expect(RuhLinkController.formatUserCode('ABC'), 'ABC');
  });
}
