# Credit assets

## TMDB logo

- `tmdb-primary-short-blue.svg`: the "primary short" blue logo, downloaded
  unchanged on 2026-11-01 from TMDB's logos and attribution page,
  https://www.themoviedb.org/about/logos-attribution (file
  `/assets/v4/logos/v2/blue_square_1-5bdc75aaebeb75dc7ae79426ddd9be3b2be1e342510f8202baf6bffa71d7f5c4.svg`).
- `tmdb-primary-short-blue.png`: the same file rasterized at 760 x 326 with a
  transparent background, because the app has no SVG renderer. Only the PNG is
  bundled; the SVG is kept as the source.

TMDB requires every application that uses its data or images to attribute
TMDB as the source. The launcher shows this logo with the notice "This product
uses the TMDB API but is not endorsed or certified by TMDB." in Settings, under
About and credits. The TMDB logo remains the property of TMDB.

## Sample pictures (demo mode only)

- `../program-contact-sheet.png`: six sample stills (a cliff over the sea, an
  astronaut, two chefs, a hiker, an archive hall, a cabin under an aurora),
  made with OpenAI's image generator (the file carries OpenAI's C2PA content
  credentials). The app shows them only as the sample
  programs of the demo mode (`--dart-define=SIMPLE_TV_FIXTURES=true`) and in
  the test golden images; no real TV ever shows them.

## Figtree typeface

- `../../fonts/Figtree-VariableFont_wght.ttf`: the variable font
  `Figtree[wght].ttf` from the google/fonts repository
  (https://github.com/google/fonts/tree/main/ofl/figtree), copied byte for
  byte on 2026-11-11 (SHA-256
  `26ad3db9b31ff7dde67a91ff515d022d2f495cd506590699cf264f0bfe6fb714`) and
  renamed only because square brackets in an asset path are awkward for
  build tooling. Its weight axis covers 300 to 900; the theme selects a
  weight through that axis (see `lib/simple_tv/presentation/tv_design.dart`).
- `../../fonts/Figtree-OFL.txt`: the font's licence file, unchanged.

Figtree is copyright 2022 The Figtree Project Authors
(https://github.com/erikdkennedy/figtree) and licensed under the SIL Open Font
License, Version 1.1. The launcher credits it in Settings, under About and
credits, with that copyright line and the licence name.

## Background paintings

All three are public domain (each painter died over a century ago), and
faithful photographs of public-domain paintings are themselves public domain
in the United States. The launcher credits them in Settings, under About and
credits.

- `../background-bierstadt.jpg`: Albert Bierstadt, *Valley of the Yosemite*
  (1864), Museum of Fine Arts, Boston. 1920 x 1188, unchanged.
- `../background-bierstadt-rocky-mountains.jpg`: Albert Bierstadt, *The Rocky
  Mountains, Lander's Peak* (1863), The Metropolitan Museum of Art.
  Converted on 2026-11-18 from a 3789 x 2269 AVIF (sRGB) to a 1920 x 1150
  JPEG, because the launcher's image decoder has no AVIF support.
- `../background-turner.jpg`: J. M. W. Turner (signed lower left), a harbour
  at sunrise with fishing boats under a cliff town; the file came without a
  title, so none is claimed here. Turner died in 1851. Re-encoded on
  2026-11-18 from a 1500 x 844 WebP to JPEG at the same size, without the
  source's EXIF block.
