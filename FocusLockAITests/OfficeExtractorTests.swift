import XCTest
import AppKit
import Compression
@testable import FocusLockAI

private struct TestZipBuilder {
    private struct Entry {
        let path: String
        let data: Data
        let compress: Bool
    }

    private var entries: [Entry] = []

    mutating func add(
        _ path: String,
        _ string: String,
        compress: Bool = true
    ) {
        entries.append(
            Entry(
                path: path,
                data: Data(string.utf8),
                compress: compress
            )
        )
    }

    mutating func add(
        _ path: String,
        data: Data,
        compress: Bool = false
    ) {
        entries.append(
            Entry(
                path: path,
                data: data,
                compress: compress
            )
        )
    }

    func build() -> Data {
        var output = Data()
        var central = Data()

        for entry in entries {
            let name = Array(entry.path.utf8)
            let raw = Array(entry.data)
            let method: UInt16
            let payload: [UInt8]

            if entry.compress,
               !raw.isEmpty,
               let compressed = Self.rawDeflate(raw),
               !compressed.isEmpty {
                method = 8
                payload = compressed
            } else {
                method = 0
                payload = raw
            }

            let localOffset = output.count

            output.appendLE32(0x0403_4B50)
            output.appendLE16(20)
            output.appendLE16(0)
            output.appendLE16(method)
            output.appendLE16(0)
            output.appendLE16(0)
            output.appendLE32(0)
            output.appendLE32(UInt32(payload.count))
            output.appendLE32(UInt32(raw.count))
            output.appendLE16(UInt16(name.count))
            output.appendLE16(0)
            output.append(contentsOf: name)
            output.append(contentsOf: payload)

            central.appendLE32(0x0201_4B50)
            central.appendLE16(20)
            central.appendLE16(20)
            central.appendLE16(0)
            central.appendLE16(method)
            central.appendLE16(0)
            central.appendLE16(0)
            central.appendLE32(0)
            central.appendLE32(UInt32(payload.count))
            central.appendLE32(UInt32(raw.count))
            central.appendLE16(UInt16(name.count))
            central.appendLE16(0)
            central.appendLE16(0)
            central.appendLE16(0)
            central.appendLE16(0)
            central.appendLE32(0)
            central.appendLE32(UInt32(localOffset))
            central.append(contentsOf: name)
        }

        let centralOffset = output.count
        let centralSize = central.count
        output.append(central)

        output.appendLE32(0x0605_4B50)
        output.appendLE16(0)
        output.appendLE16(0)
        output.appendLE16(UInt16(entries.count))
        output.appendLE16(UInt16(entries.count))
        output.appendLE32(UInt32(centralSize))
        output.appendLE32(UInt32(centralOffset))
        output.appendLE16(0)

        return output
    }

