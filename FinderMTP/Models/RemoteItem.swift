import Foundation
import UniformTypeIdentifiers

/// Un file, una cartella o una memoria (interna / scheda SD) del telefono.
struct RemoteItem: Identifiable, Hashable, Sendable {
    enum Kind: Sendable {
        case file, directory, storage
    }

    let name: String
    let path: String
    let kind: Kind
    let size: UInt64?
    let modified: Date?
    let created: Date?
    /// Per le memorie: spazio totale e libero.
    let capacity: UInt64?
    let freeSpace: UInt64?
    /// Per le memorie: scheda SD o chiavetta USB.
    let isRemovable: Bool
    let kindDescription: String

    var id: String { path }
    var isDirectory: Bool { kind != .file }
    var isStorage: Bool { kind == .storage }
    var isHidden: Bool { name.hasPrefix(".") }

    var sortSize: UInt64 { isDirectory ? 0 : (size ?? 0) }
    var sortDate: Date { modified ?? .distantPast }

    var fileExtension: String { (name as NSString).pathExtension }

    var contentType: UTType {
        if isDirectory { return .folder }
        return UTType(filenameExtension: fileExtension) ?? .data
    }

    var sizeDescription: String {
        if isStorage, let capacity {
            return ByteCountFormatter.string(fromByteCount: Int64(clamping: capacity), countStyle: .file)
        }
        guard !isDirectory, let size else { return "--" }
        return ByteCountFormatter.string(fromByteCount: Int64(clamping: size), countStyle: .file)
    }

    init(name: String, path: String, kind: Kind, size: UInt64?, modified: Date?, created: Date? = nil,
         capacity: UInt64? = nil, freeSpace: UInt64? = nil, isRemovable: Bool = false) {
        self.name = name
        self.path = path
        self.kind = kind
        self.size = size
        self.modified = modified
        self.created = created
        self.capacity = capacity
        self.freeSpace = freeSpace
        self.isRemovable = isRemovable
        self.kindDescription = RemoteItem.describeKind(name: name, kind: kind)
    }

    // MARK: - Helper

    static func describeKind(name: String, kind: Kind) -> String {
        switch kind {
        case .directory:
            return String(localized: "Cartella")
        case .storage:
            return String(localized: "Memoria")
        case .file:
            let ext = (name as NSString).pathExtension
            if ext.isEmpty { return String(localized: "Documento") }
            return UTType(filenameExtension: ext)?.localizedDescription?.capitalizedFirst ?? String(localized: "Documento")
        }
    }

    static func join(_ dir: String, _ name: String) -> String {
        if dir == "/" { return "/" + name }
        if dir.hasSuffix("/") { return dir + name }
        return dir + "/" + name
    }

    static func parent(of path: String) -> String {
        guard path != "/" else { return "/" }
        let parent = (path as NSString).deletingLastPathComponent
        return parent.isEmpty ? "/" : parent
    }

    static func components(of path: String) -> [String] {
        path.split(separator: "/").map(String.init)
    }
}

extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
