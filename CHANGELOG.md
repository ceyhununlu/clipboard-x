# Changelog

All notable changes to this project are documented in this file.

Release versions and notes are managed by [Release Please](https://github.com/googleapis/release-please)
from [Conventional Commits](https://www.conventionalcommits.org/) on `main`. When a release is
due, Release Please opens a **Release PR**; merging it creates the `v*` tag and CI publishes
the macOS DMG and zip.

## [1.2.1](https://github.com/ceyhununlu/clipboard-x/compare/v1.2.0...v1.2.1) (2026-12-20)


### Bug Fixes

* "paste as plain text" pastes what is on the clipboard instead of the newest history row ([d10345c](https://github.com/ceyhununlu/clipboard-x/commit/d10345c28a1ea5bb9f3edf959736c05b1d0dd7de))
* a copy made just before the popup opens or a paste is no longer skipped and lost ([#36](https://github.com/ceyhununlu/clipboard-x/issues/36)) ([d10345c](https://github.com/ceyhununlu/clipboard-x/commit/d10345c28a1ea5bb9f3edf959736c05b1d0dd7de))
* keep "Disk used" in Settings current while the history changes ([d10345c](https://github.com/ceyhununlu/clipboard-x/commit/d10345c28a1ea5bb9f3edf959736c05b1d0dd7de))
* keep the highlighted row in view when switching back from the Emoji tab ([d10345c](https://github.com/ceyhununlu/clipboard-x/commit/d10345c28a1ea5bb9f3edf959736c05b1d0dd7de))
* keep the newest copy when pinned items fill the history ([d10345c](https://github.com/ceyhununlu/clipboard-x/commit/d10345c28a1ea5bb9f3edf959736c05b1d0dd7de))
* keep the payloads of a history file that had to be set aside, and say so in Settings ([d10345c](https://github.com/ceyhununlu/clipboard-x/commit/d10345c28a1ea5bb9f3edf959736c05b1d0dd7de))
* refresh the age shown on history rows every time the popup opens ([d10345c](https://github.com/ceyhununlu/clipboard-x/commit/d10345c28a1ea5bb9f3edf959736c05b1d0dd7de))
* return keyboard focus to the previous app after Settings or an alert closes ([d10345c](https://github.com/ceyhununlu/clipboard-x/commit/d10345c28a1ea5bb9f3edf959736c05b1d0dd7de))
* swapping the two global shortcuts no longer leaves one of them unregistered ([d10345c](https://github.com/ceyhununlu/clipboard-x/commit/d10345c28a1ea5bb9f3edf959736c05b1d0dd7de))

## [1.2.0](https://github.com/ceyhununlu/clipboard-x/compare/v1.1.0...v1.2.0) (2026-12-20)


### Features

* ask before clearing everything, and show Settings when the app is opened again ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* complete the emoji flag list and find flags by country name ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* install downloaded updates automatically while the app is idle ([#32](https://github.com/ceyhununlu/clipboard-x/issues/32)) ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* skip clipboard content that password managers mark as concealed ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))


### Bug Fixes

* "Open at login" could stay on behind the toggle or override System Settings ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* ⌘C, ⌘V and ⌘A did nothing in the search field and in Settings ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* build the universal app on Xcode 27 and refuse to publish a build number Sparkle would ignore ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* closing the popup by clicking another app pulled focus back to the previous one ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* emoji tab arrow keys only reached the first column ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* keys typed right after the shortcut could reach the app underneath when it was slow to answer ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* no modal Accessibility alert on every paste ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* popup landed in a screen corner in terminals and Electron apps ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* reliable single-shot auto-paste; bump Sparkle to 2.10.0 ([#29](https://github.com/ceyhununlu/clipboard-x/issues/29)) ([9a46d1d](https://github.com/ceyhununlu/clipboard-x/commit/9a46d1d2cb536250a7379d0f62789e039323eef3))
* rows under a minute old showed "0m", and a re-copy kept stale formatting ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))
* search missed "İstanbul" for "istanbul"; it now ignores case and accents ([738f76e](https://github.com/ceyhununlu/clipboard-x/commit/738f76e222ac50c1f409fa95ad76949129795f14))

## [1.1.0](https://github.com/ceyhununlu/clipboard-x/compare/v1.0.3...v1.1.0) (2026-07-31)


### Features

* add emoji picker tab to the history panel ([#24](https://github.com/ceyhununlu/clipboard-x/issues/24)) ([8cdcd4e](https://github.com/ceyhununlu/clipboard-x/commit/8cdcd4ea8ced2f5d23f90305643bc9e68a83c126))

## [1.0.3](https://github.com/ceyhununlu/clipboard-x/compare/v1.0.2...v1.0.3) (2026-07-31)


### Bug Fixes

* keep history selection padding with ellipsized titles ([#22](https://github.com/ceyhununlu/clipboard-x/issues/22)) ([cac8cc9](https://github.com/ceyhununlu/clipboard-x/commit/cac8cc9c7f9d56c25ad20a81fbe586dde7317e03))

## [1.0.2](https://github.com/ceyhununlu/clipboard-x/compare/v1.0.1...v1.0.2) (2026-07-31)


### Bug Fixes

* emit valid Sparkle edSignature in appcast enclosures ([#20](https://github.com/ceyhununlu/clipboard-x/issues/20)) ([8371b6b](https://github.com/ceyhununlu/clipboard-x/commit/8371b6b0ea6da2154bb082f18ef84978ef8977a3))

## [1.0.1](https://github.com/ceyhununlu/clipboard-x/compare/v1.0.0...v1.0.1) (2026-07-31)


### Bug Fixes

* ellipsize long history row titles with hover tooltip ([#17](https://github.com/ceyhununlu/clipboard-x/issues/17)) ([154e125](https://github.com/ceyhununlu/clipboard-x/commit/154e1256e36ac2a5c90bb3a6eb73e17746f47e3f))
* retry DMG detach when Finder keeps the volume busy ([#19](https://github.com/ceyhununlu/clipboard-x/issues/19)) ([1593fc2](https://github.com/ceyhununlu/clipboard-x/commit/1593fc295d9c59e70cb2ce60036d210a6e146e0b))

## [1.0.0](https://github.com/ceyhununlu/clipboard-x/compare/v0.0.0...v1.0.0) (2026-07-30)

### Features

* Initial public ClipboardX release — macOS clipboard history manager
* Sparkle auto-updates with Developer ID–signed GitHub Releases
* Styled drag-to-Applications DMG installer
