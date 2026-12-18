# Mantle

A native, open source dynamic notch for macOS.

Mantle turns the notch into a quiet place for live activities and quick tools. It is built with Swift 6, SwiftUI and AppKit, and works on displays without a notch too.

> Mantle is in early development. There is no release yet.

## Planned for the first beta

- Compact activities: media, timer, upcoming events, file dock and status changes
- Expanded panel: media player, file dock, clipboard history, calendar and timer
- An SDK that lets other apps show activities in the notch
- Appearance and behavior options, including an optional progressive blur

## Requirements

- macOS 26 or later
- Xcode 26 or later to build

## Building

```sh
git clone https://github.com/vMatheusCouto/mantle.git
cd mantle
open Mantle.xcodeproj
```

Builds are signed to run locally by default. To sign with your own team, create `Config/Local.xcconfig`:

```
DEVELOPMENT_TEAM = <your team>
CODE_SIGN_STYLE = Automatic
CODE_SIGN_IDENTITY = Apple Development
```

## Project layout

| Path | Contents |
| --- | --- |
| `App` | App target |
| `Packages/MantleKit` | Notch window, design system and modules |
| `Packages/MantleSDK` | Public SDK for other apps |

## Versioning

Mantle uses [CalVer](https://calver.org): `YYYY.MM.PATCH`.

## License

Mantle is licensed under [GPL-3.0](LICENSE). MantleSDK is licensed under [MIT](Packages/MantleSDK/LICENSE).
