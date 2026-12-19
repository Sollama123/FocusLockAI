import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers
import ImageIO

struct ImportedSection: Equatable, Sendable {
    let location: String
    let text: String
}

struct ImportedDocument: Identifiable, Sendable {
    let id: UUID
    let title: String
    let text: String
    let sections: [ImportedSection]

    init(
        id: UUID = UUID(),
        title: String,
        text: String,
        sections: [ImportedSection]? = nil
    ) {
        self.id = id
        self.title = title
        self.text = text

        let cleaned = (sections ?? []).filter {
            !$0.text.trimmingCharacters(
                in: .whitespacesAndNewlines
            ).isEmpty
        }

        if cleaned.isEmpty {
            self.sections = [
                ImportedSection(
                    location: "Document",
                    text: text
                )
            ]
        } else {
            self.sections = cleaned
        }
    }
}

enum ImportFailure: LocalizedError {
    case unsupported
    case unreadable
    case emptyPDF
    case passwordProtected
    case tooLarge
    case invalidImage

    var errorDescription: String? {
        switch self {
        case .unsupported:
            return "This file format is not supported."

        case .unreadable:
            return "The document could not be read."

        case .emptyPDF:
            return """
            No selectable text was found in this PDF. \
            Scanned documents require OCR.
            """

        case .passwordProtected:
            return """
            This PDF is password-protected. Unlock it and export \
            a copy without a password, then import it again.
            """

        case .tooLarge:
            return "The file exceeds the 30 MB import limit."

        case .invalidImage:
            return "The image could not be decoded."
        }
    }
}

enum DocumentImporter {
    static let maximumFileBytes = 30 * 1_024 * 1_024
    static let maximumImageDimension = 2_048

    static let supportedFileExtensions: Set<String> = [
        "pdf", "txt", "md", "markdown", "csv", "tsv",
        "html", "htm", "rtf", "docx", "pptx", "xlsx"
    ]

    static var documentTypes: [UTType] {
        let extensions = [
            "md", "markdown", "docx", "pptx", "xlsx"
        ].compactMap {
            UTType(filenameExtension: $0)
        }

        return [
            .pdf,
            .plainText,
            .commaSeparatedText,
            .tabSeparatedText,
            .html,
            .rtf
        ] + extensions
    }

    static func isSupportedFile(
        _ url: URL
    ) -> Bool {
        supportedFileExtensions.contains(
            url.pathExtension.lowercased()
        )
    }

    static func expand(
        urls: [URL]
    ) -> [URL] {
        var expanded: [URL] = []

        func append(
            _ url: URL
        ) {
            expanded.append(url)
        }

        for url in urls {
            let accessing =
                url.startAccessingSecurityScopedResource()

            defer {
                if accessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let values = try? url.resourceValues(
                forKeys: [
                    .isDirectoryKey,
                    .isRegularFileKey,
                    .isSymbolicLinkKey
                ]
            )

            guard values?.isDirectory == true else {
                append(url)
                continue
            }

            let keys: [URLResourceKey] = [
                .isRegularFileKey,
                .isSymbolicLinkKey
            ]

            guard
                let enumerator = FileManager.default.enumerator(
                    at: url,
                    includingPropertiesForKeys: keys,
                    options: [
                        .skipsHiddenFiles,
                        .skipsPackageDescendants
                    ]
                )
            else {
                continue
            }

            var folderFiles: [URL] = []

            for case let fileURL as URL in enumerator {
                let resourceValues = try? fileURL.resourceValues(
                    forKeys: Set(keys)
                )

                guard
                    resourceValues?.isRegularFile == true,
                    resourceValues?.isSymbolicLink != true,
                    isSupportedFile(fileURL)
                else {
                    continue
                }

                folderFiles.append(fileURL)
            }

            for fileURL in folderFiles.sorted(by: {
                $0.path.localizedStandardCompare($1.path)
                    == .orderedAscending
            }) {
                append(fileURL)
            }
        }

        return expanded
    }

    static var imageTypes: [UTType] {
        [
            .png,
            .jpeg,
            .heic
        ]
    }

    private static func checkCancellation() throws {
        if Task.isCancelled {
            throw CancellationError()
        }
    }

    private static func validateSize(
        _ url: URL
    ) throws {
        let values = try url.resourceValues(
            forKeys: [.fileSizeKey]
        )

        if let size = values.fileSize,
           size > maximumFileBytes {
            throw ImportFailure.tooLarge
        }
    }

    // MARK: - Async, cancellable entry points

    static func importDocument(
        from url: URL
    ) async throws -> ImportedDocument {
        try checkCancellation()

        let task = Task.detached(priority: .userInitiated) {
            try document(from: url)
        }

        return try await withTaskCancellationHandler(
            operation: {
                let result = try await task.value
                try checkCancellation()
                return result
            },
            onCancel: {
                task.cancel()
            }
        )
    }

    static func importImage(
        from url: URL
    ) async throws -> Data {
        try checkCancellation()

        let task = Task.detached(priority: .userInitiated) {
            try image(from: url)
        }

        return try await withTaskCancellationHandler(
            operation: {
                let result = try await task.value
                try checkCancellation()
                return result
            },
            onCancel: {
                task.cancel()
            }
        )
    }

    static func normalizedImage(
        from data: Data
    ) async throws -> Data {
        try checkCancellation()

        let task = Task.detached(priority: .userInitiated) {
            try normalizedJPEG(from: data)
        }

        return try await withTaskCancellationHandler(
            operation: {
                let result = try await task.value
                try checkCancellation()
                return result
            },
            onCancel: {
                task.cancel()
            }
        )
    }

    // MARK: - Synchronous readers (run off the main actor by callers)

    static func document(
        from url: URL
    ) throws -> ImportedDocument {
        try checkCancellation()

        let accessing =
            url.startAccessingSecurityScopedResource()

        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        try validateSize(url)

        let ext = url.pathExtension.lowercased()

        let text: String
        let sections: [ImportedSection]

        switch ext {
        case "pdf":
            try checkCancellation()

            guard let pdf = PDFDocument(url: url) else {
                throw ImportFailure.unreadable
            }

            if pdf.isLocked {
                throw ImportFailure.passwordProtected
            }

            var pages: [String] = []
            var pageSections: [ImportedSection] = []

            for index in 0..<pdf.pageCount {
                try checkCancellation()

                guard
                    let page = pdf.page(at: index),
                    let content = page.string?
                        .trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ),
                    !content.isEmpty
                else {
                    continue
                }

                pages.append(
                    "## Page \(index + 1)\n\n\(content)"
                )
                pageSections.append(
                    ImportedSection(
                        location: "Page \(index + 1)",
                        text: content
                    )
                )
            }

            guard !pages.isEmpty else {
                throw ImportFailure.emptyPDF
            }

            text = pages.joined(separator: "\n\n")
            sections = pageSections

        case "txt", "md", "markdown", "csv", "tsv":
            try checkCancellation()

            let content = try readText(from: url)
            text = content
            sections = [
                ImportedSection(
                    location: "Document",
                    text: content
                )
            ]

        case "html", "htm":
            try checkCancellation()

            let extracted = HTMLTextExtractor.text(
                from: try readText(from: url)
            )
            text = extracted
            sections = [
                ImportedSection(
                    location: "Document",
                    text: extracted
                )
            ]

        case "rtf":
            try checkCancellation()

            let data = try Data(contentsOf: url)
            let extracted = try RTFTextExtractor.text(
                from: data
            )
            text = extracted
            sections = [
                ImportedSection(
                    location: "Document",
                    text: extracted
                )
            ]

        case "docx", "pptx", "xlsx":
            try checkCancellation()

            let data = try Data(contentsOf: url)
            let extracted: ExtractedDocument

            do {
                switch ext {
                case "docx":
                    extracted = try OfficeDocumentExtractor.docx(
                        from: data
                    )

                case "pptx":
                    extracted = try OfficeDocumentExtractor.pptx(
                        from: data
                    )

                default:
                    extracted = try OfficeDocumentExtractor.xlsx(
                        from: data
                    )
                }
            } catch let failure as ImportFailure {
                throw failure
            } catch {
                throw ImportFailure.unreadable
            }

            text = extracted.text
            sections = extracted.sections

        default:
            throw ImportFailure.unsupported
        }

        try checkCancellation()

        guard
            !text.trimmingCharacters(
                in: .whitespacesAndNewlines
            ).isEmpty
        else {
            throw ImportFailure.unreadable
        }

        return ImportedDocument(
            title: url.lastPathComponent,
            text: text,
            sections: sections
        )
    }

