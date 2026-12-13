// Tests for Sources/App/Naming.swift. Run: ./test.sh
import Foundation

var failures = 0
func check(_ got: String, _ want: String, _ what: String) {
    if got == want { print("ok    \(what)") } else { print("FAIL  \(what): got \"\(got)\", want \"\(want)\""); failures += 1 }
}

let day = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 13, hour: 12).date!
let img = NamingInput(filename: "IMG_4510", date: day)

check(pdfName(.filename, img, index: 0, total: 3, custom: "", start: 1), "IMG_4510", "filename")
check(pdfName(.filenameSequence, img, index: 1, total: 3, custom: "", start: 1), "IMG_4510-2", "filename + sequence")
check(pdfName(.customName, img, index: 0, total: 1, custom: "Statement March", start: 1), "Statement March", "custom name")
check(pdfName(.customSequence, img, index: 0, total: 10, custom: "Statement", start: 1), "Statement-01", "sequence pads to width of last number")
check(pdfName(.customSequence, img, index: 9, total: 10, custom: "Statement", start: 1), "Statement-10", "last of ten")
check(pdfName(.customSequence, img, index: 0, total: 3, custom: "Statement", start: 7), "Statement-7", "start number")
check(pdfName(.customXofY, img, index: 1, total: 4, custom: "Statement", start: 1), "Statement (2 of 4)", "x of y")
check(pdfName(.dateFilename, img, index: 0, total: 1, custom: "", start: 1), "2026-12-13 IMG_4510", "date + filename")
check(pdfName(.dateCustomSequence, img, index: 2, total: 3, custom: "BCEE", start: 1), "2026-12-13 BCEE-3", "date + custom + sequence")
check(pdfName(.customSequence, img, index: 0, total: 2, custom: "  ", start: 1), "Scan-1", "empty custom text falls back to Scan")
check(pdfName(.customName, img, index: 0, total: 1, custom: "Jan/Feb: bank", start: 1), "Jan Feb bank", "slash and colon removed, no double spaces")
check(combinedPdfName(.customXofY, first: img, custom: "Statement"), "Statement", "combined drops x of y")
check(combinedPdfName(.filenameSequence, first: img, custom: ""), "IMG_4510", "combined drops sequence")
check(combinedPdfName(.dateCustomSequence, first: img, custom: "BCEE"), "2026-12-13 BCEE", "combined date + custom")

print(failures == 0 ? "all naming tests passed" : "\(failures) naming test(s) failed")
exit(failures == 0 ? 0 : 1)
