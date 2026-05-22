import Foundation

struct LocalMetadataStore {
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.fileURL = baseURL
                .appendingPathComponent("AntaTODO", isDirectory: true)
                .appendingPathComponent("metadata.json")
        }
    }

    func load() -> LocalMetadata {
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
}
