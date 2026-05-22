import Foundation

enum LocalMetadataStoreError: LocalizedError {
    case loadFailed(URL, Error)
    case persistenceBlockedAfterLoadFailure

    var errorDescription: String? {
        switch self {
        case let .loadFailed(url, error):
            "无法读取本地 metadata：\(url.lastPathComponent)（\(error.localizedDescription)）"
        case .persistenceBlockedAfterLoadFailure:
            "本地 metadata 读取失败，已暂停写入以避免覆盖原文件"
        }
    }
}

struct LocalMetadataStore {
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            self.fileURL = AppIdentity.metadataFileURL
        }
    }

    func load() throws -> LocalMetadata {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .empty
        }

        do {
            let data = try Data(contentsOf: fileURL)
            var metadata = try JSONDecoder.rmitting.decode(LocalMetadata.self, from: data)
            metadata.repair()
            return metadata
        } catch {
            throw LocalMetadataStoreError.loadFailed(fileURL, error)
        }
    }

    func save(_ metadata: LocalMetadata) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var repaired = metadata
        repaired.repair()
        let data = try JSONEncoder.rmitting.encode(repaired)
        try data.write(to: fileURL, options: [.atomic])
    }
}
