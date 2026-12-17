import Foundation
import Narrative

let output = NarrativeTool.run(
    Array(CommandLine.arguments.dropFirst()),
    input: { String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self) },
    readFile: { FileManager.default.contents(atPath: $0) }
)
if let output {
    print(output)
} else {
    FileHandle.standardError.write(Data((NarrativeTool.usage + "\n").utf8))
    exit(2)
}
