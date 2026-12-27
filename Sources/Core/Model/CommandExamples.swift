#if DIRECT_DOWNLOAD
/// Commands that show what custom scripts can do. Off until the user turns them on.
public enum CommandExamples {
    public static let items: [MenuItem] = [
        MenuItem(
            kind: .command(command: CustomCommand(name: "Copy SHA-256 Checksum", script: checksum)),
            customSymbol: "number.square",
            isEnabled: false,
            contexts: [.files, .toolbar]
        ),
        MenuItem(
            kind: .command(command: CustomCommand(name: "Convert to PNG", script: convertToPNG)),
            customSymbol: "photo",
            isEnabled: false,
            contexts: [.files, .toolbar],
            fileExtensions: ["jpg", "jpeg", "heic", "tiff", "webp", "gif", "bmp"]
        ),
    ]

    static let checksum = #"shasum -a 256 "$@" | awk '{print $1}' | pbcopy"#
    /// Takes the next free name, as Copy To does, so a picture that is already there stays.
    static let convertToPNG = #"for f in "$@"; do out="${f%.*}.png"; n=2; while [ -e "$out" ]; do out="${f%.*} $n.png"; n=$((n+1)); done; sips -s format png "$f" --out "$out"; done"#
    /// The line up to version 1.1.0, which replaced a picture of the same name.
    fileprivate static let replacingConvertToPNG = #"for f in "$@"; do sips -s format png "$f" --out "${f%.*}.png"; done"#
}

extension AppConfig {
    /// The same settings with the current text of an example nobody has edited.
    func withCurrentExamples() -> AppConfig {
        var copy = self
        for index in copy.items.indices {
            guard case .command(var command) = copy.items[index].kind,
                  command.script == CommandExamples.replacingConvertToPNG else { continue }
            command.script = CommandExamples.convertToPNG
            copy.items[index].kind = .command(command: command)
        }
        return copy
    }
}
#endif
