import Foundation
import Testing
@testable import Dottie

struct PrivateFileTests {
    private func permissions(of url: URL) throws -> Int? {
        try (FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue
    }

    @Test func onlyTheUserCanReadTheFolderAndTheFile() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "DottieTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "file.json", directoryHint: .notDirectory)

        try PrivateFile.write(Data("first".utf8), to: file)
        #expect(try permissions(of: folder) == 0o700)
        #expect(try permissions(of: file) == 0o600)

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        try PrivateFile.write(Data("second".utf8), to: file)
        #expect(try permissions(of: file) == 0o600)
        #expect(try Data(contentsOf: file) == Data("second".utf8))
    }
}
