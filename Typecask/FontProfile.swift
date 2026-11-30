import CoreText
import Foundation
import Network
import UIKit

/// Installs a personal family for every app the one way iOS allows for a font that isn't the app's own: a
/// configuration profile with a font payload, which Safari downloads and Settings installs. Safari won't take one
/// from a share sheet or from a Safari view inside the app, so a server on the device's loopback address hands it
/// over, as xFonts did, for as long as Safari takes to ask.
enum FontProfile {
    enum Failure: LocalizedError {
        case nothingToInstall

        var errorDescription: String? {
            String(localized: "None of this family's files is a font a profile can install.")
        }
    }

    /// The profile installing the family's files. Its identifier is the family's, so installing it again, with
    /// styles added since, replaces the profile installed before. Settings refuses a whole profile if any font
    /// payload holds more than one font, so a collection goes in as its separate fonts, and a variable font as its
    /// default style alone (see `SingleFonts`).
    nonisolated static func make(for family: PersonalFamily) throws -> Data {
        let fonts = try family.files.flatMap { file in
            let stem = file.deletingPathExtension().lastPathComponent
            let pieces = SingleFonts.split(try Data(contentsOf: file))
            return pieces.enumerated().map { index, font in
                (name: pieces.count == 1 ? file.lastPathComponent : "\(stem)-\(index + 1).\(font.fileExtension)",
                 font: font.data)
            }
        }
        guard !fonts.isEmpty else { throw Failure.nothingToInstall }
        let payloads = fonts.enumerated().map { index, font -> [String: Any] in
            [
                "PayloadType": "com.apple.font",
                "PayloadVersion": 1,
                "PayloadIdentifier": "org.marquard.Typecask.font.\(family.id).\(index)",
                "PayloadUUID": UUID().uuidString,
                "PayloadDisplayName": (font.name as NSString).deletingPathExtension,
                "Name": font.name,
                "Font": font.font
            ]
        }
        let profile: [String: Any] = [
            "PayloadType": "Configuration",
            "PayloadVersion": 1,
            "PayloadIdentifier": "org.marquard.Typecask.font.\(family.id)",
            "PayloadUUID": family.id,
            "PayloadDisplayName": family.name,
            "PayloadDescription": String(localized: "Installs \(family.name) for every app. Added with Typecask."),
            "PayloadOrganization": "Typecask",
            "PayloadContent": payloads
        ]
        return try PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
    }

    /// Hands the family's profile to Safari, which asks to download it, then says it's in Settings.
    static func install(_ family: PersonalFamily) async throws {
        let data = try await Task.detached { try make(for: family) }.value
        let url = try await ProfileServer.shared.offer(data, named: family.name)
        // Long enough for Safari to ask: the app is suspended once Safari is in front, and its server with it.
        let task = BackgroundTask { ProfileServer.shared.stop() }
        ProfileServer.shared.whenServed { task.end() }
        await UIApplication.shared.open(url)
    }

    /// Time to finish in the background, ended as soon as it's no longer needed, or iOS ends the app.
    private final class BackgroundTask {
        private var id = UIBackgroundTaskIdentifier.invalid
        private let ended: () -> Void

        /// `ended` runs once the time is up or no longer needed.
        init(ended: @escaping () -> Void) {
            self.ended = ended
            id = UIApplication.shared.beginBackgroundTask(withName: "Font profile") { [weak self] in self?.end() }
        }

        func end() {
            guard id != .invalid else { return }
            ended()
            UIApplication.shared.endBackgroundTask(id)
            id = .invalid
        }
    }
}

