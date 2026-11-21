# BurnRate

BurnRate is a macOS menu bar app for tracking recurring subscriptions, upcoming charges, and prepaid top-ups. It shows monthly and daily spending in your preferred currency. Subscription data is stored locally in SwiftData. BurnRate records the account for each subscription but never stores passwords.

## Build and run

Requires macOS 15 or later and Xcode 16 or later. Open `BurnRate.xcodeproj`, select the **BurnRate** scheme, and choose **Run**. Open BurnRate from its amount or billing reminder in the menu bar.

To regenerate the project with XcodeGen, or build and test from Terminal:

```sh
xcodegen generate
xcodebuild -project BurnRate.xcodeproj -scheme BurnRate -configuration Debug -destination 'platform=macOS' build
xcodebuild -project BurnRate.xcodeproj -scheme BurnRate -destination 'platform=macOS' test
```

## Move data from a previous version

With an empty library, BurnRate tries to read the previous database at `~/Library/Application Support/com.burnrate.desktop/burnrate.db`. If macOS requires permission, quit the previous version and choose **Settings → Import from previous version…** in the menu bar panel. Select `burnrate.db` or its enclosing folder so SQLite can also read any sidecar files. The import leaves the original database intact. **Import data** also accepts version 1 JSON backups.
