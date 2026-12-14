<p align="center"><img src="docs/icon.png" width="128" alt="Better than Scanify icon"></p>

<h1 align="center">Better than Scanify</h1>

<p align="center">Turn photos of documents into clean PDFs that look like flatbed scans.<br>Free, offline, open source. For macOS 13 or later, Apple Silicon and Intel.</p>

<p align="center"><img src="docs/before.png" height="360" alt="Phone photo of a page on a table"> &nbsp;&nbsp; <img src="docs/after.png" height="360" alt="The same page as a straight, white A4 scan"></p>

## Explained simply

| Question | Answer |
|---|---|
| What does it do? | You give it a photo of a paper, and it gives you back a PDF that looks like it came out of a scanner. |
| Does it cost money? | No, it is free forever. |
| Does it need internet? | No, everything happens on your own Mac. |
| Does it send my files anywhere? | No, your photos and PDFs never leave your computer. |
| Does it use AI? | Only Apple's built in helper that finds the four corners of the paper, nothing that reads or changes your document. |
| Does it change what is written on my paper? | No, it only cuts off the table, straightens the page and makes the paper white. |
| Can I do many photos at once? | Yes, drop 10 photos in and you get 10 PDFs. |
| Can I put the front and back in one PDF? | Yes, choose "All images in one PDF". |
| Can I choose the file names? | Yes, pick a naming pattern or type a name for each PDF. |
| Does it work with screenshots? | Yes, just untick "Find the paper edges" so it keeps the whole picture. |
| Why does my Mac warn me the first time? | Because the app is free and not paid to be signed by Apple, so you click "Open Anyway" once. |

## What it does

Drop images into the window, press **Convert**, and get a PDF for each one.

- Finds the edges of the paper and cuts away the table around it
- Straightens pages photographed at an angle
- Evens out shadows and whitens the paper
- Puts every page on a real A4 sheet at 300 DPI, like a flatbed scanner
- **One PDF per image**, or **all images in one PDF** (front and back of a statement, a multi page letter)
- Screenshot mode keeps the whole image instead of looking for paper
- **File naming like Lightroom exports:** Filename, Custom Name, Custom Name + Sequence, Custom Name (x of y), Date + Filename and more, with a live example. Or type a name for any single PDF right in the list.
- Never overwrites: if `IMG_4510.pdf` exists, the new one is `IMG_4510 2.pdf`
- Reads JPG, PNG, HEIC, TIFF and more, or a whole folder at once

Everything runs on your Mac with Apple's own Vision and Core Image frameworks. No account, no subscription, no upload, no network access.

It never changes what is written on the page. It only crops, straightens and cleans up the image.

<p align="center"><img src="docs/window.png" width="620" alt="The app window with three images and the File Naming panel"></p>

## Download

1. Go to [Releases](../../releases/latest) and download `Better-than-Scanify.zip`.
2. Double click the zip, then drag **Better than Scanify** into your **Applications** folder.
3. **First launch only:** macOS will say it cannot verify the developer, because the app is not signed with a paid Apple Developer certificate. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Better than Scanify. On older macOS versions you can instead right click the app and choose **Open**.

After that it opens normally.

## Use

1. Open the app and drag images (or a folder) into the window. Files are sorted by name, the way Finder sorts them.
2. Pick **One PDF per image** or **All images in one PDF**.
3. Leave **Find the paper edges** on for photos of paper. Turn it off for screenshots.
4. Under **File Naming**, pick how the PDFs are named (for example *Custom Name + Sequence* with the text `Bank Statement` gives `Bank Statement-1.pdf`, `Bank Statement-2.pdf`). To give one PDF its own name, type it into that image's row; the round arrow puts it back on the template.
5. Choose where to save (next to each image, or a folder of your choice) and press **Convert**.

You can also drop images onto the app icon in the Dock.

### Command line

The scanner inside the app also works on its own:

```bash
"/Applications/Better than Scanify.app/Contents/Resources/scanner" --a4 front.heic back.heic -o statement.pdf
```

Options: `--a4` (A4 page at 300 DPI), `--no-crop` (keep the whole image), `--color` (skip the cleanup), `-o` (output file).

## Build from source

Needs the Xcode Command Line Tools (`xcode-select --install`), nothing else.

```bash
git clone https://github.com/the-sterling-archer/better-than-scanify.git
cd better-than-scanify
./build.sh
open build
```

A copy you build yourself opens without the security warning.

## Project layout

| Path | What |
|---|---|
| `Sources/Scanner/scanner.swift` | The scan engine (edge detection, straightening, cleanup, PDF) |
| `Sources/App/App.swift` | The SwiftUI window app |
| `Sources/App/Naming.swift` | File naming templates |
| `Tests/main.swift`, `test.sh` | Naming tests (`./test.sh`) |
| `Resources/Info.plist` | App metadata |
| `scripts/make_icon.swift` | Draws the app icon |
| `build.sh` | Builds the universal app and the release zip |

## License

MIT. Use it, change it, share it.

Not affiliated with Scanify or any other scanner app.
