import Foundation
import Compression
import AppKit

struct ExtractedDocument: Equatable, Sendable {
    let text: String
    let sections: [ImportedSection]
}

enum HTMLTextExtractor {
    static func text(
        from html: String
    ) -> String {
        var value = html

        for pattern in [
            "(?is)<!--.*?-->",
            "(?is)<script\\b[^>]*>.*?</script\\s*>",
            "(?is)<style\\b[^>]*>.*?</style\\s*>",
            "(?is)<head\\b[^>]*>.*?</head\\s*>"
        ] {
            value = replacing(
                pattern: pattern,
                in: value,
                with: " "
            )
        }

        value = replacing(
            pattern: "(?i)<br\\s*/?>",
            in: value,
            with: "\n"
        )

        value = replacing(
            pattern: "(?i)</?(?:p|div|li|ul|ol|h[1-6]|tr|table|section|article|header|footer|blockquote|pre|hr)\\b[^>]*>",
            in: value,
            with: "\n"
        )

        value = replacing(
            pattern: "(?i)</?(?:td|th)\\b[^>]*>",
            in: value,
            with: "\t"
        )

        value = replacing(
            pattern: "(?is)<[^>]+>",
            in: value,
            with: ""
        )

        value = decodeEntities(in: value)

        let lines = value
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { line in
                replacing(
                    pattern: "[\\t \\u{00A0}]+",
                    in: line,
                    with: " "
                )
                .trimmingCharacters(in: .whitespaces)
            }

        var output: [String] = []
        var previousWasEmpty = true

        for line in lines {
            if line.isEmpty {
                guard !previousWasEmpty else {
                    continue
                }

                output.append("")
                previousWasEmpty = true
            } else {
                output.append(line)
                previousWasEmpty = false
            }
        }

        while output.last == "" {
            output.removeLast()
        }

        return output.joined(separator: "\n")
    }

    private static func replacing(
        pattern: String,
        in text: String,
        with replacement: String
    ) -> String {
        guard
            let regex = try? NSRegularExpression(
                pattern: pattern,
                options: []
            )
        else {
            return text
        }

        let range = NSRange(
            text.startIndex..<text.endIndex,
            in: text
        )

        return regex.stringByReplacingMatches(
            in: text,
            options: [],
            range: range,
            withTemplate: replacement
        )
    }

    private static func decodeEntities(
        in text: String
    ) -> String {
        var value = text

        let named: [(String, String)] = [
            ("&nbsp;", " "),
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&apos;", "'"),
            ("&#39;", "'"),
            ("&mdash;", "—"),
            ("&ndash;", "–"),
            ("&hellip;", "…"),
            ("&rsquo;", "’"),
            ("&lsquo;", "‘"),
            ("&ldquo;", "“"),
            ("&rdquo;", "”")
        ]

        for (entity, replacement) in named {
            value = value.replacingOccurrences(
                of: entity,
                with: replacement
            )
        }

        guard
            let regex = try? NSRegularExpression(
                pattern: "&#(?:[xX]([0-9A-Fa-f]+)|([0-9]+));",
                options: []
            )
        else {
            return value
        }

        let matches = regex.matches(
            in: value,
            options: [],
            range: NSRange(
                value.startIndex..<value.endIndex,
                in: value
            )
        )

        for match in matches.reversed() {
            guard
                let fullRange = Range(match.range, in: value),
                let range = Range(match.range(at: 1), in: value)
                    ?? Range(match.range(at: 2), in: value)
            else {
                continue
            }

            let digits = String(value[range])
            let radix = range == Range(match.range(at: 1), in: value)
                ? 16
                : 10

            guard
                let code = UInt32(digits, radix: radix),
                let scalar = UnicodeScalar(code)
            else {
                continue
            }

            value.replaceSubrange(
                fullRange,
                with: String(Character(scalar))
            )
        }

        return value
    }
}

enum RTFTextExtractor {
    static func text(
        from data: Data
    ) throws -> String {
        let options: [
            NSAttributedString.DocumentReadingOptionKey: Any
        ] = [
            .documentType: NSAttributedString.DocumentType.rtf
        ]

        do {
            let attributed = try NSAttributedString(
                data: data,
                options: options,
                documentAttributes: nil
            )

            let text = attributed.string.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            guard !text.isEmpty else {
                throw ImportFailure.unreadable
            }

            return text
        } catch let error as ImportFailure {
            throw error
        } catch {
            throw ImportFailure.unreadable
        }
    }
}

