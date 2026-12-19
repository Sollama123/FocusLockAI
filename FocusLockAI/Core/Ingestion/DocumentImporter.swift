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
            }

            guard !pages.isEmpty else {
                throw ImportFailure.emptyPDF
            }

            text = pages.joined(separator: "\n\n")

        case "txt", "md", "markdown":
            try checkCancellation()

            text = try String(
                contentsOf: url,
                encoding: .utf8
            )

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
            text: text
        )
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
