import Darwin
import Testing
@testable import ZoneCore

struct ProgramTests {
    @Test func helpersBelongToTheOutermostApp() {
        let program = Program(
            executable: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper (GPU).app/Contents/MacOS/Google Chrome Helper (GPU)",
            responsible: nil
        )
        #expect(program.name == "Google Chrome")
        #expect(program.path == "/Applications/Google Chrome.app")
    }

    @Test func systemServicesBelongToTheAppThatStartedThem() {
        let program = Program(
            executable: "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent",
            responsible: "/Applications/Safari.app/Contents/MacOS/Safari"
        )
        #expect(program.name == "Safari")
    }

    @Test func aServiceWithNoOwningAppKeepsItsOwnName() {
        let path = "/System/Library/Frameworks/GSS.framework/XPCServices/Thing.xpc/Contents/MacOS/Thing"
        #expect(Program(executable: path, responsible: path).name == "Thing")
        #expect(Program(executable: path, responsible: nil).name == "Thing")
    }

    @Test func commandLineProgramsAreNotFoldedIntoTheTerminal() {
        let program = Program(
            executable: "/opt/homebrew/bin/node",
            responsible: "/Applications/Ghostty.app/Contents/MacOS/ghostty"
        )
        #expect(program.name == "node")
    }

    func command(_ name: String) -> Program { Program(executable: "/bin/\(name)", responsible: nil) }

    @Test func rankingAddsUpProcessesAndSortsLargestFirst() {
        let otherNode = Program(executable: "/elsewhere/node", responsible: nil)
        let ranked = ProgramUsage.rank([(1, command("node"), 1), (2, command("vim"), 3), (3, otherNode, 4)], limit: 5)
        #expect(ranked.map(\.program.name) == ["node", "vim"])
        #expect(ranked.map(\.value) == [5, 3])
        #expect(ranked[0].processes.map(\.id) == [3, 1])
        #expect(ranked[0].processes.map(\.value) == [4, 1])
    }

    @Test func rankingDropsIdleProgramsAndRespectsTheLimit() {
        let programs = (0..<5).map { (pid_t($0), command("p\($0)"), Double($0)) }
        #expect(ProgramUsage.rank(programs, limit: 2).map(\.program.name) == ["p4", "p3"])
        #expect(ProgramUsage.rank(programs, limit: 9).count == 4)
    }

    @Test func tiesSortByNameSoRowsDoNotJump() {
        let programs = ["c", "a", "b"].enumerated().map { (pid_t($0), command($1), 1.0) }
        #expect(ProgramUsage.rank(programs, limit: 3).map(\.program.name) == ["a", "b", "c"])
    }

    @Test func anOpenProgramStaysWhereItIsWhileOthersMove() {
        let programs = [("a", 9.0), ("b", 8), ("c", 7), ("open", 0)].enumerated()
            .map { (pid_t($0), command($1.0), $1.1) }
        let pin = ProgramUsage.Pin(program: "open", index: 1)
        #expect(ProgramUsage.rank(programs, limit: 3, pin: pin).map(\.program.name) == ["a", "open", "b"])
        let late = ProgramUsage.Pin(program: "open", index: 7)
        #expect(ProgramUsage.rank(programs, limit: 9, pin: late).map(\.program.name) == ["a", "b", "c", "open"])
        let gone = ProgramUsage.Pin(program: "quit", index: 0)
        #expect(ProgramUsage.rank(programs, limit: 2, pin: gone).map(\.program.name) == ["a", "b"])
    }

    func usage(_ name: String, _ details: [ProcessDetail]) -> ProgramUsage {
        ProgramUsage(program: command(name), processes: details.enumerated().map {
            ProcessUsage(id: pid_t($0), value: 1, detail: $1)
        })
    }

    @Test func aRowSaysWhatARuntimeIsRunningAndWhatStartedIt() {
        let server = ProcessDetail(title: "tsserver", origin: ["Ghostty", "nvim"], directory: "/u/shop", command: "node tsserver")
        #expect(usage("node", [server]).summary == "tsserver from nvim")
    }

    @Test func aRowListsTheDifferentThingsARuntimeIsRunning() {
        let details = ["rea", "playwright-mcp", "rea"].map {
            ProcessDetail(title: $0, origin: ["claude"], directory: nil, command: "node")
        }
        #expect(usage("node", details).summary == "rea, playwright-mcp")
    }

    @Test func aProgramWithNothingToAddToItsNameShowsItsFolders() {
        let details = ["/u/zone", "/u/babel"].map {
            ProcessDetail(title: "claude", origin: ["zellij"], directory: $0, command: nil)
        }
        #expect(usage("claude", details).summary == "in zone, babel")
        #expect(usage("claude", [details[0]]).summary == "in zone, from zellij")
    }

    @Test func anAppShowsHowManyProcessesItHas() {
        let helper = ProcessDetail(title: "Web content")
        #expect(usage("Safari", [helper, helper]).summary == "2 processes")
        #expect(usage("Safari", [helper]).summary == nil)
    }

    @Test func growthIsTheIncreaseOfEachCounter() {
        #expect(growth(from: [1: 10, 2: 5], to: [1: 25, 2: 5]) == [1: 15, 2: 0])
    }

    @Test func aCounterThatAppearsCountsInFull() {
        #expect(growth(from: [:], to: [7: 40]) == [7: 40])
    }

    @Test func aReusedProcessIDCountsFromZero() {
        #expect(growth(from: [1: 900], to: [1: 3]) == [1: 3])
    }

    @Test func readsProcessTimesFromPS() {
        let output = "    1  12:03.50\n  631 850:34.14\n garbage\n"
        #expect(parseProcessTimes(output) == [1: 723_500_000_000, 631: 51_034_140_000_000])
    }

    @Test func readsMemoryFromTop() {
        let output = """
        Processes: 900 total, 3 running
        PhysMem: 60G used (4G wired), 3G unused.

        PID    MEM
        631    1735M
        0      33M+
        42     1168K-
        7      2G
        8      512B
        """
        #expect(parseProcessMemory(output) == [
            631: 1735 << 20, 0: 33 << 20, 42: 1168 << 10, 7: 2 << 30, 8: 512,
        ])
    }

    @Test func readsTheProcessIDOfAGPUClient() {
        #expect(parseGPUClient("pid 631, WindowServer") == 631)
        #expect(parseGPUClient("nonsense") == nil)
    }
}