enum OfficeDocumentExtractor {
    static let maximumEntryBytes = 64 * 1_024 * 1_024

    static func docx(
        from data: Data
    ) throws -> ExtractedDocument {
        let archive = try ZipArchive(data: data)
        let xml = try archive.extract(
            path: "word/document.xml",
            maxBytes: maximumEntryBytes
        )
        let delegate = DocxXMLParser()
        try parseXML(xml, delegate: delegate)

        guard !delegate.paragraphs.isEmpty else {
            throw ImportFailure.unreadable
        }

        var sections: [ImportedSection] = []
        var location = "Document"
        var lines: [String] = []

        func flush() {
            let content = lines.joined(separator: "\n")
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

            if !content.isEmpty {
                sections.append(
                    ImportedSection(
                        location: location,
                        text: content
                    )
                )
            }

            lines = []
        }

        for paragraph in delegate.paragraphs {
            if paragraph.isHeading {
                flush()
                let heading = String(paragraph.text.prefix(80))
                location = "Section: \(heading)"
                lines = [paragraph.text]
            } else {
                lines.append(paragraph.text)
            }
        }

        flush()

        guard !sections.isEmpty else {
            throw ImportFailure.unreadable
        }

        return ExtractedDocument(
            text: delegate.paragraphs
                .map(\.text)
                .joined(separator: "\n"),
            sections: sections
        )
    }

    static func pptx(
        from data: Data
    ) throws -> ExtractedDocument {
        let archive = try ZipArchive(data: data)
        let slideEntries: [(number: Int, path: String)] = archive
            .paths(
                prefix: "ppt/slides/",
                suffix: ".xml"
            )
            .compactMap { path in
                let name = URL(fileURLWithPath: path)
                    .lastPathComponent

                guard name.hasPrefix("slide") else {
                    return nil
                }

                let digits = name
                    .dropFirst("slide".count)
                    .dropLast(".xml".count)

                guard
                    !digits.isEmpty,
                    let number = Int(digits)
                else {
                    return nil
                }

                return (number, path)
            }
            .sorted {
                if $0.number != $1.number {
                    return $0.number < $1.number
                }

                return $0.path < $1.path
            }

        guard !slideEntries.isEmpty else {
            throw ImportFailure.unreadable
        }

        var sections: [ImportedSection] = []

        for slide in slideEntries {
            let xml = try archive.extract(
                path: slide.path,
                maxBytes: maximumEntryBytes
            )
            let delegate = PptxTextParser()
            try parseXML(xml, delegate: delegate)
            let content = delegate.paragraphs
                .joined(separator: "\n")
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

            guard !content.isEmpty else {
                continue
            }

            sections.append(
                ImportedSection(
                    location: "Slide \(slide.number)",
                    text: content
                )
            )
        }

        guard !sections.isEmpty else {
            throw ImportFailure.unreadable
        }

        let text = sections.map {
            "## \($0.location)\n\n\($0.text)"
        }
        .joined(separator: "\n\n")

        return ExtractedDocument(
            text: text,
            sections: sections
        )
    }

