import AppKit
import HostCore
import UniformTypeIdentifiers

/// What a file button lets a person choose. A spec's step asks the same types
/// that the panel gets, so it takes no file that the panel would refuse.
@MainActor
struct FileChoice {
    let several: Bool
    let folders: Bool
    /// One of `filter_words` in FileInternal.roc for each filter. None takes every file.
    let filters: [String]
    let types: [UTTypeReference]
    let prompt: String?
    let message: String?
    let directory: NSURL?

    init(several: Bool = false, filters: String = "", folders: Bool = false,
         prompt: String? = nil, message: String? = nil, directory: NSURL? = nil) {
        self.several = several
        self.folders = folders
        self.filters = filters.split(separator: "\n").map(String.init)
        types = self.filters.map { filter in
            guard let type = Self.type(of: filter) else { fatal("macOS has no file type for the filter \(filter)") }
            return type
        }
        self.prompt = Self.nonEmpty(prompt)
        self.message = Self.nonEmpty(message)
        self.directory = directory
    }

    /// The attributes that `Ui.file_button` sends.
    init(of button: Node) {
        self.init(
            several: button.attrs["multiple"] == "true",
            filters: button.attrs["filters"] ?? "",
            folders: button.attrs["folders"] == "take",
            prompt: button.attrs["prompt"],
            message: button.attrs["message"],
            directory: button.attrs["directory"].flatMap(Self.directoryURL(for:))
        )
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    static func directoryURL(for path: String) -> NSURL? {
        guard let trimmed = nonEmpty(path), trimmed.hasPrefix("/") else { return nil }
        return NSURL(fileURLWithPath: trimmed)
    }

    /// macOS makes a type for an ending that it does not know, and only files
    /// with that ending have it.
    private static func type(of filter: String) -> UTTypeReference? {
        switch filter {
        case "audio": return UTTypeReference("public.audio")
        case "image": return UTTypeReference("public.image")
        case "video": return UTTypeReference("public.movie")
        default:
            if filter.hasPrefix(".") {
                return UTTypeReference(filenameExtension: String(filter.dropFirst()))
            }
            if filter.hasPrefix("uti:") {
                let id = String(filter.dropFirst(4))
                return id.isEmpty ? nil : UTTypeReference(id)
            }
            return nil
        }
    }

    /// Swift's own `UTType` would need a library that the host does not link.
    static func limit(_ panel: NSSavePanel, to types: [UTTypeReference]) {
        panel.setValue(types, forKey: "allowedContentTypes")
    }

    func apply(to panel: NSSavePanel) {
        if let prompt { panel.prompt = prompt }
        if let message { panel.message = message }
        if let directory { panel.directoryURL = directory as URL }
    }

    private func takes(_ name: String) -> Bool {
        guard !types.isEmpty else { return true }
        guard let type = UTTypeReference(filenameExtension: (name as NSString).pathExtension) else { return false }
        return types.contains { type.conforms(to: $0 as UTType) }
    }

    /// Why a person could not choose these files in the panel, or nil.
    func refusal(of paths: [String]) -> String? {
        if paths.isEmpty { return "takes at least one file" }
        if !several, paths.count > 1 { return "takes one file, and the step gives it \(paths.count)" }
        var refusedName: String?
        for path in paths {
            if folders, !types.isEmpty {
                var directory: ObjCBool = false
                if FileManager.default.fileExists(atPath: path, isDirectory: &directory), directory.boolValue {
                    continue
                }
            }
            let name = (path as NSString).lastPathComponent
            if refusedName == nil && !takes(name) { refusedName = name }
        }
        guard let name = refusedName else { return nil }
        return "takes only \(filters.joined(separator: ", ")) files, and \(name) is not one"
    }

    /// The format of a suggested name, whose usual ending macOS adds when the
    /// person types none. What counts as an ending is the same on every Mac.
    static func ending(of name: String) -> UTTypeReference? {
        let ending = (name as NSString).pathExtension.lowercased()
        let bytes = ending.utf8
        guard 1...31 ~= bytes.count, bytes.contains(where: { UInt8(ascii: "a")...UInt8(ascii: "z") ~= $0 }),
              bytes.allSatisfy({ UInt8(ascii: "a")...UInt8(ascii: "z") ~= $0 || UInt8(ascii: "0")...UInt8(ascii: "9") ~= $0
                  || $0 == UInt8(ascii: "-") || $0 == UInt8(ascii: "_") }) else { return nil }
        return UTTypeReference(filenameExtension: ending)
    }
}