/// A one-file web server on 127.0.0.1, which nothing off the device can reach. Each profile it offers is at a path
/// of its own random token, for a few minutes. It listens afresh for each, and stops once Safari has it or the app's
/// time in the background is up: iOS takes back a suspended app's sockets, leaving a listener that looks ready but
/// that Safari can't reach.
nonisolated final class ProfileServer: @unchecked Sendable {
    static let shared = ProfileServer()

    private struct Offer {
        let data: Data
        let fileName: String
        let expires: Date
    }

    private let queue = DispatchQueue(label: "org.marquard.Typecask.profileServer")
    // Touched only on `queue`.
    private var listener: NWListener?
    private var offers: [String: Offer] = [:]
    private var served: (@MainActor @Sendable () -> Void)?
    private var starting: [(Result<UInt16, Error>) -> Void] = []

    enum Failure: Error {
        case noPort
    }

    /// Where Safari can download the profile.
    func offer(_ data: Data, named name: String) async throws -> URL {
        let token = UUID().uuidString.lowercased()
        let safe = name.filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" }
        let fileName = (safe.isEmpty ? "Font" : safe) + ".mobileconfig"
        let port = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UInt16, Error>) in
            queue.async { [self] in
                offers = offers.filter { $0.value.expires > .now }
                offers[token] = Offer(data: data, fileName: fileName, expires: .now + 300)
                start { continuation.resume(with: $0) }
            }
        }
        let path = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "Font.mobileconfig"
        guard let url = URL(string: "http://127.0.0.1:\(port)/\(token)/\(path)") else { throw Failure.noPort }
        return url
    }

    /// Runs once the next profile has gone to Safari.
    func whenServed(_ action: @escaping @MainActor @Sendable () -> Void) {
        queue.async { [self] in served = action }
    }

    /// Stops listening, until the next offer.
    func stop() {
        queue.async { [self] in
            listener?.cancel()
            listener = nil
        }
    }

    /// The port of a new listener. On `queue`.
    private func start(_ completion: @escaping (Result<UInt16, Error>) -> Void) {
        starting.append(completion)
        // Already starting, for an earlier offer.
        guard starting.count == 1 else { return }
        listener?.cancel()
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
            let listener = try NWListener(using: parameters)
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                // Only the current listener's news: one stopped since may still fail.
                guard let self, let listener, self.listener === listener else { return }
                switch state {
                case .ready:
                    started(listener.port.map { .success($0.rawValue) } ?? .failure(Failure.noPort))
                case .failed(let error):
                    self.listener = nil
                    listener.cancel()
                    started(.failure(error))
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection)
            }
            self.listener = listener
            listener.start(queue: queue)
        } catch {
            started(.failure(error))
        }
    }

    /// Tells everything waiting for the listener how it went. On `queue`.
    private func started(_ result: Result<UInt16, Error>) {
        let waiting = starting
        starting = []
        for completion in waiting {
            completion(result)
        }
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    /// Reads the request's head, then answers it.
    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            guard let self else { return }
            let buffer = buffer + (data ?? Data())
            if buffer.range(of: Data("\r\n\r\n".utf8)) == nil, !complete, error == nil, buffer.count < 65_536 {
                receive(on: connection, buffer: buffer)
                return
            }
            // The head is ASCII, which Latin-1 reads byte for byte and never fails on.
            respond(to: String(bytes: buffer, encoding: .isoLatin1) ?? "", on: connection)
        }
    }

    private func respond(to request: String, on connection: NWConnection) {
        let words = request.prefix { $0 != "\r" && $0 != "\n" }.split(separator: " ")
        let path = words.count > 1 ? words[1].split(separator: "/").map(String.init) : []
        let offer = words.first == "GET" ? path.first.flatMap { offers[$0] }.flatMap { $0.expires > .now ? $0 : nil }
            : nil
        var response: Data
        if let offer {
            let head = [
                "HTTP/1.1 200 OK",
                "Content-Type: application/x-apple-aspen-config",
                "Content-Disposition: attachment; filename=\"\(offer.fileName)\"",
                "Content-Length: \(offer.data.count)",
                "Cache-Control: no-store",
                "Connection: close"
            ]
            response = Data((head.joined(separator: "\r\n") + "\r\n\r\n").utf8)
            response.append(offer.data)
        } else {
            response = Data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
        }
        let served = offer == nil ? nil : served
        if offer != nil {
            self.served = nil
        }
        connection.send(content: response, completion: .contentProcessed { [weak self] _ in
            connection.cancel()
            if let served {
                self?.listener?.cancel()
                self?.listener = nil
                Task { @MainActor in served() }
            }
        })
    }
}

