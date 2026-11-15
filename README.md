# Amply for Amplitude (iOS)

An [Amplitude](https://github.com/amplitude/Amplitude-Swift) destination plugin that sends the
events your app already tracks into [Amply](https://amply.tools), on the device, in time to start a
campaign. One line instead of a function that calls both SDKs.

Full guide: <https://docs.amply.tools/integrations/amplitude>

## Requirements

- iOS 14+
- AmplitudeSwift 1.9.0+
- Amply SDK for iOS 0.18.0+

## Install

Swift Package Manager. In Xcode: **File → Add Package Dependencies…**, enter
`https://github.com/amply-tools/amply-amplitude-ios` and add the `AmplyAmplitude` product. Or in
`Package.swift`:

```swift
.package(url: "https://github.com/amply-tools/amply-amplitude-ios", from: "0.18.0")
// target dependency:
.product(name: "AmplyAmplitude", package: "amply-amplitude-ios")
```

## Use

Create Amply as usual, then add the plugin once to your Amplitude instance:

```swift
import AmplitudeSwift
import AmplyAmplitude
import AmplySDK

let amply = Amply(config: amplyConfig)
let amplitude = Amplitude(configuration: Configuration(apiKey: "AMPLITUDE_API_KEY"))

amplitude.add(plugin: AmplyAmplitudePlugin(amply: amply))
```

From then on every `amplitude.track(...)` also reaches Amply, under the same name and with its
properties. The plugin never changes or drops anything on Amplitude's side.

### Options

```swift
amplitude.add(plugin: AmplyAmplitudePlugin(amply: amply, options: AmplyAmplitudeOptions(
    events: NameLists(excludePatterns: [try NSRegularExpression(pattern: "^debug_")]),
    userProperties: .keys(["plan"]),
    debug: true
)))
```

| Option | Default | What it does |
|---|---|---|
| `events` | all | Which events go to Amply, by name: `NameLists(include:includePatterns:exclude:excludePatterns:)`. |
| `eventProperties` | all | Which event properties go along, by key, the same way. |
| `filter` | none | `(AmplitudeEvent) throws -> Bool`. Only `true` lets an event through. |
| `transform` | none | `(AmplitudeEvent) throws -> ForwardedEvent?`. Rename or clean an event; `nil` drops it. |
| `autocapture` | none | Amplitude's autocaptured events to keep, by full name, e.g. `"[Amplitude] Screen Viewed"`. They arrive without the `[Amplitude] ` prefix. |
| `syncUserId` | `true` | Follow Amplitude's user id with `Amply.setUserId`. |
| `userProperties` | `.none` | Copy user properties set with `identify` into Amply's custom properties: `.keys([...])`, `.lists(NameLists(...))` or `.matching { key, value in ... }`. |
| `forwardArraysAsSets` | `false` | List properties arrive as string sets, so campaigns can ask whether a list contains a value. Off: a list arrives as one `"a,b,c"` text. |
| `debug` | `false` | Log what was skipped and why, prefixed `[Amply]`. |

In `NameLists`, no `include` means every name; `exclude` always wins. A pattern matches anywhere in
the name; anchor it with `^` and `$` to match the whole name.

If Amply already receives your events under PascalCase names, keep them with
`transform: { ForwardedEvent(name: pascalCaseEventName($0.eventType), properties: $0.eventProperties) }`.

### What reaches Amply

- Text, numbers and booleans as they are; dates as milliseconds; lists of text, numbers and
  booleans as lists (numbers as text, `1` rather than `1.0`). Nested objects, `nil` and
  non-finite numbers are left out.
- Not forwarded: Amplitude's `$identify`, `$groupidentify`, `session_start` and `session_end`.
- Nothing while Amplitude is opted out.

### Logging out

Reset Amplitude, then clear Amply's user id, so Amply does not keep the old id if the app closes
before its next event:

```swift
amplitude.reset()
amply.setUserId(userId: nil)
```

## Example

`Example/` is a small SwiftUI app that tracks a few events through Amplitude and lists what reached
Amply. Generate the project with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
cd Example && xcodegen generate && open AmplyAmplitudeExample.xcodeproj
```

To use your own Amply keys, copy `Example/Resources/AmplyConfig.example.plist` to
`AmplyConfig.plist` and fill it in. Launch with the `-autorun` argument to run the scripted
sequence on start.

## Developing this package

To build against a locally built `AmplySDK.xcframework` instead of the released one, set its
absolute path in the environment before resolving the package:

```bash
export AMPLY_SDK_XCFRAMEWORK=/absolute/path/to/AmplySDK.xcframework
xcodebuild test -scheme AmplyAmplitude -destination 'platform=iOS Simulator,name=iPhone 16'
```

## License

Apache 2.0, see [LICENSE](LICENSE).
