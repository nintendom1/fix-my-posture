import Foundation
import StoryCheck

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count <= 1 else {
    FileHandle.standardError.write(Data("usage: story-check [repository root]\n".utf8))
    exit(2)
}
let root = URL(fileURLWithPath: arguments.first ?? FileManager.default.currentDirectoryPath)
guard let input = StoryInput.repository(at: root) else {
    FileHandle.standardError.write(Data("story-check: no story.json under \(root.path)\n".utf8))
    exit(1)
}

let result = StoryChecker.check(input)
result.problems.forEach { print($0) }
func count(_ severity: StoryProblem.Severity) -> String {
    let number = result.problems.filter { $0.severity == severity }.count
    return "\(number) \(severity.rawValue)\(number == 1 ? "" : "s")"
}
print("\(input.scenes.count) scenes: \(count(.error)), \(count(.warning)).")
if let table = StorySimulator.table(result) {
    print("\n\(table)")
} else {
    print("No simulation: the app could not load this story.")
}
exit(result.hasErrors ? 1 : 0)
