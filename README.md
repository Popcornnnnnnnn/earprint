<div align="center">
  <img alt="Earprint App Icon" src="docs/showcase/app-icon.png" width="96">

  <h1>Earprint</h1>
  <p>
    <strong>Turn Apple Health headphone listening history into interactive 3D collectible cards, a PSA-style Device Dossier, and 28-day Earprint Rings on your iPhone.</strong>
  </p>

  <p>
    <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
  </p>

  <p>
    <a href="https://apps.apple.com/app/id6837883616"><img src="https://img.shields.io/badge/App%20Store-Free-007AFF?style=flat-square&logo=apple&logoColor=white" alt="Download on the App Store"></a>
    <img src="https://img.shields.io/badge/iOS-18%2B-0A84FF?style=flat-square&logo=apple&logoColor=white" alt="iOS 18+">
    <img src="https://img.shields.io/badge/SwiftUI%20%2B%20RealityKit-3D%20Foil%20Cards-149F8A?style=flat-square" alt="SwiftUI + RealityKit">
    <img src="https://img.shields.io/badge/HealthKit-100%25%20On--Device-34C759?style=flat-square" alt="HealthKit data processed on device">
    <a href="https://popcornnnnnnnn.github.io/earprint/privacy.html"><img src="https://img.shields.io/badge/Privacy%20Policy-Data%20Not%20Collected-5856D6?style=flat-square" alt="Privacy Policy"></a>
    <a href="https://popcornnnnnnnn.github.io/earprint/support.html"><img src="https://img.shields.io/badge/Support%20%26%20FAQ-Live-FF9F0A?style=flat-square" alt="Support & FAQ"></a>
    <a href="https://linux.do/"><img src="https://img.shields.io/badge/Community-LINUX%20DO-FFB003?style=flat-square" alt="LINUX DO"></a>
  </p>

  <p>
    <a href="https://apps.apple.com/app/id6837883616">App Store</a> ·
    <a href="#interactive-3d-cards-in-motion">3D Cards</a> ·
    <a href="#key-features-v110">Features</a> ·
    <a href="#light--dark-mode-gallery">Screenshots</a> ·
    <a href="#build--test">Build &amp; Test</a> ·
    <a href="https://popcornnnnnnnn.github.io/earprint/">Website</a> ·
    <a href="https://popcornnnnnnnn.github.io/earprint/privacy.html">Privacy</a> ·
    <a href="https://popcornnnnnnnn.github.io/earprint/support.html">Support</a>
  </p>

  <img src="docs/showcase/hero-showcase.png" alt="Earprint v1.0.0 Showcase — Collection, 6-Tier Collector Binder, PSA Device Dossier, and 28-Day Earprint Rings" width="100%">
</div>

---

## Interactive 3D Cards in Motion

Supported AirPods and Beats pairs become real-time **RealityKit** trading cards floating above an anodized foil plate: drag to spin with momentum, pinch to zoom, long-press to twirl with haptics, tilt your phone for metallic specular shimmer and parallax, and tap or swipe to flip between the 3D showcase and lifetime stats.

<table>
  <tr>
    <th align="center">Dark Mode · AirPods Pro 2</th>
    <th align="center">Light Mode · AirPods Max</th>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/showcase/card-3d-pro-dark.gif" alt="AirPods Pro 2 3D card demo in Dark Mode" width="320">
    </td>
    <td align="center">
      <img src="docs/showcase/card-3d-max-light.gif" alt="AirPods Max 3D card demo in Light Mode" width="320">
    </td>
  </tr>
</table>

---

## Key Features (v1.1.0)

- **Series 4 6-Tier Rarity System & Collector Binder (`Earprint/Collection/`, `Earprint/ThreeD/`):**
  - Supported AirPods and Beats pairs mint interactive 3D collectible cards with sculpted `.usdz` models (including multi-zone Beats USDZs) and retail finishes, evolving across six Series 4 liquid-silk foil tiers by lifetime listening hours:
    `Brushed Mist` (`0h+`) → `Arctic Ice` (`25h+`) → `Glacier Teal` (`120h+`) → `Deep Cobalt` (`400h+`) → `Smoked Titanium` (`1,000h+`) → `Prism Aurora` (`2,000h+`).
  - Compact 2×3 multi-device Collector Binder highlights your highest achieved tier and records real unlock months computed directly from daily HealthKit listening history.
  - The [model library](docs/ASSETS.md) covers 81 named models across 35 brands. Open **Collection → Match headphones** to override a match, use a generic card, or return to automatic matching. Open a card to download its 3D model on demand. A built-in preview stays available offline.
- **Retire to Vault & Hall of Fame (`Earprint/Collection/`, `Earprint/Dossier/`):**
  - Archive past, sold, or retired AirPods and Beats pairs out of your active Collection into the Vault while preserving full lifetime history, optional farewell notes, Hall of Fame Farewell Posters, and one-tap restore.
