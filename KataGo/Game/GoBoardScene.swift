import SpriteKit
import SwiftUI

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

// MARK: - SpriteKit Scene for Go board

class GoBoardScene: SKScene {
    struct LastPlayedStone {
        var shape: SKShapeNode
        var stone: Stone
        var x: Int
        var y: Int
    }
    let boardSize: Int
    
    let boardLayer = SKNode()       // grid, stones, heatmap, hover highlights
    let overlayLayer = SKNode()     // loupe, HUD, debug overlays
    
    private let boardMargin: CGFloat = 40
    private var stoneNodes: [[SKSpriteNode?]]
    private var hoveringStone: SKSpriteNode?
    
    private var horizontalLines: [SKShapeNode] = []
    private var verticalLines: [SKShapeNode] = []
    private var lastHighlightedV: Int?
    private var lastHighlightedH: Int?
    
    let baseLineColor = SKColor.black
    let highightLineColor = SKColor.blue
    
    var touchDown: ((Int, Int) -> Void)?
    var touchMove: ((Int, Int) -> Void)?
    var touchUp: ((Int, Int) async -> Void)?
    var touchCancel: (() -> Void)?
    var lastPlacedStone: LastPlayedStone?
    
    private var heatmapNode: SKSpriteNode?

    init(boardSize: Int = 19, size: CGSize) {
        self.boardSize = boardSize
        self.stoneNodes = Array(repeating: Array(repeating: nil, count: boardSize), count: boardSize)
        super.init(size: size)
        self.scaleMode = .resizeFill
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        rebuildBoard()
    }
    
