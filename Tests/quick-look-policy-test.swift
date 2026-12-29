// Standalone test for which files offer Quick Look: only what the system draws, never an icon.
import Foundation

@main
struct QuickLookPolicyTests {
    static func main() {
        var failures = 0
        func expect(_ condition: Bool, _ message: String) {
            if !condition {
                failures += 1
                print("FAIL: \(message)")
            }
        }
        func supports(_ name: String, isDirectory: Bool = false) -> Bool {
            QuickLookPolicy.supports(
                URL(filePath: "/Users/test/\(name)", directoryHint: .notDirectory), isDirectory: isDirectory)
        }

        for name in [
            "a.png", "a.heic", "a.svg", "a.pdf", "a.txt", "a.SWIFT", "a.json", "a.xml", "a.plist", "a.csv",
            "a.html", "a.rtf", "a.docx", "a.xlsx", "a.pptx", "a.ttf", "a.ics", "a.eml", "a.usdz", "a.stl",
            "a.mp4", "a.mov", "a.mp3", "a.flac", "한글 문서.pdf"
        ] {
            expect(supports(name), "\(name) offers Quick Look")
        }
        for name in [
            "a.ts", "a.mts", "a.yml", "a.css", "a.zip", "a.rss", "a.xib", "a.mobileconfig", "a.vcf",
            "a.mid", "a.unknownextension", "Makefile", ".gitignore"
        ] {
            expect(!supports(name), "\(name) would only draw an icon")
        }
        expect(!supports("a.pdf", isDirectory: true), "a folder named like a file is refused")

        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
