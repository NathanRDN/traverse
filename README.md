<p align="center">
  <img src="docs/assets/traverse-icon.png" alt="" width="96" height="96">
</p>

<h1 align="center">Traverse</h1>

<p align="center">Free, native window management for macOS. Arrange windows with two fingers.</p>

<p align="center">
  <a href="https://github.com/NathanRDN/traverse/releases/latest/download/Traverse-macOS.zip"><strong>Download for macOS</strong></a>
  · <a href="docs/guide-fr.md">Guide en français</a>
  · <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <img src="docs/assets/gestures.png" alt="Traverse settings with a diagram of the eight swipe directions and independent horizontal and vertical controls" width="720">
</p>

## Get started

1. Download and unzip `Traverse-macOS.zip`, move `Traverse.app` to **Applications**, and open it.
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
| ⌥ + swipe | Use the selected 2 × 2, 3 × 2 or 3 × 3 grid |
| ⇧ + swipe | Move to a neighboring display |
| Pinch in or out | Close the window or toggle full screen |

Change each swipe axis independently in **Gestes**. Configure global shortcuts and spacing in **Grille et clavier**. Use **⌥⌘Z** to restore the previous window size and **⌥⌘G** to show shared dividers. Spaces gestures use the macOS Mission Control shortcuts. Some apps enforce a minimum window size.

## Built for the menu bar

The Rust engine recognizes swipe paths and computes window layouts. Native AppKit, Quartz and Accessibility APIs handle windows and input. Traverse runs locally without telemetry or an account. On one Apple silicon Mac, the app’s idle physical memory footprint was about 13 MB with settings closed.

## Build from source

You’ll need Rust 1.85+ and Xcode or the Xcode command-line tools.

```sh
cargo test --locked
./build.sh
```

The app is built at `dist/Traverse.app`. To compile both architectures in one bundle, run:

```sh
rustup target add aarch64-apple-darwin x86_64-apple-darwin
./build.sh --universal
```

The build uses a local ad-hoc signature. Grant Accessibility to the copy you run.

<p align="center"><sub>Made for People by Augmented Nathan</sub></p>
