//
//  GoBoardScene+Loupe.swift
//  KataGo
//
//  Created by Aurelien Cobb on 28/09/2025.
//

import SpriteKit
import SwiftUI

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

// MARK: - Loupe (magnifier) overlay
extension GoBoardScene {
    // Tune these
    var loupeRadius: CGFloat { 64 }         // visible circle radius (pts)
    var loupeZoom: CGFloat { 2.5 }          // magnification
    var loupeOffset: CGPoint { CGPoint(x: 90, y: 90) }  // offset from finger

    // If you already have all board visuals under a container, set it here
    // Otherwise, we'll snapshot from the whole scene (self)
    var sourceNodeForLoupe: SKNode { boardLayer }  // replace `boardLayer` if you have one

    // Nodes
    private var loupe: SKCropNode? {
        get { overlayLayer.childNode(withName: "loupe") as? SKCropNode }
        set {
            if let node = newValue { node.name = "loupe"; overlayLayer.addChild(node) }
            else { overlayLayer.childNode(withName: "loupe")?.removeFromParent() }
        }
    }
    private var loupeContent: SKSpriteNode? { loupe?.children.first as? SKSpriteNode }
    private var loupeMask: SKShapeNode? { loupe?.maskNode as? SKShapeNode }
    private var loupeRing: SKShapeNode? { loupe?.childNode(withName: "loupeRing") as? SKShapeNode }

    // State
    struct LoupeState {
        static var active = false
        static var lastSceneTouch: CGPoint?
    }

    // Call once (e.g. in didMove(to:))
    func setupLoupe() {
        guard loupe == nil else { return }

        let crop = SKCropNode()
        crop.zPosition = 2000
        crop.isHidden = true

        // Content that will receive the cropped texture
        let content = SKSpriteNode()
        content.name = "loupeContent"
        content.zPosition = 0
        content.texture = nil
        content.size = .zero
        crop.addChild(content)

        // Circular mask (alpha defines visible area)
        let maskPath = CGPath(
            ellipseIn: CGRect(
                x: -loupeRadius,
                y: -loupeRadius,
                width: loupeRadius * 2,
                height: loupeRadius * 2
            ),
            transform: nil
        )
        let mask = SKShapeNode(path: maskPath)
        mask.fillColor = .white
        mask.strokeColor = .clear
        crop.maskNode = mask

        // Optional bezel ring
        let ring = SKShapeNode(path: maskPath)
        ring.name = "loupeRing"
        ring.fillColor = .clear
        ring.strokeColor = SKColor.black.withAlphaComponent(0.85)
//        ring.lineWidth = 2.0 / (view?.contentScaleFactor ?? 2.0)
        ring.zPosition = 1
        crop.addChild(ring)

        loupe = crop
    }

    // Show/hide
    func showLoupe(at scenePoint: CGPoint) {
        setupLoupe()
        LoupeState.active = true
        LoupeState.lastSceneTouch = scenePoint
        loupe?.isHidden = false
        updateLoupeIfNeeded() // draw first frame immediately
    }

    func hideLoupe() {
        LoupeState.active = false
        LoupeState.lastSceneTouch = nil
        loupe?.isHidden = true
    }

    // Call this every frame *after* your hover/highlight has been updated.
    // E.g. from didFinishUpdate().
    override func didFinishUpdate() {
        super.didFinishUpdate()
        updateLoupeIfNeeded()
    }

    // Core update: capture small crop and display it magnified in the circle
    private func updateLoupeIfNeeded() {
        guard LoupeState.active,
              let scenePt = LoupeState.lastSceneTouch,
              let view = self.view else { return }

        let src = sourceNodeForLoupe

        // Convert touch to the source node’s space
        let p = src.convert(scenePt, from: self)

        // Input crop radius so that output radius == loupeRadius at given zoom
        let inputR = loupeRadius / loupeZoom
        let cropRect = CGRect(
            x: p.x - inputR,
            y: p.y - inputR,
            width: inputR * 2,
            height: inputR * 2
        )

        // Snapshot a tiny region (fast); returns texture in node's current transform
        guard let tex = view.texture(from: src, crop: cropRect) else { return }

        // Update content sprite
        if let content = loupeContent {
            content.texture = tex
            content.size = CGSize(
                width: cropRect.width * loupeZoom,
                height: cropRect.height * loupeZoom
            )
        }

        // Position the loupe near the finger (offset), clamped inside scene
        var displayPos = scenePt + loupeOffset
        let margin: CGFloat = loupeRadius + 8
        displayPos.x = max(margin, min(size.width - margin, displayPos.x))
        displayPos.y = max(margin, min(size.height - margin, displayPos.y))
        loupe?.position = displayPos
    }
}

private func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
