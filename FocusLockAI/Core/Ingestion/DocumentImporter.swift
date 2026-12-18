import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers
import ImageIO

struct ImportedDocument: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let text: String
}

enum ImportFailure: LocalizedError {
    case unsupported
    case unreadable
    case emptyPDF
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

        case .tooLarge:
            return "The file exceeds the 30 MB import limit."

        case .invalidImage:
            return "The image could not be decoded."
        }
    }
}

enum DocumentImporter {
    static var documentTypes: [UTType] {
        [
            .pdf,
            .plainText,
            UTType(filenameExtension: "md")
                ?? .plainText,
            UTType(filenameExtension: "markdown")
                ?? .plainText
        ]
    }

    static var imageTypes: [UTType] {
        [
            .png,
            .jpeg,
            .heic
        ]
    }

    private static func validateSize(
        _ url: URL
    ) throws {
        let values = try url.resourceValues(
            forKeys: [.fileSizeKey]
        )

        if let size = values.fileSize,
           size > 30 * 1_024 * 1_024 {
            throw ImportFailure.tooLarge
        }
    }

    static func document(
        from url: URL
    ) throws -> ImportedDocument {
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

        switch ext {
        case "pdf":
            guard let pdf = PDFDocument(url: url) else {
                throw ImportFailure.unreadable
            }

            var pages: [String] = []

            for index in 0..<pdf.pageCount {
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
            }

            guard !pages.isEmpty else {
                throw ImportFailure.emptyPDF
            }

            text = pages.joined(separator: "\n\n")

        case "txt", "md", "markdown":
            text = try String(
                contentsOf: url,
                encoding: .utf8
            )

        default:
            throw ImportFailure.unsupported
        }

        guard
            !text.trimmingCharacters(
                in: .whitespacesAndNewlines
            ).isEmpty
        else {
            throw ImportFailure.unreadable
        }

        return ImportedDocument(
            title: url.lastPathComponent,
            text: text
        )
    }

    static func image(
        from url: URL
    ) throws -> Data {
        let accessing =
            url.startAccessingSecurityScopedResource()

        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        try validateSize(url)

        let data = try Data(contentsOf: url)

        return try normalizedJPEG(from: data)
    }

    static func normalizedJPEG(
        from data: Data
    ) throws -> Data {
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
                2_048,

            kCGImageSourceShouldCacheImmediately:
                true
        ]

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

        return jpeg
    }

    @MainActor
    static func clipboardImage() throws -> Data {
        let pasteboard = NSPasteboard.general

        guard
            let image = NSImage(
                pasteboard: pasteboard
            ),

            let data = image.tiffRepresentation
        else {
            throw ImportFailure.invalidImage
        }

        return try normalizedJPEG(
            from: data
        )
    }
}