    static func xlsx(
        from data: Data
    ) throws -> ExtractedDocument {
        let archive = try ZipArchive(data: data)

        var sharedStrings: [String] = []

        if let sharedXML = try? archive.extract(
            path: "xl/sharedStrings.xml",
            maxBytes: maximumEntryBytes
        ) {
            let delegate = SharedStringsParser()
            try parseXML(sharedXML, delegate: delegate)
            sharedStrings = delegate.strings
        }

        var sheetRefs: [SheetReference] = []
        var relationships: [String: String] = [:]

        if let workbookXML = try? archive.extract(
            path: "xl/workbook.xml",
            maxBytes: maximumEntryBytes
        ) {
            let delegate = WorkbookParser()
            try parseXML(workbookXML, delegate: delegate)
            sheetRefs = delegate.sheets
        }

        if let relsXML = try? archive.extract(
            path: "xl/_rels/workbook.xml.rels",
            maxBytes: maximumEntryBytes
        ) {
            let delegate = WorkbookRelationshipsParser()
            try parseXML(relsXML, delegate: delegate)
            relationships = delegate.relationships
        }

        var resolved: [(name: String, path: String)] = []

        for sheet in sheetRefs {
            guard
                let target = relationships[sheet.relationshipID]
            else {
                continue
            }

            let path = resolveWorkbookTarget(target)

            guard archive.contains(path) else {
                continue
            }

            resolved.append((sheet.name, path))
        }

        if resolved.isEmpty {
            let fallback = archive
                .paths(
                    prefix: "xl/worksheets/",
                    suffix: ".xml"
                )
                .filter { !$0.contains("/_rels/") }
                .sorted()

            for (index, path) in fallback.enumerated() {
                resolved.append(
                    ("Sheet \(index + 1)", path)
                )
            }
        }

        guard !resolved.isEmpty else {
            throw ImportFailure.unreadable
        }

        var sections: [ImportedSection] = []
        var usedNames: [String: Int] = [:]

        for sheet in resolved {
            let xml = try archive.extract(
                path: sheet.path,
                maxBytes: maximumEntryBytes
            )
            let delegate = WorksheetParser(
                sharedStrings: sharedStrings
            )
            try parseXML(xml, delegate: delegate)

            let content = delegate.rows
                .joined(separator: "\n")
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

            guard !content.isEmpty else {
                continue
            }

            let baseName = sheet.name.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            let safeName = baseName.isEmpty
                ? "Sheet \(sections.count + 1)"
                : baseName
            let occurrence = (usedNames[safeName] ?? 0) + 1
            usedNames[safeName] = occurrence
            let label = occurrence == 1
                ? "Sheet: \(safeName)"
                : "Sheet: \(safeName) (\(occurrence))"

            sections.append(
                ImportedSection(
                    location: label,
                    text: content
                )
            )
        }

        guard !sections.isEmpty else {
            throw ImportFailure.unreadable
        }

        let text = sections.map {
            "## \($0.location)\n\n\($0.text)"
        }
        .joined(separator: "\n\n")

        return ExtractedDocument(
            text: text,
            sections: sections
        )
    }

    private static func resolveWorkbookTarget(
        _ target: String
    ) -> String {
        let normalized = target.replacingOccurrences(
            of: "\\",
            with: "/"
        )

        if normalized.hasPrefix("/") {
            return String(normalized.dropFirst())
        }

        let combined = normalized.hasPrefix("xl/")
            ? normalized
            : "xl/" + normalized

        var components: [String] = []

        for component in combined.split(separator: "/") {
            switch component {
            case ".":
                continue

            case "..":
                if !components.isEmpty {
                    components.removeLast()
                }

            default:
                components.append(String(component))
            }
        }

        return components.joined(separator: "/")
    }

    private static func parseXML(
        _ data: Data,
        delegate: XMLParserDelegate
    ) throws {
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.delegate = delegate

        guard parser.parse() else {
            throw ImportFailure.unreadable
        }
    }
}

private struct SheetReference {
    let name: String
    let relationshipID: String
}

private func xmlLocalName(
    _ name: String
) -> String {
    guard let colon = name.lastIndex(of: ":") else {
        return name
    }

    return String(name[name.index(after: colon)...])
}

private func xmlAttribute(
    _ localName: String,
    in attributes: [String: String]
) -> String? {
    for (key, value) in attributes
    where xmlLocalName(key) == localName {
        return value
    }

    return nil
}

private final class DocxXMLParser: NSObject, XMLParserDelegate {
    struct Paragraph {
        let text: String
        let isHeading: Bool
    }

    private(set) var paragraphs: [Paragraph] = []

    private var currentText = ""
    private var currentStyle: String?
    private var outlineLevel: String?
    private var inParagraph = false
    private var inText = false
    private var textBuffer = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        switch xmlLocalName(elementName) {
        case "p":
            inParagraph = true
            currentText = ""
            currentStyle = nil
            outlineLevel = nil
            inText = false
            textBuffer = ""

        case "pStyle":
            if inParagraph {
                currentStyle = xmlAttribute(
                    "val",
                    in: attributeDict
                )
            }

        case "outlineLvl":
            if inParagraph {
                outlineLevel = xmlAttribute(
                    "val",
                    in: attributeDict
                )
            }

        case "t":
            if inParagraph {
                inText = true
                textBuffer = ""
            }

        case "tab":
            if inParagraph {
                currentText += "\t"
            }

        case "br", "cr":
            if inParagraph {
                currentText += "\n"
            }

        default:
            break
        }
    }

    func parser(
        _ parser: XMLParser,
        foundCharacters string: String
    ) {
        if inText {
            textBuffer += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        switch xmlLocalName(elementName) {
        case "t":
            if inText {
                currentText += textBuffer
                textBuffer = ""
                inText = false
            }

        case "p":
            guard inParagraph else {
                return
            }

            let text = currentText
                .replacingOccurrences(of: "\u{00A0}", with: " ")
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

            if !text.isEmpty {
                let style = (currentStyle ?? "").lowercased()
                let level = outlineLevel.flatMap(Int.init)
                let isHeading =
                    style == "title"
                    || style.hasPrefix("heading")
                    || (level != nil && level! <= 8)

                paragraphs.append(
                    Paragraph(
                        text: text,
                        isHeading: isHeading
                    )
                )
            }

            currentText = ""
            currentStyle = nil
            outlineLevel = nil
            inParagraph = false
            inText = false
            textBuffer = ""

        default:
            break
        }
    }
}

