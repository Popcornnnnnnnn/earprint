Earprint turns read-only HealthKit headphone history into iPhone cards and widgets.

- No standalone verify command. Regenerate the project with `xcodegen generate` after changing `project.yml`.
- With Xcode 16+ and an installed simulator, run `xcodebuild test -project Earprint.xcodeproj -scheme Earprint -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath build`. Substitute an available simulator name.
- Use Debug `-demo` for fixture screens. Check the Release Info.plist for read-only HealthKit access before App Store distribution.
- The Pages workflow deploys the website separately from the iOS app.