    override func didMove(to view: SKView) {
        print(">>>>", #function)
        addChild(boardLayer)
        addChild(overlayLayer)
        overlayLayer.zPosition = 1000 // always above board content
        rebuildBoard()
    }
    
    private func rebuildBoard() {
        boardLayer.removeAllChildren()          // <- prevents stacked grids
        horizontalLines.removeAll(keepingCapacity: true)
        verticalLines.removeAll(keepingCapacity: true)
        stoneNodes = Array(repeating: Array(repeating: nil, count: boardSize), count: boardSize)
        lastHighlightedV = nil; lastHighlightedH = nil
        drawBackground()
        drawBoardGrid()
    }
    
    func syncBoard(positions: [[Stone?]]) {
        for y in 0..<19 {
            for x in 0..<19 {
                let position = positions[x][y]
                if let stone = position {
                    placeStone(atX: x, y: y, stone: stone)
                } else {
                    clearStone(atX: x, y: y)
                }
            }
        }
    }
    
    func repositionStones() {
        for x in 0..<boardSize {
            for y in 0..<boardSize {
                if let stone = stoneNodes[x][y] {
                    let spacing = gridSpacing()
                    stone.size = CGSize(width: spacing * 0.9, height: spacing * 0.9)
                    stone.position = position(forX: x, y: y)
                    boardLayer.addChild(stone)
                }
            }
        }
        
        drawLastPlayedStoneIndicator()
    }

    // MARK: - Drawing Helpers

    private func gridSpacing() -> CGFloat {
        return (min(size.width, size.height) - 2 * boardMargin) / CGFloat(boardSize - 1)
    }

    private func gridOrigin() -> CGPoint {
        let spacing = gridSpacing()
        return CGPoint(
            x: (size.width - CGFloat(boardSize - 1) * spacing) / 2,
            y: (size.height - CGFloat(boardSize - 1) * spacing) / 2
        )
    }

    private func drawBackground() {
        let woodTexture = SKTexture(imageNamed: "wood")
        woodTexture.filteringMode = .linear // smoother on Retina screens

        // Get texture size in points (not pixels)
        let tileSize = CGSize(width: woodTexture.size().width, height: woodTexture.size().height)

        // Avoid edge artifacts by wrapping inside SKSpriteNode
        for x in stride(from: 0.0, to: size.width, by: tileSize.width) {
            for y in stride(from: 0.0, to: size.height, by: tileSize.height) {
                let tile = SKSpriteNode(texture: woodTexture)
                tile.anchorPoint = .zero
                tile.position = CGPoint(x: x, y: y)
                tile.size = tileSize
                tile.zPosition = -1
                boardLayer.addChild(tile)
            }
        }
    }
    
    private func drawBoardGrid() {
        let spacing = gridSpacing()
        let origin = gridOrigin()

        // Fonts
        let fontSize = spacing * 0.35
#if os(iOS)
        let font = UIFont.systemFont(ofSize: fontSize)
#elseif os(macOS)
        let font = NSFont.systemFont(ofSize: fontSize)
#endif
        // Coordinate letters (A, B, ..., T) — skipping 'I'
        func letter(for index: Int) -> String {
            var adjustedIndex = index
            if index >= 8 { adjustedIndex += 1 } // skip I
            return String(UnicodeScalar(UInt8(ascii: "A") + UInt8(adjustedIndex)))
        }
        verticalLines = []
        horizontalLines = []
        lastHighlightedH = nil
        lastHighlightedV = nil

        // Vertical lines
        for i in 0..<boardSize {
            let xPos = origin.x + CGFloat(i) * spacing

            let path = CGMutablePath()
            path.move(to: CGPoint(x: xPos, y: origin.y))
            path.addLine(to: CGPoint(x: xPos, y: origin.y + CGFloat(boardSize - 1) * spacing))
            let line = SKShapeNode(path: path)
            line.strokeColor = baseLineColor
            boardLayer.addChild(line)
            verticalLines.append(line)

            // Letter label (top)
            let label = SKLabelNode(text: letter(for: i))
            label.fontName = font.fontName
            label.fontSize = font.pointSize
            label.fontColor = .black
            label.position = CGPoint(x: xPos, y: origin.y + CGFloat(boardSize - 1) * spacing + spacing * 0.7)
            label.verticalAlignmentMode = .center
            label.horizontalAlignmentMode = .center
            label.zPosition = 100
            boardLayer.addChild(label)
        }

        // Horizontal lines
        for j in 0..<boardSize {
            let yPos = origin.y + CGFloat(j) * spacing

            let path = CGMutablePath()
            path.move(to: CGPoint(x: origin.x, y: yPos))
            path.addLine(to: CGPoint(x: origin.x + CGFloat(boardSize - 1) * spacing, y: yPos))
            let line = SKShapeNode(path: path)
            line.strokeColor = baseLineColor
            boardLayer.addChild(line)
            horizontalLines.append(line)

            // Number label (left)
            let label = SKLabelNode(text: "\(boardSize - j)")
            label.fontName = font.fontName
            label.fontSize = font.pointSize
            label.fontColor = .black
            label.position = CGPoint(x: origin.x - spacing * 0.7, y: yPos)
            label.verticalAlignmentMode = .center
            label.horizontalAlignmentMode = .center
            label.zPosition = 100
            boardLayer.addChild(label)
        }

        // Star points (hoshi) for 19×19 boards
        if boardSize == 19 {
            let hoshi: [Int] = [3, 9, 15]
            for x in hoshi {
                for y in hoshi {
                    let center = CGPoint(
                        x: origin.x + CGFloat(x) * spacing,
                        y: origin.y + CGFloat(y) * spacing
                    )
                    let dot = SKShapeNode(circleOfRadius: spacing * 0.18)
                    dot.fillColor = baseLineColor
                    dot.strokeColor = .clear
                    dot.position = center
                    dot.zPosition = 10
                    boardLayer.addChild(dot)
                }
            }
        }
    }

    // MARK: - Coordinate conversion

    func boardCoordinate(for point: CGPoint) -> (Int, Int)? {
        let spacing = gridSpacing()
        let origin = gridOrigin()

        let dx = point.x - origin.x
        let dy = point.y - origin.y

        let x = Int(round(dx / spacing))
        let y = Int(round(dy / spacing))

        // Ensure the snapped coordinate is inside the board
        guard (0..<boardSize).contains(x), (0..<boardSize).contains(y) else {
            return nil
        }

        return (x, y)
    }

    // MARK: - Stone placement
    
    func position(forX x: Int, y: Int) -> CGPoint {
        let spacing = gridSpacing()
        let origin = gridOrigin()
        return CGPoint(
            x: origin.x + CGFloat(x) * spacing,
            y: origin.y + CGFloat(y) * spacing
        )
    }
    
    func stoneSprite(atX x: Int, y: Int, stone: Stone) -> SKSpriteNode {
        let textureName = stone.textureName
        let texture = SKTexture(imageNamed: textureName)
        let stoneNode = SKSpriteNode(texture: texture)
        stoneNode.size = CGSize(width: gridSpacing() * 0.9, height: gridSpacing() * 0.9)
        stoneNode.position = position(forX: x, y: y)
        return stoneNode
    }
    
    func hoverStoneBegin(atX x: Int, y: Int, stone: Stone) {
        guard hoveringStone == nil else { return }
        
        let sprite = stoneSprite(atX: x, y: y, stone: stone)
        sprite.alpha = 0.5
        sprite.zPosition = 100
        sprite.setScale(1.3)
        
        let fadeIn = SKAction.fadeAlpha(to: 0.5, duration: 0.1)
        let scaleUp = SKAction.scale(to: 1.0, duration: 0.1)
        sprite.run(.group([fadeIn, scaleUp]))
                
        hoveringStone = sprite
        boardLayer.addChild(sprite)
        highlightLines(x: x, y: y)
    }
    
    func removeHoverStone() {
        hoveringStone?.removeFromParent()
        clearHighlight()
        hoveringStone = nil
    }
    
    func hoverStoneMove(atX x: Int, y: Int) {
        guard let hoveringStone else { return }
        let spacing = gridSpacing()
        let origin = gridOrigin()
        let position = CGPoint(
            x: origin.x + CGFloat(x) * spacing,
            y: origin.y + CGFloat(y) * spacing
        )
        let move = SKAction.move(to: position, duration: 0.1)
        move.timingMode = .easeOut
        hoveringStone.run(move)
        highlightLines(x: x, y: y)
    }
    
    private func highlightLines(x: Int, y: Int) {
        clearHighlight()
        
        guard x >= 0, y >= 0, x < verticalLines.count, y < horizontalLines.count else { return }
        set(verticalLines[x], highlighted: true)
        set(horizontalLines[y], highlighted: true)
        
        lastHighlightedV = x; lastHighlightedH = y
    }
    
    func clearHighlight() {
        if let lastHighlightedV {
            set(verticalLines[lastHighlightedV], highlighted: false)
        }
        if let lastHighlightedH {
            set(horizontalLines[lastHighlightedH], highlighted: false)
        }
        lastHighlightedV = nil
        lastHighlightedH = nil
    }
    
    private func set(_ line: SKShapeNode, highlighted: Bool) {
        line.strokeColor = highlighted ? highightLineColor : baseLineColor
        line.blendMode = .alpha
        line.glowWidth = 0 // or try a tiny glow if you like
        line.zPosition = highlighted ? 40 : 1
        if let p = line.path {
            line.path = p.copy()                      // force redraw
        } else {
            line.lineWidth += 0.0001; line.lineWidth -= 0.0001
        }
    }

    func placeStone(atX x: Int, y: Int, stone: Stone) {
        removeHoverStone()
        guard stoneNodes[x][y] == nil else { return } // already occupied
        let stoneSprite = stoneSprite(atX: x, y: y, stone: stone)
        stoneSprite.zPosition = 10
        boardLayer.addChild(stoneSprite)
        stoneNodes[x][y] = stoneSprite
    }
    
    func drawLastPlayedStoneIndicator() {
        guard let lastPlacedStone else { return }
        let shape = lastPlacedStone.shape
        shape.lineWidth = 2
        switch lastPlacedStone.stone.color {
        case .black:
            shape.strokeColor = .white
        default:
            shape.strokeColor = .black
        }
        shape.fillColor = .clear
        shape.zPosition = 12
        shape.position = position(forX: lastPlacedStone.x, y: lastPlacedStone.y)
        boardLayer.addChild(shape)
    }
    
    func lastPlayed(x: Int, y: Int, stone: Stone) {
        lastPlacedStone?.shape.removeFromParent()
        lastPlacedStone = LastPlayedStone(
            shape: SKShapeNode(circleOfRadius: gridSpacing() / 4),
            stone: stone,
            x: x,
            y: y
        )
        drawLastPlayedStoneIndicator()
    }
    
    func clearStone(atX x: Int, y: Int) {
        if let stone = stoneNodes[x][y] {
            stone.removeFromParent()
            stoneNodes[x][y] = nil
        }
    }
    
    func removeHeatmap() {
        heatmapNode?.removeFromParent()
    }
    
    func foo_probeHM(x: Int, y: Int) -> [Float] {
        let N = 19
        var h = [Float](repeating: 0, count: N*N)
            h[y*N + x] = 1.0 // top-left origin, (0,0) should be A1 in your UI
            return h
    }
    
    func apply(heatmap: [Float]) {
//        let heatmap = foo_probeHM(x: 0, y: 0)
        if let node = createHeatmapNode(from: heatmap) {
            node.zPosition = 9
            boardLayer.addChild(node)
            heatmapNode = node
        }
    }
    
    private func createHeatmapNode(from heatmap: [Float]) -> SKSpriteNode? {
        guard let texture = heatmapTexture(from: heatmap) else { return nil }
        let node = SKSpriteNode(texture: texture)
        node.size = CGSize(width: CGFloat(boardSize) * gridSpacing(), height: CGFloat(boardSize) * gridSpacing())
        node.position = CGPoint(x: frame.midX, y: frame.midY)
        node.alpha = 1
        return node
    }
    
    private func heatmapTexture(from heatmap: [Float]) -> SKTexture? {
        let size = boardSize
        guard size > 0 else { return nil }
        let maxValue = heatmap.max() ?? 0
        guard maxValue > 0 else { return nil }

        var pixels = [UInt8](repeating: 0, count: size * size * 4)

        for y in 0..<size {
            let fy = flipped(y)           // <- choose vertical flip for DEST
            for x in 0..<size {
                let srcIndex = y * size + x  // read from heatmap (top-left origin)
                let dstIndex = fy * size + x // write to pixel buffer (flip vertically if desired)

                let value = heatmap[srcIndex] / maxValue
                let v = value.isNaN ? 0 : min(max(value, 0), 1)

                let p = dstIndex * 4
                pixels[p + 0] = 255          // R
                pixels[p + 1] = 0            // G
                pixels[p + 2] = 0            // B
                pixels[p + 3] = UInt8(v * 255) // A
            }
        }

        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let cgImage = CGImage(
            width: size, height: size,
            bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent
        )
        return cgImage.map { SKTexture(cgImage: $0) }
    }
    
    private func flipped(_ c: Int) -> Int {
        return boardSize - 1 - c
    }

    // MARK: - Touch handling
    
#if os(iOS)
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let location = touches.first?.location(in: self),
              let (x, y) = boardCoordinate(for: location) else { return }
        touchDown?(x, y)
        showLoupe(at: location)
    }
    
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let location = touches.first?.location(in: self),
              let (x, y) = boardCoordinate(for: location) else { return }
        touchMove?(x, y)
        LoupeState.lastSceneTouch = location
    }
    
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchCancel?()
        hideLoupe()
    }
    
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let location = touches.first?.location(in: self),
              let (x, y) = boardCoordinate(for: location) else {
            touchCancel?()
            return
        }
        Task {
            await touchUp?(x, y)
        }
        hideLoupe()
    }
#elseif os(macOS)
    override func mouseDown(with event: NSEvent) {
        let location = event.location(in: self)
        if let (x, y) = boardCoordinate(for: location) {
            touchDown?(x, y)
        }
    }
    override func mouseDragged(with event: NSEvent) {
        let location = event.location(in: self)
        if let (x, y) = boardCoordinate(for: location) {
            touchMove?(x, y)
        }
    }
    
    override func mouseUp(with event: NSEvent) {
        let location = event.location(in: self)
        if let (x, y) = boardCoordinate(for: location) {
            Task {
                await touchUp?(x, y)
            }
        } else {
            touchCancel?()
        }
    }
    
    override func mouseExited(with event: NSEvent) {
        touchCancel?()
    }
#endif
}


