import AppKit
@testable import HostCore
@testable import HostTestSupport
@testable import RocHost
import UniformTypeIdentifiers

/// Which files a file button takes, and the ending that a save keeps.
@MainActor
enum FileChoiceTests {
    static func types(_ panel: NSSavePanel) -> [String] {
        (panel.value(forKey: "allowedContentTypes") as? [UTTypeReference] ?? []).map { $0.identifier }
    }

    private static func refusal(_ filters: String, _ names: String..., several: Bool = false) -> String? {
        FileChoice(several: several, filters: filters).refusal(of: names)
    }

    static let cases: [Case] = [
        Case("FileChoiceTests.takesFormats") {
            for (filters, name) in [("", "SHA256SUMS"), (".csv", "DATA.CSV"), (".jpg", "a.jpeg"), (".7z", "a.7z"), (".txt", "main.swift"),
                                    (".csv\naudio", "song.mp3"), ("image", "a.png"), ("video", "a.mov")] {
                try check(refusal(filters, "folder/" + name) == nil, "\(filters) refuses \(name).")
            }
            for (filters, name) in [(".csv", "a.json"), (".csv", "csv"), ("audio", "a.png"), (".json", "a.b/c")] {
                try check(refusal(filters, name) != nil, "\(filters) takes \(name).")
            }
            try check(refusal(".csv\naudio", "a/notes.txt") == "takes only .csv, audio files, and notes.txt is not one", "Another sentence.")
        },
        // Nothing on a Mac knows this ending.
        Case("FileChoiceTests.unknownEndingTakesOnlyItsFiles") {
            try check(refusal(".zzqq", "a.zzqq") == nil && refusal(".zzqq", "a.ZZQQ") == nil, "An unknown ending refuses its own files.")
            for name in ["a.zzqr", "a.txt", "zzqq", "a"] { try check(refusal(".zzqq", name) != nil, "An unknown ending takes \(name).") }
        },
        Case("FileChoiceTests.unknownFilter", fatalMessage: "macOS has no file type for the filter csv") { _ = FileChoice(filters: "csv") },
        Case("FileChoiceTests.howMany") {
            try check(refusal("", "a", "b") == "takes one file, and the step gives it 2" && refusal("", "a", "b", several: true) == nil
                      && refusal("", several: true) != nil, "Wrong number of files.")
        },
        Case("FileChoiceTests.folderSelection") {
            let directory = "host/tests/corpus"
            let choice = FileChoice(several: true, filters: ".csv", folders: true)
            try check(choice.refusal(of: [directory, "a.csv"]) == nil, "A mixed choice refused a folder.")
            try check(choice.refusal(of: [directory, "a.txt"]) != nil, "A mixed choice ignored its file filter.")
            try check(FileChoice(filters: ".csv").refusal(of: [directory]) != nil, "A files-only filter ignored a folder path.")
            try check(FileChoice().refusal(of: [directory]) == nil, "An unfiltered choice probed a folder path.")
            try check(FileChoice(folders: true).refusal(of: [directory, "a.csv"]) != nil, "A single choice took two items.")
        },
        Case("FileChoiceTests.nativeOpenPanel") {
            let systemDefault = NSOpenPanel().treatsFilePackagesAsDirectories
            for (several, folders, filters) in [(false, false, ""), (true, false, ".csv"), (false, true, ".csv"), (true, true, ".csv\naudio")] {
                let choice = FileChoice(several: several, filters: filters, folders: folders)
                let panel = NativeFilePanels.openPanel(for: choice)
                try check(panel.canChooseFiles && panel.canChooseDirectories == folders && panel.allowsMultipleSelection == several
                          && panel.treatsFilePackagesAsDirectories == (folders ? true : systemDefault)
                          && types(panel) == choice.types.map { $0.identifier }, "The native open panel lost its choice.")
            }
        },
        Case("FileChoiceTests.steps") {
            try ServiceTableTests.recording { host in
                host.apply([0] + AlertTests.elem("ui-file-button", 1, in: 0) + AlertTests.attr("filters", ".csv", at: 1))
                for (verb, fields) in [("files", ["a.txt"]), ("files", ["a.csv", "b.csv"]), ("files-at", ["1", "file-button#", "1", "a.txt"])] {
                    guard case .failed(let reason, _) = host.perform(.init(k: 1, verb: verb, fields: fields)), reason.contains(" takes ") else {
                        throw CheckFailure(message: "\(verb) \(fields) reached the app.", file: #filePath, line: #line)
                    }
                }
            }
        },
        Case("FileChoiceTests.saveKeepsItsEnding") {
            for (name, ending) in [("report.csv", ".csv"), ("song.lrc", ".lrc"), ("archive.tar.gz", ".gz"), ("DATA.CSV", ".csv")] {
                let panel = NativeFilePanels.savePanel(for: name)
                try check(types(panel) == FileChoice(filters: ending).types.map { $0.identifier } && panel.allowsOtherFileTypes
                          && panel.nameFieldStringValue == name, "\(name) became \(panel.nameFieldStringValue) with \(types(panel)).")
            }
            for name in ["Export", "Notes 2024.12", "Dr. Smith", ".hidden"] {
                let panel = NativeFilePanels.savePanel(for: name)
                try check(types(panel).isEmpty && panel.nameFieldStringValue == name, "\(name) has an ending.")
            }
        },
    ]
}
