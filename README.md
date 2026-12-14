<p align="center">
  <img src="docs/assets/traverse-icon.png" alt="" width="96" height="96">
</p>

<h1 align="center">Traverse</h1>

<p align="center">Free, native window management for macOS. Arrange windows with two fingers.</p>

<p align="center">
  <a href="https://github.com/NathanRDN/traverse/releases/latest/download/Traverse.dmg"><strong>Download for macOS (.dmg)</strong></a>
  · <a href="docs/guide-fr.md">Guide en français</a>
  · <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <img src="docs/assets/gestures.png" alt="Traverse settings with a diagram of the eight swipe directions and independent horizontal and vertical controls" width="720">
</p>

## Get started

[Download Traverse.dmg](https://github.com/NathanRDN/traverse/releases/latest/download/Traverse.dmg). The app is ready to use. No Rust, Xcode or Terminal required.

1. Open the disk image, drag **Traverse** onto **Applications**, then launch Traverse from your Applications folder.
2. Select **Autoriser** and enable Traverse in **System Settings › Privacy & Security › Accessibility**. If prompted, also enable **Input Monitoring**.
3. Hover over the top of a window and swipe with two fingers.

Requires macOS 13 or later. The download contains a universal binary for Apple silicon and Intel. The settings interface is in French.

The release is ad-hoc signed and has not been notarized. macOS may ask you to review it in **Privacy & Security** after the first launch attempt. [Apple’s guide to opening downloaded apps](https://support.apple.com/en-us/102445).

## Gestures

| Swipe on a window title bar | Result |
| --- | --- |
| ← or → | Place it on the left or right half |
| ↑ or ↓ | Fill the screen or minimize |
| ↑, then ← in one movement | Preview the upper-left corner and place it on release |
| ⌥ + swipe | Place it in the active grid (2 × 2 by default) |
| ⇧ + swipe | Move to a neighboring display |
| Pinch in or out | Close the window or toggle full screen |

Change each swipe axis independently in **Gestes**. Use **⌥⌘Z** to restore the previous window size and **⌥⌘G** to show shared dividers. Spaces gestures use the macOS Mission Control shortcuts. Some apps enforce a minimum window size.

## Preferences

Open **Réglages… › Général** from the Traverse menu.

- Turn off **Afficher l’aperçu du placement** to hide the overlay. Lift your fingers to apply the placement, including after a turn.
- Enable **Lancer Traverse à l’ouverture de session** to start Traverse when you log in to your Mac.
- **Vérifier les mises à jour chaque semaine** is on by default. While Traverse is running, it automatically checks GitHub at most once every seven days, including across relaunches. A newer stable release triggers a prompt with a link to its download. Select **Vérifier maintenant** to check immediately, even when weekly checks are off. The network process exits after each check.

## Built for the menu bar

The Rust engine recognizes swipe paths and computes window layouts. Native AppKit, Quartz and Accessibility APIs handle windows and input. Traverse runs locally without telemetry or an account.

## Price and performance

| | Traverse | Swish |
| --- | ---: | ---: |
| **Price** | **Free (€0)** | **€12 one-time in France** |
| RAM at idle after relaunch | 14.1 MiB | 15.4 MiB |
| RAM with settings open | 25.3 MiB | 36.9 MiB |
| CPU at idle | <0.01% | <0.01% |
| Median app launch time | 0.10 s | 0.95 s |

Swish's price is tax-inclusive, as quoted by its checkout for France on 8 December 2026. [Swish product page](https://highlyopinionated.co/swish/) · [Paddle price quote](https://checkout.paddle.com/api/1.0/prices?product_id=561930&quantity=1)

Measured on one Apple M3 Pro Mac running macOS 27.2.1, with Traverse 1.0.3 and Swish 1.13.3 (Setapp). RAM is the median physical footprint of each app's main process. Launch times are medians of seven alternating launches per app, timed until macOS reported the app as launched.

## Build from source (developers only)

You’ll need Rust 1.85+ and Xcode or the Xcode command-line tools.

```sh
cargo test --locked
./build.sh
```

The app is built at `dist/Traverse.app`. To compile both architectures in one bundle, run:

```sh
rustup target add aarch64-apple-darwin x86_64-apple-darwin
./build.sh --universal
./tools/package-dmg.sh
```

The build uses a local ad-hoc signature. Grant Accessibility to the copy you run.

<p align="center"><sub>Made for People by Augmented Nathan</sub></p>