private final class PptxTextParser: NSObject, XMLParserDelegate {
    private(set) var paragraphs: [String] = []

    private var current = ""
    private var inText = false
    private var textBuffer = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        switch xmlLocalName(elementName) {
        case "t":
            inText = true
            textBuffer = ""

        case "br":
            current += "\n"

        default:
            break
        }
    }

    func parser(
        _ parser: XMLParser,
        foundCharacters string: String
    ) {
        if inText {
            textBuffer += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        switch xmlLocalName(elementName) {
        case "t":
            if inText {
                current += textBuffer
                textBuffer = ""
                inText = false
            }

        case "p":
            let text = current.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            if !text.isEmpty {
                paragraphs.append(text)
            }

            current = ""
            inText = false
            textBuffer = ""

        default:
            break
        }
    }
}

private final class SharedStringsParser: NSObject, XMLParserDelegate {
    private(set) var strings: [String] = []

    private var current = ""
    private var inString = false
    private var inText = false
    private var textBuffer = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        switch xmlLocalName(elementName) {
        case "si":
            inString = true
            current = ""
            inText = false
            textBuffer = ""

        case "t":
            if inString {
                inText = true
                textBuffer = ""
            }

        default:
            break
        }
    }

    func parser(
        _ parser: XMLParser,
        foundCharacters string: String
    ) {
        if inText {
            textBuffer += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        switch xmlLocalName(elementName) {
        case "t":
            if inText {
                current += textBuffer
                textBuffer = ""
                inText = false
            }

        case "si":
            if inString {
                strings.append(current)
                current = ""
                inString = false
            }

        default:
            break
        }
    }
}

private final class WorkbookParser: NSObject, XMLParserDelegate {
    private(set) var sheets: [SheetReference] = []

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        guard xmlLocalName(elementName) == "sheet" else {
            return
        }

        let name = xmlAttribute(
            "name",
            in: attributeDict
        ) ?? ""
        let relationshipID = xmlAttribute(
            "id",
            in: attributeDict
        ) ?? ""

        sheets.append(
            SheetReference(
                name: name,
                relationshipID: relationshipID
            )
        )
    }
}

private final class WorkbookRelationshipsParser:
    NSObject,
    XMLParserDelegate {
    private(set) var relationships: [String: String] = [:]

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        guard xmlLocalName(elementName) == "Relationship" else {
            return
        }

        guard
            let id = xmlAttribute("Id", in: attributeDict),
            let target = xmlAttribute(
                "Target",
                in: attributeDict
            )
        else {
            return
        }

        relationships[id] = target
    }
}

private final class WorksheetParser: NSObject, XMLParserDelegate {
    private let sharedStrings: [String]

    private(set) var rows: [String] = []

    private var currentRow: [Int: String] = [:]
    private var inRow = false
    private var inCell = false
    private var inValue = false
    private var inInline = false
    private var inInlineText = false
    private var cellColumn = 0
    private var nextColumn = 0
    private var cellType = ""
    private var cellValue = ""
    private var inlineValue = ""

    init(
        sharedStrings: [String]
    ) {
        self.sharedStrings = sharedStrings
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        switch xmlLocalName(elementName) {
        case "row":
            inRow = true
            currentRow = [:]
            nextColumn = 0

        case "c":
            guard inRow else {
                return
            }

            inCell = true
            cellType = xmlAttribute(
                "t",
                in: attributeDict
            ) ?? ""
            cellColumn = Self.columnIndex(
                xmlAttribute("r", in: attributeDict)
            ) ?? nextColumn
            cellValue = ""
            inlineValue = ""
            inValue = false
            inInline = false
            inInlineText = false

        case "v":
            if inCell {
                inValue = true
            }

        case "is":
            if inCell {
                inInline = true
            }

        case "t":
            if inInline {
                inInlineText = true
            }

        default:
            break
        }
    }

