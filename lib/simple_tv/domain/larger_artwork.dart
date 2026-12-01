/* Simple TV - GPL-3.0-or-later */

/// The address of a bigger copy of a provider's picture, for New's hero, or
/// null when there is none to ask for.
///
/// The apps hand the launcher pictures sized for their own cards: Disney+
/// 544 px wide, Hulu 378, Max 600, ESPN 640, some of Paramount+'s 768. The
/// hero's billboard is 1560 px wide and would blow them up three or four
/// times. Their image servers take the size in the address, so the hero
/// asks for a bigger copy of the same picture. Each rule below asks for a
/// size its server was seen to answer (November 2026); Max answers only
/// some widths (600, 1000 and 1920, not 800, 1200, 1280 or 1600), and Hulu
/// answered 1280x720 at once but timed out on 1920x1080. Netflix's
/// addresses carry no size. A picture already as big is left alone.
Uri? largerArtworkUri(Uri uri) {
  if (uri.scheme != 'https') return null;
  final host = uri.host.toLowerCase();
  final query = uri.queryParameters;
  int? number(String name) => int.tryParse(query[name] ?? '');

  // Disney+: .../scale?format=webp&height=306&width=544
  if (host.endsWith('.bamgrid.com')) {
    final width = number('width');
    final height = number('height');
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    if (width >= _width) return null;
    return _withQuery(uri, {
      'width': '$_width',
      'height': '${(_width * height / width).round()}',
    });
  }

  // Hulu: ...&size=378x210&format=jpeg&user_token=...
  if (host == 'hulu.com' || host.endsWith('.hulu.com')) {
    final size = (query['size'] ?? '').split('x');
    final width = size.length == 2 ? int.tryParse(size[0]) : null;
    final height = size.length == 2 ? int.tryParse(size[1]) : null;
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    // Only the 16:9 size its server answers; another shape would be cut.
    if (width >= 1280 || (width / height - 16 / 9).abs() > 0.05) return null;
    return _withQuery(uri, {'size': '1280x720'});
  }

  // Max: ...jpeg?w=600&q=85&p=true&f=jpg
  if (host.endsWith('.discomax.com')) {
    final width = number('w');
    if (width == null || width <= 0 || width >= 1920) return null;
    return _withQuery(uri, {'w': '1920'});
  }

  // ESPN: .../default?width=640&apikey=...
  if (host == 'artwork.api.espn.com') {
    final width = number('width');
    if (width == null || width <= 0 || width >= _width) return null;
    return _withQuery(uri, {'width': '$_width'});
  }

  // Pluto TV: ...?fill=blur&fit=fill&w=1092&h=614&q=60&fm=webp
  if (host == 'images.pluto.tv') {
    final width = number('w');
    final height = number('h');
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    if (width >= _width) return null;
    return _withQuery(uri, {
      'w': '$_width',
      'h': '${(_width * height / width).round()}',
    });
  }

  // Paramount+: https://thumbnails.cbsig.net/_x/w768-q70/...
  if (host == 'thumbnails.cbsig.net') {
    final segments = uri.pathSegments;
    final at = segments.indexOf('_x');
    if (at < 0 || at + 1 >= segments.length) return null;
    var changed = false;
    final options = segments[at + 1].split('-').map((option) {
      final width =
          option.startsWith('w') ? int.tryParse(option.substring(1)) : null;
      if (width == null || width <= 0 || width >= _width) return option;
      changed = true;
      return 'w$_width';
    }).join('-');
    if (!changed) return null;
    return uri.replace(pathSegments: [
      ...segments.take(at + 1),
      options,
      ...segments.skip(at + 2),
    ]);
  }

  return null;
}

/// The width asked of servers that take any width: the native reader
/// brings every picture down to 1600 px anyway.
const _width = 1600;

/// [uri] with the named query values replaced and every other part of the
/// query kept exactly as the app wrote it (some carry signed tokens).
Uri _withQuery(Uri uri, Map<String, String> values) => uri.replace(
      query: [
        for (final part in uri.query.split('&'))
          switch (values[part.split('=').first]) {
            final value? => '${part.split('=').first}=$value',
            null => part,
          },
      ].join('&'),
    );
