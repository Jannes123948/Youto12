# CLAUDE.md – Youto12

YouTube-Client für **iOS 12+** (UIKit, Swift 5). Datenquelle: **InnerTube** (YouTube-interne API, direkt vom Gerät).
Sprache der App, der Commits und der Kommunikation mit dem Nutzer: **Deutsch**.

- Repo (privat): https://github.com/Jannes123948/Youto12
- Releases: `v0.0.1` (Invidious), `v0.0.2` (InnerTube + Shorts), `v0.0.3` (DASH→HLS), `v0.0.4` (Anmeldung,
  Qualitätsstufen, Hintergrund-Fix), `v0.0.5` (neue Oberfläche mit Mini-Player), `v0.0.5.5` (Android-VR ohne PO-Token,
  Shorts-Ersatzquellen, Anmelde-Fix), `v0.0.5.6` (Shorts: normale Tonspur, Zeitlimit), `v0.0.6` (lokaler Stream-Proxy),
  `v0.0.7` (Shorts: erste 10 s vorladen, kein Neulade-Kreislauf),
  `v0.0.7.2` (Client-Wechsel im Proxy gegen 1:02), `v0.0.8` (vier Wiedergabe-Wege ①–④),
  `v0.0.8.1` (Shorts-Vorladen repariert), `v0.0.8.2` (① spielt im iOS-Player), `v0.0.8.3` (Hintergrund/Bild-in-Bild), `v0.0.9` (Tonspuren/KI-Synchronisation, Symbole, Vollbild-⚙), `v0.0.9.1` (Automatisch = Pi/Web), `v0.0.9.2` (Automatisch = Pi → Android-VR → Web, BotGuard-Fix), `v0.1.0` (③ = Web-HLS mit Anmeldung + PO-Token), `v0.1.5` (Sprachwahl überall, Shorts-Vorladen), `v0.1.6` (③ mit Konto-Token, lange Shorts), `v0.2.0` (Anmelde-Nachfrage bei ③), `v0.2.2` (③ ohne Stream-Token, Pi-Bild-Fix), `v0.2.3` (Shorts vorgepuffert, frischer Feed, ③ schneller), `v0.2.4` (Downloads, Suchvorschläge, ③-Löser einmal übersetzt, Sprache pro Video), `v0.2.5` (⋮ überall rechts, Download-Symbol oben), `v0.2.6` (Download-Quelle/③-Downloads, Warteschlange, Wiederholen), `v0.2.7` (⌄ über dem Video, Start-Tab rot, Shorts-Ton immer), `v0.2.8` (③ lässt abgelehnte Stufen weg), `v0.2.9` (Download-Quellen als Kette, Fehler sichtbar, Nur Ton über ③), `v0.3.0` (Shorts-Downloads, Ordner Videos/Shorts, Startseite offline), `v0.3.1` (Youto12-Player, Hell/Dunkel), `v0.3.2` (Shorts-Oberfläche neu, Kommentare schreiben), `v0.3.3` (Weitere Videos im Vollbild, Restzeit, Von vorne), `v0.3.5` (Shorts-Doppeltippen = Herz, Start-Wächter, ③-Download mit Ersatzquelle; 0.3.4 ohne Release), `v0.3.6` (aktuell, Start-Wächter wechselt den Weg + Meldung mit Grund), jeweils mit unsignierter `Youto12.ipa`
- Lokal: Git und GitHub CLI (`gh` als Jannes123948 angemeldet), Python 3.12 + Pillow.
- Entwickelt wird auf **Windows** (kein Xcode lokal!). Gebaut wird nur über GitHub Actions (macOS-Runner).
- Installation beim Nutzer: Sideloadly / AltStore.
- Git-Identität im Repo: `user.name = Jannes123948`, E-Mail = GitHub-**noreply**-Adresse (niemals die private Mail).
- Commit-Nachrichten über Datei (`git commit -F`), weil PowerShell 5.1 Anführungszeichen zerlegt.
- Größere Python-Patches als Datei im Scratchpad ablegen und ausführen (Heredocs mit „“-Zeichen brachen in Bash ab).

## Stand 11.12.2026 – hier weitermachen

- **Aktuell: `v0.3.6`**, alle Builds grün, auf dem Gerät **ungetestet** (0.3.1–0.3.3 an einem Tag).
- Zuerst Rückmeldung holen: Youto12-Player (Hoch/Quer, Weitere Videos, Restzeit, Von vorne), Hell/Dunkel,
  Shorts-Oberfläche + Ladezeit (vorher ~20 s), Like-/Abozahl, Kommentare schreiben (echtes Konto!), Abo auf YouTube.
- Offen/ungetestet: `createComment` baut die Parameter selbst (YouTube.js-Protobuf), falls YouTube keine liefert;
  Abo wird bei Anmeldung auch auf YouTube gesetzt (`InnerTube.subscribe`, in `Store.toggleSubscription`).
- **GitHub Actions:** privates Repo, macOS-Minuten zählen 10×; das Limit war am 10./11.12. mehrfach erreicht
  (Annotation „spending limit“). Nur Doku → `[skip ci]`; Stream-Test startet bei Push auf HLS.swift/Proxy.swift von
  selbst → abbrechen, wenn nicht gebraucht. Mac-Runner stehen oft in der Warteschlange.

## Wünsche des Nutzers (Stand 0.0.5)

- Aussehen **wie eine typische Video-App** (Feed mit großen Kacheln, Chips, Mini-Player, Video-Seite mit Knopfreihe,
  Untermenüs von unten). **Keine 1:1-Kopie** von YouTube (kein YouTube-Logo/-Icon, eigenes Logo „Youto12“, roter Kreis mit Play).
- Qualität im Video hinter **⚙** (Untermenüs Qualität / Geschwindigkeit / Untertitel); gewählte Qualität **wird gemerkt**
  (`Settings.lastQualityLabel`).
- Qualitätsstufen wie bei YouTube: 144p, 240p, 360p, 480p, 720p60, 1080p60 (nur was das Video hat).
- Keine abgeschnittenen Knopftexte (Knöpfe immer in Textbreite, Reihen scrollbar – nie `fillEqually`).
- Shorts, Anmeldung mit Google für personalisierte Videos/Shorts, Hintergrund-Wiedergabe.
- Version gibt der Nutzer vor (auch vierstellig wie 0.0.5.5); nach jedem Release CLAUDE.md und Memory aktualisieren.
- Release-Beschreibung mit Abschnitten **Neu / Behoben / Bekannt** (`gh release edit vX --notes-file`).
- Nutzer schreibt kurz und ungeduldig; er will, dass Fehler selbst gefunden werden, statt Rückfragen. Trotzdem gezielt
  nach ⚙ → „Stream-Infos“ fragen (dort steht die Quelle inkl. Grund, warum Android-VR abgelehnt hat).
