// File naming for exported PDFs, modelled on Lightroom's export templates.
// Pure Foundation so it can be tested without the UI (see Tests/).

import Foundation
import ImageIO

enum NamingTemplate: String, CaseIterable, Identifiable {
    case filename, filenameSequence, customName, customSequence, customXofY, dateFilename, dateCustomSequence
    var id: String { rawValue }

    var label: String {
        switch self {
        case .filename: return "Filename"
        case .filenameSequence: return "Filename + Sequence"
        case .customName: return "Custom Name"
        case .customSequence: return "Custom Name + Sequence"
        case .customXofY: return "Custom Name (x of y)"
        case .dateFilename: return "Date + Filename"
        case .dateCustomSequence: return "Date + Custom Name + Sequence"
        }
    }
    var usesCustomText: Bool { [.customName, .customSequence, .customXofY, .dateCustomSequence].contains(self) }
    var usesSequence: Bool { [.filenameSequence, .customSequence, .customXofY, .dateCustomSequence].contains(self) }
}

struct NamingInput {
    let filename: String   // original name without extension
    let date: Date         // capture date (EXIF) or file creation date
}

let dayFormat: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    return f
}()

// Characters macOS or other systems choke on in a file name.
func sanitized(_ s: String) -> String {
    let bad = CharacterSet(charactersIn: "/:\\?%*|\"<>").union(.newlines)
    let cleaned = s.components(separatedBy: bad).joined(separator: " ")
    return cleaned.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
}

// Base name (no .pdf) for file `index` (0-based) of `total` when each image gets its own PDF.
func pdfName(_ t: NamingTemplate, _ input: NamingInput, index: Int, total: Int, custom: String, start: Int) -> String {
    let text = sanitized(custom).isEmpty ? "Scan" : sanitized(custom)
    let number = start + index
    let width = String(start + max(total, 1) - 1).count
    let seq = String(format: "%0\(width)d", number)
    let date = dayFormat.string(from: input.date)
    let name: String
    switch t {
    case .filename: name = input.filename
    case .filenameSequence: name = "\(input.filename)-\(seq)"
    case .customName: name = text
    case .customSequence: name = "\(text)-\(seq)"
    case .customXofY: name = "\(text) (\(index + 1) of \(total))"
    case .dateFilename: name = "\(date) \(input.filename)"
    case .dateCustomSequence: name = "\(date) \(text)-\(seq)"
    }
    let clean = sanitized(name)
    return clean.isEmpty ? "Scan" : clean
}

// Base name when all images go into one PDF: no sequence, no "x of y".
func combinedPdfName(_ t: NamingTemplate, first: NamingInput, custom: String) -> String {
    let text = sanitized(custom).isEmpty ? "Scan" : sanitized(custom)
    let date = dayFormat.string(from: first.date)
    switch t {
    case .filename, .filenameSequence: return sanitized(first.filename)
    case .customName, .customSequence, .customXofY: return text
    case .dateFilename: return sanitized("\(date) \(first.filename)")
    case .dateCustomSequence: return "\(date) \(text)"
    }
}

// Capture date from EXIF, else the file's creation date, else now.
func captureDate(_ url: URL) -> Date {
    if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
       let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
       let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
       let raw = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        if let d = f.date(from: raw) { return d }
    }
    let values = try? url.resourceValues(forKeys: [.creationDateKey])
    return values?.creationDate ?? Date()
}