    func parser(
        _ parser: XMLParser,
        foundCharacters string: String
    ) {
        if inValue {
            cellValue += string
        } else if inInlineText {
            inlineValue += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        switch xmlLocalName(elementName) {
        case "v":
            inValue = false

        case "t":
            inInlineText = false

        case "is":
            inInline = false

        case "c":
            guard inCell else {
                return
            }

            let raw = cellType == "inlineStr"
                ? inlineValue
                : cellValue
            let resolved: String

            switch cellType {
            case "s":
                let index = Int(
                    cellValue.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )
                ) ?? -1

                if sharedStrings.indices.contains(index) {
                    resolved = sharedStrings[index]
                } else {
                    resolved = ""
                }

            case "b":
                let flag = cellValue.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
                resolved = flag == "1" ? "TRUE" : "FALSE"

            default:
                resolved = raw
            }

            let cleaned = resolved.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            if !cleaned.isEmpty {
                currentRow[cellColumn] = cleaned
            }

            nextColumn = cellColumn + 1
            inCell = false
            inValue = false
            inInline = false
            inInlineText = false

        case "row":
            if inRow {
                emitRow()
                inRow = false
            }

        default:
            break
        }
    }

    func parserDidEndDocument(
        _ parser: XMLParser
    ) {
        if inRow {
            emitRow()
            inRow = false
        }
    }

    private func emitRow() {
        let columns = currentRow.keys.sorted()

        guard
            let first = columns.first,
            let last = columns.last,
            first <= last
        else {
            currentRow = [:]
            return
        }

        let cells = (first...last).map {
            currentRow[$0] ?? ""
        }

        rows.append(cells.joined(separator: "\t"))
        currentRow = [:]
    }

    private static func columnIndex(
        _ reference: String?
    ) -> Int? {
        guard let reference else {
            return nil
        }

        var value = 0
        var found = false

        for character in reference.uppercased() {
            guard
                let ascii = character.asciiValue,
                ascii >= 65,
                ascii <= 90
            else {
                break
            }

            value = value * 26 + Int(ascii - 64)
            found = true

            if value > 1_000_000 {
                return nil
            }
        }

        return found ? value - 1 : nil
    }
}

// shortcut: classic ZIP only; add ZIP64 support if imported Office files exceed the 4 GB ZIP limit.
private struct ZipArchive {
    private struct Entry {
        let flags: UInt16
        let method: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    private let bytes: [UInt8]
    private let entries: [String: Entry]

    init(
        data: Data
    ) throws {
        let bytes = [UInt8](data)
        self.bytes = bytes

        guard bytes.count >= 22 else {
            throw ZipArchiveError.malformed
        }

        let minimumOffset = max(
            0,
            bytes.count - 22 - 65_535
        )
        var eocdOffset: Int?
        var cursor = bytes.count - 22

        while cursor >= minimumOffset {
            if ZipArchive.u32(bytes, cursor) == 0x0605_4B50 {
                eocdOffset = cursor
                break
            }

            cursor -= 1
        }

        guard let eocdOffset else {
            throw ZipArchiveError.malformed
        }

        let entryCount = Int(
            ZipArchive.u16(bytes, eocdOffset + 10)
        )
        let directorySize = Int(
            ZipArchive.u32(bytes, eocdOffset + 12)
        )
        let directoryOffset = Int(
            ZipArchive.u32(bytes, eocdOffset + 16)
        )

        guard
            directoryOffset >= 0,
            directorySize >= 0,
            directoryOffset <= bytes.count,
            directorySize <= bytes.count - directoryOffset
        else {
            throw ZipArchiveError.malformed
        }

        var entries: [String: Entry] = [:]
        var offset = directoryOffset

        for _ in 0..<entryCount {
            guard
                offset >= 0,
                offset + 46 <= bytes.count,
                ZipArchive.u32(bytes, offset) == 0x0201_4B50
            else {
                throw ZipArchiveError.malformed
            }

            let flags = ZipArchive.u16(bytes, offset + 8)
            let method = ZipArchive.u16(bytes, offset + 10)
            let compressedSize = Int(
                ZipArchive.u32(bytes, offset + 20)
            )
            let uncompressedSize = Int(
                ZipArchive.u32(bytes, offset + 24)
            )
            let nameLength = Int(
                ZipArchive.u16(bytes, offset + 28)
            )
            let extraLength = Int(
                ZipArchive.u16(bytes, offset + 30)
            )
            let commentLength = Int(
                ZipArchive.u16(bytes, offset + 32)
            )
            let localHeaderOffset = Int(
                ZipArchive.u32(bytes, offset + 42)
            )

            guard
                offset + 46 + nameLength + extraLength
                    + commentLength <= bytes.count
            else {
                throw ZipArchiveError.malformed
            }

            let nameStart = offset + 46
            let nameEnd = nameStart + nameLength
            let name = String(
                bytes: bytes[nameStart..<nameEnd],
                encoding: .utf8
            ) ?? String(
                decoding: bytes[nameStart..<nameEnd],
                as: UTF8.self
            )

            if !name.isEmpty, !name.hasSuffix("/") {
                entries[name] = Entry(
                    flags: flags,
                    method: method,
                    compressedSize: compressedSize,
                    uncompressedSize: uncompressedSize,
                    localHeaderOffset: localHeaderOffset
                )
            }

            offset += 46 + nameLength + extraLength
                + commentLength
        }

        self.entries = entries
    }

