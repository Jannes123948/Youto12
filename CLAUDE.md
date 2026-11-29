# CLAUDE.md – Youto12

YouTube-Client für **iOS 12+** (UIKit, Swift 5). Datenquelle: **InnerTube** (YouTube-interne API, direkt vom Gerät).
Sprache der App, der Commits und der Kommunikation mit dem Nutzer: **Deutsch**.

- Repo (privat): https://github.com/Jannes123948/Youto12
- Releases: `v0.0.1` (Invidious), `v0.0.2` (InnerTube + Shorts), `v0.0.3` (DASH→HLS), `v0.0.4` (aktuell, Anmeldung, Qualitätsstufen, Hintergrund-Fix), jeweils mit unsignierter `Youto12.ipa`
- Lokal: Git und GitHub CLI (`gh` als Jannes123948 angemeldet), Python 3.12 + Pillow.
- Entwickelt wird auf **Windows** (kein Xcode lokal!). Gebaut wird nur über GitHub Actions (macOS-Runner).
- Installation beim Nutzer: Sideloadly / AltStore.
- Git-Identität im Repo: `user.name = Jannes123948`, E-Mail = GitHub-**noreply**-Adresse (niemals die private Mail).
- Commit-Nachrichten über Datei (`git commit -F`), weil PowerShell 5.1 Anführungszeichen zerlegt.

## Datenquelle (InnerTube, `InnerTube.swift`)

Invidious (0.0.1) war ein Fehlschlag: Öffentliche Instanzen sperren ihre API (HTTP 403, Stand 11/2026). Deshalb jetzt direkt:
- **WEB-Client** (`clientVersion 2.20251120.01.00`) für `search`, `browse` (Kanal-Tabs), `next` (ähnliche Videos, Kanal-Avatar).
  Antworten generisch parsen (`Parser.items`): `videoRenderer`, `lockupViewModel` (neues Layout), `shortsLockupViewModel`,
  `reelItemRenderer`, `channelRenderer`, `continuationItemRenderer` → Token.
- **Player:** **IOS-Client** (20.10.4) liefert `hlsManifestUrl` ohne Signatur/PO-Token (getestet). Fallback **ANDROID_VR**
  (1.62.27) mit MP4 itag 18 + Audio itag 140. Stream-URLs sind an die IP des Geräts gebunden, deshalb holt das Gerät sie selbst.
- **Wichtig:** Der IOS-Client liefert bei Shorts **und** auf dem Gerät oft auch bei Videos **kein** `hlsManifestUrl`,
  sondern nur `adaptiveFormats` (fMP4 mit `initRange`/`indexRange`). ANDROID_VR verlangt dann oft eine Bot-Prüfung.
  Deshalb `DashHLS` (in `HLS.swift`): sidx jeder Spur per Range-Request lesen, daraus fMP4-HLS mit `#EXT-X-MAP` +
  `#EXT-X-BYTERANGE` bauen (avc1-Spuren + Standard-Audio 140, `audioTrack.audioIsDefault`). Reihenfolge in `player()`:
  YouTube-HLS → eigenes HLS aus DASH → ANDROID_VR.
- **HLS** (`HLS.swift`): Master enthält avc1 **und** VP9. iOS 12 kann kein VP9, deshalb filtert `HLSMaster` auf avc1.
  Feste Qualität = Master mit nur dieser Auflösung, ausgeliefert über `HLSLoader` (AVAssetResourceLoader, Schema `youto12hls`).
- **Abo-Feed:** RSS `feeds/videos.xml?channel_id=` (genaues Datum, Shorts erkennbar an `/shorts/`-Link), 10 Minuten Cache.
- Suchparameter: Videos `EgIQAQ%3D%3D`, Shorts `EgIQCQ%3D%3D`, Kanäle `EgIQAg%3D%3D`, beliebt/Woche `CAMSBAgDEAE=`;
  Kanal-Tabs: Videos `EgZ2aWRlb3PyBgQKAjoA`, Shorts `EgZzaG9ydHPyBgUKA5oBAA%3D%3D`.
- Startseite ohne Login und `FEtrending` liefern nichts bzw. HTTP 400. Deshalb „Für dich“ = ähnliche Videos zu den
  letzten 4 Verlaufseinträgen, Kategorien = Suche „beliebt diese Woche“.