- Shorts: die nächsten 4 vorladen = **die ersten 10 s Video** (nicht nur die Daten).
- Wunsch „echtes YouTube-Logo“ wurde abgelehnt (Marke) – eigenes Logo bleibt.

## Datenquelle (InnerTube, `InnerTube.swift`)

Invidious (0.0.1) war ein Fehlschlag: Öffentliche Instanzen sperren ihre API (HTTP 403, Stand 11/2026). Deshalb jetzt direkt:
- **WEB-Client** (`clientVersion 2.20251120.01.00`) für `search`, `browse` (Kanal-Tabs, Startseite, Abos), `next`
  (ähnliche Videos, Kanal-Avatar, Likes `likeButtonViewModel.title`, Kommentar-Token `itemSectionRenderer` mit
  `sectionIdentifier == "comment-item-section"`). Kommentare: `next` mit Token → `commentEntityPayload`
  (`properties.content`, `author.displayName/avatarThumbnailUrl`, `toolbar.likeCountNotliked/replyCount`), nächste Seite =
  letzter `continuationItemRenderer` in `onResponseReceivedEndpoints`.
  Antworten generisch parsen (`Parser.items`): `videoRenderer`, `lockupViewModel` (neues Layout), `shortsLockupViewModel`,
  `reelItemRenderer`, `channelRenderer`/`gridChannelRenderer`, `continuationItemRenderer` → Token. Kanalbilder:
  `channelThumbnailSupportedRenderers` bzw. `avatarViewModel` im Lockup.
- **Player:** **IOS-Client** (20.10.4). Untertitel: `captions.playerCaptionsTracklistRenderer.captionTracks[].baseUrl`
  + `&fmt=json3` (events/segs), eigene Anzeige im `contentOverlayView` (funktioniert auch im Vollbild).
- **Wichtig:** Der IOS-Client liefert bei Shorts **und** auf dem Gerät oft auch bei Videos **kein** `hlsManifestUrl`,
  sondern nur `adaptiveFormats` (fMP4 mit `initRange`/`indexRange`). ANDROID_VR verlangt oft eine Bot-Prüfung.
  Deshalb `DashHLS` (in `HLS.swift`): sidx jeder Spur per Range-Request lesen, daraus fMP4-HLS mit `#EXT-X-MAP` +
  `#EXT-X-BYTERANGE` bauen (avc1-Spuren je Qualitätsstufe + Standard-Audio, `audioTrack.audioIsDefault`).
  Reihenfolge in `player()` (seit nach 0.0.5): **ANDROID_VR** (DASH → eigenes HLS, braucht kein PO-Token; lehnt Shorts
  mit LOGIN_REQUIRED ab) → iOS: YouTube-HLS → iOS: eigenes HLS aus DASH (iOS-Streams brauchen eigentlich PO-Token →
  vermutlich Ursache für 1:02) → VR-MP4. `Settings.streamSource` (Schlüssel `streamSource2`) kann das erzwingen.
  `sourceName` enthält bei iOS-Fallback den Grund, warum Android-VR abgelehnt hat (sichtbar in „Stream-Infos“).
  Shorts zusätzlich: `playerAlternative` Schritt 1 = ANDROID-Client (DASH→HLS), Schritt 2 = ANDROID MP4 itag 18.
  Getestet von Windows (11/2026): VR ok für Videos, **LOGIN_REQUIRED für alle Shorts** (alle VR-Versionen);
  IOS/ANDROID ok für Shorts; IOS_MUSIC, ANDROID_MUSIC, IOS_CREATOR, ANDROID_UNPLUGGED → LOGIN_REQUIRED;
  WEB/MWEB/TV → „Seite muss neu geladen werden“ (bräuchten signatureTimestamp + Signatur-Entschlüsselung).
- Shorts-Tonspuren gibt es mehrfach mit gleicher itag (`xtags` drc = komprimiert, vb = Sprachverstärkung) → nur die
  normale Spur behalten (in `parsePlayer`).
- **Stream-Test-Ergebnis (11/2026, macOS-Runner):** Unsere Pipeline (DashHLS + Proxy + AVPlayer) spielt über 1:02
  hinaus, Seek um +90 s funktioniert, Video läuft bis zum Ende – mit **jedem** Client (VR, iOS, Android), mit und ohne
  Proxy. Der Code ist also richtig; das 1:02-Problem entsteht nur auf dem Gerät/Anschluss des Nutzers (YouTube-Seite).
- Dateien einer itag sind bei allen Clients **byte-gleich** (gleiche `contentLength`, `indexRange`, `lastModified`/`lmt`).
  Android-VR lehnt auch manche normale Videos ab (z. B. `9bZkp7q19f0`, LOGIN_REQUIRED) → dort greift der iOS-Weg.
- **Client-Wechsel im Proxy (0.0.7.2):** Fehlschlag eines Stücks → abwechselnd frische URL desselben Clients und Wechsel
  zum nächsten Client (`ANDROID_VR` → `ANDROID` → `IOS`, `switchClient`/`trySwitch`, nur bei gleichem `lmt`), bis 6
  Versuche. Alle Spuren des Videos ziehen mit um; Log „Wechsel zu Client …“ in Stream-Infos. Test-Hook
  `LocalProxy.testRefuse` + `REFUSE_AFTER=<Byte>` im Stream-Test simuliert die Sperre.
