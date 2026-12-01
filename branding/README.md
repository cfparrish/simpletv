# Simple TV brand sources

`simple-tv-brand.html` draws the Android TV banner and the launcher icon: the
lit valley of the Bierstadt painting that is the launcher's own background
(`../assets/simple_tv/background-bierstadt.jpg`, public domain), under the
same shade as New's hero, with STV in Figtree 800 (`../assets/fonts/`, SIL
Open Font License 1.1). The page names its four drawings: the 16:9 banner,
the square icon, and the adaptive icon's painting and STV layers.

The PNGs here are those drawings, rendered at full size:

- `simple-tv-banner-source.png`, 1280 x 720
- `simple-tv-icon-source.png`, 768 x 768
- `simple-tv-icon-background-source.png`, 768 x 768, the 108 dp canvas
- `simple-tv-icon-foreground-source.png`, 768 x 768 on transparency, with STV
  inside the 66 dp circle that every launcher's mask keeps

Run `../tool/render_android_brand_assets.ps1` to export the packaged
densities from them. Add `-RenderSources` to draw the PNGs again from the
page first, after changing it; that step serves the project locally with
Python and screenshots each drawing with headless Chrome.
