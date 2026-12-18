# Mantle

A native, open source dynamic notch for macOS.

Mantle turns the notch into a quiet place for live activities and quick tools. It is built with Swift 6, SwiftUI and AppKit, and works on displays without a notch too.

> Mantle is in early development. There is no release yet.

## Features

- **Compact activities** beside the notch: media, timer, upcoming events, file dock, calls, screen recording, status changes and activities from other apps
- **Expanded panel** with a media player, timer, calendar, file dock and clipboard history
- **Private by design**: clipboard history stays in memory, and calendar events never leave your Mac
- **Customizable**: choose and reorder modules, set how the notch opens, and turn on progressive blur inside or around it
- **Open to other apps** through [MantleSDK](Packages/MantleSDK/README.md), a command line tool, links and Shortcuts

Available in English and Brazilian Portuguese.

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
| `Agent` | Background item that passes activities from other apps to Mantle |
| `NowPlayingBridge` | Reads what is playing |
| `Packages/MantleKit` | Notch window, design system and modules |
| `Packages/MantleSDK` | Public SDK for other apps |
| `Examples` | Sample app that uses the SDK |

## Contributing

Bug reports, ideas and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## Versioning

Mantle uses [CalVer](https://calver.org): `YYYY.MM.PATCH`.

## License

Mantle is licensed under [GPL-3.0](LICENSE). MantleSDK is licensed under [MIT](Packages/MantleSDK/LICENSE).