/// A font file as fonts Settings will take in a profile, each of which must be exactly one font: a collection's
/// fonts each as a file of its own, and a variable font as its default style alone, since Core Text, and so
/// Settings, counts each of its named styles as a font of its own. A TrueType variable font becomes the static font
/// of its default outlines, without its variation tables; a CFF2 one, whose outlines can't be parted from their
/// variations so simply, keeps them without its named styles. Other apps then get the default style alone, since
/// iOS can't make the named styles into fonts of their own. Each file is rebuilt with its checksums made good.
nonisolated enum SingleFonts {
    struct Font {
        let data: Data
        let fileExtension: String
    }

    /// The file's fonts, each one font as Core Text counts them, leaving out any that still isn't.
    static func split(_ data: Data) -> [Font] {
        let starts = isCollection(data) ? (0..<min(u32(data, 8) ?? 0, 1000)).compactMap { u32(data, 12 + $0 * 4) } : [0]
        let fonts = starts.compactMap { tables(of: data, at: $0) }
        return fonts.map(defaultStyle).map(assemble).filter { count(of: $0) == 1 }.map {
            Font(data: $0, fileExtension: $0.starts(with: Array("OTTO".utf8)) ? "otf" : "ttf")
        }
    }

    /// Whether the file is a variable font with named styles, which other apps get only the default of.
    static func hasNamedInstances(_ data: Data) -> Bool {
        guard !isCollection(data), let fvar = tables(of: data, at: 0)?.table("fvar") else { return false }
        return (u16(fvar, 12) ?? 0) > 0
    }

    static func isCollection(_ data: Data) -> Bool {
        data.starts(with: Array("ttcf".utf8))
    }

    private static func count(of data: Data) -> Int {
        (CTFontManagerCreateFontDescriptorsFromData(data as CFData) as? [CTFontDescriptor])?.count ?? 0
    }

    private struct Table {
        let tag: String
        let data: Data
    }

    private struct Tables {
        let flavor: Data
        var tables: [Table]

        func table(_ tag: String) -> Data? {
            tables.first { $0.tag == tag }?.data
        }
    }

    /// The tables of the font whose table directory starts at the offset: the file's start, or one of a
    /// collection's, whose fonts share tables.
    private static func tables(of data: Data, at start: Int) -> Tables? {
        guard let flavor = bytes(data, start, 4), let tableCount = u16(data, start + 4) else { return nil }
        var tables: [Table] = []
        for index in 0..<tableCount {
            let record = start + 12 + index * 16
            guard let tag = bytes(data, record, 4), let offset = u32(data, record + 8),
                  let length = u32(data, record + 12), let contents = bytes(data, offset, length) else { return nil }
            // Tags are four ASCII characters, which Latin-1 reads byte for byte and never fails on.
            tables.append(Table(tag: String(bytes: tag, encoding: .isoLatin1) ?? "", data: contents))
        }
        return Tables(flavor: flavor, tables: tables)
    }

    /// The font as its default style alone (see the type's comment).
    private static func defaultStyle(_ font: Tables) -> Tables {
        guard var fvar = font.table("fvar") else { return font }
        var font = font
        if font.table("glyf") != nil {
            let variations: Set = ["fvar", "gvar", "avar", "cvar", "HVAR", "VVAR", "MVAR"]
            font.tables.removeAll { variations.contains($0.tag) }
        } else if fvar.count >= 14 {
            fvar.replaceSubrange(fvar.startIndex + 12..<fvar.startIndex + 14, with: [0, 0])
            font.tables = font.tables.map { $0.tag == "fvar" ? Table(tag: "fvar", data: fvar) : $0 }
        }
        return font
    }

    /// The font as a file: its table directory, sorted by tag, then its tables, each padded to four bytes, with
    /// every checksum the format asks for.
    private static func assemble(_ font: Tables) -> Data {
        let tables = font.tables.sorted { $0.tag < $1.tag }.map { table -> Table in
            // head's own checksum is figured with its adjustment for the whole file zeroed.
            guard table.tag == "head", table.data.count >= 12 else { return table }
            var head = table.data
            head.replaceSubrange(head.startIndex + 8..<head.startIndex + 12, with: [0, 0, 0, 0])
            return Table(tag: "head", data: head)
        }
        // The directory's binary search fields, from the largest power of two at most the table count.
        var power = 1, log = 0
        while power * 2 <= tables.count {
            power *= 2
            log += 1
        }
        var file = font.flavor
        file.append(be16(tables.count))
        file.append(be16(power * 16))
        file.append(be16(log))
        file.append(be16(tables.count * 16 - power * 16))
        var offset = 12 + tables.count * 16
        var headOffset: Int?
        for table in tables {
            if table.tag == "head" {
                headOffset = offset
            }
            file.append(table.tag.data(using: .isoLatin1) ?? Data(count: 4))
            file.append(be32(checksum(table.data)))
            file.append(be32(offset))
            file.append(be32(table.data.count))
            offset += (table.data.count + 3) / 4 * 4
        }
        for table in tables {
            file.append(table.data)
            file.append(Data(count: (4 - table.data.count % 4) % 4))
        }
        if let headOffset, headOffset + 12 <= file.count {
            let adjustment = (0xB1B0_AFBA - checksum(file)) & 0xFFFF_FFFF
            file.replaceSubrange(headOffset + 8..<headOffset + 12, with: be32(adjustment))
        }
        return file
    }

    /// The sum of the data's big-endian 32-bit words, the last padded with zeros, as the format sums them.
    private static func checksum(_ data: Data) -> Int {
        var sum: UInt32 = 0
        var word: UInt32 = 0
        for (index, byte) in data.enumerated() {
            word = word << 8 | UInt32(byte)
            if index % 4 == 3 {
                sum &+= word
                word = 0
            }
        }
        if data.count % 4 != 0 {
            sum &+= word << (8 * (4 - data.count % 4))
        }
        return Int(sum)
    }

    private static func bytes(_ data: Data, _ offset: Int, _ count: Int) -> Data? {
        guard offset >= 0, count >= 0, offset + count <= data.count else { return nil }
        let start = data.startIndex + offset
        return Data(data[start..<start + count])
    }

    private static func u16(_ data: Data, _ offset: Int) -> Int? {
        bytes(data, offset, 2).map { $0.reduce(0) { $0 << 8 | Int($1) } }
    }

    private static func u32(_ data: Data, _ offset: Int) -> Int? {
        bytes(data, offset, 4).map { $0.reduce(0) { $0 << 8 | Int($1) } }
    }

    private static func be16(_ value: Int) -> Data {
        Data([UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)])
    }

    private static func be32(_ value: Int) -> Data {
        Data([24, 16, 8, 0].map { UInt8(truncatingIfNeeded: value >> $0) })
    }
}
