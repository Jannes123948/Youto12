# Youto12

Ein schlanker YouTube-Client für **iOS 12+** (UIKit, Swift). Ohne Google-Konto und ohne Werbung. Er spricht
YouTube direkt an (interne InnerTube-API), es ist kein Server dazwischen.

<img src="docs/icon.png" width="128" alt="App-Icon">

## Funktionen

- **Start**: große Vorschaubilder, Kategorie-Chips (Alle, Musik, Gaming, News, Sport …), Shorts-Reihe;
  „Alle“ ist personalisiert (angemeldet: deine Startseite, sonst ähnlich zu deinem Verlauf)
- **Mini-Player**: Video mit ⌄ oder Wischen nach unten verkleinern und weiter stöbern; Tippen vergrößert wieder
- **Video-Seite**: Kanal + Abonnieren, Mag ich, Teilen, Speichern, Beschreibung und Kommentare als Panel von unten,
  ähnliche Videos
- **⚙ im Video**: Qualität (Auto, 144p … 1080p60, Nur Audio; wird für die nächsten Videos gemerkt),
  Wiedergabegeschwindigkeit, Untertitel, Stream-Infos
- **Shorts**: vertikal wischen, Endlosschleife; „Entdecken“ und „Abos“
- **Suche** (🔍 oben) nach Videos, Shorts und Kanälen
- **Hintergrund-Wiedergabe** mit Steuerung im Sperrbildschirm; Bild-in-Bild auf dem iPad
- **Abos** lokal oder von deinem YouTube-Konto übernommen; **Mediathek** mit Verlauf und Gespeichertem
- **Anmeldung mit Google** (optional) für personalisierte Videos und Shorts

> Hinweise
> - Ohne Konto gibt es keine personalisierte YouTube-Startseite. „Für dich“ wird deshalb aus deinem Verlauf berechnet.
> - YouTube hat die Trends abgeschafft. Die Kategorien zeigen die meistgesehenen Videos der Woche.
> - YouTube ändert seine interne API gelegentlich. Dann braucht die App ein Update.

## Bauen

- **GitHub Actions**: Jeder Push auf `main` baut eine unsignierte `Youto12.ipa` (als Artifact).
  Ein Tag `v*` erstellt zusätzlich ein Release mit der IPA.
- **Lokal auf dem Mac**: `Youto12.xcodeproj` in Xcode 15/16 öffnen, ein Team wählen und auf dem Gerät ausführen.

## Installieren (von Windows aus)

1. IPA aus dem Release herunterladen.
2. Mit [Sideloadly](https://sideloadly.io) oder AltStore und deiner Apple-ID auf das Gerät (iOS 12) laden.
3. Bei einer kostenlosen Apple-ID muss die App alle 7 Tage neu signiert werden.
