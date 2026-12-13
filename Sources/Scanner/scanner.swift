// scanner: turns a photo of a document into a scan-style PDF.
// Apple Vision finds the paper edges, CoreImage straightens the page and
// evens out shadows (CIDocumentEnhancer), and the result is written as a PDF.
// The content of the document is never changed: only cropped, straightened
// and whitened. No dependencies, fully offline.
//
// Usage:  scanner <image...> [-o out.pdf] [--no-crop] [--color] [--a4]
//         Several images become pages of one PDF, in the order given.
//         --a4       put each page on an A4 sheet at 300 DPI (what the app uses)
//         --no-crop  keep the whole image (screenshots)
//         --color    skip the document enhancement
//         Default output: first input's name with .pdf.

import Foundation
import CoreImage
import Vision
import ImageIO
import UniformTypeIdentifiers

let DPI: CGFloat = 200
let MAX_EDGE: CGFloat = 2000
let JPEG_QUALITY = 0.55
let A4_PX = CGSize(width: 2480, height: 3508)   // 210 x 297 mm at 300 DPI
let A4_DPI: CGFloat = 300
let A4_JPEG_QUALITY = 0.82

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write(("error: " + msg + "\n").data(using: .utf8)!)
    exit(1)
}

var inputs: [URL] = []
var output: URL? = nil
var noCrop = false
var keepColor = false
var a4 = false
var i = 1
let argv = CommandLine.arguments
while i < argv.count {
    switch argv[i] {
    case "-o":
        i += 1
        guard i < argv.count else { fail("-o needs a path") }
        output = URL(fileURLWithPath: argv[i])
    case "--no-crop": noCrop = true
    case "--color": keepColor = true
    case "--a4": a4 = true
    case "-h", "--help":
        print("usage: scanner <image...> [-o out.pdf] [--no-crop] [--color] [--a4]")
        exit(0)
    default:
        inputs.append(URL(fileURLWithPath: argv[i]))
    }
    i += 1
}
guard !inputs.isEmpty else { fail("no input images. usage: scanner <image...> [-o out.pdf]") }
let outURL = output ?? inputs[0].deletingPathExtension().appendingPathExtension("pdf")

let ciCtx = CIContext(options: nil)

func zeroOrigin(_ img: CIImage) -> CIImage {
    img.transformed(by: CGAffineTransform(translationX: -img.extent.origin.x, y: -img.extent.origin.y))
}

func loadImage(_ url: URL) -> CIImage {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fail("cannot read \(url.path)")
    }
    var img = CIImage(cgImage: cg)
    if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
       let raw = props[kCGImagePropertyOrientation] as? UInt32,
       let orient = CGImagePropertyOrientation(rawValue: raw) {
        img = img.oriented(orient)
    }
    return zeroOrigin(img)
}

func detectAndCrop(_ img: CIImage) -> (CIImage, Bool) {
    let request = VNDetectDocumentSegmentationRequest()
    let handler = VNImageRequestHandler(ciImage: img, options: [:])
    guard (try? handler.perform([request])) != nil,
          let obs = request.results?.first, obs.confidence > 0.4,
          let f = CIFilter(name: "CIPerspectiveCorrection") else {
        return (img, false)
    }
    let w = img.extent.width, h = img.extent.height
    func pt(_ p: CGPoint) -> CIVector { CIVector(x: p.x * w, y: p.y * h) }
    f.setValue(img, forKey: kCIInputImageKey)
    f.setValue(pt(obs.topLeft), forKey: "inputTopLeft")
    f.setValue(pt(obs.topRight), forKey: "inputTopRight")
    f.setValue(pt(obs.bottomLeft), forKey: "inputBottomLeft")
    f.setValue(pt(obs.bottomRight), forKey: "inputBottomRight")
    guard let out = f.outputImage else { return (img, false) }
    return (zeroOrigin(out), true)
}

func enhance(_ img: CIImage) -> CIImage {
    if !keepColor, let f = CIFilter(name: "CIDocumentEnhancer") {
        f.setValue(img, forKey: kCIInputImageKey)
        f.setValue(1.0, forKey: "inputAmount")
        if let out = f.outputImage { return out }
    }
    guard let f = CIFilter(name: "CIColorControls") else { return img }
    f.setValue(img, forKey: kCIInputImageKey)
    f.setValue(keepColor ? 1.0 : 0.0, forKey: kCIInputSaturationKey)
    f.setValue(1.15, forKey: kCIInputContrastKey)
    return f.outputImage ?? img
}

