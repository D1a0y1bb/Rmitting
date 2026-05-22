import Foundation

struct LocalMetadataStore {
    private let fileURL: URL
    private let legacyFileURLs: [URL]

    init(fileURL: URL? = nil, legacyFileURLs: [URL]? = nil) {
        if let fileURL {
            self.fileURL = fileURL
            self.legacyFileURLs = legacyFileURLs ?? []
        } else {
            let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.fileURL = baseURL
                .appendingPathComponent(AppIdentity.metadataDirectoryName, isDirectory: true)
                .appendingPathComponent("metadata.json")
            self.legacyFileURLs = legacyFileURLs ?? AppIdentity.previousMetadataDirectoryNames.map { directoryName in
                baseURL
                    .appendingPathComponent(directoryName, isDirectory: true)
                    .appendingPathComponent("metadata.json")
            }
        }
    }

    func load() -> LocalMetadata {
        migrateLegacyMetadataIfNeeded()

        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .empty
        }

        do {
            let data = try Data(contentsOf: fileURL)
            var metadata = try JSONDecoder.antaTODO.decode(LocalMetadata.self, from: data)
            metadata.repair()
            return metadata
        } catch {
            return .empty
        }
    }

    func save(_ metadata: LocalMetadata) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var repaired = metadata
        repaired.repair()
        let data = try JSONEncoder.antaTODO.encode(repaired)
        try data.write(to: fileURL, options: [.atomic])
    }

    private func migrateLegacyMetadataIfNeeded() {
        guard !FileManager.default.fileExists(atPath: fileURL.path) else { return }

        for legacyFileURL in legacyFileURLs where FileManager.default.fileExists(atPath: legacyFileURL.path) {
            do {
                let directory = fileURL.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: legacyFileURL, to: fileURL)
                return
            } catch {
                continue
            }
        }
    }
}