- **PSA-Style Device Dossier (`Earprint/Dossier/`):**
  - Flip any card and open its acoustic grading slab (`EAR GRADE` `1.0–10.0`) backed by real per-device Apple Health session history (`ListeningAggregate` v2), with `Week / Month / Year / All` ranges, 30-day scrub trend chart, 24-hour radial Day Clock, Habits & Hearing cards, milestone ETAs, and guilloché certificate.
- **Earprint Wrapped, Custom Foils & Exports (`Earprint/Wrapped/`, `Earprint/Studio/`):**
  - Replay any recorded year, compare two years side by side, and export the selected year as a 6-second spinning 3D card reel (`1080×1920` MP4 or `540×960` GIF) offline.
  - Customize cards and slabs with four foil finishes (`Gold Bullion`, `Obsidian Prism`, `Sakura Pearl`, `Raw Titanium`) and per-card title/serial engraving, export watermark-free `2100×2800` Dossier posters, and back up multi-year summaries as CSV or JSON — **100% free with zero In-App Purchases**.
- **28-Day Earprint Rings & WHO Hearing Budget (`Earprint/Home/`, `Earprint/Design/`):**
  - Plots the last `28 days × 24 hours` in a concentric local-time chronometer dial colored by energy-averaged loudness (`Leq` in `dB(A)`), paired with listening personas and weekly **WHO / ITU H.870** budget tracking (`80 dB(A)` for 40h/week, halving every `+3 dB`).
- **Widgets, Themes & Accessibility (`Earprint/Design/`, `EarprintWidgets/`):**
  - Place Home & Lock Screen widgets, switch among `41` custom app icons, and enjoy Light/Dark/System craft, higher-contrast labels, VoiceOver clarity, and full `English` & `简体中文` localization.