    private static func rawDeflate(
        _ input: [UInt8]
    ) -> [UInt8]? {
        let capacity = max(input.count * 2 + 64, 1_024)
        var output = [UInt8](repeating: 0, count: capacity)

        let written = input.withUnsafeBufferPointer { source in
            output.withUnsafeMutableBufferPointer { destination in
                guard
                    let sourceBase = source.baseAddress,
                    let destinationBase = destination.baseAddress
                else {
                    return 0
                }

                return compression_encode_buffer(
                    destinationBase,
                    destination.count,
                    sourceBase,
                    source.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }

        guard written > 0 else {
            return nil
        }

        return Array(output.prefix(written))
    }
}

private extension Data {
    mutating func appendLE16(
        _ value: UInt16
    ) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    mutating func appendLE32(
        _ value: UInt32
    ) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}

final class OfficeExtractorTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "FocusLockExtractorTests-\(UUID().uuidString)",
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
        data: Data
    ) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: url)
        return url
    }

    private func write(
        _ name: String,
        text: String
    ) throws -> URL {
        try write(name, data: Data(text.utf8))
    }

    private func assertUnreadable(
        _ expression: () throws -> some Any,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            _ = try expression()
            XCTFail("Expected unreadable failure", file: file, line: line)
        } catch let error as ImportFailure {
            XCTAssertEqual(
                error.errorDescription,
                ImportFailure.unreadable.errorDescription,
                file: file,
                line: line
            )
        } catch {
            XCTFail(
                "Expected ImportFailure.unreadable, got \(error)",
                file: file,
                line: line
            )
        }
    }

    // MARK: - Office formats

    func testImportsDocxWithHeadingsAndParagraphs() throws {
        let documentXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
          <w:body>
            <w:p>
              <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
              <w:r><w:t>Cell Biology</w:t></w:r>
            </w:p>
            <w:p>
              <w:r><w:t>Cells divide through </w:t></w:r>
              <w:r><w:t>mitosis.</w:t></w:r>
            </w:p>
            <w:p><w:r><w:t>Second paragraph.</w:t></w:r></w:p>
            <w:p>
              <w:pPr><w:pStyle w:val="Heading2"/></w:pPr>
              <w:r><w:t>Energy</w:t></w:r>
            </w:p>
            <w:p><w:r><w:t>Chloroplasts capture light.</w:t></w:r></w:p>
          </w:body>
        </w:document>
        """

        var zip = TestZipBuilder()
        zip.add(
            "[Content_Types].xml",
            "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"/>"
        )
        zip.add("word/document.xml", documentXML, compress: true)
        let url = try write("biology.docx", data: zip.build())

        let document = try DocumentImporter.document(from: url)

        XCTAssertEqual(document.title, "biology.docx")
        XCTAssertEqual(
            document.text,
            "Cell Biology\nCells divide through mitosis.\nSecond paragraph.\nEnergy\nChloroplasts capture light."
        )
        XCTAssertEqual(document.sections.count, 2)
        XCTAssertEqual(
            document.sections[0].location,
            "Section: Cell Biology"
        )
        XCTAssertEqual(
            document.sections[0].text,
            "Cell Biology\nCells divide through mitosis.\nSecond paragraph."
        )
        XCTAssertEqual(
            document.sections[1].location,
            "Section: Energy"
        )
        XCTAssertEqual(
            document.sections[1].text,
            "Energy\nChloroplasts capture light."
        )
    }

    func testImportsPptxSlidesInNumericOrder() throws {
        func slideXML(_ text: String) -> String {
            """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
              <p:cSld>
                <p:spTree>
                  <p:sp>
                    <p:txBody>
                      <a:p><a:r><a:t>\(text)</a:t></a:r></a:p>
                      <a:p><a:r><a:t>Details</a:t></a:r></a:p>
                    </p:txBody>
                  </p:sp>
                </p:spTree>
              </p:cSld>
            </p:sld>
            """
        }

        var zip = TestZipBuilder()
        zip.add("ppt/slides/slide10.xml", slideXML("Tenth slide"), compress: false)
        zip.add("ppt/slides/slide2.xml", slideXML("Second slide"), compress: false)
        zip.add("ppt/slides/slide1.xml", slideXML("Welcome"), compress: false)
        let url = try write("deck.pptx", data: zip.build())

        let document = try DocumentImporter.document(from: url)

        XCTAssertEqual(
            document.sections.map(\.location),
            ["Slide 1", "Slide 2", "Slide 10"]
        )
        XCTAssertEqual(
            document.sections[0].text,
            "Welcome\nDetails"
        )
        XCTAssertEqual(
            document.sections[2].text,
            "Tenth slide\nDetails"
        )
        XCTAssertTrue(
            document.text.hasPrefix("## Slide 1\n\nWelcome\nDetails")
        )
        XCTAssertTrue(document.text.contains("## Slide 10\n\nTenth slide"))
    }

    func testImportsXlsxSheetsWithSharedAndInlineStrings() throws {
        let workbookXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>
            <sheet name="Grades" sheetId="1" r:id="rId1"/>
            <sheet name="Notes" sheetId="2" r:id="rId2"/>
          </sheets>
        </workbook>
        """

        let relationshipsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>
        </Relationships>
        """

        let sharedStringsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="2" uniqueCount="2">
          <si><t>Student</t></si>
          <si><r><t>Photo</t></r><r><t>synthesis</t></r></si>
        </sst>
        """

        let sheet1XML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <sheetData>
            <row r="1">
              <c r="A1" t="s"><v>0</v></c>
              <c r="B1" t="s"><v>1</v></c>
            </row>
            <row r="2">
              <c r="A2"><v>95</v></c>
              <c r="C2" t="inlineStr"><is><t>Great</t></is></c>
            </row>
          </sheetData>
        </worksheet>
        """

        let sheet2XML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <sheetData>
            <row r="1">
              <c r="A1" t="b"><v>1</v></c>
              <c r="B1" t="str"><v>Formula</v></c>
            </row>
          </sheetData>
        </worksheet>
        """

        var zip = TestZipBuilder()
        zip.add("xl/workbook.xml", workbookXML, compress: true)
        zip.add("xl/_rels/workbook.xml.rels", relationshipsXML, compress: true)
        zip.add("xl/sharedStrings.xml", sharedStringsXML, compress: true)
        zip.add("xl/worksheets/sheet1.xml", sheet1XML, compress: true)
        zip.add("xl/worksheets/sheet2.xml", sheet2XML, compress: true)
        let url = try write("grades.xlsx", data: zip.build())

        let document = try DocumentImporter.document(from: url)

        XCTAssertEqual(
            document.sections.map(\.location),
            ["Sheet: Grades", "Sheet: Notes"]
        )
        XCTAssertEqual(
            document.sections[0].text,
            "Student\tPhotosynthesis\n95\t\tGreat"
        )
        XCTAssertEqual(
            document.sections[1].text,
            "TRUE\tFormula"
        )
        XCTAssertTrue(
            document.text.hasPrefix("## Sheet: Grades")
        )
    }

    func testMalformedOfficeArchivesAndXMLAreUnreadable() throws {
        let badZip = try write(
            "broken.docx",
            data: Data("not a zip archive".utf8)
        )

        assertUnreadable {
            try DocumentImporter.document(from: badZip)
        }

        var missingXML = TestZipBuilder()
        missingXML.add("word/styles.xml", "<styles/>")
        let missingURL = try write(
            "missing.docx",
            data: missingXML.build()
        )

        assertUnreadable {
            try DocumentImporter.document(from: missingURL)
        }

        var badXML = TestZipBuilder()
        badXML.add(
            "word/document.xml",
            "<w:document><w:body><w:p>",
            compress: true
        )
        let badXMLURL = try write(
            "badxml.docx",
            data: badXML.build()
        )

        assertUnreadable {
            try DocumentImporter.document(from: badXMLURL)
        }

        var encrypted = TestZipBuilder()
        encrypted.add(
            "word/document.xml",
            "<w:document/>",
            compress: false
        )
        var encryptedData = encrypted.build()
        // Set the encrypted flag in the local and central headers.
        encryptedData[6] |= 1
        let centralSignature = Data([0x50, 0x4B, 0x01, 0x02])
        if let range = encryptedData.range(of: centralSignature) {
            encryptedData[range.lowerBound + 8] |= 1
        }
        let encryptedURL = try write(
            "encrypted.docx",
            data: encryptedData
        )

        assertUnreadable {
            try DocumentImporter.document(from: encryptedURL)
        }
    }

    // MARK: - Text formats

    func testImportsCsvTsvAndHtml() throws {
        let csvURL = try write(
            "scores.csv",
            text: "name,score\nMaya,95\n"
        )
        let tsvURL = try write(
            "roster.tsv",
            text: "name\tscore\nMaya\t95\n"
        )
        let htmlURL = try write(
            "reading.html",
            text: """
            <html>
              <head>
                <style>.hidden { color: red; }</style>
                <script>alert("nope")</script>
              </head>
              <body>
                <h1>Biology</h1>
                <p>Cells &amp; tissues&nbsp;divide &#8212; quickly.</p>
                <ul><li>Mitosis</li><li>Meiosis</li></ul>
              </body>
            </html>
            """
        )

        let csv = try DocumentImporter.document(from: csvURL)
        XCTAssertEqual(csv.title, "scores.csv")
        XCTAssertEqual(csv.text, "name,score\nMaya,95\n")
        XCTAssertEqual(
            csv.sections,
            [ImportedSection(location: "Document", text: "name,score\nMaya,95\n")]
        )

        let tsv = try DocumentImporter.document(from: tsvURL)
        XCTAssertEqual(tsv.text, "name\tscore\nMaya\t95\n")

        let html = try DocumentImporter.document(from: htmlURL)
        XCTAssertTrue(html.text.contains("Biology"))
        XCTAssertTrue(html.text.contains("Cells & tissues divide — quickly."))
        XCTAssertTrue(html.text.contains("Mitosis"))
        XCTAssertTrue(html.text.contains("Meiosis"))
        XCTAssertFalse(html.text.contains("alert"))
        XCTAssertFalse(html.text.contains(".hidden"))
        XCTAssertEqual(html.sections.count, 1)
        XCTAssertEqual(html.sections[0].location, "Document")
    }

    func testAsyncRtfAndOfficeImportsRunOffMainThread() async throws {
        let rtf = #"{\rtf1\ansi\deff0{\fonttbl{\f0 Helvetica;}}\f0\fs24 Async RTF notes.\par}"#
        let rtfURL = try write(
            "async.rtf",
            data: Data(rtf.utf8)
        )
        let rtfDocument = try await DocumentImporter.importDocument(
            from: rtfURL
        )
        XCTAssertTrue(rtfDocument.text.contains("Async RTF notes."))

        var zip = TestZipBuilder()
        zip.add(
            "word/document.xml",
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
              <w:body><w:p><w:r><w:t>Async Office notes.</w:t></w:r></w:p></w:body>
            </w:document>
            """,
            compress: true
        )
        let docxURL = try write(
            "async.docx",
            data: zip.build()
        )
        let docxDocument = try await DocumentImporter.importDocument(
            from: docxURL
        )
        XCTAssertEqual(docxDocument.text, "Async Office notes.")
    }

    func testImportsRtfAndRejectsEmptyHtml() throws {
        let rtf = #"{\rtf1\ansi\deff0{\fonttbl{\f0 Helvetica;}}\f0\fs24 RTF notes: cells divide.\par}"#
        let rtfURL = try write(
            "notes.rtf",
            data: Data(rtf.utf8)
        )

        let document = try DocumentImporter.document(from: rtfURL)
        XCTAssertTrue(document.text.contains("RTF notes: cells divide."))
        XCTAssertEqual(document.sections.count, 1)

        let emptyHTML = try write(
            "empty.html",
            text: "<html><head><script>only()</script></head><body></body></html>"
        )

        assertUnreadable {
            try DocumentImporter.document(from: emptyHTML)
        }
    }

    // MARK: - Folder expansion

    func testExpandRecursesFiltersUnsupportedAndKeepsExplicitFiles() throws {
        let folder = directory.appendingPathComponent(
            "Course",
            isDirectory: true
        )
        let nested = folder.appendingPathComponent(
            "Week 2",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: nested,
            withIntermediateDirectories: true
        )

        let first = try write("Course/notes.txt", text: "Notes")
        let second = try write("Course/Week 2/slides.md", text: "# Slides")
        let third = try write("Course/Week 2/deck.pptx", text: "slides")
        _ = try write("Course/Week 2/reading.pdf", text: "pdf")
        _ = try write("Course/.hidden.txt", text: "hidden")
        _ = try write("Course/image.png", data: Data([1, 2, 3]))
        _ = try write("Course/Week 2/data.json", text: "{}")
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("Empty"),
            withIntermediateDirectories: true
        )

        let explicitUnsupported = try write(
            "outside.pages",
            text: "explicit root file"
        )

        let expanded = DocumentImporter.expand(
            urls: [folder, explicitUnsupported, folder]
        )

        let names = expanded.map(\.lastPathComponent)

        XCTAssertEqual(names.count, 9)
        XCTAssertEqual(
            Set(names.prefix(4)),
            ["notes.txt", "deck.pptx", "reading.pdf", "slides.md"]
        )
        XCTAssertEqual(names.dropFirst(4).first, "outside.pages")
        XCTAssertEqual(
            names.dropFirst(5),
            names.prefix(4)
        )
        XCTAssertTrue(expanded.map { $0.resolvingSymlinksInPath() }.contains(first.resolvingSymlinksInPath()))
        XCTAssertTrue(expanded.map { $0.resolvingSymlinksInPath() }.contains(second.resolvingSymlinksInPath()))
        XCTAssertTrue(expanded.map { $0.resolvingSymlinksInPath() }.contains(third.resolvingSymlinksInPath()))
        XCTAssertTrue(expanded.map { $0.resolvingSymlinksInPath() }.contains(explicitUnsupported.resolvingSymlinksInPath()))
    }

    func testSupportedExtensionsMapToDeclaredTypes() {
        XCTAssertEqual(
            DocumentImporter.supportedFileExtensions,
            [
                "pdf", "txt", "md", "markdown", "csv", "tsv",
                "html", "htm", "rtf", "docx", "pptx", "xlsx"
            ]
        )
        XCTAssertTrue(DocumentImporter.documentTypes.contains(.rtf))
        XCTAssertTrue(DocumentImporter.documentTypes.contains(.html))
        XCTAssertTrue(DocumentImporter.documentTypes.contains(.commaSeparatedText))
        XCTAssertTrue(
            DocumentImporter.documentTypes.contains {
                $0.preferredFilenameExtension == "docx"
            }
        )
        XCTAssertFalse(DocumentImporter.isSupportedFile(explicitURL("pages")))
        XCTAssertTrue(DocumentImporter.isSupportedFile(explicitURL("DOCX")))
    }

    private func explicitURL(
        _ ext: String
    ) -> URL {
        directory.appendingPathComponent("sample.\(ext)")
    }
}
