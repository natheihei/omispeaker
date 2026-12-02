#!/usr/bin/env swift
// Renders the Omispeaker app icon ("singing screen": a big screen with a face,
// the docked iPhone as its mouth showing level bars) as 1024x1024 PNGs for the
// light, dark and tinted home-screen appearances.
//
//     swift tools/make-app-icon.swift [output-dir]      (run from ios/)
//     (default: Omispeaker/Assets.xcassets/AppIcon.appiconset)
//
// Geometry is in a 100x100 space with y pointing down, matching the SVG studies.
// iOS applies the rounded mask itself, so the tile is drawn as a full square.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Palette {
    var tile: CGColor
    var screen: CGColor
    var eyes: CGColor
    var phone: CGColor
    var bars: CGColor
}

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
}

let yellow = rgb(0xFFD23F)
let ink = rgb(0x14161C)
let white = rgb(0xFFFFFF)

let variants: [(file: String, palette: Palette)] = [
    ("AppIcon.png", Palette(tile: yellow, screen: ink, eyes: yellow, phone: white, bars: ink)),
    ("AppIcon-dark.png", Palette(tile: ink, screen: yellow, eyes: ink, phone: white, bars: ink)),
    // Tinted: iOS uses the luminance as a mask and applies the user's tint.
    ("AppIcon-tinted.png", Palette(tile: rgb(0x000000), screen: rgb(0xFFFFFF), eyes: rgb(0x000000),
                                   phone: rgb(0xA8A8A8), bars: rgb(0x000000))),
]

func roundedRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
}

func draw(_ p: Palette, in ctx: CGContext) {
    // Tile.
    ctx.setFillColor(p.tile)
    ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 100))

    // Screen (the face).
    ctx.addPath(roundedRect(14, 18, 72, 54, 7))
    ctx.setFillColor(p.screen)
    ctx.fillPath()

    // Happy eyes: two upward arcs.
    ctx.setStrokeColor(p.eyes)
    ctx.setLineWidth(4)
    ctx.setLineCap(.round)
    for cx: CGFloat in [35.5, 64.5] {
        ctx.move(to: CGPoint(x: cx - 5, y: 43))
        ctx.addQuadCurve(to: CGPoint(x: cx + 5, y: 43), control: CGPoint(x: cx, y: 34))
    }
    ctx.strokePath()

    // Phone docked across the bottom edge of the screen (the mouth).
    let phone = roundedRect(31, 64, 38, 16, 5)
    ctx.addPath(phone)
    ctx.setFillColor(p.phone)
    ctx.fillPath()
    ctx.addPath(phone)
    ctx.setStrokeColor(p.screen)
    ctx.setLineWidth(3)
    ctx.strokePath()

    // Level bars on the phone.
    ctx.setFillColor(p.bars)
    let bars: [(x: CGFloat, h: CGFloat)] = [(38.5, 3), (43, 7), (47.5, 10), (52, 6), (56.5, 9), (61, 4)]
    for bar in bars {
        ctx.addPath(roundedRect(bar.x - 1.3, 72 - bar.h / 2, 2.6, bar.h, 1.3))
    }
    ctx.fillPath()
}

let size = 1024
let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Omispeaker/Assets.xcassets/AppIcon.appiconset")

for (file, palette) in variants {
    // No alpha channel: App Store icons must be opaque.
    guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        fatalError("could not create bitmap context")
    }
    let scale = CGFloat(size) / 100
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: scale, y: -scale)
    draw(palette, in: ctx)

    let url = outDir.appendingPathComponent(file)
    guard let image = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("could not create \(url.path)")
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("could not write \(url.path)") }
    print("wrote \(url.path)")
}
