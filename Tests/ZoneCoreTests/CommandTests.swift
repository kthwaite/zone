import Testing
@testable import ZoneCore

struct CommandTitleTests {
    func title(_ arguments: String...) -> String {
        Command(executable: "/opt/homebrew/bin/" + arguments[0], arguments: arguments).title
    }

    @Test func aRuntimeIsNamedAfterTheScriptItRuns() {
        #expect(title("node", "/u/.npm/_npx/a17/node_modules/.bin/playwright-mcp") == "playwright-mcp")
        #expect(title("node", "/u/lib/node_modules/typescript/lib/tsserver.js", "--stdio") == "tsserver")
        #expect(title("python3.12", "/u/tools/bin/zotero-mcp", "serve") == "zotero-mcp")
        #expect(title("bash", "/u/bin/backup.sh") == "backup")
    }

    @Test func aScriptWithAGenericNameIsNamedAfterItsPackageOrFolder() {
        #expect(title("node", "/u/node_modules/@scope/server/dist/index.js") == "@scope/server")
        #expect(title("node", "/u/node_modules/pyright/langserver.index.js") == "langserver.index")
        #expect(title("node", "/u/code/shop/server.js") == "shop/server.js")
        #expect(title("node", "index.js") == "index.js")
    }

    @Test func runtimeOptionsAreSkipped() {
        #expect(title("node", "--max-old-space-size=4096", "-r", "ts-node/register", "/u/app/worker.ts") == "worker")
        #expect(title("java", "-Xmx2g", "-cp", "/a:/b", "-jar", "/u/jdtls.jar") == "jdtls")
        #expect(title("python3", "-m", "http.server", "8000") == "http.server")
        #expect(title("python3", "-c", "print(1)") == "inline code")
    }

    @Test func aLauncherIsNamedAfterWhatItLaunches() {
        #expect(title("uv", "tool", "uvx", "mcp-for-blender") == "mcp-for-blender")
        #expect(title("bun", "run", "dev") == "dev")
    }

    @Test func aProcessThatRenamedItselfKeepsThatName() {
        let command = Command(executable: "/opt/homebrew/bin/node", arguments: ["npm exec @playwright/mcp@latest", "", ""])
        #expect(command.title == "npm exec @playwright/mcp@latest")
        #expect(command.shortTitle == "npm")
        #expect(command.text == "npm exec @playwright/mcp@latest")
    }

    @Test func aParentRunningInlineCodeIsListedByItsOwnName() {
        let shell = Command(executable: "/bin/zsh", arguments: ["/bin/zsh", "-c", "npm start"])
        #expect(shell.shortTitle == "zsh")
        #expect(shell.title == "inline code")
    }

    @Test func otherProgramsKeepTheirOwnName() {
        #expect(title("rust-analyzer", "--log-file", "/tmp/x") == "rust-analyzer")
        #expect(title("node") == "node")
        #expect(Command(executable: "/usr/libexec/trustd", arguments: nil).title == "trustd")
    }
}

struct CommandTextTests {
    func text(_ arguments: String...) -> String? {
        Command(executable: "/bin/tool", arguments: arguments, home: "/Users/me").text
    }

    @Test func theHomeFolderIsShortened() {
        #expect(text("tool", "/Users/me/code/a.js", "--root=/Users/me/code") == "tool ~/code/a.js --root=~/code")
        #expect(text("tool", "/Users/meg/a.js") == "tool /Users/meg/a.js")
    }

    @Test func theProgramIsShownByNameNotByPath() {
        #expect(text("/very/long/path/to/tool", "--stdio") == "tool --stdio")
    }

    @Test func argumentsWithSpacesAreQuoted() {
        #expect(text("tool", "a b") == "tool \"a b\"")
    }

    @Test func aProgramWithoutArgumentsHasNoText() {
        #expect(text("tool") == nil)
        #expect(Command(executable: "/bin/tool", arguments: nil).text == nil)
    }

    @Test(arguments: [
        (["--api-key", "abc123"], "--api-key ••••"),
        (["--api-key=abc123"], "--api-key=••••"),
        (["--token", "abc", "--port", "80"], "--token •••• --port 80"),
        (["GITHUB_TOKEN=abc"], "GITHUB_TOKEN=••••"),
        (["--header", "Authorization: Bearer abc.def"], "--header \"Authorization: ••••\""),
        (["https://me:hunter2@host/x"], "https://••••@host/x"),
        (["sk-abcdefghijklmnop1234"], "••••"),
        (["ghp_abcdefghijklmnop1234"], "••••"),
        (["--password"], "--password"),
        (["--token", "--verbose"], "--token --verbose"),
    ])
    func secretsAreHidden(arguments: [String], expected: String) {
        #expect(Command(executable: "/bin/tool", arguments: ["tool"] + arguments).text == "tool " + expected)
    }

