import Foundation
import Testing
@testable import CamKit

@Test func theBundleCheckerDistinguishesMenuBarAndDocumentApps() throws {
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: folder) }
    let app = folder.appendingPathComponent("CamFixture.app")
    let contents = app.appendingPathComponent("Contents")
    let resources = contents.appendingPathComponent("Resources/CamKit_CamKit.bundle")
    let binary = contents.appendingPathComponent("MacOS/CamFixture")
    try fm.createDirectory(at: resources, withIntermediateDirectories: true)
    try fm.createDirectory(at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
    let source = folder.appendingPathComponent("fixture.c")
    try "int main(void) { return 0; }\n".write(to: source, atomically: true, encoding: .utf8)
    let runner = CamProcessRunner()
    let compile = runner.run("/usr/bin/clang", ["-mmacosx-version-min=14.0", "-Wl,-platform_version,macos,14.0,26.0",
                                                source.path, "-o", binary.path])
    try #require(compile.status == 0, "\(compile.output)")

    let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../scripts/check-app.sh")
    let shared: [String: Any] = ["CFBundleExecutable": "CamFixture", "CFBundleShortVersionString": "1.2.3"]
    func run(_ fields: [String: Any]) throws -> (status: Int32, output: String) {
        let info = shared.merging(fields) { _, value in value }
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        return runner.run("/bin/sh", [script.path, app.path])
    }
    func passes(_ fields: [String: Any], location: SourceLocation = #_sourceLocation) throws {
        let result = try run(fields)
        #expect(result.status == 0 && result.output.contains("CAMKIT_CHECK_OK"), "\(result.output)", sourceLocation: location)
    }
    func fails(_ fields: [String: Any], with key: String, location: SourceLocation = #_sourceLocation) throws {
        let result = try run(fields)
        #expect(result.status == 1 && result.output.contains("CAMKIT_CHECK_FAIL \(key)"), "\(result.output)", sourceLocation: location)
    }

    try passes(["LSUIElement": true])
    try passes(["CamAppKind": "menubar", "LSUIElement": true])
    try fails([:], with: "LSUIElement")
    try fails(["CamAppKind": "menubar", "LSUIElement": false], with: "LSUIElement")
    try fails(["CamAppKind": "utility", "LSUIElement": true], with: "CamAppKind")
    try fails(["CamAppKind": "", "LSUIElement": true], with: "CamAppKind")
    try fails(["CamAppKind": "menubar\n", "LSUIElement": true], with: "CamAppKind")
    try fails(["CamAppKind": false, "LSUIElement": true], with: "CamAppKind")

    let type = "local.camkit.fixture"
    let document: [String: Any] = [
        "CamAppKind": "document",
        "CFBundleDocumentTypes": [["CFBundleTypeName": "Fixture", "LSItemContentTypes": [type], "CFBundleTypeRole": "Editor"]],
        "UTExportedTypeDeclarations": [["UTTypeIdentifier": type, "UTTypeConformsTo": ["public.data"],
                                        "UTTypeTagSpecification": ["public.filename-extension": ["camfixture"]]]],
    ]
    try passes(document)
    try passes(document.merging(["LSUIElement": false]) { _, value in value })
    try fails(document.merging(["LSUIElement": true]) { _, value in value }, with: "LSUIElement")
    try fails(document.merging(["LSUIElement": "false"]) { _, value in value }, with: "LSUIElement")
    for key in ["CFBundleDocumentTypes", "UTExportedTypeDeclarations"] {
        var invalid = document
        invalid.removeValue(forKey: key)
        try fails(invalid, with: key)
        invalid[key] = "not an array"
        try fails(invalid, with: key)
        invalid[key] = [String]()
        try fails(invalid, with: key)
    }

    for var fields in [["LSUIElement": true] as [String: Any], document] {
        fields["CFBundleShortVersionString"] = "1.2"
        try fails(fields, with: "version")
        fields["CFBundleShortVersionString"] = "1.2.3"
        fields["CFBundleExecutable"] = "missing"
        try fails(fields, with: "executable SDK stamp")
    }
    try fm.removeItem(at: resources)
    try fails(["LSUIElement": true], with: "CamKit_CamKit.bundle")
    try fails(document, with: "CamKit_CamKit.bundle")
}
