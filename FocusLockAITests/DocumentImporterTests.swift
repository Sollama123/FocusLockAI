import XCTest
import AppKit
import CoreText
import ImageIO
@testable import FocusLockAI

final class DocumentImporterTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "FocusLockAITests-\(UUID().uuidString)",
                isDirectory: true
            )
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func write(
        _ name: String,
        contents: String
    ) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try contents.write(
            to: url,
            atomically: true,
            encoding: .utf8
        )
        return url
    }

    private func assertImportFailure(
        _ expected: ImportFailure,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ expression: () throws -> some Any
    ) {
        do {
            _ = try expression()
            XCTFail("Expected \(expected), but no error was thrown", file: file, line: line)
        } catch let error as ImportFailure {
            XCTAssertEqual(
                error.errorDescription,
                expected.errorDescription,
                file: file,
                line: line
            )
        } catch {
            XCTFail("Expected ImportFailure.\(expected), got \(error)", file: file, line: line)
        }
    }

    // MARK: - Text documents

    func testReadsPlainTextAndMarkdownDocuments() throws {
        let textURL = try write(
            "biology.txt",
            contents: "Cells are the basic unit of life.\nCafé — 光合作用"
        )
        let markdownURL = try write(
            "chemistry.md",
            contents: "# Chemistry\n\n- Atoms bond\n- Reactions change energy"
        )

        let text = try DocumentImporter.document(from: textURL)
        XCTAssertEqual(text.title, "biology.txt")
        XCTAssertEqual(
            text.text,
            "Cells are the basic unit of life.\nCafé — 光合作用"
        )

        let markdown = try DocumentImporter.document(from: markdownURL)
        XCTAssertEqual(markdown.title, "chemistry.md")
        XCTAssertEqual(
            markdown.text,
            "# Chemistry\n\n- Atoms bond\n- Reactions change energy"
        )
    }

    func testAsyncImportDocumentMatchesSynchronousImport() async throws {
        let url = try write(
            "notes.markdown",
            contents: "Hello async import"
        )

        let document = try await DocumentImporter.importDocument(from: url)

        XCTAssertEqual(document.title, "notes.markdown")
        XCTAssertEqual(document.text, "Hello async import")
    }

    func testRejectsUnsupportedAndEmptyDocuments() throws {
        let unsupportedURL = try write(
            "slides.key",
            contents: "not a supported document"
        )
        let emptyURL = try write("empty.txt", contents: "")
        let whitespaceURL = try write("whitespace.md", contents: "  \n\t  \n")

        assertImportFailure(.unsupported) {
            try DocumentImporter.document(from: unsupportedURL)
        }
        assertImportFailure(.unreadable) {
            try DocumentImporter.document(from: emptyURL)
        }
        assertImportFailure(.unreadable) {
            try DocumentImporter.document(from: whitespaceURL)
        }
    }

    func testRejectsFilesOverThirtyMegabytes() throws {
        let url = directory.appendingPathComponent("huge.txt")
        XCTAssertTrue(
            FileManager.default.createFile(
                atPath: url.path,
                contents: nil
            )
        )

        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(
            atOffset: UInt64(DocumentImporter.maximumFileBytes + 1)
        )
        try handle.close()

        assertImportFailure(.tooLarge) {
            try DocumentImporter.document(from: url)
        }
    }

    func testSynchronousReadHonorsTaskCancellation() async throws {
        let url = try write("cancelled.txt", contents: "Some content")

        let error: Error? = await Task {
            withUnsafeCurrentTask { $0?.cancel() }

            do {
                _ = try DocumentImporter.document(from: url)
                return nil
            } catch {
                return error
            }
        }.value

        XCTAssertTrue(error is CancellationError, "Unexpected error: \(String(describing: error))")
    }

    func testAsyncImportHonorsPreCancelledTask() async throws {
        let url = try write("cancelled-async.txt", contents: "Some content")

        let error: Error? = await Task {
            withUnsafeCurrentTask { $0?.cancel() }

            do {
                _ = try await DocumentImporter.importDocument(from: url)
                return nil
            } catch {
                return error
            }
        }.value

        XCTAssertTrue(error is CancellationError, "Unexpected error: \(String(describing: error))")
    }

    // MARK: - PDF documents

    private func makePDF(
        at url: URL,
        lines: [String]
    ) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)

        guard let context = CGContext(
            url as CFURL,
            mediaBox: &mediaBox,
            nil
        ) else {
            throw XCTSkip("Could not create a PDF graphics context")
        }

        context.beginPDFPage(nil)

        let font = CTFontCreateWithName(
            "Helvetica" as CFString,
            24,
            nil
        )

        var y: CGFloat = 700

        for line in lines {
            let attributed = NSAttributedString(
                string: line,
                attributes: [
                    NSAttributedString.Key(
                        kCTFontAttributeName as String
                    ): font
                ]
            )
            let ctLine = CTLineCreateWithAttributedString(attributed)

            context.textPosition = CGPoint(x: 72, y: y)
            CTLineDraw(ctLine, context)

            y -= 40
        }

        context.endPDFPage()
        context.closePDF()
    }

    func testReadsSelectablePDFTextWithPageMarkers() throws {
        let url = directory.appendingPathComponent("sample.pdf")
        try makePDF(
            at: url,
            lines: ["Hello PDF", "Second line"]
        )

        let document = try DocumentImporter.document(from: url)

        XCTAssertEqual(document.title, "sample.pdf")
        XCTAssertTrue(document.text.hasPrefix("## Page 1\n\n"))
        XCTAssertTrue(document.text.contains("Hello PDF"))
        XCTAssertTrue(document.text.contains("Second line"))
    }

    func testBlankPDFReturnsEmptyPDFError() throws {
        let url = directory.appendingPathComponent("blank.pdf")
        try makePDF(at: url, lines: [])

        assertImportFailure(.emptyPDF) {
            try DocumentImporter.document(from: url)
        }
    }

    // MARK: - Images

    private func makePNG(
        width: Int,
        height: Int
    ) throws -> Data {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw XCTSkip("Could not allocate bitmap")
        }

        guard let data = bitmap.representation(
            using: .png,
            properties: [:]
        ) else {
            throw XCTSkip("Could not encode PNG")
        }

        return data
    }

    private func imageDimensions(
        of data: Data
    ) throws -> (width: Int, height: Int) {
        let source = try XCTUnwrap(
            CGImageSourceCreateWithData(data as CFData, nil)
        )
        let properties = try XCTUnwrap(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any]
        )

        return (
            width: properties[kCGImagePropertyPixelWidth] as? Int ?? 0,
            height: properties[kCGImagePropertyPixelHeight] as? Int ?? 0
        )
    }

    func testNormalizesImageToJPEGWithinMaximumDimension() throws {
        let png = try makePNG(width: 40, height: 20)

        let jpeg = try DocumentImporter.normalizedJPEG(from: png)

        XCTAssertNotNil(jpeg.range(of: Data([0xFF, 0xD8, 0xFF])))
        let dimensions = try imageDimensions(of: jpeg)
        XCTAssertEqual(dimensions.width, 40)
        XCTAssertEqual(dimensions.height, 20)

        let largePNG = try makePNG(width: 3_000, height: 1_500)
        let normalized = try DocumentImporter.normalizedJPEG(from: largePNG)
        let largeDimensions = try imageDimensions(of: normalized)

        XCTAssertLessThanOrEqual(
            max(largeDimensions.width, largeDimensions.height),
            DocumentImporter.maximumImageDimension
        )
        XCTAssertEqual(largeDimensions.width, 2_048)
        XCTAssertEqual(largeDimensions.height, 1_024)
    }

    func testImportsImageFromURL() async throws {
        let png = try makePNG(width: 64, height: 32)
        let url = directory.appendingPathComponent("work.png")
        try png.write(to: url)

        let data = try await DocumentImporter.importImage(from: url)

        XCTAssertNotNil(data.range(of: Data([0xFF, 0xD8, 0xFF])))
        let dimensions = try imageDimensions(of: data)
        XCTAssertEqual(dimensions.width, 64)
        XCTAssertEqual(dimensions.height, 32)
    }

    func testRejectsInvalidImageData() async throws {
        let invalid = Data("this is not an image".utf8)

        assertImportFailure(.invalidImage) {
            try DocumentImporter.normalizedJPEG(from: invalid)
        }

        do {
            _ = try await DocumentImporter.normalizedImage(from: invalid)
            XCTFail("Expected invalidImage")
        } catch let error as ImportFailure {
            XCTAssertEqual(
                error.errorDescription,
                ImportFailure.invalidImage.errorDescription
            )
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let url = directory.appendingPathComponent("broken.png")
        try invalid.write(to: url)

        do {
            _ = try await DocumentImporter.importImage(from: url)
            XCTFail("Expected invalidImage")
        } catch let error as ImportFailure {
            XCTAssertEqual(
                error.errorDescription,
                ImportFailure.invalidImage.errorDescription
            )
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testSupportedTypesCoverDeclaredFormats() {
        XCTAssertTrue(DocumentImporter.documentTypes.contains(.pdf))
        XCTAssertTrue(DocumentImporter.documentTypes.contains(.plainText))
        XCTAssertTrue(DocumentImporter.imageTypes.contains(.png))
        XCTAssertTrue(DocumentImporter.imageTypes.contains(.jpeg))
        XCTAssertTrue(DocumentImporter.imageTypes.contains(.heic))
    }
}