func downscale(_ img: CIImage) -> CIImage {
    let long = max(img.extent.width, img.extent.height)
    guard long > MAX_EDGE, let f = CIFilter(name: "CILanczosScaleTransform") else { return img }
    f.setValue(img, forKey: kCIInputImageKey)
    f.setValue(MAX_EDGE / long, forKey: kCIInputScaleKey)
    f.setValue(1.0, forKey: kCIInputAspectRatioKey)
    return f.outputImage ?? img
}

// Vision's edge sits a few pixels outside the paper, so a sliver of table
// survives the crop and turns into a dark line. Trim it, like a scanner lid.
func trimEdges(_ img: CIImage, _ frac: CGFloat = 0.008) -> CIImage {
    let dx = (img.extent.width * frac).rounded(), dy = (img.extent.height * frac).rounded()
    return zeroOrigin(img.cropped(to: img.extent.insetBy(dx: dx, dy: dy)))
}

// Fit the page onto a white A4 sheet (landscape if the page is wider than
// tall), centred, the way a flatbed scanner frames a sheet of paper.
func onA4(_ img: CIImage) -> CIImage {
    let sheet = img.extent.width > img.extent.height
        ? CGSize(width: A4_PX.height, height: A4_PX.width) : A4_PX
    let s = min(sheet.width / img.extent.width, sheet.height / img.extent.height)
    var scaled = img
    if let f = CIFilter(name: "CILanczosScaleTransform") {
        f.setValue(img, forKey: kCIInputImageKey)
        f.setValue(s, forKey: kCIInputScaleKey)
        f.setValue(1.0, forKey: kCIInputAspectRatioKey)
        scaled = zeroOrigin(f.outputImage ?? img)
    }
    let placed = scaled.transformed(by: CGAffineTransform(
        translationX: ((sheet.width - scaled.extent.width) / 2).rounded(),
        y: ((sheet.height - scaled.extent.height) / 2).rounded()))
    let paper = CIImage(color: CIColor.white).cropped(to: CGRect(origin: .zero, size: sheet))
    return placed.composited(over: paper).cropped(to: paper.extent)
}

// Encode to JPEG, then re-read: CGPDFContext passes untouched JPEG data
// through into the PDF, which is what keeps the file small.
func jpegWrapped(_ img: CIImage) -> CGImage {
    let im = zeroOrigin(img)
    guard let cg = ciCtx.createCGImage(im, from: im.extent) else { fail("render failed") }
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
        fail("jpeg encode failed")
    }
    let opts: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: a4 ? A4_JPEG_QUALITY : JPEG_QUALITY]
    CGImageDestinationAddImage(dest, cg, opts as CFDictionary)
    guard CGImageDestinationFinalize(dest),
          let src = CGImageSourceCreateWithData(data, nil),
          let out = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fail("jpeg encode failed")
    }
    return out
}

let pdfData = NSMutableData()
guard let consumer = CGDataConsumer(data: pdfData) else { fail("pdf consumer failed") }
var zero = CGRect.zero
guard let pdf = CGContext(consumer: consumer, mediaBox: &zero, nil) else { fail("pdf context failed") }

var pageCount = 0
for url in inputs {
    var img = loadImage(url)
    var cropped = false
    if !noCrop { (img, cropped) = detectAndCrop(img) }
    if a4 && cropped { img = trimEdges(img) }
    img = enhance(img)
    img = a4 ? onA4(img) : downscale(img)
    let cg = jpegWrapped(img)
    let dpi = a4 ? A4_DPI : DPI
    var box = CGRect(x: 0, y: 0, width: CGFloat(cg.width) / dpi * 72.0, height: CGFloat(cg.height) / dpi * 72.0)
    let boxData = Data(bytes: &box, count: MemoryLayout<CGRect>.size)
    pdf.beginPDFPage([kCGPDFContextMediaBox as String: boxData] as CFDictionary)
    pdf.interpolationQuality = .high
    pdf.draw(cg, in: box)
    pdf.endPDFPage()
    pageCount += 1
    let note = cropped ? "cropped + deskewed" : (noCrop ? "full frame" : "no document edge found, kept full frame")
    print("page \(pageCount): \(url.lastPathComponent) (\(note))")
}
pdf.closePDF()
do { try pdfData.write(to: outURL, options: .atomic) } catch {
    fail("cannot write \(outURL.path): \(error.localizedDescription)")
}
print("wrote \(outURL.path) (\(pageCount) page\(pageCount == 1 ? "" : "s"), \(pdfData.length / 1024) KB)")
