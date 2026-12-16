# EditSift

[English](README.md)

Kleine native Mac-App für JPEG- und PNG-Dateien. Sie erkennt ausgewählte KI-Bearbeitungsschritte aus Lightroom und Camera Raw und prüft eingebettete C2PA Content Credentials lokal. Die App schreibt nur neue Dateien. Bilddaten werden beim Export unverändert übernommen.

## Installation

Lade auf einem Mac mit Apple Silicon und macOS 14 oder neuer die Datei `EditSift-…-macOS-arm64.zip` unter [Releases](https://github.com/CaskLabs/EditSift/releases) herunter. Entpacke sie und verschiebe `EditSift.app` in den Ordner „Programme“.

Alternativ kannst du EditSift auf Apple Silicon mit [Homebrew](https://github.com/CaskLabs/tap) installieren.

```sh
brew tap CaskLabs/tap https://github.com/CaskLabs/tap
brew install --cask casklabs/tap/editsift
```

> [!NOTE]
> EditSift ist ad hoc signiert und wurde von Apple nicht notarisiert. Das gilt für die ZIP-Datei und für die Installation über Homebrew.
> Wenn macOS beim ersten Start den Entwickler nicht verifizieren kann, prüfe die Downloadquelle. Wenn du dieser Kopie vertraust, wähle unter **Systemeinstellungen → Datenschutz und Sicherheit** für EditSift **Dennoch öffnen** und bestätige die Rückfrage. Siehe [Apples Anleitung](https://support.apple.com/de-de/102445).
>
> Alternativ kannst du bei einer geprüften Kopie im Ordner „Programme“ das Quarantäneattribut von EditSift im Terminal entfernen.
>
> ```sh
> xattr -dr com.apple.quarantine /Applications/EditSift.app
> ```

## Benutzung

1. Ziehe Bilder auf das Fenster oder benutze **Bilder auswählen** (⌘O). Auch mehrere Bilder sind möglich.
2. Prüfe die Hinweise neben jedem Bild. **KI in XMP** steht für erkannte Bearbeitungsfelder. **KI in C2PA** bedeutet, dass auch das Manifest entsprechende Hinweise enthält.
3. Wähle den Modus und klicke **Kopien speichern**. Wähle den Zielordner. Bereits vorhandene Dateien erhalten keine Änderungen. Bei Namenskonflikten wird die neue Kopie nummeriert.
4. Über das Ordnersymbol gelangst du zur Kopie im Finder. Ein Rechtsklick auf eine Zeile bietet weitere Optionen.

EditSift übernimmt automatisch die helle oder dunkle Darstellung von macOS und folgt der Spracheinstellung des Systems. Die App unterstützt Deutsch und Englisch. Wenn keine bevorzugte Sprache unterstützt wird, verwendet sie Englisch.

### C2PA schützen (Voreinstellung)

EditSift behält den eingebetteten Nachweis bei und prüft das Original sowie eine geänderte Fassung im Arbeitsspeicher mit dem C2PA-SDK. Die aktive Manifest-ID, die Signaturprüfung und die Bindung an die Bilddatei müssen übereinstimmen. Wenn der signierte Verlauf selbst KI-Hinweise enthält, die Prüfsumme das XMP schützt oder der Nachweis nicht überprüft werden kann, überspringt EditSift den Export. Dateien ohne Credentials lassen sich bei erkannten XMP-Feldern direkt bereinigen. Es werden keine neuen Credentials erstellt.

**C2PA · intakt** bezieht sich auf die kryptografische Prüfung. Die Identität des Ausstellers ist damit nicht automatisch bestätigt. Der Tooltip gibt Auskunft über den Vertrauensstatus. Remote-Manifeste und Online-Abfragen für Zertifikatswiderrufe sind deaktiviert.

### Ohne C2PA exportieren

Diese ausdrückliche Auswahl entfernt bei Dateien mit erkannten KI-Hinweisen den gesamten eingebetteten C2PA-Nachweis und die unterstützten XMP-Einträge aus der Kopie. Auch Angaben zur Herkunft und frühere signierte Bearbeitungsschritte gehen in der Kopie verloren. Die App erzeugt keine neue Signatur. Diese Option bleibt bis zum Moduswechsel, zum Leeren der Liste oder zum Beenden der App aktiv.

### Grenzen

- JPEG mit Standard-XMP und PNG mit unkomprimiertem XMP (iTXt oder tEXt), bis 180 MB. Kein HEIC, RAW, erweitertes JPEG-XMP oder komprimiertes bzw. lokalisiertes PNG-XMP.
- Die Erkennung umfasst unter anderem Camera-Raw-Filter für Generative Expand, Generative Fill und Firefly sowie ausgewählte GenAIInfo- und IPTC-Felder. Das ist keine allgemeine Erkennung aller KI-Werkzeuge oder Wasserzeichen. Kameradaten, GPS, Vorschaubilder, Farbprofile und andere Metadaten können erhalten bleiben.
- Die App bearbeitet nur eingebettete Metadaten. Sie kann keine veröffentlichten Credentials, externen Kopien oder Einträge auf Plattformen zurückrufen.
- [C2PA-Spezifikation zur Bearbeitungshistorie und zu Redaktionen](https://spec.c2pa.org/specifications/specifications/2.5/specs/C2PA_Specification.html) und [Validierung mit dem C2PA-SDK](https://opensource.contentauthenticity.org/docs/manifest/reading/manifest-validation/).

## Build und Tests

Apple Silicon, macOS 14 oder neuer, Xcode mit Swift-Toolchain. Aus dem Projektverzeichnis ausführen.

```sh
./build.sh test
open build/EditSift.app
```

Der erste Build lädt die native Bibliothek aus dem macOS-arm64-Wheel von c2pa-python 0.39.1 und prüft Archiv und Bibliothek per SHA-256. Die Bibliothek wird in die lokal signierte App eingebettet. Python wird weder zum Bauen noch zum Ausführen benötigt. Die MIT-Lizenz liegt unter Resources. Der lokale Build ist nicht von Apple notarisiert.

Die Tests erzeugen temporäre Bilder, prüfen Metadaten, identische Bilddaten, beschädigte Eingaben und kollisionsfreie Dateinamen. Als zusätzliches Argument akzeptiert `./build.sh test` ein Lightroom-JPEG mit signiertem Generative Expand und geschütztem XMP für den Integrationstest. Private Fotos gehören nicht ins Repository.

## Releases

Der [GitHub-Actions-Workflow](.github/workflows/macos.yml) baut, testet und verpackt die App bei Pull Requests, Pushes auf `main` und manuellen Starts. Das Artefakt `EditSift-macOS-arm64` lässt sich direkt aus dem jeweiligen Durchlauf herunterladen.

Zum Veröffentlichen setzt du auf dem gewünschten Commit einen neuen Tag im Format `vMAJOR.MINOR.PATCH`. Für Version 1.2.3 führst du beispielsweise diese Befehle aus.

```sh
git tag v1.2.3
git push origin v1.2.3
```

Der Workflow übernimmt die Version aus dem Tag, führt die Tests aus und prüft die Signatur der entpackten App. Anschließend erstellt er einen GitHub Release mit automatisch erstellten Versionshinweisen, ZIP und SHA-256-Prüfsumme. Nur der Veröffentlichungsschritt benötigt Schreibzugriff auf das Repository. Er verwendet das integrierte GitHub-Token.

Alternativ kannst du einen Release mit einem neuen Versions-Tag direkt in GitHub veröffentlichen. Der Workflow hängt die Dateien nachträglich an. Bei [unveränderlichen Releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases) verwendest du den Tag-Push wie oben, damit die Dateien vor der Veröffentlichung angehängt werden.

Lokal erzeugt `./package.sh v1.2.3` beide Dateien unter `build/release/`. Um einen Download zu prüfen, speichere beide Dateien im selben Ordner und führe dort `shasum -a 256 -c EditSift-1.2.3-macOS-arm64.zip.sha256` mit der jeweiligen Versionsnummer aus.
