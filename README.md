# Youto12

Ein schlanker YouTube-Client für **iOS 12+** (UIKit, Swift). Ohne Google-Konto und ohne Werbung. Die Daten kommen
über eine [Invidious](https://invidious.io)-Instanz, die du in der App frei wählen kannst.

<img src="docs/icon.png" width="128" alt="App-Icon">

## Funktionen

- **Start**: Trends, Musik, Gaming, Beliebt (Region einstellbar)
- **Suche** nach Videos und Kanälen, mit Suchverlauf und Nachladen beim Scrollen
- **Wiedergabe** mit dem nativen iOS-Player: Qualitätswahl, „Nur Audio“, Weiterschauen an der letzten Stelle,
  ähnliche Videos, Beschreibung, Teilen
- **Hintergrund-Wiedergabe**: Der Ton läuft weiter bei gesperrtem Gerät oder in einer anderen App, mit Steuerung im
  Sperrbildschirm und Kontrollzentrum (±15 s, Position)
- **Bild-in-Bild** auf dem iPad
- **Lokale Abos**: Kanäle abonnieren, Feed „Neueste“ aus allen Abos
- **Mediathek**: Verlauf (mit Fortschrittsbalken) und Favoriten
- Wischgesten in Listen: links für Favorit, rechts für den Kanal
- **Einstellungen**: Instanz eintragen, aus der öffentlichen Liste wählen und testen, „Über Instanz streamen“ (Proxy),
  Standard-Qualität, Region, Verlauf

> Hinweise
> - Öffentliche Invidious-Instanzen fallen gelegentlich aus oder werden von YouTube blockiert. Dann in den
>   Einstellungen eine andere wählen (Liste und Test eingebaut).
> - Invidious liefert fertige Video+Ton-Streams meist nur in 360p (manchmal 720p).
> - YouTube hat die Trends-Seite teilweise abgeschafft, dann bleibt „Trends“ eventuell leer.

## Bauen

- **GitHub Actions**: Jeder Push auf `main` baut eine unsignierte `Youto12.ipa` (als Artifact).
  Ein Tag `v*` erstellt zusätzlich ein Release mit der IPA.
- **Lokal auf dem Mac**: `Youto12.xcodeproj` in Xcode 15/16 öffnen, ein Team wählen und auf dem Gerät ausführen.

## Installieren (von Windows aus)

1. IPA aus dem Release herunterladen.
2. Mit [Sideloadly](https://sideloadly.io) oder AltStore und deiner Apple-ID auf das Gerät (iOS 12) laden.
3. Bei einer kostenlosen Apple-ID muss die App alle 7 Tage neu signiert werden.