- **Wiedergabe-Wege ①–④ (0.0.8)**, umschaltbar in Einstellungen und im Video unter ⚙ → „Wiedergabe-Weg“
  (`StreamSource` .web/.tv/.potoken/.server, Code in `AltSources.swift`):
  ① `WebPlayerView` + `WebPlayerPage`: IFrame-API im WKWebView, Seite mit Origin/Referer `https://com.youto12.app`
  (App-Kennung, wie YouTube es verlangt); bei Fehler 101/150/152/153 automatisch m.youtube.com mit eingespieltem
  Skript (nur `<video>` sichtbar). `player()` holt dafür nur Metadaten. **Ab 0.0.8.2 Übergabe an den iOS-Player:**
  Web-Player startet stumm und unsichtbar (alpha 0.01); `sourceScript` (in allen Frames, auch im Embed-iFrame)
  meldet `video.currentSrc` (iOS 12 hat kein MSE → echte googlevideo-/HLS-URL, keine Werbung: `.ad-showing` und
  Längenvergleich) → `handOffToNative` spielt sie im AVPlayer (Vollbild, Hintergrund, PiP). Ohne Adresse nach 12 s
  bleibt der Web-Player sichtbar mit Ton. Neu laden (`PlayerManager.onNeedsWebReload`) geht über den Web-Player.
  ② `Decipher.swift`: TV-Seite (`/tv`, Cobalt-UA) → Version, visitorData, `tv-player-ias.js`, `signatureTimestamp`;
  Löser yt-dlp/ejs (Public Domain, `tools/solver/`, in CI mit esbuild auf Safari 12 gesenkt → Data-Asset `solver`)
  in JavaScriptCore; vorverarbeiteter Player in Caches. Test `solvertest.yml`: Löser OK (~2 s, danach sofort),
  **TV-Client selbst wird abgelehnt** (Windows: „Seite muss neu geladen werden“, GitHub: LOGIN_REQUIRED Bot-Prüfung);
  bei Anmeldung werden Cookies mitgeschickt. WEB/MWEB liefern 11/2026 nur SABR (keine URLs).
  ③ `BotGuard.swift`: `jnn/v1/Create` → Interpreter im versteckten WKWebView → `GenerateIT` → Minter;
  Token für visitorData (`visitor_id`) als `&pot=` an iOS-Streams + Player-Token für die Video-ID.
  **Test 12/2026** (`potest.yml`, macOS-WKWebView; Token für eine vorgegebene Besucher-ID per Eingabe `visitor`,
  dann Streams vom Windows-PC mit Python geprüft): BotGuard liefert Token in ~2 s (Fehler vorher: VM startete,
  bevor die versteckte Seite geladen war → jetzt Meldung `ready` abwarten). Aber: **iOS- und Android-Streams brechen
  vom Heimanschluss nach dem Anfang mit 403 ab (= 1:02), auch mit Web-Token** (iOS braucht App-Attest-Token);
  WEB/MWEB (mit sts) liefern auch mit Token nur SABR (+ itag 18); TVHTML5 „Seite muss neu geladen werden“.
  **Android-VR lädt komplett in 1080p** (ohne Token). Von GitHub aus: alle Clients LOGIN_REQUIRED (Bot-Prüfung).
  **Ab 0.1.0 ist ③ = WEB-Client mit Safari-UA `…Version/15.5 Safari/605.1.15,gzip(gfe)` (wie yt-dlp „web_safari“),
  angemeldet (Cookies), Player-Token (Video-ID) + sts → `hlsManifestUrl` (avc1+AAC, itag 95 = 720p, 96 = 1080p),
  Stream-Token als `/pot/<token>` im Manifest-Pfad **vor** `/file/index.m3u8` (`manifestWithPot`, wie yt-dlp; dahinter
  → 403), `/n/` im Pfad wird gelöst. Token-Bindung wie yt-dlp (`pot/utils.py get_webpo_content_binding`): angemeldet =
  **datasyncId** (`responseContext.mainAppWebResponseContext.datasyncId`, ganze Zeichenkette „x||“; deshalb erst
  Player-Anfrage mit Video-ID-Token, dann Stream-Token), Experiment `html5_generate_content_po_token` = Video-ID,
  abgemeldet = visitorData. `firstWorking` probiert Konto → Video → Besucher (Master + Stufe + erstes Stück), Fehler
  mit HTTP-Codes je Token. Nutzer meldete mit 0.1.5 HTTP 403 (vorher fehlte die datasyncId beim ersten Video).
  **Nach 0.2.0** (Nutzer: weiter 403, angemeldet): laut yt-dlp-PO-Token-Guide brauchen web_safari-**HLS** kein GVS-Token
  (in 0.1.0 hing es wirkungslos hinter `index.m3u8` → lief). Jetzt zuerst **ohne** Token, dann Konto/Video/Besucher;
  geprüft wird die Startvariante (`ordered.first`) mit AppleCoreMedia-UA. Stream-Infos: „Stream-Token: ohne/Konto/…“.
  Laut Nutzerberichten (yt-dlp #18181, #17456) liefern web_safari/web_embedded so 720p/1080p; **ohne Konto** (eigener Test)
  nur SABR bzw. web_embedded „nicht verfügbar“. Nutzer bestätigt: ③ spielt (angemeldet).
  **Sprachen im ③-HLS:** je Sprache ein eigener Variantensatz (eigene AUDIO-Gruppe) → AVPlayer nahm die erste
  (Italienisch o. ä.). `HLSMaster.pickLanguage` liest Sprache/Art aus `YT-EXT-XTAGS`, `/xtags/…` im URI, LANGUAGE/NAME
  der Gruppe; behält nur die bevorzugte Sprache (`AudioTracks.score`, „auto“ = wie YouTube: Deutsch, sonst Original),
  Rest in `audioChoices` → ⚙ → „Tonspur“ baut den Master neu (`sourceText`). Eine Gruppe mit mehreren Renditions →
  DEFAULT/AUTOSELECT umsetzen. „Auto (direkt)“ entfällt dann. Test: `hlstest.yml` (nachgebaute Master).
  ④ Invidious `/api/v1/videos/<id>?local=true` → eigenes HLS über den Proxy (Client „SERVER“).
  Proxy-Auffrischung: `streamURLs` → `altStreamURLs` für TVHTML5/IOS_PO/SERVER.
  Web-Test `webtest.yml` (macOS-WKWebView): von GitHub aus nicht aussagekräftig (Fehler 150 bzw. startet nicht).
- **Tonspuren (0.0.9):** Sprache/Art stehen im `xtags`-Parameter der Stream-URL (`acont=original|dubbed|dubbed-auto`,
  `lang=de`, Varianten `drc`/`vb`) – bei allen Clients und bei Invidious (dort fehlt `audioTrack`). `AudioTracks.pick`
  wählt bis zu 4 Spuren (eine je Sprache), bevorzugt nach `Settings.audioLanguage` („auto“ = Deutsch, sonst Original);
  `DashHLS` legt je Spur ein `EXT-X-MEDIA` an (erste = DEFAULT). Gleiche itag gibt es je Sprache → Proxy-Schlüssel und
  `streamURLs` nutzen `DashFormat.trackKey` (itag/lang[/drc|/vb]). ⚙ → „Tonspur“ wählt per AVMediaSelection.
  Web-Player: `hl:'de'`.
- **Symbole (0.0.9):** gezeichnet in `Icons.swift` (`Icons.set(button, …)`, Menü-Codes über `Icons.menu`). Textzeichen
  wie „⚙“ saßen zu hoch und bekamen mit „Tastenformen“ einen Unterstrich. ⚙ im Vollbild über
  `willBeginFullScreenPresentation` (Menüs dann vom Vollbild-VC aus, `presenter`). Tab-Leiste: `StableTabBar` gegen
  den iOS-12-Fehler (springende Knöpfe), nicht durchscheinend.
- **Web-Player schneller (0.0.9):** startet schon in `loadDetails`, Übergabe sobald `readyState >= 1`, bleibt danach
  geladen (`parkedWeb`, nächstes Video per `loadVideoById`); HLS-Adresse → `HLSMaster` → Qualitätsstufen.
- **Automatisch:** `Settings.effectiveSource(for: videoId)`: bei `.auto` → `.server`, wenn `ServerCheck` den Pi
  erreicht (`/api/v1/stats`, 2 s, 60 s gemerkt; beim Start/Aktivwerden), sonst Stufe je Video (`autoStage`):
  0 = **`.vr`** (Android-VR, HD), 1 = `.potoken` (nur angemeldet), 2 = `.web`. Fehler über den Pi → unerreichbar
  markieren und neu laden (→ VR); Weg lehnt ab oder bricht 3× ab (`PlayerManager.recover`) → `Settings.autoFallBack`
  (Grund in `autoLog` → Stream-Infos „Übersprungen“).
  Shorts nehmen bei Automatisch weiter `.own`. Alter Weg = `.own` („Eigener Player“).
  **Web-Weg unter iOS 12 nur 360p** (getestet 11/2026): YouTube gibt Browsern ohne MSE nur `formats` 360p, HD nur über
  SABR; WEB-`hlsManifestUrl` (selten) bis 1080p, aber Segmente → 403 (PO-Token/n). HD also nur über ④ oder Android-VR.
  Vollbild-⚙ erscheint per Tippen mit der AVKit-Steuerung, verschwindet nach 3,5 s beim Abspielen.
- **Lange Shorts (nach 0.1.5):** Android-Streams brechen ohne PO-Token nach ~1 Minute ab (403) → Shorts > 55 s
  (`lengthSeconds` aus der Android-Antwort) holt Schritt 0 über `longSource`: Pi (erreichbar, Weg auto/server) oder ③
  (angemeldet, Weg auto/potoken); scheitert das, bleibt die Android-Quelle.
- **Shorts-Quellen (0.0.8.1):** Schritt 0 = Android-Client mit eigenem HLS (nur so lassen sich die ersten 10 s in
  den Proxy vorladen), 1 = normaler Weg (`player(forShorts:)`, nie Web-Player), 2 = Android-MP4. `workingStep`
  merkt die zuletzt funktionierende Quelle; Vorladen (`prepared`, Schlüssel `id#step`) nutzt sie.
- **Offenes Hauptproblem: Abbruch bei 1:02 auf dem Gerät** (0.0.4–0.0.7, alle Videos; 0.0.5.5 zeitweise ab 0:15).
  Ab 0.0.7.2 soll der Client-Wechsel das abfangen – laut Nutzer (30.11.2026) **weiterhin 1:02**.
  Ab 0.0.8: Weg ① umgeht es (YouTubes Player), Rückmeldung zu ①–④ steht aus.
  In 0.0.6 mit Proxy: Bild bleibt stehen, Ton auch weg. Von Windows aus laden **alle** Segmente (VR und iOS, auch mit
  AppleCoreMedia-UA, auch sequenziell wie AVPlayer) → auf dem PC nicht reproduzierbar.
  Wahrscheinlichste Ursache: Auf dem Gerät lehnt YouTube Android-VR ab → Fallback iOS-Client → iOS-Streams ohne
  GVS-PO-Token werden nach ~1 Minute mit 403 abgewiesen (in yt-dlp so dokumentiert); auch frische URLs helfen nicht.
  Nächste Schritte: (1) Stream-Infos vom Nutzer holen (welche Quelle, welcher VR-Grund, welche HTTP-Codes);
  (2) Stream-Test auf macOS auswerten (s. u.); (3) falls VR auf dem Gerät abgelehnt wird: Client ohne PO-Token mit
  Signatur-Entschlüsselung (TVHTML5 + player-JS in JavaScriptCore) oder PO-Token (BotGuard) – beides aufwendig.
- **Wiederaufnahme** (`PlayerManager.recover`): nie, wenn der Nutzer pausiert hat (`rate == 0` und Item nicht fehlgeschlagen);
  Stall → erst nach 20 s; 403 im Fehlerlog → nur bei 3× in 15 s, höchstens alle 30 s, 5× je Video (vorher: Neulade-
  Kreislauf alle ~5 s, weil AVPlayer auch harmlose 403 meldet und jedes Neuladen `play()` aufrief). Max. 40 Versuche,
  dann „Die Wiedergabe bricht immer wieder ab“.
- **Lokaler Proxy** (`Proxy.swift`, ab 0.0.6): eigene DASH-HLS-Segmente als `http://127.0.0.1:<port>/s/<key>/<start>-<end>`
  (ohne BYTERANGE), `key = videoId-client-itag`. Bei Fehler: bis 3 Versuche, dazwischen `InnerTube.streamURLs` (frische
  URLs, mehrere Stücke teilen sich eine Anfrage, höchstens alle 4 s). Meldungen landen im Fehlerlog („Stück bei Byte …“).
  Vorladen (`preload`): Segment-Cache im Speicher, max. 60 MB; Shorts laden die ersten 10 s (Start-Variante + Ton) der
  nächsten 4 vor; `HLSMaster.startLabel` = Start-Variante (Shorts ≤ 720p), weil AVPlayer mit der ersten Variante beginnt.
- **Stream-Test** (`tools/streamtest/main.swift`, Workflow `streamtest.yml`, macOS-Runner): kompiliert `HLS.swift` +
  `Proxy.swift` mit Stub-`InnerTube`, spielt ein echtes Video im AVPlayer (150 s, Seek um +90 s in der Mitte) und
  protokolliert alle 2 s Position, Status, Bilder (`AVPlayerItemVideoOutput`), Puffer, Fehler. Läuft bei Push auf diese
  Dateien oder per `gh workflow run streamtest.yml -f video=<id>`; Auswertung: `gh run view <id> --log | grep ERGEBNIS`.
- **HLS** (`HLS.swift`): YouTube-Master enthält avc1 **und** VP9. iOS 12 kann kein VP9 → `HLSMaster` filtert auf avc1.
  Feste Qualität = Master nur mit dieser Stufe (`playlist(label:)`), ausgeliefert über `HLSLoader`
  (AVAssetResourceLoader, Schema `youto12hls`, Host `dash` für eigene Media-Playlists).
- **Abo-Feed:** RSS `feeds/videos.xml?channel_id=` (genaues Datum, Shorts erkennbar an `/shorts/`-Link), 10 Minuten Cache.
- Suchparameter: Videos `EgIQAQ%3D%3D`, Shorts `EgIQCQ%3D%3D`, Kanäle `EgIQAg%3D%3D`, beliebt/Woche `CAMSBAgDEAE=`;
  Kanal-Tabs: Videos `EgZ2aWRlb3PyBgQKAjoA`, Shorts `EgZzaG9ydHPyBgUKA5oBAA%3D%3D`.
- Ohne Login: Startseite `FEwhat_to_watch` leer, `FEtrending` HTTP 400 → „Alle“ = ähnliche Videos zu den letzten 4
  Verlaufseinträgen, Kategorien = Suche „beliebt diese Woche“. Mit Login: `FEwhat_to_watch` (Shorts daraus für die Shorts-Reihe).
- **Anmeldung** (`Account.swift`): WKWebView-Login (Safari-UA), YouTube-Cookies im Schlüsselbund, WEB-Anfragen mit
  `Cookie` + `SAPISIDHASH`/`SAPISID1PHASH`/`SAPISID3PHASH`; Alternative „Cookies einfügen“. Like: `like/like`,
  `like/removelike`. Abo-Import: `FEchannels`. **Mit echtem Konto ungetestet.**
- Bricht etwas: zuerst die Client-Versionen erhöhen und die Renderer-Namen prüfen (mit Python gegen die API testen).

## Harte Einschränkungen (iOS 12)

- **Kein SwiftUI, keine SF Symbols, kein Combine, kein async/await, keine Scene-Delegates, kein Diffable Data Source.**
- Keine `.systemBackground`-Farben usw. (iOS 13), sondern eigene Farben in `Theme.swift` (dunkles Design).
- Icons werden mit `UIBezierPath` in `Icons.swift` gezeichnet.
- Deployment Target 12.0, iPhone + iPad (`TARGETED_DEVICE_FAMILY = "1,2"`, nötig für Bild-in-Bild auf dem iPad), arm64.
- Menüs als `BottomSheetController` (`presentMenu`, `presentSheet`), nicht `UIAlertController.actionSheet`.
- Eigenschaftsnamen, die UIKit (iOS 18 SDK) schon hat, vermeiden (z. B. `tab` auf UIViewController).
- **Tabellen nie teilweise aktualisieren** (`reloadRows`), wenn sich die Zeilenzahl gleichzeitig ändern kann → Absturz (0.0.3).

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
| `AppDelegate.swift` | Audio-Session; `MainTabBarController` (Start, Shorts, Abos, Mediathek) ist **Gastgeber des Players**: `play(_:)`, `setMini(_:animated:)`, `closePlayer()`, `minimizeAndPush(_:)`; Mini-Player 60 pt über der Tab-Leiste, `additionalSafeAreaInsets` |
| `PlayerViewController.swift` | Video-Seite (Kind des Tab-Controllers, Frame-Layout): Leiste ⌄/⚙, `AVPlayerViewController`, Untertitel, Mini-Modus, ⚙-Menü, Infos, ähnliche Videos, Hintergrund-Wiedergabe |
| `VideoInfoCell.swift` | Titel, Kanalzeile, Knopfreihe (Mag ich, Teilen, Speichern, Qualität), Beschreibungs- und Kommentar-Karte |
| `Sheets.swift` | `BottomSheetController`, `MenuViewController`/`MenuEntry` (mit Untermenüs), `DescriptionViewController`, `CommentsViewController` |
| `Feed.swift` | `BrandView` (Logo), `installTopBar`, `showVideoMenu` (⋮), `ChipBar`, `FeedCell` (große Kachel), `ShortsShelfCell`/`ShortCardCell` |
| `PlayerManager.swift` | `Streams` (Optionen, gemerkte Qualität, `makeItem`), gemeinsamer `AVPlayer`: Sperrbildschirm, Geschwindigkeit, keine Auto-Sperre, **automatische Wiederaufnahme**, Fehlerlog |
| `InnerTube.swift` | JSON-Helfer `J`, `Parser`, `RSSParser`, Client (search, channel, feed, popular, forYou, home, next, player, comments, captions, like, accountName, subscribedChannels) |
| `WebPlayerView.swift` / `WebPlayerPage.swift` | Weg ①: YouTube-IFrame-Player im WKWebView, Rückfall m.youtube.com |
| `Decipher.swift` | Weg ②: TV-Seite, Player-Skript, Signatur-/n-Löser in JavaScriptCore |
| `BotGuard.swift` | Weg ③: PO-Token aus YouTubes BotGuard im versteckten WKWebView |
| `AltSources.swift` | `InnerTube`-Erweiterung für ①–④ (Web-Metadaten, TV, PO-Token, Invidious) |
| `HLS.swift` | `HLSMaster`, `DashHLS` (sidx → HLS), `HLSLoader` |
| `Proxy.swift` | `LocalProxy`: HTTP-Server auf 127.0.0.1 (Network.framework). Eigene DASH-HLS-Segmente laufen darüber (`/s/<key>/<start>-<end>`), die App lädt per URLSession; bei 403 frische URLs (`InnerTube.streamURLs`) und dasselbe Stück erneut |
| `Account.swift` | Keychain, `Account` (Cookies, SAPISIDHASH), `LoginViewController` |
| `ShortsViewController.swift` | Vertikaler Shorts-Player (Tab: Entdecken/Abos; aus Listen: feste Liste), eigener AVPlayer mit Schleife |
| `VideoListViewController.swift` | Basis für Listen (große Kacheln oder kompakt, Shorts-Reihe, Paging, Pull-to-Refresh, Swipe) |
| `Home/Search/Subscriptions/Library/ChannelViewController.swift` | Start (Chips + Shorts-Reihe), Suche (über 🔍 oben), Abos, Mediathek (kompakt, ⚙ = Einstellungen), Kanal |
| `SettingsViewController.swift` | Konto, Wiedergabe (Qualität, Hintergrund, Stream-Quelle), Inhalte, Info |
| `Settings.swift` / `Store.swift` / `Models.swift` / `Cells.swift` / `Theme.swift` / `Icons.swift` / `Fmt.swift` | Einstellungen, lokale Daten, Modelle, kompakte Zellen, Farben/Knöpfe, Vektor-Icons, Formatierung |

## Verlauf

- **0.0.1**: Erste Version mit Invidious.
- **0.0.2**: Umstieg auf InnerTube (Invidious: HTTP 403). HLS bis 1080p, Shorts-Tab, „Für dich“ aus dem Verlauf, Abo-Feed per RSS.
- **0.0.3**: Wiedergabe-Fix: eigenes HLS aus DASH-Spuren; Shorts hochkant (`oar2.jpg`) und bildschirmfüllend.
- **0.0.4**: Hintergrund-Wiedergabe-Fix (Player schon bei `willResignActive` von der Bildschicht trennen), Qualitätsstufen
  mit Bildrate (z. B. 720p60), Google-Anmeldung, Absturz beim Abspielen behoben (`reloadRows`).
- **0.0.5**: Neue Oberfläche: Feed mit großen Kacheln, Kategorie-Chips, Shorts-Reihe, eigenes Logo + 🔍 oben, Mini-Player,
  Video-Seite mit Knopfreihe, Beschreibung und Kommentaren als Panel von unten, ⚙-Menü (Qualität, Geschwindigkeit,
  Untertitel, Stream-Infos), ⋮-Menü an Videos, Likes (angemeldet). Qualität wird gemerkt, keine Auto-Sperre während der
  Wiedergabe, automatische Wiederaufnahme bei Hängern, Stream-Quelle wählbar, keine abgeschnittenen Knopftexte.
- **0.0.5.5**: Wiedergabe zuerst über Android-VR (kein PO-Token → Fix für Abbruch bei 1:02, ungetestet), 403 → sofort
  neu laden; Shorts: Ersatzkette Android-Client HLS → MP4 360p, Fehlerliste statt endlosem Laden; Anmeldung mit echter
  iOS-Kennung + Knopf „Ansicht“ (PC-Firefox / Mac-Safari). Echtes YouTube-Logo abgelehnt (Marke).
- **0.0.5.6**: Shorts: normale Tonspur statt drc/vb-Variante (`xtags`), 20 s Zeitlimit je Quelle.
- **0.0.6**: Shorts: Daten der nächsten 4 vorladen; lokaler Proxy für Segmente (gegen Abbruch bei 0:15/1:02, Vorspulen);
  Neulade-Kreislauf alle 5 s entschärft (Neuladen nur ohne Nutzer-Pause, 403 erst bei 3× in 15 s).
- **0.0.7**: Shorts: erste 10 s der nächsten 4 Shorts im Speicher (Proxy-Cache), Shorts starten mit ≤ 720p; Stall →
  erst nach 20 s neu laden (Nutzer meldete weiterhin Neuladen alle paar Sekunden). Stream-Test-Workflow neu.
  **Weiterhin offen:** Abbruch bei 1:02 (Bild steht, Ton weg).
- **0.0.8**: Vier umschaltbare Wiedergabe-Wege: ① Web-Player, ② TV-Client + Signatur-Löser, ③ PO-Token (BotGuard),
  ④ eigener Invidious-Server. Tests auf macOS: Signatur-Löser, Web-Player.
- **0.3.6:** Nutzer: neues Video im Youto12-Player schwarz + stumm, auch Zurückschieben hilft nicht (Ursache offen).
  `checkStart`: 4 s neu anspringen → 10 s neu aufbauen → nächster Weg (`autoFallBack` / Pi `markUnreachable`) →
  Meldung `startDiagnosis` (Weg, Qualität, Status, reasonForWaitingToPlay, HTTP-Fehler). **Foto dieser Meldung holen.**
- **0.3.5:** Shorts: Tipp-Geste ignoriert Knöpfe/Bilder mit eigener Geste (Like/Abo pausierte das Short), Doppeltippen
  = Mag ich + Herz-Animation (`showHeart`). Aus 0.3.4: `PlayerManager.checkStart` (neues Video hängt bei 0 s → nach 4 s
  neu anspringen, nach 10 s neu aufbauen), unsichtbarer Web-Player ohne Berührungen, `LocalProxy.whenReady` (Download
  wartet auf den Server), ③-Download scheitert beim Laden → `choices(skipPo:)` + `Downloads.closest` (andere Quelle,
  gleiche/nächstniedrigere Qualität). Nutzer meldete: neues Video schwarz ohne Ton (Ursache ungeklärt → Stream-Infos holen).
- **0.3.3:** `MoreVideosView.swift`: „Weitere Videos“ im Vollbild (Chips Alle / Von <Kanal> / Ähnlich / Empfehlungen /
  Kürzlich hochgeladen, große Kacheln, `MoreVideoCard`); Zeit antippen = Restzeit (`showRemaining`), Video zu Ende =
  Von-vorne-Symbol (`playIcon` 2, `Icons.drawReplay`), Leiste inline 6 pt höher (Punkt wurde vom `videoBox` abgeschnitten),
  `timeLabel` mit `intrinsicContentSize` (sizeToFit ließ die Polsterung weg → abgeschnitten), `Settings.autoRotate`.
- **0.3.2:** Shorts-Oberfläche wie YouTube (`ShortActionButton`: Herz+Zahl, Kommentare+Zahl, Speichern, Teilen, Download,
  Kanalbild; unten Avatar, Name/@handle, Abonnieren, Titel, Pille „Automatisch synchronisiert“; oben Zurück/Suche/⋯ mit
  Qualität, Tonspur, Geschwindigkeit, Download, Stream-Infos; Navigationsleiste versteckt, Fortschrittsbalken).
  Like-Zahl aus `next`: `defaultButtonViewModel`/`toggledButtonViewModel` title (= Zahl wenn geliked), `likeStatus`,
  Kommentarzahl aus `engagementPanelTitleHeaderRenderer.contextualInfo`, Handle aus `canonicalBaseUrl`. Abozahl ±1
  (`Fmt.bump`, gerundete Zahlen bleiben). Kommentare schreiben (`comment/create_comment`, `CommentsViewController(videoId:)`).
  Shorts schneller: lange Shorts (> 55 s) starten über Android, ③/Pi lädt nebenher und übernimmt bei 40 s (`longUpgrade`);
  Zeitlimits 10 s/8 s statt 20 s/12 s.
- **0.3.1:** Youto12-Player (`VideoPlayerView.swift`, `Settings.ownPlayer`, auch für iOS 27): eigene Steuerung hoch/quer,
  PiP über `AVPictureInPictureController(playerLayer:)`, Vollbild = `FullscreenPlayerController`. Symbole neu (`Icons.vec`,
  24er-Raster). Hell/Dunkel/Automatisch (`Settings.appearance`, `Theme` berechnet, `AppDelegate.rebuildUI`). „Original“
  = auch ungekennzeichnete Spur; ③ ohne und mit Player-Token gleichzeitig. Nur Ton über ③ ohne eigene Tonspur:
  Ton aus den TS-Stücken (`TSAudio.extract`).
- **0.3.0:** **Downloads:** Automatisch = ③ zuerst (Nutzer: geht am besten), dann VR → Pi → Android; Shorts ≤ 55 s
  zusätzlich über die Android-DASH-Spuren (`downloadSource(short:length:)`). Shorts-Player hat ⬇ (`ShortCell.onDownload`,
  grün = vorhanden), spielt Heruntergeladenes zuerst (`fetch`). Downloads-Tab = laufende + Ordner „Videos“/„Shorts“
  (`DownloadFolderViewController`, Shorts-Ordner nur wenn vorhanden; Einteilung über `video.isShort`). Vorschaubilder
  werden mitgespeichert (`Downloads.thumbFolder`, `ImageLoader` liest sie zuerst). **Offline-Startseite:** `NetState`
  (NWPathMonitor) oder Netzwerkfehler → heruntergeladene Videos als Kacheln, darunter Shorts-Reihe (`shelfBelow`).
  Heruntergeladene Videos: Datei startet sofort, Online-Stufen kommen in ⚙ → Qualität dazu (`PlayerManager.addOnline`,
  `VideoDetails.offlineURL`), jedes Video auch „Nur Ton (offline)“. Einstellung „③: Qualitätsstufen prüfen“ (`Settings.poCheck`,
  aus = sofort starten).
- **0.2.9:** **Downloads: Quellen als Kette** (`downloadSource`, `Step`): die gewählte Quelle zuerst, dann die übrigen (③ → VR → Pi → Android).
  Grund: Der Nutzer hatte ③ gewählt, ③ lehnte jede Stufe ab (403), deshalb scheiterte jeder Download. Gründe stehen als Liste da, ③ gekürzt (`shortReason`). Nutzer: über ③ lädt kein Download (nur „⬇ Fehler“, Grund unbekannt). Jetzt: Fehler sofort als Meldung
  (`Downloads.fail`) und im Downloads-Tab. ③-Download probiert zwei Wege (`attempt`): YouTubes Master direkt (https,
  Qualität über `AVAssetDownloadTaskMinimumRequiredMediaBitrateKey`) und unseren Master über `LocalProxy` `/t/`.
  Bei mehreren Sprachen zuerst den lokalen Master. Ablage = Pfad ab „Library/“. Nur Ton über ③ = Standard-Tonspur
  (`HLSMaster.youtubeAudioMaster` bzw. die Ton-Liste direkt). Nutzer bestätigt: ③ spielt das Musikvideo (1:09).
- **0.2.8:** ③-Prüfung (`firstWorking`) prüft **alle** Video-Stufen + Ton parallel (Liste + `Range: 0-1023`).
  Abgelehnte Stufen fliegen raus (`HLSMaster.dropVariants`), Fehler nur, wenn alle Stufen oder der Ton abgelehnt werden.
  Nutzer-Meldung: Musikvideo (Bass Swipe), nur „Start 144p Stück HTTP 403“ mit allen Tokens, der Ton ging durch.
- **0.2.7:**
  - **Layout-Test** `layouttest.yml` (`gh workflow run layouttest.yml`, dann `gh run download <id> -n layout-shots`): Simulator-Build, Bildschirmfotos auf iPhone SE 3 (= iPhone-6-Größe) und iPhone 12 Pro: Startseite, Shorts (`-openTab 1`), Video (`-openVideo <id>`). Shorts und Wiedergabe scheitern dort an der Bot-Prüfung, das Layout ist trotzdem sichtbar.
  - **Video-Seite:** bekommt von iOS **keine Safe Area** (Kind des Tab-Controllers, im Simulator 0 auf dem 12 Pro). Deshalb saß ⌄ in der Statusleiste. Jetzt nimmt sie die Höhe aus `window.safeAreaInsets`/`statusBarFrame`. ⌄ sitzt in einer Zeile über dem Video (`Layout.collapseGap/collapseHeight`), ⚙ im Video.
  - **Start-Tab:** beim Start rot (`tabBar.tintColor` direkt gesetzt + erneute Auswahl in `viewDidAppear`).
  - **Shorts:** Ton-Knopf immer sichtbar (AUTO/ORIG/Sprache). Menü: Original, Wie Einstellungen, Spuren.
- **0.2.6:** Video-Seite: ⌄/⚙ als runde Knöpfe im Video (wie Vollbild-⚙, Tippen
  zeigt/versteckt, 3,5 s), Leiste darüber nur noch Statusleisten-Höhe. Downloads: `Settings.downloadSource`
  (Automatisch = VR → Pi → ③ → Android; Namen = `StreamSource`-Titel), ③ = `HLSDownloads`
  (AVAssetDownloadURLSession, Master über `LocalProxy.registerText` `/t/<name>`, Ergebnis .movpkg, `file = "hls:<Pfad
  unter Home>"`); Test 12/2026: Musikvideo `lGQ-_Pd2Xo4` → VR LOGIN_REQUIRED, Android ohne itag 18, Android-DASH
  403 ab ~16 MB auch mit frischen URLs. Warteschlange (`maxParallel = 1`, `order`, `moveToFront`, `startNow`,
  „Sofort herunterladen“ = gemerkte Qualität sofort). `Downloads.Extra` (Beschreibung/Likes/Abos mitspeichern →
  `DownloadItem.info`, offline in `InnerTube.player`). ⚙ → Wiederholen (`PlayerManager.repeatVideoId`).
- **0.2.5**: ⋮ (rechts) auch in kompakten `VideoCell`-Zeilen (`onMore`, sonst versteckt) und auf `ShortCardCell`
  (`ShortsShelfCell.onMore(index)`); ⋮-Menü: Herunterladen, Kanal (de)abonnieren, Sprache nur für dieses Video
  (`AudioTracks.override/clearOverride`). Download-Symbol oben neben der Suche (`installDownloadIndicator` in
  `installTopBar`, `DownloadIndicatorButton` mit Fortschrittsring, nur während Downloads; Tippen →
  `DownloadProgressViewController`: Prozent, MB, `UIProgressView`).
- **0.2.4**: **Downloads** (`Downloads.swift`, Tab `DownloadsViewController`): Quelle `InnerTube.downloadSource`
  (Android-VR-DASH → Pi → Android-MP4 itag 18), `choices` mit Größe aus `clen` (sonst Bitrate × Länge),
  4-MB-Range-Stücke (403 → `streamURLs` desselben Clients), Zusammensetzen per `AVAssetExportSession` Passthrough
  → Documents/Downloads (Info.plist: `UIFileSharingEnabled`), `InnerTube.player` spielt vorhandene Datei
  (`VideoDetails.offlineLabel`). Suche: `SuggestionCell`, YouTube-Vorschläge `suggestqueries-clients6…client=youtube&oe=utf-8`
  (JSONP), Suchverlauf/„Zuletzt angesehen“ löschbar. ③: Löser übersetzt das vorverarbeitete Player-Skript nur noch
  einmal (`Decipher.compileIfNeeded`, vorher `Function(...)` je Aufruf = Sekunden), Player-Anfrage zuerst ohne
  Player-Token (`poTokenAttempt`), Zeiten in `sourceName`, Prüfung von Start-/gemerkter Stufe + Ton-Liste
  (`checkMediaList`), 403 beim Abspielen → `InnerTube.poTokenRefused` (Stufe 1 Player-Token, 2 Stream-Token zuerst).
  `videoDetails(playerReady:)` startet ohne auf `next` zu warten. Sprache: `appliesMediaSelectionCriteriaAutomatically
  = false` + `AudioTracks.applyPreference`; Wahl im Video = `AudioTracks.setOverride` (nur dieses Video, auch im
  ⋮-Menü). Hänger-Wächter `PlayerManager.checkStuck` (6 s ohne Fortschritt → Item neu, max. 4×). Abos:
  `InnerTube.feeds` (max. 6 parallel, Wiederholung, Kanalseite + `Fmt.secondsAgo`), `syncFromYouTube` (alle 6 h).
- **0.2.3**: Shorts: die nächsten 2 bekommen einen eigenen pausierten AVPlayer (`ShortsViewController.ready`,
  `makeReady`, puffert ≤ 10 s, Zelle zeigt schon das erste Bild); beim Wischen wird `player` getauscht
  (`observePlayer`). Proxy räumt nach zuletzt benutzten Videos auf (`recent`, vorher blieb bei > 400 Spuren nur das
  neueste Video → vorbereitete Shorts 404 → Ersatzquelle). Frischer Feed: `Store.markShown`/`fresh` (gezeigte nach
  hinten, gesehene raus, Shorts-Entdecken ohne Gezeigte), zufällige Themen/„Für dich“-Ausgangsvideos;
  `.feedRefresh` nach > 10 min im Hintergrund (sofort) und nach 10 min geschautem Video (`PlayerManager.countWatchTime`).
  ③: BotGuard-Token und TV-Daten parallel, Stream-Tokens nur wenn „ohne“ scheitert, Prüfung mit `Range: 0-1023`,
  `warmUpPoToken` beim Aktivwerden. Tab-Leiste: `StableTabBar.layoutSubviews` verteilt die Knöpfe gleichmäßig.
  Mini-Player mit `UIVisualEffectView` (dunkle Unschärfe).
- **0.2.2**: ③ zuerst ohne Stream-Token; ④: Codecs aus Invidious kleingeschrieben (`parseInvidious`, Invidious liefert
  „avc1.4D401F“ → Nutzer: Pi ohne Bild; macOS spielt beides, Stream-Test `UPPER_CODECS=1`), Start ≤ 720p
  (Pi reicht alles durch, gemessen ~7,5 Mbit/s).
- **0.2.0**: Beim Wählen von ③ fragt `confirmGoogleAccount` (Account.swift, UIViewController-Erweiterung) „Bist du … angemeldet?“
  Ja/Nein; ohne Anmeldung → `LoginViewController`, danach ③.
- **0.1.6**: ③ bindet das Stream-Token an die datasyncId (angemeldet) und setzt es vor `/file/index.m3u8`; Shorts > 55 s
  über Pi bzw. ③.
- **0.1.5**: Sprache für alle Videos/Shorts in den Einstellungen (`Settings.audioLanguages`, 17 Einträge), Knopf „Ton“
  bei mehrsprachigen Shorts (AVMediaSelection), ③-HLS wählt die Sprache (`HLSMaster.pickLanguage`). Shorts-Vorladen:
  `workingStep` springt nach 60 s auf 0 zurück (Ersatzquellen sind nicht vorladbar), `LocalProxy.checkAlive()` beim
  Aktivwerden (iOS schließt den Socket im Hintergrund still → neuer Listener). Nutzer: ③ spielt angemeldet.
- **0.1.0**: ③ = YouTube-HLS bis 1080p mit Anmeldung + PO-Token (web_safari); Automatisch = Pi → VR → ③ → Web.
- **0.0.9.2**: „Automatisch“ unterwegs über Android-VR in HD (Web nur noch bei Ablehnung), BotGuard-Fix; PO-Token
  bringt kein HD (iOS 403, Web nur SABR).
- **0.0.9.1**: „Automatisch“ = zu Hause Pi in HD, sonst Web-Player; Vollbild-⚙ nur mit der Steuerung.
- **0.0.9**: Tonspuren/KI-Synchronisation (Deutsch bevorzugt), gezeichnete Symbole, ⚙ im Vollbild, Tab-Leisten-Fix,
  schnellerer Web-Player mit Qualitätswahl.
- **0.0.8.3**: `PlayerManager.activateAudio()` setzt die Audio-Session vor jeder Wiedergabe und beim Verlassen auf
  .playback (WebKit stellte sie bei stummem Web-Video um → kein Hintergrund-Ton). Bild-in-Bild: ab iOS 14.2
  `canStartPictureInPictureAutomaticallyFromInline`, Bild wird dann erst nach 0,8 s abgetrennt (`autoPiP`).
  iPhone mit iOS 12/13 hat systembedingt kein Bild-in-Bild.
- **0.0.8.2**: ① übergibt die Stream-Adresse des Web-Players an den normalen iOS-Player (Vollbild/Seitenverhältnis-Fix).
- **0.0.8.1**: Shorts laden die ersten 10 s der nächsten 4 wirklich vor (vorher nur Vorschaubilder/Daten).
- **0.0.7.2**: Proxy wechselt bei verweigerten Stücken automatisch den Client (Android-VR → Android → iOS, byte-gleiche
  Dateien) und lädt dasselbe Stück dort; Stream-Test simuliert die Sperre (`REFUSE_AFTER`). Ziel: Fix für 1:02.
