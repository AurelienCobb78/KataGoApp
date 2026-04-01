//
//  KatagoEngine.swift
//  KataGo
//
//  Created by Aurelien Cobb on 06/06/2025.
//

import Foundation

struct AnalysisResult {
    let boardSize: Int
    let winrate: Float          // 0..1, side-to-move
    let scoreLead: Float        // points, + means side-to-move ahead
    let policy: [Float]         // N*N (plus +1 at end if includePolicyPass==1)
    let ownership: [Float]?     // N*N, or nil if not requested/available
    let passProbability: Float? // present iff includePolicyPass==1
}

//@MainActor
class KataGoEngine: ObservableObject {
    private var enginePtr: UnsafeMutableRawPointer?
    
    init() {
        guard
            let configPath = Bundle.main.path(forResource: "katago-config", ofType: "cfg"),
            let modelPath = Bundle.main.path(forResource: "model", ofType: "bin"),
            let cfgText = try? String(contentsOfFile: configPath, encoding: .utf8),
            let ptr = katago_initialize(cfgText, modelPath)
        else {
            return
        }
        self.enginePtr = ptr
    }
    
    deinit {
        katago_cleanup(enginePtr)
    }
    
    func play(color: String, move: String) -> Bool {
        guard let enginePtr else { return false }
        return katago_play(enginePtr, color, move)
    }
    
    /// Asynchronously generates a move using a background thread.
    func generateMove(jsonInput: String = "{}") async -> String? {
        let engine = enginePtr
        return await withCheckedContinuation { continuation in
            Task.detached {
                guard let resultCStr = katago_genmove(engine, jsonInput) else {
                    continuation.resume(returning: nil)
                    return
                }
                let result = String(cString: resultCStr)
                katago_free_result(resultCStr)
                continuation.resume(returning: result)
            }
        }
    }
    
    func getBoardFlatArray() -> [UInt8] {
        guard let enginePtr else { return [] }
        guard let ptr = katago_boardPosition(enginePtr) else { return [] }
        let buffer = UnsafeBufferPointer(start: ptr, count: 19 * 19)
        return Array(buffer)
    }
    
    func analyzePosition(
        includeOwnership: Bool = true,
        includePolicyPass: Bool = true,
        policyTemp: Float = 1.0
    ) -> AnalysisResult? {
        guard let enginePtr else { return nil }
        
        var opts = KataGoAnalyzeOptions(
            maxVisits: 0,
            maxPlayouts: 0,
            maxTimeSeconds: 0,
            includeOwnership: includeOwnership ? 1 : 0,
            includePolicyPass: includePolicyPass ? 1 : 0,
            policyTemp: policyTemp
        )
        
        var out = KataGoAnalysisOut(
            boardSize: 0,
            winrate: 0,
            scoreLead: 0,
            policy: nil,
            ownership: nil
        )
        
        let ok = withUnsafePointer(to: &opts) { optsPtr in
            withUnsafeMutablePointer(to: &out) { outPtr in
                katago_analyze_position(enginePtr, optsPtr, outPtr)
            }
        }
        guard ok else { return nil }
        
        let N = Int(out.boardSize)
        let policyCount = N*N + (includePolicyPass ? 1 : 0)
        
        // Copy C buffers into Swift arrays
        var forward = Array(UnsafeBufferPointer(start: out.policy, count: policyCount))
        guard forward.count > 0 else { return nil }
        
        var ownership: [Float]? = nil
        if includeOwnership, let ownPtr = out.ownership {
            ownership = Array(UnsafeBufferPointer(start: ownPtr, count: N*N))
        }
        
        // Extract pass prob if requested (it's the element right after N*N)
        let passProb: Float? = includePolicyPass ? forward.removeLast() : nil
        
        // Free C-allocated memory
        katago_free_analysis_out(&out)
        
        return AnalysisResult(
            boardSize: N,
            winrate: out.winrate,
            scoreLead: out.scoreLead,
            policy: forward,
            ownership: ownership,
            passProbability: passProb
        )
    }
}
