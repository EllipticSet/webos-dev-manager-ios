/// Edits the line being typed in a basic terminal. Without a PTY nothing on the TV handles Delete,
/// so the line is kept here and only sent, already corrected, when Return is pressed.
struct BasicLineEditor {
  private var line = ""

  /// Returns what to show in the terminal and what to send to the shell.
  mutating func handle(_ input: some Sequence<UInt8>) -> (echo: String, output: String) {
    let text = String(decoding: Array(input), as: UTF8.self)
    var echo = ""
    var output = ""
    // Arrows and function keys, which a plain shell would take as part of the command.
    if text.hasPrefix("\u{1B}") { return (echo, output) }
    for scalar in text.unicodeScalars {
      switch scalar {
      case "\r", "\n":
        echo += "\r\n"
        output += line + "\n"
        line = ""
      case "\u{7F}", "\u{08}":
        if !line.isEmpty {
          line.removeLast()
          echo += Self.erase
        }
      case "\u{15}":  // Control-U clears the line.
        echo += String(repeating: Self.erase, count: line.count)
        line = ""
      case "\u{03}":  // Control-C abandons it.
        echo += "^C\r\n"
        line = ""
      case "\t":
        line.unicodeScalars.append(scalar)
        echo += " "  // One column, so that Delete can erase it.
      case "\u{00}"..<"\u{20}":
        break
      default:
        line.unicodeScalars.append(scalar)
        echo.unicodeScalars.append(scalar)
      }
    }
    return (echo, output)
  }

  private static let erase = "\u{08} \u{08}"
}