    func contains(
        _ path: String
    ) -> Bool {
        entries[path] != nil
    }

    func paths(
        prefix: String,
        suffix: String
    ) -> [String] {
        entries.keys.filter {
            $0.hasPrefix(prefix) && $0.hasSuffix(suffix)
        }
        .sorted()
    }

    func extract(
        path: String,
        maxBytes: Int
    ) throws -> Data {
        guard let entry = entries[path] else {
            throw ZipArchiveError.missingEntry
        }

        guard entry.flags & 1 == 0 else {
            throw ZipArchiveError.encrypted
        }

        guard
            entry.compressedSize >= 0,
            entry.uncompressedSize >= 0,
            entry.compressedSize <= maxBytes,
            entry.uncompressedSize <= maxBytes
        else {
            throw ZipArchiveError.tooLarge
        }

        let localOffset = entry.localHeaderOffset

        guard
            localOffset >= 0,
            localOffset + 30 <= bytes.count,
            ZipArchive.u32(bytes, localOffset) == 0x0403_4B50
        else {
            throw ZipArchiveError.malformed
        }

        let nameLength = Int(
            ZipArchive.u16(bytes, localOffset + 26)
        )
        let extraLength = Int(
            ZipArchive.u16(bytes, localOffset + 28)
        )
        let dataStart = localOffset + 30 + nameLength
            + extraLength

        guard
            dataStart >= 0,
            dataStart <= bytes.count,
            entry.compressedSize <= bytes.count - dataStart
        else {
            throw ZipArchiveError.malformed
        }

        let dataEnd = dataStart + entry.compressedSize

        switch entry.method {
        case 0:
            guard
                entry.compressedSize == entry.uncompressedSize
            else {
                throw ZipArchiveError.malformed
            }

            return Data(bytes[dataStart..<dataEnd])

        case 8:
            let size = entry.uncompressedSize

            guard size > 0 else {
                return Data()
            }

            let compressed = Array(bytes[dataStart..<dataEnd])
            var output = [UInt8](
                repeating: 0,
                count: size
            )

            let written = compressed.withUnsafeBufferPointer {
                source in

                output.withUnsafeMutableBufferPointer {
                    destination in

                    guard
                        let sourceBase = source.baseAddress,
                        let destinationBase = destination.baseAddress
                    else {
                        return 0
                    }

                    return compression_decode_buffer(
                        destinationBase,
                        destination.count,
                        sourceBase,
                        source.count,
                        nil,
                        COMPRESSION_ZLIB
                    )
                }
            }

            guard written > 0, written <= size else {
                throw ZipArchiveError.corrupt
            }

            return Data(output.prefix(written))

        default:
            throw ZipArchiveError.unsupportedCompression
        }
    }

    private static func u16(
        _ bytes: [UInt8],
        _ offset: Int
    ) -> UInt16 {
        guard offset >= 0, offset + 2 <= bytes.count else {
            return 0
        }

        return UInt16(bytes[offset])
            | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func u32(
        _ bytes: [UInt8],
        _ offset: Int
    ) -> UInt32 {
        guard offset >= 0, offset + 4 <= bytes.count else {
            return 0
        }

        return UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }
}

private enum ZipArchiveError: Error {
    case malformed
    case missingEntry
    case encrypted
    case tooLarge
    case corrupt
    case unsupportedCompression
}
