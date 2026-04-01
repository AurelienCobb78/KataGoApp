//
//  GoBoardView.swift
//  KataGo
//
//  Created by Aurelien Cobb on 12/07/2025.
//

import SpriteKit
import SwiftUI

struct GoBoardView: View {
    @State private var scene = GoBoardScene(size: CGSize(width: 500, height: 500))
    @ObservedObject var viewModel: GoBoardViewModel
    
    var body: some View {
        GeometryReader { geo in
            let boardWidth = min(geo.size.height, geo.size.width)
            SpriteView(scene: scene)
                .aspectRatio(1, contentMode: .fit) // keep the board square
                .frame(width: boardWidth, height: boardWidth)
                .onAppear {
                    bind()
                }
                .padding(0)
                .onChange(of: viewModel.heatmap) { oldValue, newValue in
                    if viewModel.isHeatmapVisible && oldValue != newValue {
                        scene.removeHeatmap()
                        scene.apply(heatmap: viewModel.heatmap)
                    } else {
                        scene.removeHeatmap()
                    }
                }
        }
    }
    
    private func bind() {
        scene.touchDown = { x, y in
            guard !viewModel.isLoading else { return }
            scene.hoverStoneBegin(atX: x, y: y, stone: viewModel.stone)
        }
        scene.touchMove = { x, y in
            guard !viewModel.isLoading else { return }
            scene.hoverStoneMove(atX: x, y: y)
        }
        scene.touchCancel = {
            guard !viewModel.isLoading else { return }
            scene.removeHoverStone()
        }
        scene.touchUp = { x, y async in
            guard
                !viewModel.isLoading,
                await viewModel.placeStone(x: x, y: y)
            else { return }
            scene.placeStone(atX: x, y: y, stone: viewModel.stone)
            scene.lastPlayed(x: x, y: y, stone: viewModel.stone)
            viewModel.nextPlayer()
            await viewModel.generate(x: x, y: y)
            scene.syncBoard(positions: viewModel.boardPosition)
            if let lastMove = viewModel.lastPlayedMove {
                scene.lastPlayed(x: lastMove.x, y: lastMove.y, stone: lastMove.stone)
            }
        }
    }
}