- **On-device listening history (`Earprint/Data/`, `PrivacyInfo.xcprivacy`):**
  - Reads **only** `HKQuantityType(.headphoneAudioExposure)` in strict read-only mode (requests read-only access with `toShare: []` and never writes to Apple Health; `NSHealthUpdateUsageDescription` is included solely to satisfy App Store Connect's HealthKit validation).
  - Listening records stay on the phone. The static model host can see the requested file and IP address. No accounts, analytics or advertising SDKs. Incremental `HKAnchoredObjectQueryDescriptor` sync runs off the main thread into an encrypted Application Support cache (`NSFileProtectionCompleteUntilFirstUserAuthentication`).

---

## Light & Dark Mode Gallery

<table>
  <tr>
    <th align="center">Collection · Dark Mode</th>
    <th align="center">Collection · Light Mode</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/showcase/collection-dark.png" alt="Collection Dark Mode" width="280"></td>
    <td align="center"><img src="docs/showcase/collection-light.png" alt="Collection Light Mode" width="280"></td>
  </tr>
  <tr>
    <th align="center">6-Tier Collector Binder · Light</th>
    <th align="center">6-Tier Collector Binder · Dark</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/showcase/card-tiers-light.png" alt="6-Tier Collector Binder Light Mode" width="280"></td>
    <td align="center"><img src="docs/showcase/card-tiers-dark.png" alt="6-Tier Collector Binder Dark Mode" width="280"></td>
  </tr>
  <tr>
    <th align="center">Device Dossier · Dark</th>
    <th align="center">Device Dossier · Light</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/showcase/dossier-dark.png" alt="Device Dossier Dark Mode" width="280"></td>
    <td align="center"><img src="docs/showcase/dossier-light.png" alt="Device Dossier Light Mode" width="280"></td>
  </tr>
</table>

<table>
  <tr>
    <th align="center">28-Day Rings · Dark</th>
    <th align="center">28-Day Rings · Light</th>
    <th align="center">3:4 Share Poster · Light</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/showcase/rings-dark.png" alt="Rings Dark Mode" width="235"></td>
    <td align="center"><img src="docs/showcase/rings-light.png" alt="Rings Light Mode" width="235"></td>
    <td align="center"><img src="docs/showcase/share-poster-light.png" alt="3:4 Share Poster Light Mode" width="235"></td>
  </tr>
</table>

---

## Build & Test

Most users should grab **Earprint** free on the [App Store](https://apps.apple.com/app/id6837883616). Want to build, test, or customize it from source? Send this to **Claude Code, Codex, Cursor, or any coding agent**:

```text
Clone https://github.com/Popcornnnnnnnn/earprint and set up an Xcode build on my Mac. Follow its README: verify XcodeGen and Xcode 16+, run `xcodebuild test` on an available iOS Simulator, and pause only if I want to configure signing for my own iPhone.
```

<details>
<summary><strong>Manual XcodeGen, simulator tests &amp; debug arguments (for agents or contributors)</strong></summary>

Requires Xcode 16+ (iOS 18+ SDK) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
# Regenerate Earprint.xcodeproj from project.yml (if modified)
xcodegen generate

# Run unit tests (70 tests in EarprintTests)
xcodebuild test -project Earprint.xcodeproj -scheme Earprint \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath build

# Generic iOS Release build & read-only Info.plist check
xcodebuild build -project Earprint.xcodeproj -scheme Earprint \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO -derivedDataPath build

# Verify Release requests read-only HealthKit access and skips export compliance prompts
plutil -p build/Build/Products/Release-iphoneos/Earprint.app/Info.plist \
  | grep -E "NSHealth|ITSAppUsesNonExemptEncryption"
```

### Useful Debug Launch Arguments

- `-demo`, `-demoIndex <n>`, `-cardDetail`, `-cardHintOnce`
- `-cardTiers`, `-dossier`, `-rings`, `-showShare`
- `-appearance <light|dark>`, `-firstLaunch`, `-hideSampleBanner`
- `-tab <collection|rings|probe>`, `-seedHealth` (Debug Simulator only)

> On the Debug Simulator, press and hold the Settings gear icon in **Collection** for **Developer Tools → Data Probe**. For signed Release test builds that repeat the flip hint, add `SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) EARPRINT_REPEAT_CARD_HINT'`.

### Project Architecture & Docs

- [3D Assets & Attribution Pipeline](docs/ASSETS.md)
- [HealthKit Pipeline & Device Catalog](docs/DATA.md)
- [Device Dossier Design](docs/DOSSIER.md)
- [Home & Lock Screen Widgets](docs/WIDGETS.md)
- [iPhone Duo Foldable Adaptation](docs/IPHONE_DUO.md)
- [Physical Device Acceptance Checklist (Issue #2)](https://github.com/Popcornnnnnnnn/earprint/issues/2)

</details>

---

## Privacy, Support & Credits

- **Website:** <https://popcornnnnnnnn.github.io/earprint/>
- **Privacy Policy:** <https://popcornnnnnnnn.github.io/earprint/privacy.html>
- **Support & FAQ:** <https://popcornnnnnnnn.github.io/earprint/support.html>
- **Community:** [LINUX DO](https://linux.do/)
- **Contact:** Weizhi Wang (`wmax43906@gmail.com`)

### 3D Model Attributions (CC-BY 4.0)

| Bundled Asset | Source Title | Author | License & Modifications |
| --- | --- | --- | --- |
| `AirPods4.usdz` | [AirPods 4](https://sketchfab.com/3d-models/airpods-4-e44730974131402eb496352cab19c82e) | [Falah3D (`3dFalah`)](https://sketchfab.com/3dFalah) | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) · Decimated open pose, merged materials, normalized, texture-compressed, converted to USDZ |
| `AirPodsMax.usdz` | [Airpods max sky blue](https://sketchfab.com/3d-models/airpods-max-sky-blue-3d0643db08fc4ef89bda55a74077ece4) | [polyman Studio (`Polyman_3D`)](https://sketchfab.com/Polyman_3D) | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) · Decimated, joined meshes, baked PBR factors, canopy cutout opacity threshold, USDZ |
| `AirPodsPro.usdz` | [Airpods Pro With Magsafe Charging Case Ios15](https://sketchfab.com/3d-models/airpods-pro-with-magsafe-charging-case-ios15-52e5f28b37f94f05b6c0768773137689) | [polyman Studio (`Polyman_3D`)](https://sketchfab.com/Polyman_3D) | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) · Removed internal occlusion shell, decimated, merged materials, PBR baked, USDZ |
| `HeadphoneGeneric.usdz` | [Studio Headphones](https://sketchfab.com/3d-models/studio-headphones-2f04830fbf884632a89445db0d170ba8) | [crow (`crow.bite`)](https://sketchfab.com/crow.bite) | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) · Decimated, single-mesh normalized, baked roughness map, 2048 px compressed textures, USDZ |

See [docs/ASSETS.md](docs/ASSETS.md) for full provenance links and `AirPods4Credits.txt` details. In-app credits also ship in **Settings → Credits & Attributions**.

---

## Disclaimer

Earprint is an independent app developed by Weizhi Wang and is **not** affiliated with, sponsored by, or endorsed by Apple Inc. **Apple**, **Apple Health**, **AirPods**, **AirPods Pro**, and **AirPods Max** are trademarks of Apple Inc. **Beats** is a trademark of Beats Electronics, LLC. Earprint visualizations, WHO weekly budget bars, and Ear Grade scores are for personal informational and collectible entertainment purposes only and are not a medical device.
