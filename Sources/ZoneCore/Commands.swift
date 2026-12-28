import Foundation

/// A process's command line, in the terms a person would use for it.
struct Command {
    /// What is running: the script for a runtime such as `node`, otherwise the program's own name.
    let title: String
    /// One word for the command, for listing it as another process's parent.
    let shortTitle: String
    /// The command line on one line, or `nil` if it adds nothing to the program's name.
    let text: String?

    init(executable: String, arguments: [String]?, home: String = NSHomeDirectory()) {
        let name = (executable as NSString).lastPathComponent
        let arguments = (arguments ?? []).filter { !$0.isEmpty }
        // Some programs, npm among them, replace their arguments with one descriptive string.
        if let first = arguments.first, first.contains(" "), !first.hasPrefix("/") {
            let words = first.split(separator: " ").map { shorten(String($0), home: home) }
            title = hidingSecrets(in: words).joined(separator: " ")
            text = title
            shortTitle = String(words[0])
            return
        }
        title = scriptName(for: name, arguments: arguments.dropFirst()) ?? name
        shortTitle = title == inlineCode ? name : title
        let shown = hidingSecrets(in: arguments.dropFirst().map { shorten($0, home: home) })
        text = shown.isEmpty ? nil : ([name] + shown.map { $0.contains(" ") ? "\"\($0)\"" : $0 }).joined(separator: " ")
    }
}

private func shorten(_ argument: String, home: String) -> String {
    let argument = argument.replacingOccurrences(of: home + "/", with: "~/")
    return argument.hasSuffix(home) ? argument.dropLast(home.count) + "~" : argument
}

// MARK: - Runtimes

/// Programs that exist to run something else.
private func isRuntime(_ name: String) -> Bool {
    let runtimes = /(node|nodejs|bun|deno|[Pp]ython[\d.]*|ruby|perl|php|java|lua|luajit|Rscript|osascript|uv|uvx|npx|bash|zsh|sh|fish|dash)/
    return name.wholeMatch(of: runtimes) != nil
}

/// Words that come before the script, as in `bun run dev` or `uv tool uvx name`.
private let launchWords: Set = ["run", "exec", "tool", "uvx", "x", "dlx"]
/// Options whose value is the next argument, so it is not mistaken for the script.
private let optionsWithValues: Set = [
    "-r", "--require", "--import", "--loader", "--experimental-loader", "-W", "-X", "-I",
    "-cp", "-classpath", "--class-path", "--with", "--from", "--python",
]
private let inlineCode = "inline code"
private let inlineCodeOptions: Set = ["-c", "-e", "-p", "--eval", "--print"]
/// File names that say nothing about the program they belong to.
private let genericNames: Set = ["index", "main", "server", "cli", "app", "run", "start", "bin", "bundle", "__main__"]

/// What a runtime was asked to run, or `nil` if `name` is not a runtime or is waiting for input.
private func scriptName(for name: String, arguments: ArraySlice<String>) -> String? {
    guard isRuntime(name) else { return nil }
    var rest = arguments
    while let argument = rest.popFirst() {
        if argument == "-m" { return rest.first }
        if inlineCodeOptions.contains(argument) { return inlineCode }
        if optionsWithValues.contains(argument) {
            _ = rest.popFirst()
        } else if !argument.hasPrefix("-"), !launchWords.contains(argument) {
            return scriptName(path: argument)
        }
    }
    return nil
}

private func scriptName(path: String) -> String {
    let parts = path.split(separator: "/").map(String.init)
    guard let file = parts.last else { return path }
    let name = file.replacing(/\.(js|mjs|cjs|ts|mts|py|rb|pl|php|lua|jar|sh)$/, with: "")
    guard genericNames.contains(name) else { return name }
    if let modules = parts.lastIndex(of: "node_modules"), modules + 1 < parts.count - 1 {
        let package = parts[modules + 1]
        return package.hasPrefix("@") ? package + "/" + parts[modules + 2] : package
    }
    return parts.suffix(2).joined(separator: "/")
}

