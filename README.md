# AstroPull

**Live Downloader, Calibrator & Stacker for ZWO ASIAIR and Seestar (S50 / S30)**

AstroPull connects to one or more ASIAIR and Seestar devices over your home Wi-Fi or field hotspot, downloads new frames with FITS integrity checks, organizes them for PixInsight or Siril, applies optional live calibration, and performs full-resolution star-aligned live stacking — all in a single Windows application.

---

## Download

**[Download the latest AstroPull.exe from the Releases page](https://github.com/Shady-Hill-AP/AstroPull/releases/latest)**

> **Windows SmartScreen / Antivirus warning**  
> Because the program is not yet code-signed, Windows will show a warning the first time you run it.  
> Click **More info** → **Run anyway**.  
> You can also right-click the `.exe` → **Properties** → check **Unblock** → OK.)**

---

## Requirements

- Windows 10 or Windows 11 (64-bit recommended)
- .NET Framework 4.7.2 or later (already installed on most Windows 10/11 PCs)
- ASIAIR or Seestar on the same network (home router or the telescope’s own hotspot)

---

## Quick Start

1. Download `AstroPull.exe` from the Releases page.
2. Double-click to run (no installer needed).
3. Create a rig profile:
   - Give it a name (e.g. “Seestar S50” or “ASIAIR Plus”)
   - Set the **Device Network Path** (examples):
     - Seestar: `\\SeeStar\EMMC Images\MyWorks`
     - ASIAIR: `\\ASIAIR\EMMC Images`
   - Choose a local **Destination Folder**
4. Click **Login / Connect…** and enter credentials if needed (often `guest` with blank password, or `asiair`).
5. Click **Start Live Monitoring**.

The program will watch for new frames, verify they are complete, download them, and (optionally) live-stack them.

---

## Key Features

- **Multi-rig support** – run several ASIAIR and Seestar units at the same time
- **Network auto-discovery** with MAC address fingerprinting (survives DHCP IP changes)
- **FITS completeness verification** before copying (prevents truncated files that break PixInsight WBPP)
- **Live dark + flat calibration** (non-destructive — raw files stay untouched)
- **Full-resolution star-aligned live stacker** with triangle matching and readout-tear rejection
- **One-click folder layouts** for Siril and PixInsight (WBPP-style with Night_1, Night_2… folders)
- **Built-in tools**: STF stretch, background extraction, photometric color calibration, histogram/curves, SCNR, false Hubble palette
- **Optional external tools**: StarNet++ / StarXTerminator, BlurXTerminator, NoiseXTerminator, GraXpert
- **Astronomy red night mode**
- **Session log collection** and truncated-file repair tool

---

## Tips

- Use hostname paths (`\\SeeStar\...` or `\\ASIAIR\...`) so the same profile works both at home and on the telescope’s hotspot.
- Uncheck “Download existing files on device at Start” if you only want new frames captured after you click Start.
- Press **F5** to cycle STF → STF+ → STF++ for faint nebulosity.
- Press **F1** for the complete built-in user guide.

---

## Disclaimer

AstroPull is an unofficial, community-developed tool. It is **not** affiliated with, endorsed by, or supported by ZWO.  
Use at your own risk. Always keep backups of important data. The author is not responsible for any data loss or equipment issues.

---

## License

MIT License

Copyright (c) 2026 Shady-Hill-AP

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

---

## Feedback & Issues

Found a bug or have a suggestion?  
Open an issue on the [Issues](https://github.com/Shady-Hill-AP/AstroPull/issues) page.
