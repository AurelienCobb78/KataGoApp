//
//  ContentView.swift
//  KataGo
//
//  Created by Aurelien Cobb on 01/06/2025.
//

import SwiftUI

// MARK: - Example ContentView

struct ContentView: View {
    @StateObject private var viewModel = GoBoardViewModel()
    
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Toggle(
                    "Heatmap",
                    isOn: Binding(
                        get: { viewModel.isHeatmapVisible },
                        set: { viewModel.setHeatmap(visible: $0) }
                    )
                )
                if viewModel.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .progressViewStyle(CircularProgressViewStyle())
                }
                Spacer()
            }
            GoBoardView(viewModel: viewModel)
                .padding()
            if !viewModel.passProb.isEmpty {
                Text("Score Lead \(viewModel.scoreLead)")
            }
            if !viewModel.passProb.isEmpty {
                Text("Win Rate \(viewModel.winRate)")
            }
            if !viewModel.passProb.isEmpty {
                Text("Pass Prob \(viewModel.passProb)")
            }
        }
        .padding()
    }
}

#Preview {
    ContentView()
        .frame(width: 400, height: 450)
}
