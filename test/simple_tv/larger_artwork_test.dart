// WHAT: the address of a bigger copy of a provider's picture, for each image
// server that takes the size in its address: Disney+, Hulu, Max, ESPN,
// Pluto TV and Paramount+. Everything else in the address is kept exactly
// as the app wrote it, a picture already as big is left alone, and an
// address with no size (Netflix's) has no bigger copy.
// WHY: the apps hand the launcher card-sized pictures (Disney+ 544 px wide,
// Hulu 378) that New's 1560 px hero blew up; the sizes asked for here are
// the ones each server was seen to answer.
// USED BY: lib/simple_tv/domain/larger_artwork.dart,
// lib/simple_tv/presentation/home_controller.dart (heroArtwork).

import 'package:simple_tv_launcher/simple_tv/domain/larger_artwork.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? larger(String address) =>
      largerArtworkUri(Uri.parse(address))?.toString();

  test('Disney+ is asked for 1600 wide at the same shape', () {
    expect(
      larger('https://disney.images.edge.bamgrid.com/ripcut-delivery/v2/'
          'variant/disney/2709cf39/scale?format=webp&height=306&width=544'),
      'https://disney.images.edge.bamgrid.com/ripcut-delivery/v2/'
      'variant/disney/2709cf39/scale?format=webp&height=900&width=1600',
    );
    expect(
      larger('https://disney.images.edge.bamgrid.com/ripcut-delivery/v2/'
          'variant/disney/2709cf39/scale?format=webp&height=900&width=1600'),
      isNull,
    );
  });

  test('Hulu is asked for 1280 x 720, its signed token untouched', () {
    const token = 'abCD/efGH5ijKL6mn_OP-qrST7uv+wx/yzAB';
    expect(
      larger('https://img4.hulu.com/user/v3/artwork/7bc47319?'
          'base_image_bucket_name=image_manager&base_image=01a1d605&'
          'size=378x210&format=jpeg&user_token=$token'),
      'https://img4.hulu.com/user/v3/artwork/7bc47319?'
      'base_image_bucket_name=image_manager&base_image=01a1d605&'
      'size=1280x720&format=jpeg&user_token=$token',
    );
    expect(
      larger('https://img.hulu.com/user/v3/artwork/1?size=300x450'),
      isNull,
      reason: 'a poster would be cut to 16:9',
    );
    expect(
        larger('https://img.hulu.com/user/v3/artwork/1?size=1280x720'), isNull);
  });

  test('Max is asked for one of the widths its server answers', () {
    expect(
      larger('https://images.cdn.prd.api.discomax.com/Bp6Gj/K8bGr6d.jpeg'
          '?w=600&q=85&p=true&f=jpg'),
      'https://images.cdn.prd.api.discomax.com/Bp6Gj/K8bGr6d.jpeg'
      '?w=1920&q=85&p=true&f=jpg',
    );
    expect(
      larger('https://images.cdn.prd.api.discomax.com/a.jpeg?w=1920&q=85'),
      isNull,
    );
  });

  test('ESPN and Pluto TV are asked for 1600 wide', () {
    expect(
      larger('https://artwork.api.espn.com/artwork/collections/airings/9fcc/'
          'default?width=640&apikey=abc&timestamp=202606160519'),
      'https://artwork.api.espn.com/artwork/collections/airings/9fcc/'
      'default?width=1600&apikey=abc&timestamp=202606160519',
    );
    expect(
      larger('https://images.pluto.tv/channels/5ba3/featuredImage.jpg'
          '?fill=blur&fit=fill&w=1092&h=614&q=60&fm=webp'),
      'https://images.pluto.tv/channels/5ba3/featuredImage.jpg'
      '?fill=blur&fit=fill&w=1600&h=900&q=60&fm=webp',
    );
  });

  test("Paramount+'s width lives in the path", () {
    expect(
      larger('https://thumbnails.cbsig.net/_x/w768-q70/CBS_VMS/2015/'
          'CBS_SURVIVOR_16x9_1920x1080.jpg?format=webp'),
      'https://thumbnails.cbsig.net/_x/w1600-q70/CBS_VMS/2015/'
      'CBS_SURVIVOR_16x9_1920x1080.jpg?format=webp',
    );
    expect(
      larger('https://thumbnails.cbsig.net/_x/q70/CBS_VMS/2020/'
          'TRM_1920x1080.jpg?format=webp'),
      isNull,
      reason: 'no width asked for: already the full picture',
    );
  });

  test('no size in the address, or not https, is no bigger copy', () {
    expect(
      larger('https://occ-0-1-2.1.nflxso.net/dnm/api/v6/bhmVQ/AAAAB.jpg'
          '?r=8a4'),
      isNull,
    );
    expect(
        larger('https://is1-ssl.mzstatic.com/image/thumb/LEDx/1920x1080.jpg'),
        isNull);
    expect(
      larger(
          'http://disney.images.edge.bamgrid.com/a/scale?width=544&height=306'),
      isNull,
    );
  });
}
