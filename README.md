# Mantle

A native, open source dynamic notch for macOS.

Mantle turns the notch into a quiet place for live activities and quick tools. It is built with Swift 6, SwiftUI and AppKit, and works on displays without a notch too.

> Mantle is in beta. Expect rough edges, and please [report them](https://github.com/vMatheusCouto/mantle/issues).

https://github.com/user-attachments/assets/e1d0a8bc-7550-469f-9f09-70f271194e40

| Media | Keep files | Share them |
| --- | --- | --- |
| ![Media controls in the open notch](docs/images/media.jpg) | ![A photo dragged to the notch](docs/images/drop.jpg) | ![A photo dragged from the file dock to the share bar](docs/images/share.jpg) |

## Features

- **Compact activities** beside the notch: media, timer, upcoming events, file dock, calls, screen recording, status changes and activities from other apps
- **Short events** that open the notch for a moment, such as a timer that ends or a meeting about to start
- **Volume and brightness** beside the notch, in place of the macOS indicator if you like
- **Files in hand**: drag files to the notch to keep, compress or convert them, or send them with AirDrop or Blip. Drop an app or its `.dmg` to install it
- **Lock screen**: your music, with lyrics that follow the singer, for songs in Apple Music and Spotify
- **Swipes**: two fingers sideways change the song, down opens the notch and up closes it
- **Expanded panel** with a media player, timer with focus sessions, calendar, file dock and clipboard history
- **Private by design**: clipboard history stays in memory, and calendar events never leave your Mac. With the lock screen on, Mantle looks up lyrics on [LRCLIB](https://lrclib.net) by the title, artist, album and length of the song. A second source, NetEase, is off until you turn it on, and gets the title and artist
- **Customizable**: choose and reorder modules, set how the notch opens, turn on progressive blur inside or around it, or a blurred cover behind your music
- **Open to other apps** through [MantleSDK](Packages/MantleSDK/README.md), a command line tool, links and Shortcuts

Available in English and Brazilian Portuguese.

## Installing

Requires macOS 26 or later.

1. Download the latest `.dmg` from [Releases](https://github.com/vMatheusCouto/mantle/releases) and drag Mantle to Applications
2. Open Mantle. macOS blocks it, because betas are not notarized by Apple yet
3. Go to System Settings → Privacy & Security, scroll down and click **Open Anyway**

From beta 3 on, new versions appear in the notch and install with one click. To update from an older beta, quit Mantle first, then follow the steps above and choose **Replace**.

## Building

Requires Xcode 26 or later.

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
