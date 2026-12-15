import Foundation

func install(source: URL, destination: URL) throws {
    let files = FileManager.default
    let identifier = "dev.superlowburn.TakeItEasy"
    let directory = destination.deletingLastPathComponent().appendingPathComponent(".easy-\(UUID())")
    try files.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: directory) }

    let staged = directory.appendingPathComponent(destination.lastPathComponent)
    try files.copyItem(at: source, to: staged)
    guard try staged.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
          let bundle = Bundle(url: staged), bundle.bundleIdentifier == identifier,
          let binary = bundle.executableURL, files.isExecutableFile(atPath: binary.path) else {
        throw CocoaError(.fileReadCorruptFile)
    }
    let verify = Process()
    verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    verify.arguments = ["--verify", "--strict", "--deep", staged.path]
    try verify.run()
    verify.waitUntilExit()
    guard verify.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }

    if files.fileExists(atPath: destination.path) {
        guard try destination.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
              Bundle(url: destination)?.bundleIdentifier == identifier else {
            throw CocoaError(.fileWriteFileExists)
        }
        guard renamex_np(staged.path, destination.path, UInt32(RENAME_SWAP)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    } else {
        try files.moveItem(at: staged, to: destination)
    }
}

guard CommandLine.arguments.count == 3 else { exit(2) }
do {
    try install(source: URL(fileURLWithPath: CommandLine.arguments[1]),
                destination: URL(fileURLWithPath: CommandLine.arguments[2]))
} catch {
    print("Couldn’t install Take It Easy: \(error.localizedDescription)")
    exit(1)
}
