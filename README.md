# CMatrix

A Matrix-style digital rain animation plasmoid for KDE Plasma 6.

## Features
- Katakana / ASCII / mixed character sets
- Adjustable speed, font size, density and colors
- Rainbow (`-r`), vivid rainbow (`-R`), bold (`-B`), old-style (`-o`)
  and asynchronous scroll (`-a`) modes, mirroring the classic `cmatrix` flags
- Transparent background, translucent trailing glyphs

## Install
```sh
./install.sh
```
or manually:

```sh
mkdir -p ~/.local/share/plasma/plasmoids
cp -r org.kde.cmatrix ~/.local/share/plasma/plasmoids/
```

Then restart the shell (`kquitapp6 plasmashell; plasmashell &`) and
add **CMatrix** from the widget picker.

## Package for the KDE Store
```sh
(cd org.kde.cmatrix && zip -r ../org.kde.cmatrix.zip .)
```
The resulting `.zip` can be uploaded to [store.kde.org](https://store.kde.org).

## License
GPL-2.0-or-later

## Development
`tools/` holds the benchmark harness used to measure CPU use: `bench.sh`,
`measure.sh`, `compare.sh`, `parity.sh`, and `reference/CMatrixReference.qml`
(the pre-optimisation renderer, kept as the state-parity oracle).

## Credits
Based on the original CMatrix plasmoid by [welchjrmxshtr](https://github.com/welchjrmxshtr)
(v1.2, preserved on the `v1.2-original` branch).