    @Test func secretsAreHiddenWhenAProcessRenamesItself() {
        let command = Command(executable: "/bin/node", arguments: ["npm exec @scope/server --api-key abc123", ""])
        #expect(command.text == "npm exec @scope/server --api-key ••••")
        #expect(command.title == "npm exec @scope/server --api-key ••••")
    }

    @Test func secretsInWebAddressesAreHidden() {
        #expect(text("tool", "https://host/x?user=me&token=abc") == "tool https://host/x?user=me&token=••••")
    }

    @Test func ordinaryArgumentsAreNotMistakenForSecrets() {
        #expect(text("tool", "--keymap", "vim", "--author", "me", "skeleton-screen-component-x")
            == "tool --keymap vim --author me skeleton-screen-component-x")
    }
}

struct HelperNameTests {
    func name(_ executable: String, _ arguments: String...) -> String {
        helperName(executable: "/x/" + executable, app: "Helium", arguments: [executable] + arguments)
    }

    @Test func browserProcessesAreNamedByTheirJob() {
        #expect(name("Helium Helper (Renderer)", "--type=renderer") == "Web content")
        #expect(name("Helium Helper (Renderer)", "--type=renderer", "--extension-process") == "Extension")
        #expect(name("Helium Helper", "--type=gpu-process") == "Graphics")
        #expect(name("Helium Helper", "--type=utility", "--utility-sub-type=network.mojom.NetworkService")
            == "Network service")
        #expect(name("Helium Helper", "--type=utility", "--utility-sub-type=video_capture.mojom.VideoCaptureService")
            == "Video capture service")
        #expect(name("chrome_crashpad_handler") == "Crash reporter")
    }

    @Test func safariProcessesAreNamedByTheirJob() {
        #expect(name("com.apple.WebKit.WebContent") == "Web content")
        #expect(name("com.apple.WebKit.GPU") == "Graphics")
        #expect(name("com.apple.WebKit.Networking") == "Network service")
    }

    @Test func otherHelpersDropTheAppNameTheyRepeat() {
        #expect(name("Helium") == "Main process")
        #expect(name("Helium Helper (Plugin)") == "Plugin")
        #expect(name("Helium Updater") == "Updater")
        #expect(name("disclaimer") == "disclaimer")
    }
}

struct LineageTests {
    /// Child to parent, as a real tree looks: an app, its agent, npm, then the server.
    let parents: [Int32: Int32] = [50: 40, 40: 30, 30: 20, 20: 10, 10: 1]

    func lineage(_ labels: [Int32: String], from process: Int32 = 50) -> [String] {
        ZoneCore.lineage(of: process, parent: { parents[$0] }, label: { labels[$0] })
    }

    @Test func listsAncestorsOutermostFirst() {
        #expect(lineage([10: "Ghostty", 20: "nvim", 30: "npm", 40: "x"]) == ["Ghostty", "nvim", "npm", "x"])
    }

    @Test func leavesOutShellsAndOtherUnlabelledSteps() {
        #expect(lineage([10: "Ghostty", 20: "zsh", 30: "nvim"]) == ["Ghostty", "nvim"])
    }

    @Test func aProgramThatAppearsTwiceInARowIsListedOnce() {
        #expect(lineage([10: "Claude", 20: "Claude", 30: "claude", 40: "zsh"]) == ["Claude", "claude"])
    }

    @Test func aProcessStartedByLaunchdHasNoLineage() {
        #expect(lineage([:], from: 10) == [])
    }

    @Test func aLoopInTheProcessTableEnds() {
        #expect(ZoneCore.lineage(of: 1000, parent: { $0 }, label: { _ in "a" }).count <= 1)
    }
}

struct CommandLineTests {
    @Test func readsTheArgumentsAndStopsBeforeTheEnvironment() {
        let bytes: [UInt8] = [3, 0, 0, 0] + Array("/bin/node\0\0\0\0node\0\0--stdio\0SECRET=1\0".utf8)
        #expect(parseCommandLine(bytes) == ["node", "", "--stdio"])
    }

    @Test func aTruncatedReplyDoesNotCrash() {
        #expect(parseCommandLine([1, 0]) == nil)
        #expect(parseCommandLine([9, 0, 0, 0] + Array("/x\0a".utf8)) == ["a"])
    }
}
