import Foundation

/// Provides sandboxed file system operations.
enum FileExecutor {

    enum FileError: LocalizedError {
        case fileTooLarge(Int)
        case pathBlocked(String)
        case readFailed(String)
        case writeFailed(String)

        var errorDescription: String? {
            switch self {
            case .fileTooLarge(let size):
                return "File too large: \(size) bytes exceeds 1MB limit"
            case .pathBlocked(let path):
                return "Path blocked for safety: \(path)"
            case .readFailed(let reason):
                return "Read failed: \(reason)"
            case .writeFailed(let reason):
                return "Write failed: \(reason)"
            }
        }
    }

    struct FileItem: Encodable {
        let name: String
        let path: String
        let isDirectory: Bool
        let size: Int64

        enum CodingKeys: String, CodingKey {
            case name
            case path
            case isDirectory = "is_directory"
            case size
        }
    }

    struct FileMetadata: Encodable {
        let exists: Bool
        let isDirectory: Bool
        let size: Int64
        let created: String?
        let modified: String?
        let permissions: String

        enum CodingKeys: String, CodingKey {
            case exists
            case isDirectory = "is_directory"
            case size
            case created
            case modified
            case permissions
        }
    }

    static let blockedPrefixes = ["/System", "/Library", "/usr", "/bin", "/sbin", "/private/var/db"]

    private static let maxFileSize = 1_000_000

    // MARK: - Path Validation

    /// Validates that the path is not in a blocked system directory.
    static func validatePath(_ path: String) throws {
        let standardized = (path as NSString).standardizingPath
        for prefix in blockedPrefixes {
            if standardized.hasPrefix(prefix) {
                throw FileError.pathBlocked(standardized)
            }
        }
    }

    // MARK: - Read File

    /// Reads a file as UTF-8 text, up to 1MB.
    static func readFile(path: String) throws -> String {
        try validatePath(path)

        let url = URL(fileURLWithPath: path)
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        let fileSize = (attributes[.size] as? Int) ?? 0

        if fileSize > maxFileSize {
            throw FileError.fileTooLarge(fileSize)
        }

        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            return content
        } catch {
            throw FileError.readFailed(error.localizedDescription)
        }
    }

    // MARK: - Write File

    /// Writes content to a file. If append is true, appends to existing content.
    static func writeFile(path: String, content: String, append: Bool) throws {
        try validatePath(path)

        let url = URL(fileURLWithPath: path)

        if append {
            if FileManager.default.fileExists(atPath: path) {
                guard let fileHandle = FileHandle(forWritingAtPath: path) else {
                    throw FileError.writeFailed("Cannot open file for appending")
                }
                defer { fileHandle.closeFile() }
                fileHandle.seekToEndOfFile()
                guard let data = content.data(using: .utf8) else {
                    throw FileError.writeFailed("Cannot encode content as UTF-8")
                }
                fileHandle.write(data)
            } else {
                // File doesn't exist yet, create it
                do {
                    try content.write(to: url, atomically: true, encoding: .utf8)
                } catch {
                    throw FileError.writeFailed(error.localizedDescription)
                }
            }
        } else {
            do {
                // Create parent directory if needed
                let parentDir = url.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
                try content.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                throw FileError.writeFailed(error.localizedDescription)
            }
        }
    }

    // MARK: - List Directory

    /// Lists the contents of a directory.
    static func listDirectory(path: String) throws -> [FileItem] {
        try validatePath(path)

        let fm = FileManager.default
        let url = URL(fileURLWithPath: path)

        guard fm.fileExists(atPath: path) else {
            throw FileError.readFailed("Directory does not exist: \(path)")
        }

        let contents: [URL]
        do {
            contents = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey])
        } catch {
            throw FileError.readFailed(error.localizedDescription)
        }

        return contents.map { itemURL in
            let isDir = (try? itemURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let size = (try? itemURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return FileItem(
                name: itemURL.lastPathComponent,
                path: itemURL.path,
                isDirectory: isDir,
                size: Int64(size)
            )
        }
    }

    // MARK: - File Info

    /// Returns metadata about a file or directory.
    static func fileInfo(path: String) throws -> FileMetadata {
        try validatePath(path)

        let fm = FileManager.default
        let exists = fm.fileExists(atPath: path)

        guard exists else {
            return FileMetadata(
                exists: false,
                isDirectory: false,
                size: 0,
                created: nil,
                modified: nil,
                permissions: ""
            )
        }

        let attributes = try fm.attributesOfItem(atPath: path)
        let isDirectory = (attributes[.type] as? FileAttributeType) == .typeDirectory
        let size = (attributes[.size] as? Int64) ?? 0

        let formatter = ISO8601DateFormatter()
        let created = (attributes[.creationDate] as? Date).map { formatter.string(from: $0) }
        let modified = (attributes[.modificationDate] as? Date).map { formatter.string(from: $0) }

        let posixPermissions = (attributes[.posixPermissions] as? Int) ?? 0
        let permissions = String(format: "%o", posixPermissions)

        return FileMetadata(
            exists: true,
            isDirectory: isDirectory,
            size: size,
            created: created,
            modified: modified,
            permissions: permissions
        )
    }
}