    private static func readText(
        from url: URL
    ) throws -> String {
        if let utf8 = try? String(
            contentsOf: url,
            encoding: .utf8
        ) {
            return utf8
        }

        let data = try Data(contentsOf: url)

        if data.starts(with: [0xFF, 0xFE])
            || data.starts(with: [0xFE, 0xFF]) {
            if let utf16 = String(
                data: data,
                encoding: .utf16
            ) {
                return utf16
            }
        }

        if let windows = String(
            data: data,
            encoding: .windowsCP1252
        ) {
            return windows
        }

        if let latin1 = String(
            data: data,
            encoding: .isoLatin1
        ) {
            return latin1
        }

        throw ImportFailure.unreadable
    }

    static func image(
        from url: URL
    ) throws -> Data {
        try checkCancellation()

        let accessing =
            url.startAccessingSecurityScopedResource()

        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        try validateSize(url)
        try checkCancellation()

        let data = try Data(contentsOf: url)

        return try normalizedJPEG(from: data)
    }

    static func normalizedJPEG(
        from data: Data
    ) throws -> Data {
        try checkCancellation()

        guard
            let source = CGImageSourceCreateWithData(
                data as CFData,
                nil
            )
        else {
            throw ImportFailure.invalidImage
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways:
                true,

            kCGImageSourceCreateThumbnailWithTransform:
                true,

            kCGImageSourceThumbnailMaxPixelSize:
                maximumImageDimension,

            kCGImageSourceShouldCacheImmediately:
                true
        ]

        try checkCancellation()

        guard
            let image =
                CGImageSourceCreateThumbnailAtIndex(
                    source,
                    0,
                    options as CFDictionary
                )
        else {
            throw ImportFailure.invalidImage
        }

        try checkCancellation()

        let bitmap = NSBitmapImageRep(
            cgImage: image
        )

        guard
            let jpeg = bitmap.representation(
                using: .jpeg,
                properties: [
                    .compressionFactor: 0.88
                ]
            )
        else {
            throw ImportFailure.invalidImage
        }

        try checkCancellation()

        return jpeg
    }

    @MainActor
    static func clipboardImageData() throws -> Data {
        let pasteboard = NSPasteboard.general

        if let png = pasteboard.data(forType: .png) {
            return png
        }

        if let tiff = pasteboard.data(forType: .tiff) {
            return tiff
        }

        guard
            let image = NSImage(
                pasteboard: pasteboard
            ),
            let data = image.tiffRepresentation
        else {
            throw ImportFailure.invalidImage
        }

        return data
    }

    @MainActor
    static func clipboardImage() throws -> Data {
        try normalizedJPEG(from: clipboardImageData())
    }
}
