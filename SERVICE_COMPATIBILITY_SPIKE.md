# macOS Services Compatibility Spike

Status: source-side provider and bundle metadata added; per-app validation remains.

Speakr now has a runtime `NSApp.servicesProvider` handler for `readWithSpeakr`.
It accepts selected text and supported file URLs from an `NSPasteboard`, then routes
through `PlaybackController.submit(content:mode:)`.

The packaged app exposes this `NSServices` entry in `Info.plist`:

```xml
<key>NSServices</key>
<array>
  <dict>
    <key>NSMenuItem</key>
    <dict>
      <key>default</key>
      <string>Read with Speakr</string>
    </dict>
    <key>NSMessage</key>
    <string>readWithSpeakr</string>
    <key>NSPortName</key>
    <string>Speakr</string>
    <key>NSSendTypes</key>
    <array>
      <string>public.utf8-plain-text</string>
      <string>public.file-url</string>
    </array>
  </dict>
</array>
```

Validation matrix:

| App | Services menu | Right-click menu | Hotkey fallback |
|---|---|---|---|
| Safari | Untested | Untested | Required |
| Chrome | Untested | Untested | Required |
| Arc | Untested | Untested | Required |
| Brave | Untested | Untested | Required |
| Firefox | Untested | Untested | Required |
| Mail | Untested | Untested | Required |
| Notes | Untested | Untested | Required |
| Finder files | Untested | Untested | Required |

Notes:
- Keep the global hotkey fallback regardless of Services results.
- Validate from a real packaged `.app`; SwiftPM raw executables do not reliably
  register Services menu metadata.
- Finder file support may be sufficient through this Service. Add a separate
  Quick Action target only if Finder validation is poor.
- Canonical bundle metadata lives at `Packaging/Speakr-Info.plist`.
- `Scripts/install-packaging-metadata.sh [path/to/Speakr.app]` installs the
  canonical plist into a built app, validates it, and asks Launch Services to
  re-register the app.
- `Scripts/build-app.sh` is currently marked `compressed,dataless` by macOS, so
  it still needs to be hydrated before safely patching it to copy the canonical
  plist during every build.
