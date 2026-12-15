import Foundation

/// Original 5x7 pixel font used to build neon sign letters from code.
/// Each glyph is seven rows of five characters: '#' is a lit cell.
enum ProceduralText {
    static let glyphWidth = 5
    static let glyphHeight = 7
    static let letterSpacing = 1

    struct Cell: Equatable {
        let column: Int
        let row: Int
    }

    private static let glyphs: [Character: [String]] = [
        "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        "C": [".####", "#....", "#....", "#....", "#....", "#....", ".####"],
        "D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
        "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
        "I": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
        "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
        "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
        "N": ["#...#", "##..#", "#.#.#", "#.#.#", "#..##", "#...#", "#...#"],
        "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
        "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
        "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
        "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
        "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."]
    ]

    static func glyph(for character: Character) -> [String]? {
        glyphs[Character(character.uppercased())]
    }

    static func supportedCharacters() -> [Character] {
        glyphs.keys.sorted { String($0) < String($1) }
    }

    /// Total columns in a text line, including single-column gaps.
    static func columnCount(for text: String) -> Int {
        let characters = Array(text.uppercased())
        guard !characters.isEmpty else { return 0 }
        return characters.count * (glyphWidth + letterSpacing) - letterSpacing
    }

    /// Lit cells across a text line. Unknown characters leave a blank gap.
    static func litCells(for text: String) -> [Cell] {
        var cells: [Cell] = []
        var cursor = 0
        for character in text.uppercased() {
            if let rows = glyphs[character] {
                for row in 0..<min(rows.count, glyphHeight) {
                    let characters = Array(rows[row])
                    for column in 0..<min(characters.count, glyphWidth) where characters[column] == "#" {
                        cells.append(Cell(column: cursor + column, row: row))
                    }
                }
            }
            cursor += glyphWidth + letterSpacing
        }
        return cells
    }
}
