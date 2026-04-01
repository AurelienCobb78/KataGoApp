//
//  GoBoardViewModel.swift
//  KataGo
//
//  Created by Aurelien Cobb on 18/06/2025.
//

import Foundation

final class GoBoardViewModel: ObservableObject {
    struct Move {
        var x: Int
        var y: Int
        var stone: Stone
    }
    let katagoEngine = KataGoEngine()
    @Published private(set) var isHeatmapVisible: Bool = false
    @Published private(set) var heatmap: [Float] = []
    @Published private(set) var passProb: String = ""
    @Published private(set) var winRate: String = ""
    @Published private(set) var scoreLead: String = ""
    
    private(set) var stone: Stone = .black
    private(set) var lastPlayedMove: Move?
    private(set) var boardPosition: [[Stone?]] = []
    
    @Published
    private(set) var isLoading = false
    var boardSize = 19 {
        didSet {
            boardPosition = Array(repeating: Array(repeating: nil, count: boardSize), count: boardSize)
        }
    }
    
    init(boardSize: Int = 19) {
        boardPosition = Array(repeating: Array(repeating: nil, count: boardSize), count: boardSize)
    }
    
    @MainActor
    func setHeatmap(visible: Bool) {
        isHeatmapVisible = visible
        if visible,
           let analytics = katagoEngine.analyzePosition() {
            winRate = String(analytics.winrate)
            heatmap = analytics.policy
            scoreLead = String(analytics.scoreLead)
            passProb = String(analytics.passProbability ?? 0)
        } else {
            heatmap = []
            winRate = ""
            scoreLead = ""
            passProb = ""
        }
    }
    
    @MainActor
    func generate(x: Int, y: Int) async {
        isLoading = true
        defer { isLoading = false }
        
        guard let moveStr = await katagoEngine.generateMove() else {
            print("⚠️ Engine returned nil move")
            return
        }
        
        let lower = moveStr.lowercased()
        switch lower {
        case "null":
            print("⚠️ Engine returned null — possibly illegal state")
            return
        case "pass":
            print("ℹ️ Engine passes")
            stone = stone.next()
            return
        case "resign":
            print("ℹ️ Engine resigns")
            return
        default:
            // Assume coordinate like "Q16"
            let bp = BoardPosition.position(coordinate: moveStr, boardSize: boardSize)
            if await placeStone(x: bp.x, y: bp.y) {
                stone = stone.next()
            }
        }
    }
    
    func placeStone(x: Int, y: Int) async -> Bool {
        let moveCoordinate = BoardPosition(x: x, y: y, boardSize: boardSize).coordinate
        let isValid = katagoEngine.play(color: stone.colorInitials, move: moveCoordinate)
        await setHeatmap(visible: isHeatmapVisible)
        if isValid {
            syncBoardFromEngine(x: x, y: y, stone: stone)
        }
        return isValid
    }
    
    func nextPlayer() {
        stone = stone.next()
    }
    
    func syncBoardFromEngine(x: Int, y: Int, stone: Stone) {
        let flat = katagoEngine.getBoardFlatArray()
        for y in 0..<19 {
            for x in 0..<19 {
                let stone = flat[y * 19 + x]
                switch stone {
                case 1: boardPosition[x][y] = .black
                case 2: boardPosition[x][y] = .white
                default: boardPosition[x][y] = nil
                }
            }
        }
        lastPlayedMove = Move(x: x, y: y, stone: stone)
    }
}

struct BoardPosition: Hashable {
    let x: Int
    let y: Int
    let boardSize: Int

    // e.g., A17 or Q4
    var coordinate: String {
        let aCode = UnicodeScalar("A").value
        let offset = x >= 8 ? x + 1 : x // Skip 'I' in Go notation
        let letter = UnicodeScalar(aCode + UInt32(offset)).map { Character($0) } ?? "?"
        let goY = boardSize - y
        return "\(letter)\(goY)"
    }

    static func position(coordinate: String?, boardSize: Int) -> Self {
        guard let coordinate,
              coordinate.count >= 2,
              let letter = coordinate.first,
              let number = Int(coordinate.dropFirst()) else {
            fatalError("Invalid coordinate format: \(coordinate ?? "")")
        }

        let aCode = UnicodeScalar("A").value
        let letterValue = UnicodeScalar(String(letter))?.value ?? aCode
        var x = Int(letterValue - aCode)
        if letter >= "J" { x -= 1 }

        let y = boardSize - number
        return .init(x: x, y: y, boardSize: boardSize)
    }
}

struct Stone: Hashable {
    enum Color: Int {
        case black
        case white1
        case white2
        case white3
        
        func nextWhite() -> Color {
            switch self {
            case .white1: return .white2
            case .white2: return .white3
            case .white3, .black: return .white1
            }
        }
    }
    
    static var black: Stone { .init() }
    static var white: Stone { .init(color: Color(rawValue: Int.random(in: 1...3)) ?? .white1)}
    
    private(set) var color: Color = .black
    
    var textureName: String {
        switch color {
        case .black: return "black"
        case .white1: return "white_1"
        case .white2: return "white_2"
        case .white3: return "white_3"
        }
    }
    
    func next() -> Self {
        switch color {
        case .white1, .white2, .white3: return .black
        case .black: return .white
        }
    }
    
    var colorInitials: String {
        switch self {
        case .black: return "B"
        default: return "W"
        }
    }
}