// MARK: - Secrets

private let hidden = "••••"

/// Replaces passwords, keys and tokens, because the popover may be on a shared screen.
private func hidingSecrets(in arguments: [String]) -> [String] {
    var follows = false
    return arguments.map { argument in
        let isValue = follows && !argument.hasPrefix("-")
        follows = argument.hasPrefix("-") && !argument.contains("=") && namesSecret(argument)
        if isValue || looksLikeKey(argument) { return hidden }
        if let match = argument.wholeMatch(of: /([^=:\/?]+)(=|:\s*)(.+)/), namesSecret(String(match.1)) {
            return "\(match.1)\(match.2)\(hidden)"
        }
        return argument
            .replacing(/:\/\/[^\/@\s]+@/, with: "://\(hidden)@")
            .replacing(/([?&])([^=&]+)=([^&]+)/) { match in
                namesSecret(String(match.2)) ? "\(match.1)\(match.2)=\(hidden)" : String(match.0)
            }
    }
}

/// Recognises the prefixes that common services give their keys.
private func looksLikeKey(_ argument: String) -> Bool {
    let formats =
        /(sk|pk|rk|gh[opsu]|github_pat|glpat|xox[a-z]|ctx7sk)[-_][A-Za-z0-9_\-]{16,}|AKIA[A-Z0-9]{12,}|eyJ[A-Za-z0-9_.\-]{16,}/
    return argument.wholeMatch(of: formats) != nil
}

private func namesSecret(_ name: String) -> Bool {
    let name = name.lowercased()
    let words = name.split { !$0.isLetter && !$0.isNumber }
    return words.contains { ["key", "auth", "authorization", "bearer", "pwd", "passphrase", "credentials"].contains($0) }
        || words.contains { word in ["token", "secret", "password", "passwd", "apikey"].contains { word.hasSuffix($0) } }
}

// MARK: - Helpers

/// What a process does for the app it belongs to.
func helperName(executable: String, app: String, arguments: [String]) -> String {
    func option(_ name: String) -> String? {
        arguments.first { $0.hasPrefix(name + "=") }.map { String($0.dropFirst(name.count + 1)) }
    }
    let name = (executable as NSString).lastPathComponent
    // Apps built on Chromium say what each process is for.
    switch option("--type") {
    case "renderer": return arguments.contains("--extension-process") ? "Extension" : "Web content"
    case "gpu-process": return "Graphics"
    case "utility":
        // For example "network.mojom.NetworkService".
        if let service = option("--utility-sub-type")?.split(separator: ".").last {
            let words = service.replacing(/([a-z])([A-Z])/) { "\($0.1) \($0.2)" }
            return words.prefix(1).uppercased() + words.dropFirst().lowercased()
        }
    default: break
    }
    if name.contains("crashpad") { return "Crash reporter" }
    switch name {
    case app: return "Main process"
    case "com.apple.WebKit.WebContent": return "Web content"
    case "com.apple.WebKit.GPU": return "Graphics"
    case "com.apple.WebKit.Networking": return "Network service"
    default: break
    }
    guard name.hasPrefix(app) else { return name }
    if let role = name.firstMatch(of: /\(([^)]+)\)$/) { return String(role.1) }
    return name.dropFirst(app.count).trimmingCharacters(in: .whitespaces)
}

// MARK: - Lineage

private let shells: Set = ["zsh", "bash", "sh", "fish", "dash", "tcsh", "nu", "login", "sudo", "env"]

/// The programs that led to a process, outermost first. Shells are left out because they only pass things on.
func lineage(of process: pid_t, parent: (pid_t) -> pid_t?, label: (pid_t) -> String?) -> [String] {
    var names: [String] = []
    var current = process
    // Process 1 is launchd, which starts everything. The limit guards against a table that changes as it is read.
    for _ in 0..<16 {
        guard let next = parent(current), next > 1, next != current else { break }
        if let name = label(next), !shells.contains(name), name != names.last { names.append(name) }
        current = next
    }
    return names.reversed()
}
