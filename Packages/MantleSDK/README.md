# MantleSDK

Show live activities from your app, script or shortcut in the Mantle notch.

People choose whether to receive activities. They turn on **Allow other apps to show activities** in Mantle's settings, and can block any app there. Links and shortcuts work without that option.

## Swift

Requires macOS 14 or later. Add the package:

```swift
.package(url: "https://github.com/vMatheusCouto/mantle.git", branch: "main")
```

Then depend on the `MantleSDK` product:

```swift
.product(name: "MantleSDK", package: "mantle")
```

Publish an activity, update it by publishing again with the same identifier, and end it when the work is done:

```swift
import MantleSDK

let mantle = MantleClient()

try await mantle.publish(Activity(
    id: "export",
    title: "Exporting Video",
    subtitle: "Scene 2 of 5",
    symbolName: "film",
    progress: .determinate(0.4)
))

try await mantle.end("export")
```

`publish` throws `MantleError.unavailable` when Mantle is not running or activities are off, and `MantleError.rejected` when it refuses the activity. Treat both as optional: your app should work the same without Mantle.

### Activity

| Property | Meaning |
| --- | --- |
| `id` | Identifies the activity within your app, up to 128 characters |
| `title` | Up to 120 characters |
| `subtitle` | Optional, up to 160 characters |
| `symbolName` | An SF Symbol name |
| `progress` | `.indeterminate`, `.determinate(0...1)` or `.countdown(until:)` |
| `priority` | `.low`, `.normal` or `.high` |
| `staleAfter` | Seconds without an update before Mantle removes it. One hour by default, one day at most |
| `opensNotch` | Opens the notch for a moment to show this update, at most once every 5 seconds. For news people wait for |

An app can show up to 8 activities at once.

### Sample app

[`Examples/ActivitySample`](../../Examples/ActivitySample) shows a pretend export in the notch. Run it with `swift run --package-path Examples/ActivitySample`.

### Sandboxed apps

Add this entitlement:

```xml
<key>com.apple.security.temporary-exception.mach-lookup.global-name</key>
<array>
    <string>io.github.vmatheuscouto.Mantle.activities</string>
</array>
```

## Command line

The `mantle` tool is inside the app:

```sh
ln -s /Applications/Mantle.app/Contents/Helpers/mantle /usr/local/bin/mantle
```

Show an activity for as long as a program runs. The exit status is the program's own:

```sh
mantle run --title "Building" --symbol hammer.fill -- make all
```

Or control it yourself:

```sh
mantle post --id deploy --title "Deploying" --progress 0.5
mantle end --id deploy
```

Run `mantle help` for every option.

### Coding agents

`mantle agent` shows what a coding agent is doing: working, waiting for you, or finished. It reads the JSON events that agents such as Claude Code send to their hooks, and always succeeds, so it never interrupts the agent.

Run it for the events `UserPromptSubmit`, `Notification`, `Stop` and `SessionEnd`. In Claude Code, add this to `~/.claude/settings.json`:

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "mantle agent --name Claude" }] }],
    "Notification": [{ "hooks": [{ "type": "command", "command": "mantle agent --name Claude" }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "mantle agent --name Claude" }] }],
    "SessionEnd": [{ "hooks": [{ "type": "command", "command": "mantle agent --name Claude" }] }]
  }
}
```

## Links

```
mantle://activity/post?id=build&title=Building&symbol=hammer.fill&progress=0.4
mantle://activity/end?id=build
```

`mantle://settings` opens Mantle's settings.

`post` also accepts `subtitle` and `countdown` in seconds. Use `progress=indeterminate` when there is nothing to measure.

## Shortcuts

Mantle adds the actions **Show Activity**, **End Activity** and **Start Timer**.

## License

MIT
