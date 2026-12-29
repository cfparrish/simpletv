// WHAT: a service is named once whatever its plan or the storefront that
// resells it, and a catalog card says one thing about where its title can
// be watched: the apps on this TV that include it (at most two), a "+"
// when only services this TV lacks include it, the store glyph when it is
// only for rent or sale in a store app this TV has, or nothing; and the
// app the title panel opens: the first app here that includes the title,
// else a store app here that rents or sells it, else none.
// WHY: JustWatch lists "Netflix" and "Netflix Standard with Ads", and four
// names for AMC+, for one title; the cards must not show a store next to
// an app that already includes the title.
// USED BY: lib/simple_tv/ruh/ruh_availability.dart (the hero's lines, the
// panel's rows, the cards' chips and the panel's Open).

import 'package:simple_tv_launcher/simple_tv/domain/models.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_availability.dart';
import 'package:simple_tv_launcher/simple_tv/ruh/ruh_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  WatchOffer offer(String name) => WatchOffer(providerName: name);
  InstalledApp app(String id, String label) =>
      InstalledApp(id: id, label: label, accentColor: 0xFF000000);

  // The apps on the TV in the living room.
  final tvApps = [
    app('netflix', 'Netflix'),
    app('prime-video', 'Prime Video'),
    app('max', 'Max'),
    app('hulu', 'Hulu'),
    app('apple-tv', 'Apple TV'),
    app('peacock', 'Peacock'),
    app('youtube', 'YouTube'),
    app('disney-plus', 'Disney+'),
    app('espn', 'ESPN'),
    app('paramount-plus', 'Paramount+'),
    app('spotify', 'Spotify'),
  ];

  group('serviceName', () {
    test('drops the plan', () {
      expect(serviceName('Netflix Standard with Ads'), 'Netflix');
      expect(serviceName('Netflix basic with Ads'), 'Netflix');
      expect(serviceName('Amazon Prime Video with Ads'), 'Amazon Prime Video');
      expect(serviceName('Peacock Premium'), 'Peacock');
      expect(serviceName('Peacock Premium Plus'), 'Peacock');
      expect(serviceName('Paramount Plus Essential'), 'Paramount+');
      expect(serviceName('Paramount Plus Premium'), 'Paramount+');
    });

    test('drops the storefront that resells it', () {
      expect(serviceName('HBO Max Amazon Channel'), 'HBO Max');
      expect(serviceName('Sony Pictures Core Amazon Channel'),
          'Sony Pictures Core');
      expect(serviceName('AMC+ Amazon Channel'), 'AMC+');
      expect(serviceName('AMC Plus Apple TV channel'), 'AMC+');
      expect(serviceName('AMC+ Roku Premium Channel'), 'AMC+');
      expect(serviceName('Paramount+ Amazon Channel'), 'Paramount+');
    });

    test('writes Plus the way the brands do, and knows old names', () {
      expect(serviceName('Disney Plus'), 'Disney+');
      expect(serviceName('MGM Plus'), 'MGM+');
      expect(serviceName('Max'), 'HBO Max');
      expect(serviceName('Apple TV Plus'), 'Apple TV');
    });

    test('leaves everything else alone', () {
      for (final name in [
        'Netflix',
        'Hulu',
        'The Roku Channel',
        'YouTube TV',
        'fuboTV',
        'Philo',
        'Sundance Now',
        'Fawesome',
        'Amazon Video',
        'Apple TV Store',
        'Google Play Movies',
        'Fandango At Home',
      ]) {
        expect(serviceName(name), name);
      }
      expect(serviceName('  Hulu '), 'Hulu');
    });

    test('a list names each service once, in order', () {
      expect(
        serviceNames([
          offer('AMC+'),
          offer('AMC+ Amazon Channel'),
          offer('AMC Plus Apple TV channel'),
          offer('Philo'),
          offer('AMC+ Roku Premium Channel'),
        ]),
        ['AMC+', 'Philo'],
      );
      expect(
        streamingServices(
          WatchAvailability(
            stream: [offer('Netflix'), offer('Netflix Standard with Ads')],
            free: [offer('Fawesome')],
            ads: [offer('netflix standard with ads')],
          ),
        ),
        ['Netflix', 'Fawesome'],
      );
    });
  });

  group('cardAvailability', () {
    List<String> appIds(CardAvailability availability) =>
        switch (availability) {
          OnTheseApps(:final apps) => [for (final app in apps) app.id],
          _ => const [],
        };

    test('an app this TV has includes it: that app, and never the store', () {
      // Fleabag: Prime Video includes it, and the stores sell it too.
      final fleabag = cardAvailability(
        WatchAvailability(
          stream: [
            offer('Amazon Prime Video'),
            offer('Amazon Prime Video with Ads'),
          ],
          free: [offer('Amazon Prime Video')],
          buy: [offer('Amazon Video'), offer('Apple TV Store')],
        ),
        tvApps,
      );
      expect(fleabag, isA<OnTheseApps>());
      expect(appIds(fleabag), ['prime-video']);
    });

    test('at most two apps, in the feed order', () {
      final availability = cardAvailability(
        WatchAvailability(
          stream: [
            offer('Hulu'),
            offer('HBO Max Amazon Channel'),
            offer('Netflix'),
          ],
          ads: [offer('Peacock Premium')],
        ),
        tvApps,
      );
      expect(appIds(availability), ['hulu', 'max']);
    });

    test('a reseller counts for the service it resells', () {
      // HBO Max Amazon Channel is HBO Max: a subscriber watches it there.
      expect(
        appIds(cardAvailability(
          WatchAvailability(stream: [offer('HBO Max Amazon Channel')]),
          tvApps,
        )),
        ['max'],
      );
    });

    test('included only by services this TV lacks: a service to add', () {
      // Predestination and Over Your Dead Body, both also sold in stores.
      expect(
        cardAvailability(
          WatchAvailability(
            stream: [offer('Sony Pictures Core Amazon Channel')],
            free: [offer('Fawesome')],
            ads: [offer('The Roku Channel')],
            rent: [offer('Amazon Video')],
            buy: [offer('Apple TV Store')],
          ),
          tvApps,
        ),
        isA<OnOtherServices>(),
      );
      expect(
        cardAvailability(
          WatchAvailability(
            stream: [
              offer('AMC+'),
              offer('Philo'),
              offer('Sundance Now'),
              offer('fuboTV'),
              offer('YouTube TV'),
            ],
            buy: [offer('Amazon Video')],
          ),
          tvApps,
        ),
        isA<OnOtherServices>(),
        reason: 'YouTube TV is not the YouTube app',
      );
    });

    test('for rent or sale only, in a store app this TV has: the store', () {
      // Gosford Park.
      expect(
        cardAvailability(
          WatchAvailability(
            rent: [offer('Amazon Video'), offer('Google Play Movies')],
            buy: [offer('Apple TV Store')],
          ),
          tvApps,
        ),
        isA<ToBuy>(),
      );
      expect(
        cardAvailability(
          WatchAvailability(
            buy: [offer('Google Play Movies'), offer('Fandango At Home')],
          ),
          tvApps,
        ),
        isA<Unavailable>(),
        reason: 'neither store has an app on this TV',
      );
    });

    test('an app that is not on this TV does not count', () {
      final withoutNetflix = [
        for (final candidate in tvApps)
          if (candidate.id != 'netflix') candidate,
      ];
      expect(
        cardAvailability(
          WatchAvailability(stream: [offer('Netflix')]),
          withoutNetflix,
        ),
        isA<OnOtherServices>(),
      );
    });

    test('nothing known, or nowhere to watch, is nothing shown', () {
      expect(cardAvailability(null, tvApps), isA<Unavailable>());
      expect(
        cardAvailability(const WatchAvailability(), tvApps),
        isA<Unavailable>(),
      );
    });
  });

  group('watchApp', () {
    test('the first app here that includes it, in the feed order', () {
      final app = watchApp(
        WatchAvailability(
          stream: [offer('Mubi'), offer('HBO Max'), offer('Netflix')],
          buy: [offer('Apple TV Store')],
        ),
        tvApps,
      );
      expect(app?.label, 'Max',
          reason: 'Mubi has no app here; a store never beats a service');
    });

    test('only for rent or sale: a store app here that has it', () {
      expect(
        watchApp(
          WatchAvailability(
            stream: [offer('Mubi')],
            rent: [offer('Google Play Movies'), offer('Amazon Video')],
          ),
          tvApps,
        )?.label,
        'Prime Video',
      );
    });

    test('no app here has it, or nothing is known: none', () {
      expect(
        watchApp(
          WatchAvailability(
            stream: [offer('Mubi')],
            buy: [offer('Fandango At Home')],
          ),
          tvApps,
        ),
        isNull,
      );
      expect(watchApp(null, tvApps), isNull);
      expect(watchApp(const WatchAvailability(), tvApps), isNull);
    });
  });
}
