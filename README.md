# Youto12

Ein schlanker YouTube-Client für **iOS 12+** (UIKit, Swift). Ohne Google-Konto und ohne Werbung. Er spricht
YouTube direkt an (interne InnerTube-API), es ist kein Server dazwischen.

<img src="docs/icon.png" width="128" alt="App-Icon">

## Funktionen

- **Start**: „Für dich“ (ähnliche Videos zu deinem Verlauf), beliebte Videos der Woche aus Musik, Gaming, News und Sport
- **Shorts**: vertikal wischen, Endlosschleife, Antippen pausiert. „Entdecken“ zeigt Shorts zu vielen Themen,
  „Abos“ die Shorts deiner Kanäle
- **Suche** nach Videos, Shorts und Kanälen, mit Suchverlauf und Nachladen beim Scrollen
- **Wiedergabe** mit dem nativen iOS-Player über HLS: Auto-Qualität oder fest 144p bis 1080p, „360p (MP4)“,
  „Nur Audio“, Weiterschauen an der letzten Stelle, ähnliche Videos, Beschreibung, Teilen
- **Hintergrund-Wiedergabe** mit Steuerung im Sperrbildschirm und Kontrollzentrum (±15 s, Position)
- **Bild-in-Bild** auf dem iPad
- **Lokale Abos**: Kanäle abonnieren, Feed „Neueste“; Kanalseite mit Videos und Shorts
- **Mediathek**: Verlauf (mit Fortschrittsbalken) und Favoriten; ⚙ öffnet die Einstellungen
- Wischgesten in Listen: links für Favorit, rechts für den Kanal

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
