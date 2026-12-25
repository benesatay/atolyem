# Atölyem

A SwiftUI macOS app for a personal 3D printing workshop: it watches a Bambu Lab A1 on the local network, keeps a
versioned archive of every print, and holds filament records. Version 0.1.3, preview. The camera stays off outside prints.
The Overview card lets you switch the A1 light on or off independently and shows the state reported by the printer.

## What it does

- **Automatic archive.** When a print finishes, the app fetches its file from the printer's SD card over FTPS, saves
  it as a new version of its project and asks only whether you liked it.
- **Catalog.** Search, cover images and daily picks over MakerWorld collection data that lives on your Mac and is
  refreshed on demand.
- **Print control.** Upload and start a sliced version from the archive when its checksum matches; pause, resume and
  stop (with confirmation) the running job.
- **Monitoring.** Reads the A1's local MQTT status with certificate pinning and notifies you when a print ends.
- **Filaments.** Spools and product data (temperature range, drying, max speed) in the archive's local record file.

The app does not work while the Mac or the app is closed; a print that ends meanwhile is not archived.

## Build

Apple Silicon Mac, macOS 14 or later and Xcode. No developer account is needed: the default signing is ad-hoc. To
sign with your own team, put `DEVELOPMENT_TEAM` and `CODE_SIGN_IDENTITY = Apple Development` in
`AtolyemApp/Config/Signing.local.xcconfig`, which git ignores.

The archive, catalog, models and printer client live in the [AtolyemKit](https://github.com/benesatay/atolyem-kit)
package, which Xcode fetches by its release tag. Clone this repository alone, open `AtolyemApp/Atolyem.xcodeproj` and
run the `Atolyem` scheme, or from the command line:

```sh
cd AtolyemApp
xcodebuild -project Atolyem.xcodeproj -scheme Atolyem -destination platform=macOS test
```

The test host never opens your real archive, and tests use temporary folders and a loopback TLS server; they never
connect to a real printer. To change the kit as well, clone both repositories side by side; `scripts/verify.py` then
generates a workspace that builds the kit from the sibling folder.

On first launch the app asks for an archive folder: an existing archive that contains `projects/`, or an empty folder
where it creates a new archive.

## Security

The printer connection goes only to the private IPv4 address you choose, on port 8883, and the access code is sent
only after the TLS certificate pin is checked. The access code is kept in the macOS Keychain and never written to
process arguments, logs or the archive. The client subscribes only to status reports and publishes only a closed set of
commands (`project_file`, `stop`, `pause`, `resume`, manual `chamber_light` via `ledctrl`). Records stay in
the local archive and are not sent to any server. No absolute security guarantee is given. See
[SECURITY.md](SECURITY.md) to report a vulnerability.

The app and the kit use only Apple frameworks; there are no third-party dependencies. Printer protocol details come
from the OpenBambuAPI documentation. The design notes and business rules under `docs/` are written in Turkish.

## License

[PolyForm Noncommercial 1.0.0](LICENSE): free for personal, research, hobby and other noncommercial use. Commercial
use needs a separate license from the author.

This project is not affiliated with, endorsed by or sponsored by Bambu Lab. Bambu Lab and MakerWorld are trademarks of
their respective owners.
