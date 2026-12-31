# AstroPull

**Live downloader, sorter and stacker for ZWO ASIAIR, Seestar and N.I.N.A.**

AstroPull is a free Windows app for astrophotographers. It copies new images from your telescope to your PC while you are still imaging, checks and sorts them, and shows a live stack.

### [Download the latest version](https://github.com/Shady-Hill-AP/AstroPull/releases/latest)

Under **Assets**, click `AstroPull.exe`. There is nothing to install.

> **Windows shows a warning the first time.** This is because the app has no paid signing certificate. Click **More info**, then **Run anyway**.

---

## What it does

**Downloads safely**
- Works with several ASIAIR and Seestar devices, and PCs running N.I.N.A., at the same time
- Finds ASIAIR and Seestar devices on your network
- Checks every image and downloads it again if the copy is cut off or scrambled
- Never deletes images from your telescope or imaging PC

**Sorts your images**
- Puts all frames under one `Frames` folder for each object
- Can sort lights by filter, night and exposure
- Can sort flats by filter and night, with the same night numbers as your lights
- One-click layouts for PixInsight (WBPP) and Siril
- Uses the same folders as [AstroTidy](https://github.com/Shady-Hill-AP/Astro-Tidy)

**Helps you pick your best frames**
- **Blink & Grade** plays through your light frames, stretched, and scores each one from 0 to 100
- Measures star size (FWHM), roundness, clouds and sky brightness, and finds satellite and airplane trails
- Tells you the reason for every score
- Moves the frames you discard to a `_Rejected` folder, or to a folder you choose

**Finds bad frames**
- Compares each new light frame with your others and spots clouds, or something blocking the view, such as a tree or roof
- Moves those frames to an `_Obstructed` folder and leaves them out of the live stack
- **Review Bad Frames** shows them one at a time, so you can keep them or send them to the Recycle Bin

**Shows your image as it builds up**
- Live, star-aligned stacking with optional darks and flats
- Removes satellite trails and cosmic rays when you re-stack
- RGB, SHO and HOO color view for mono cameras
- Automatic stretch, background extraction, color calibration, histogram and curves
- Works with StarNet++, GraXpert and the RC-Astro tools, if you have them

**Made for the dark**
- Red night mode for the whole app, or your whole screen

---

## Getting started

1. Put `AstroPull.exe` in its own folder, such as `C:\AstroPull`. It keeps its settings next to it.
2. Open it and accept the license.
3. Click **Rigs > Auto-Discover Devices on Network**. For N.I.N.A., click **Rigs > Add N.I.N.A. PC**.
4. Choose a **Destination Folder** on your PC.
5. Click **Login / Connect** if your device asks for a login.
6. Click **Start Live Monitoring**.

If your device isn't found, press **F1** and open **Connecting by Hand** in the user guide. It has steps for ASIAIR, Seestar and N.I.N.A.

---

## How your folders will look

With the PixInsight (WBPP) layout:

```
M 1
  Frames
    Lights
      H
        Night_1
          300s
    Flats
      H
        Night_1
    Darks
      300s
    DarkFlats
      1.5s
    Biases
  Stacked
```

A night runs from noon to noon, so flats taken before noon count as the night before. With the Siril layout, `lights`, `flats`, `darks`, `biases` and `process` are all inside `Frames`.

---

## Tips

- To download only new images, uncheck **Download existing files on device at Start**.
- Press **F5** to make faint detail brighter on screen.
- For Siril, set the working folder to the object's `Frames` folder.
- The cloud check needs at least 5 frames of the same target and filter. Change how strict it is under **Options > Clouds and Obstructions**.

---

## What you need

- Windows 10 or 11
- .NET Framework 4.7.2 or later, which most Windows 10 and 11 PCs already have
- An ASIAIR, a Seestar or a PC running N.I.N.A. on the same network as your PC

---

## Also try AstroTidy

[AstroTidy](https://github.com/Shady-Hill-AP/Astro-Tidy) is a free companion app that sorts and cleans up the image folders you already have.

## Problems or ideas?

Tell me on the [Issues](https://github.com/Shady-Hill-AP/AstroPull/issues) page. Say which device you use, and add a screenshot if you can.

Don't upload your `settings.json` file, because it can hold your device logins.

## Disclaimer

AstroPull is an unofficial tool. It is not made, supported or endorsed by ZWO or the N.I.N.A. project. Use it at your own risk, and always keep a backup of your images.

## License

[MIT License](LICENSE). Copyright (c) 2026 Shady-Hill-AP.
