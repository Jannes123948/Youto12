# CLAUDE.md – Youto12

YouTube-Client für **iOS 12+** (UIKit, Swift 5). Datenquelle: **Invidious-API** (Instanz in der App einstellbar).
Sprache der App, der Commits und der Kommunikation mit dem Nutzer: **Deutsch**.

- Repo (privat): https://github.com/Jannes123948/Youto12
- Releases: `v0.0.1` (aktuell), jeweils mit unsignierter `Youto12.ipa`
- Lokal: Git und GitHub CLI (`gh` als Jannes123948 angemeldet), Python 3.12 + Pillow.
- Entwickelt wird auf **Windows** (kein Xcode lokal!). Gebaut wird nur über GitHub Actions (macOS-Runner).
- Installation beim Nutzer: Sideloadly / AltStore.
- Git-Identität im Repo: `user.name = Jannes123948`, E-Mail = GitHub-**noreply**-Adresse (niemals die private Mail).
- Commit-Nachrichten über Datei (`git commit -F`), weil PowerShell 5.1 Anführungszeichen zerlegt.

## Plan Datenquelle

1. **Invidious** (jetzt umgesetzt). Der Nutzer testet zuerst.
2. Wenn Invidious nicht gut läuft: **InnerTube direkt** (YouTube-interne API, z. B. iOS-Client mit `hlsManifestUrl`,
   damit wären auch höhere Qualitäten über HLS möglich). Die Schnittstelle dafür ist `Invidious.swift` plus `Streams`
   in `PlayerManager.swift`. Ein zweiter Client sollte dieselben Modelle (`Video`, `VideoDetails`, `ChannelInfo`) liefern.

## Harte Einschränkungen (iOS 12)

- **Kein SwiftUI, keine SF Symbols, kein Combine, kein async/await, keine Scene-Delegates, kein Diffable Data Source.**
- Keine `.systemBackground`-Farben usw. (iOS 13), sondern eigene Farben in `Theme.swift` (dunkles Design).
- Icons werden mit `UIBezierPath` in `Icons.swift` gezeichnet.
- Deployment Target 12.0, iPhone + iPad (`TARGETED_DEVICE_FAMILY = "1,2"`, nötig für Bild-in-Bild auf dem iPad), arm64.
- Action Sheets immer über `presentSheet(_:from:)` (Popover-Quelle fürs iPad).

## Build & Release

- Workflow `.github/workflows/build.yml` (Kopie von iPod2Phone): Push auf `main` → IPA-Artifact, Tag `v*` → Release
  „Youto12 vX.Y.Z“ mit `Youto12.ipa`.
- **Release-Ablauf:** Version in `tools/gen_pbxproj.py` erhöhen (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`) →
  `python tools/gen_pbxproj.py .` → commit → push `main` → CI grün abwarten (`gh run watch`) →
  `git tag vX.Y.Z && git push origin vX.Y.Z` → `gh release view`.
- Neue Swift-Datei → in `srcs` in `tools/gen_pbxproj.py` eintragen und neu generieren (`project.pbxproj` nie von Hand).
- `python tools/render.py .` erzeugt die App-Icons und `docs/icon.png`.

## Architektur (`Youto12/`)

| Datei | Inhalt |
|---|---|
| `AppDelegate.swift` | Audio-Session `.playback`, `MainTabBarController` (Start, Suche, Abos, Mediathek, Einstellungen) |
| `Settings.swift` | UserDefaults: Instanz, Proxy (`local=true`), Region, Qualität, Hintergrund, Verlauf; Notifications |
| `Models.swift` | Tolerantes Decoding (`Lossy`, `flexInt`), `Video`, `VideoDetails`, `ChannelInfo`, `SearchItem`, `Format` |
| `Invidious.swift` | API-Client: trending, popular, search, videos, channels, channel videos (continuation), Test, öffentliche Instanzen |
| `Store.swift` | Lokale Abos, Verlauf (+ Position zum Weiterschauen), Favoriten, Suchverlauf |
| `PlayerManager.swift` | `Streams` (Auswahl muxed formatStreams / Nur Audio / HLS live) und ein gemeinsamer `AVPlayer` mit Sperrbildschirm-Steuerung |
| `PlayerViewController.swift` | `AVPlayerViewController` eingebettet, Info-Zelle, ähnliche Videos; Hintergrund: Player beim Wechsel in den Hintergrund vom Layer trennen |
| `VideoListViewController.swift` | Basis für Listen (Laden, Paging, Pull-to-Refresh, Swipe-Aktionen) |
| `Home/Search/Subscriptions/Library/ChannelViewController.swift` | Tabs bzw. Kanalseite |
| `SettingsViewController.swift` | Einstellungen + `InstancePickerViewController` |
| `Cells.swift` | `VideoCell`, `ChannelCell`, `ChannelHeaderView`, `VideoInfoCell`, `MessageView` |

## Verlauf

- **0.0.1**: Erste Version mit Invidious: Start (Trends/Musik/Gaming/Beliebt), Suche (Videos/Kanäle), Player mit
  Qualitätswahl/Nur Audio/Weiterschauen, Hintergrund-Audio, Bild-in-Bild (iPad), lokale Abos und Feed, Verlauf, Favoriten,
  Instanz-Auswahl und -Test.
