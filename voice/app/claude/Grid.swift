/// The least of a terminal screen that is needed to read what Claude Code shows.
struct Grid {
    let rows: Int, columns: Int
    private(set) var cells: [[Character]]
    private var row = 0, column = 0
    private var rest: [Unicode.Scalar] = []  // the start of a code whose end has not come yet

    init(rows: Int, columns: Int) {
        (self.rows, self.columns) = (rows, columns)
        cells = Array(repeating: Array(repeating: " ", count: columns), count: rows)
    }

    var lines: [String] { cells.map { String($0) } }

    mutating func feed(_ text: String) {
        let input = rest + Array(text.unicodeScalars)
        rest = []
        var index = 0
        while index < input.count {
            if input[index] == "\u{1B}" {
                guard let end = code(input, from: index) else {
                    if input.count - index < 4_096 { rest = Array(input[index...]) }
                    return
                }
                index = end
            } else {
                put(input[index])
                index += 1
            }
        }
    }

    /// Reads one escape code. Returns where it ends, or nil if it is not complete.
    private mutating func code(_ input: [Unicode.Scalar], from start: Int) -> Int? {
        guard start + 1 < input.count else { return nil }
        switch input[start + 1] {
        case "[":
            guard let end = input[(start + 2)...].firstIndex(where: { (0x40...0x7E).contains($0.value) }) else { return nil }
            let body = String(String.UnicodeScalarView(input[(start + 2)..<end]))
            if !body.contains(where: { "?<=> !$'".contains($0) }) {
                move(input[end], body.split(separator: ";", omittingEmptySubsequences: false).map { Int($0) ?? 0 })
            }
            return end + 1
        case "]", "P", "_", "^":
            for index in (start + 2)..<max(start + 2, input.count) {
                if input[index] == "\u{07}" { return index + 1 }
                if input[index] == "\\", input[index - 1] == "\u{1B}" { return index + 1 }
            }
            return nil
        case "(", ")", "#": return start + 2 < input.count ? start + 3 : nil
        default: return start + 2
        }
    }

    private mutating func put(_ scalar: Unicode.Scalar) {
        switch scalar {
        case "\r": column = 0
        case "\n": newLine()
        case "\u{08}": column = max(0, column - 1)
        case "\t": column = min(columns - 1, (column / 8 + 1) * 8)
        case _ where scalar.value < 32 || scalar.properties.generalCategory == .nonspacingMark || scalar.value == 0xFE0F: break
        default:
            if column >= columns { column = 0; newLine() }
            cells[row][column] = Character(scalar)
            column += 1
        }
    }

    private mutating func newLine() {
        guard row == rows - 1 else { return row += 1 }
        cells.removeFirst()
        cells.append(Array(repeating: " ", count: columns))
    }

    private mutating func move(_ command: Unicode.Scalar, _ numbers: [Int]) {
        let first = numbers.first ?? 0, step = max(1, first)
        switch command {
        case "A": row = max(0, row - step)
        case "B": row = min(rows - 1, row + step)
        case "C": column = min(columns - 1, column + step)
        case "D": column = max(0, column - step)
        case "E": (row, column) = (min(rows - 1, row + step), 0)
        case "F": (row, column) = (max(0, row - step), 0)
        case "G": column = min(columns, step) - 1
        case "d": row = min(rows, step) - 1
        case "H", "f":
            (row, column) = (min(rows, step) - 1, min(columns, max(1, numbers.count > 1 ? numbers[1] : 1)) - 1)
        case "K": clear(row, first == 0 ? min(column, columns)..<columns : 0..<(first == 1 ? min(column + 1, columns) : columns))
        case "J":
            if first == 0 { clear(row, min(column, columns)..<columns) }
            for line in first == 0 ? row + 1..<rows : first == 1 ? 0..<row : 0..<rows { clear(line, 0..<columns) }
        default: break
        }
    }

    private mutating func clear(_ line: Int, _ range: Range<Int>) {
        for position in range { cells[line][position] = " " }
    }
}
