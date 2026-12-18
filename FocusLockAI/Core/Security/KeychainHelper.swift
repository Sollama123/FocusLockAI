import Foundation
import Security

actor KeychainHelper {
    static let shared = KeychainHelper()

    private let service: String

    private init() {
        service = (
            Bundle.main.bundleIdentifier
                ?? "com.focuslock.desktop"
        ) + ".api-keys"
    }

    enum KeychainError: LocalizedError {
        case unexpectedStatus(OSStatus)
        case invalidData
        case emptyValue

        var errorDescription: String? {
            switch self {
            case .unexpectedStatus(let status):
                if let description =
                    SecCopyErrorMessageString(status, nil) {
                    return description as String
                }

                return "Keychain error: \(status)"

            case .invalidData:
                return "Unable to decode the stored API key."

            case .emptyValue:
                return "The API key cannot be empty."
            }
        }
    }

    private func baseQuery(
        account: String
    ) -> [String: Any] {
        // shortcut: the file-based login keychain is used so local and ad-hoc
        // builds work without a provisioning profile. Move to the data
        // protection keychain once the app ships with Keychain Sharing.
        [
            kSecClass as String:
                kSecClassGenericPassword,

            kSecAttrService as String:
                service,

            kSecAttrAccount as String:
                account
        ]
    }

    func save(
        _ value: String,
        account: String
    ) throws {
        let cleaned = value.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !cleaned.isEmpty else {
            throw KeychainError.emptyValue
        }

        let data = Data(cleaned.utf8)
        let query = baseQuery(account: account)

        let updates: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(
            query as CFDictionary,
            updates as CFDictionary
        )

        if updateStatus == errSecSuccess {
            return
        }

        guard updateStatus == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(
                updateStatus
            )
        }

        var item = query

        item[kSecValueData as String] = data

        let addStatus = SecItemAdd(
            item as CFDictionary,
            nil
        )

        if addStatus == errSecDuplicateItem {
            let retry = SecItemUpdate(
                query as CFDictionary,
                updates as CFDictionary
            )

            guard retry == errSecSuccess else {
                throw KeychainError.unexpectedStatus(
                    retry
                )
            }

            return
        }

        guard addStatus == errSecSuccess else {
            throw KeychainError.unexpectedStatus(
                addStatus
            )
        }
    }

    func read(
        account: String
    ) throws -> String? {
        var query = baseQuery(account: account)

        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] =
            kSecMatchLimitOne

        var result: CFTypeRef?

        let status = SecItemCopyMatching(
            query as CFDictionary,
            &result
        )

        if status == errSecItemNotFound {
            return nil
        }

        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(
                status
            )
        }

        guard
            let data = result as? Data,
            let value = String(
                data: data,
                encoding: .utf8
            )
        else {
            throw KeychainError.invalidData
        }

        return value
    }

    func delete(
        account: String
    ) throws {
        let query = baseQuery(account: account)

        let status = SecItemDelete(
            query as CFDictionary
        )

        guard
            status == errSecSuccess ||
            status == errSecItemNotFound
        else {
            throw KeychainError.unexpectedStatus(
                status
            )
        }
    }

    func contains(
        account: String
    ) throws -> Bool {
        var query = baseQuery(account: account)

        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] =
            kSecMatchLimitOne

        var result: CFTypeRef?

        let status = SecItemCopyMatching(
            query as CFDictionary,
            &result
        )

        switch status {
        case errSecSuccess:
            return true

        case errSecItemNotFound:
            return false

        default:
            throw KeychainError.unexpectedStatus(
                status
            )
        }
    }
}
