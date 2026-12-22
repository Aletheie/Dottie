import Foundation
import Testing
@testable import Dottie

struct NotesFileTests {
    @Test func notesSurviveARoundTripAndStayPrivate() throws {
        try Fixtures.withTemporaryFile { file in
            let notes = [
                Note(text: "one", createdAt: Fixtures.now),
                Note(text: "two", createdAt: Fixtures.now, doneAt: Fixtures.now),
            ]
            #expect(NotesFile.load(from: file).isEmpty)
            #expect(NotesFile.save(notes, to: file))
            #expect(NotesFile.load(from: file) == notes)
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        }
    }
}