- Bricht etwas: zuerst die Client-Versionen erhöhen und die Renderer-Namen prüfen (mit Python gegen die API testen).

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
| `AppDelegate.swift` | Audio-Session `.playback`, `MainTabBarController` (Start, Shorts, Suche, Abos, Mediathek) |
| `Settings.swift` | UserDefaults: Region (`gl`), Qualität, Hintergrund, Verlauf; Notifications |
| `Models.swift` | `Video` (Codable, mit `isShort`), `VideoDetails`, `ChannelInfo`, `VideoPage`, `SearchPage` |
| `InnerTube.swift` | JSON-Helfer `J`, `Parser`, `RSSParser`, Client (search, channel, feed, popular, forYou, next, player, videoDetails) |
| `HLS.swift` | `HLSMaster` (avc1-Filter, Qualitäten), `HLSLoader` |
| `ShortsViewController.swift` | Vertikaler Shorts-Player (Tab: Entdecken/Abos; aus Listen: feste Liste), eigener AVPlayer mit Schleife |
| `Store.swift` | Lokale Abos, Verlauf (+ Position zum Weiterschauen), Favoriten, Suchverlauf |
| `PlayerManager.swift` | `Streams` (HLS Auto/fest, MP4, Nur Audio; `makeItem`) und ein gemeinsamer `AVPlayer` mit Sperrbildschirm-Steuerung |
| `PlayerViewController.swift` | `AVPlayerViewController` eingebettet, Info-Zelle, ähnliche Videos; Hintergrund: Player beim Wechsel in den Hintergrund vom Layer trennen |
| `VideoListViewController.swift` | Basis für Listen (Laden, Paging, Pull-to-Refresh, Swipe-Aktionen) |
| `Home/Search/Subscriptions/Library/ChannelViewController.swift` | Tabs bzw. Kanalseite |
| `SettingsViewController.swift` | Einstellungen (erreichbar über ⚙ in der Mediathek) |
| `Cells.swift` | `VideoCell`, `ChannelCell`, `ChannelHeaderView`, `VideoInfoCell`, `MessageView` |

## Verlauf

- **0.0.1**: Erste Version mit Invidious: Start (Trends/Musik/Gaming/Beliebt), Suche (Videos/Kanäle), Player mit
  Qualitätswahl/Nur Audio/Weiterschauen, Hintergrund-Audio, Bild-in-Bild (iPad), lokale Abos und Feed, Verlauf, Favoriten,
  Instanz-Auswahl und -Test.
- **0.0.2**: Umstieg auf InnerTube (Invidious: HTTP 403). HLS bis 1080p mit Qualitätswahl, Shorts-Tab (Entdecken/Abos),
  Shorts in Suche und auf Kanalseiten, „Für dich“ aus dem Verlauf, Abo-Feed per RSS, Einstellungen in der Mediathek.
- **0.0.3**: Wiedergabe-Fix („Video kann nicht abgespielt werden“ bei Shorts und Videos): eigenes HLS aus DASH-Spuren,
  Option „Auto (direkt)“, Nur Audio über HLS; Shorts mit Hochkant-Vorschaubild (`oar2.jpg`) und bildschirmfüllend.
- **0.0.4**: Hintergrund-Wiedergabe-Fix (Player schon bei `willResignActive` von der Bildschicht trennen, im Hintergrund
  sofort `play()`, bei `didBecomeActive` wieder anhängen). Qualitätsstufen mit Bildrate (`HLSMaster.label`, z. B. 720p60)
  + ⚙-Knopf im Video. **Google-Anmeldung** (`Account.swift`): WKWebView-Login (Safari-UA), YouTube-Cookies im Schlüsselbund,
  WEB-Anfragen mit `Cookie` + `SAPISIDHASH`/`SAPISID1PHASH`/`SAPISID3PHASH`; Alternative: Cookies einfügen.
  Angemeldet: Start „Für dich“ = `FEwhat_to_watch`, Shorts „Entdecken“ = Shorts aus der Startseite (+ Themen),
  Abo-Import über `FEchannels`. Ungetestet mit echtem Konto.
