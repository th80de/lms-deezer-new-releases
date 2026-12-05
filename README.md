# Deezer-Neuerscheinungen für Lyrion Music Server

Dieses LMS-Plugin findet Deezer-Alben, EPs und Singles der vergangenen zwölf Monate von Albuminterpreten, die lokale Audiodateien in der LMS-Bibliothek haben. Die Liste steht unter **Apps → Deezer-Neuerscheinungen**. Eintrag öffnen oder abspielen verwendet das Plugin **Deezer local** und dessen angemeldetes Konto.

## Voraussetzungen

- Lyrion Music Server 9.0 oder neuer und eine gescannte lokale Bibliothek mit Albuminterpreten.
- Das Community-Plugin [Deezer local](https://github.com/philippe44/lms-deezer), für die Wiedergabe mit angemeldetem Deezer-Konto.
- Der LMS-Server benötigt Internetzugang zu `api.deezer.com`. Die Suche sendet Namen lokaler Albuminterpreten an Deezer. Die Katalogschnittstelle von Deezer kann sich ändern oder Anfragen begrenzen.

## Installation

Nach Veröffentlichung im Plugin-Katalog unter **Einstellungen → Plugins → Zusätzliche Repositories** die folgende URL eintragen:

```text
https://raw.githubusercontent.com/th80de/lms-plugin-repository/main/repo.xml
```

Das Plugin aktivieren und LMS neu starten. Alternativ das Release-ZIP im Plugins-Verzeichnis von LMS entpacken; es muss `Plugins/DeezerNewReleases/install.xml` entstehen. Dann LMS neu starten.

## Bedienung und Zuordnung

Beim ersten Start läuft ein Abgleich im Hintergrund, danach einmal pro Woche. Im Plugin-Menü oder den Plugin-Einstellungen startet **Jetzt aktualisieren** eine zusätzliche Suche. Eine laufende Suche wird nicht doppelt gestartet. Die Liste zeigt das Datum des letzten vollständig erfolgreichen Laufs; bei Ausfällen werden vorhandene Ergebnisse betroffener Künstler beibehalten.

In **Einstellungen → Plugins → Deezer-Neuerscheinungen** zeigt eine Tabelle das Ergebnis der Künstlerzuordnung und Deezer-Vorschläge. Ein leeres ID-Feld verwendet die automatische Zuordnung: Nur genau ein Treffer mit gleichem Namen (Groß-/Kleinschreibung und Leerraum werden normalisiert) wird übernommen. Eine Deezer-Künstler-ID erzwingt die Auswahl; `0` schließt den Künstler aus. Nach Änderungen speichern und die Suche erneut starten. Die numerische ID steht in der Deezer-Künstler-URL oder bei den Vorschlägen in der Tabelle. Der Button **Ersten Vorschlag für mehrdeutige Interpreten übernehmen** füllt nur leere Felder mit dem ersten Vorschlag. Vorhandene IDs und Ausschlüsse bleiben erhalten. Die fünf sichtbaren Vorschläge behalten die Reihenfolge von Deezer; diese garantiert nicht den richtigen Treffer. Abweichende Namen sind orange markiert. Änderungen überprüfen, speichern und die Suche erneut starten. Eine vollständige Neuanlage der LMS-Datenbank kann interne Künstler-IDs ändern; Zuordnungen anschließend prüfen.

Bereits lokal vorhandene Alben werden ebenfalls angezeigt. Fehlt bei einem Release ein gültiges Datum, kann es nicht in die Liste aufgenommen werden. Bei nicht erreichbarer API, ungültigen Antworten oder fehlender lokaler Bibliothek zeigt das Plugin einen Status; weitere Hinweise stehen im LMS-Serverprotokoll. Die Abfrage verwendet die öffentliche Deezer-Katalog-API und kopiert keine Deezer-Zugangsdaten.

## Entwicklung und Tests

```sh
prove -v t/*.t
node t/mapping-ui.js
xmllint --noout install.xml
```

Die Tests simulieren LMS und Deezer; sie ersetzen keinen Test mit einem echten LMS, Deezer-Konto und Player. Das Plugin nutzt Deezer locals `renderItem`-Schnittstelle für Albumansicht und Wiedergabe; Änderungen an dieser Schnittstelle können eine Anpassung erfordern.
