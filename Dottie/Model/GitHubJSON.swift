import Foundation

/// Drops null elements and elements that fail to decode, instead of failing the whole response.
nonisolated struct LossyArray<Element: Codable & Sendable>: Codable, Sendable {
    var elements: [Element]

    init(_ elements: [Element]) {
        self.elements = elements
    }

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var result: [Element] = []
        while !container.isAtEnd {
            let index = container.currentIndex
            do {
                if let value = try container.decode(Element?.self) {
                    result.append(value)
                }
            } catch {
                _ = try? container.decode(SkippedValue.self)
            }
            if container.currentIndex == index { break }
        }
        elements = result
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        for element in elements {
            try container.encode(element)
        }
    }
}

/// Decodes successfully from any JSON value, so a bad element can be stepped over.
private nonisolated struct SkippedValue: Decodable {
    init(from decoder: Decoder) throws {}
}

nonisolated struct Connection<Node: Codable & Sendable>: Codable, Sendable {
    var nodes: LossyArray<Node>?
    var totalCount: Int?

    init(_ nodes: [Node] = []) {
        self.nodes = LossyArray(nodes)
    }

    var items: [Node] { nodes?.elements ?? [] }
}

nonisolated struct SearchResult<Node: Codable & Sendable>: Codable, Sendable {
    var issueCount: Int?
    var nodes: LossyArray<Node>?

    init(_ nodes: [Node] = []) {
        self.nodes = LossyArray(nodes)
        issueCount = nodes.count
    }

    var items: [Node] { nodes?.elements ?? [] }

    /// How many GitHub found, which can be more than it returned.
    var total: Int { issueCount ?? items.count }
}

nonisolated struct GraphQLErrorEntry: Codable, Sendable {
    var message: String?
    var type: String?
}

nonisolated struct GraphQLEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    var data: Payload?
    var errors: LossyArray<GraphQLErrorEntry>?
    /// Present on some non-GraphQL error bodies, such as a bad token.
    var message: String?
}

nonisolated enum GitHubJSON {
    /// GitHub sends ISO 8601 timestamps; a few endpoints add fractional seconds.
    static func parseDate(_ string: String) -> Date? {
        if let date = try? Date(string, strategy: .iso8601) {
            return date
        }
        return try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parseDate(string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not an ISO 8601 date")
            }
            return date
        }
        return decoder
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
