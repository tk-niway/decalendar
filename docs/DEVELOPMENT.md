# Development

This page is for people who want to build or test decalendar from source.
For what the app does and how to use it, see the [README](../README.md).

## Building

- Open `decalendar.xcodeproj` in Xcode 26 or later and build it.
- Dependencies are fetched with Swift Package Manager. Their licenses are collected in the app's `Contents/Resources/ThirdPartyLicenses.txt` (review this document together with it when you update a version).

  | Library | Purpose | License |
  |---|---|---|
  | [Sparkle](https://sparkle-project.org/) | Automatic updates | MIT |
  | [MCP Swift SDK](https://github.com/modelcontextprotocol/swift-sdk) | AI integration (MCP) communication. Used only by the helper `decalendar-mcp` | Apache-2.0 (partly MIT) |
  | [swift-system](https://github.com/apple/swift-system) | Dependency of the MCP Swift SDK | Apache-2.0 |
  | [swift-log](https://github.com/apple/swift-log) | Dependency of the MCP Swift SDK | Apache-2.0 |
  | [EventSource](https://github.com/mattt/eventsource) | Dependency of the MCP Swift SDK | MIT |

- The app target `decalendar` bundles the AI integration helper `decalendar-mcp` (a command line tool). The code shared with the app is in `MCPShared/`.
- Releases are built, signed, notarized, and published by GitHub Actions ([.github/workflows/release.yml](../.github/workflows/release.yml)) when a version tag such as `v1.2.3` is pushed.

## Testing

- Unit tests are in `decalendarTests/` (Swift Testing). Run them with Product → Test (⌘U) in Xcode, or with the following command:

  ```bash
  xcodebuild test \
    -project decalendar.xcodeproj \
    -scheme decalendar \
    -configuration Release \
    -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath build/DerivedData \
    ONLY_ACTIVE_ARCH=NO \
    ENABLE_TESTABILITY=YES \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) DECALENDAR_TEST_HOOKS' \
    CODE_SIGNING_ALLOWED=NO
  ```

  The tests run in the Release configuration, so `ENABLE_TESTABILITY=YES`, which `@testable import` needs, and the test condition `DECALENDAR_TEST_HOOKS` are added.

- The tests run in Japan time (`Asia/Tokyo`). It is fixed by the `TZ` environment variable in the scheme's Test action, so the results do not depend on the time zone of the Mac running them.

## Continuous integration

On pull requests, GitHub Actions (Build) builds in the Release configuration and runs the tests.
