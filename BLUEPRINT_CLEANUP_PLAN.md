# Blueprint Cleanup Plan

## Goal

Turn the copied AIAdvent project into a clean iOS blueprint project.

The resulting app should keep the architectural skeleton and shared foundation, but remove AIAdvent product features, screens, business logic, repositories, migrations, book/dictionary resources, and feature-specific dependencies. The app should launch into the SwiftUI `AIAdventRequestView`.

## Keep

- App target and Xcode project.
- Coordinator and Router architecture.
- `DefaultRouter`.
- Base `Coordinator`, but cleaned from AIAdvent-specific deep links and feature flows.
- `AlertsDemonstrator`.
- `R.swift`.
- `NavigationBackButton`, but replace the asset-based back image with a system image or simple programmatic button so it does not depend on AIAdvent resources.
- SPM core modules:
  - `Utils`
  - `DI`
  - `CoreModels`
  - `PersistentStore`
  - `Dependencies`
- Shared helper modules:
  - `Shared/NetworkClient`
  - `Shared/UDStorage`
  - `Shared/CommonUIKit`
- Dependencies that should remain in `Dependencies`:
  - `DITranquillity`
  - `R.swift`
  - `SnapKit`
  - `SQLite.swift`
  - `OrderedCollections`
  - `GRDB`
  - local `PersistentStore`
  - local `CoreModels`
  - local `DI`
  - local `Utils`
  - local `UDStorage`
  - local `NetworkClient`
  - local `CommonUIKit`

## Remove

- All AIAdvent feature screens and business logic.
- Entire old AIAdvent feature-era folders under `AIAdvent/`, including:
  - `bookshelf`
  - `reader`
  - `settings`
  - `server`
  - `store`
  - `web`
  - `load`
  - `files`
  - `translating`
  - `chatgpt`
  - `oxford`
  - `kmm`
  - `shared`
  - `view`
  - `SB`
  - `ViewControllers`
- Old top-level AIAdvent files related to translations, books, purchases, ads, validators, resources, languages, security, and handlers.
- `AIAdvent/NewApproach/Features`.
- `AIAdvent/NewApproach/FeaturesShared`.
- `AIAdvent/NewApproach/DataSource`.
- `AIAdvent/NewApproach/Services`.
- Shared feature modules:
  - `Shared/KnownWords`
  - `Shared/BookLoaders`
  - `Shared/BooksStore`
- Legacy modules:
  - `LegacyAuth`
  - `LegacyCore`
- AIAdvent-specific models in `CoreModels`, including books, bookmarks, dictionary words, known words, FB2/EPUB parsing, AI custom actions, languages, typed books, and translator DTOs.
- All tables and migrations from `PersistentStore`.
- AIAdvent-specific resources:
  - book assets
  - dictionary assets
  - translator assets
  - store assets
  - tab bar assets
  - localized AIAdvent strings
  - `Books.json`
  - AIAdvent document type declarations
  - AIAdvent URL schemes
  - App Store metadata
  - generated or local build/user files such as `.DS_Store`, package build folders, and user workspace state

## Dependencies To Remove

Remove these from `Dependencies/Package.swift`, local package references, imports, and Xcode build settings:

- `Alamofire`
- `IQKeyboardManager`
- `Kingfisher`
- `Mute`
- `RxSwift`
- `SWXMLHash`
- `EPUBKit`
- `Zip`
- `KannaPointers`
- `AIAdventMultiplatform`
- local `BooksStore`
- local `KnownWords`
- local `BookLoaders`
- local `LegacyAuth`
- local `LegacyCore`

## Dependency Notes

- Keep `R.swift`, `SQLite.swift`, `SnapKit`, `GRDB`, and `DITranquillity`.
- `CoreModels` should remain as an empty or minimal package with no AIAdvent domain models.
- `PersistentStore` should keep GRDB access, but no tables and no domain migrations.
- `Dependencies` should become a clean umbrella package for the blueprint-approved dependencies and local helper modules.

## New App Shape

- Create `AIAdventRequestView`.
- Create `AIAdventRequestViewModel`.
- Register the dependencies needed by `AIAdventRequestViewModel`.
- `MainCoordinator.start` should show `AIAdventRequestView`.
- Keep routing methods generic.
- Remove AIAdvent-specific deep links such as open book, open reader, refresh books.
- `AppDelegate` should:
  - register base dependencies
  - initialize `PersistentStore`
  - run empty migrations
  - create the root window
  - attach router root controller
  - start `MainCoordinator`

## Resource Plan

- Keep `PrivacyInfo.xcprivacy`.
- Keep or regenerate minimal `LaunchScreen.storyboard`.
- Replace app icon assets with empty/minimal placeholder assets or remove custom icon references if Xcode allows it cleanly.
- Remove AIAdvent image/color assets.
- Replace `NavigationBackButton` image usage with a system symbol, for example `chevron.left`.
- Clean `Info.plist` from AIAdvent product metadata:
  - document type declarations
  - custom book UTIs
  - AIAdvent URL schemes
  - Facebook and AdMob keys
  - file sharing/document browser settings unless needed for the blueprint
  - background modes tied to AIAdvent notifications unless needed for the blueprint

## Xcode Project Cleanup

- Remove deleted source files from `PBXSourcesBuildPhase`.
- Remove deleted resources from `PBXResourcesBuildPhase`.
- Remove deleted groups and file references.
- Remove IAP capability unless the blueprint should include purchases.
- Remove bridging header if no Objective-C bridge remains.
- Refresh or regenerate `Package.resolved` after package cleanup.

## Verification

- Resolve Swift packages.
- Build the app target for simulator.
- Confirm the app launches.
- Confirm the first screen is `AIAdventRequestView`.
- Confirm no imports remain for removed dependencies or modules:
  - `Alamofire`
  - `IQKeyboardManager`
  - `Kingfisher`
  - `Mute`
  - `RxSwift`
  - `SWXMLHash`
  - `EPUBKit`
  - `Zip`
  - `Kanna`
  - `AIAdventMultiplatform`
  - `BooksStore`
  - `KnownWords`
  - `BookLoaders`
  - `LegacyAuth`
  - `LegacyCore`
