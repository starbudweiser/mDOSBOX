#!/usr/bin/env python3
"""Génère l'icône plate mDOSBOX (1024x1024 PNG + AppIcon.icns).
Règle Socle : carré arrondi 824 px dans canevas 1024 px, fond uni coloré ambre CRT,
motif blanc pur (#FFFFFF) sans ombre, contour ni relief (compatible mode icônes sombres macOS).
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "assets")
os.makedirs(ASSETS, exist_ok=True)
PNG_1024 = os.path.join(ASSETS, "AppIcon-1024.png")
ICONSET = os.path.join(ASSETS, "AppIcon.iconset")
ICNS = os.path.join(ASSETS, "AppIcon.icns")

SWIFT_RENDER = r'''
import AppKit
import Foundation

let size: CGFloat = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .calibratedRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Fond transparent autour du squircle 824 px (règle Socle)
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()

let inset: CGFloat = 100 // 1024 - 2*100 = 824 px
let box = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
let radius: CGFloat = box.width * 0.227

// Fond uni ambre CRT (#F59E0B), plat sans effet ni ombre
let bgColor = NSColor(srgbRed: 245.0/255.0, green: 158.0/255.0, blue: 11.0/255.0, alpha: 1.0)
bgColor.setFill()
NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius).fill()

// Motif blanc pur (#FFFFFF) : écran CRT + prompt >_
NSColor.white.setStroke()
NSColor.white.setFill()

// Cadre écran CRT
let monitorRect = NSRect(x: 242, y: 364, width: 540, height: 392)
let monitorPath = NSBezierPath(roundedRect: monitorRect, xRadius: 56, yRadius: 56)
monitorPath.lineWidth = 46
monitorPath.stroke()

// Pied d'écran
let stand = NSBezierPath()
stand.lineWidth = 46
stand.lineCapStyle = .round
stand.move(to: NSPoint(x: 512, y: 364))
stand.line(to: NSPoint(x: 512, y: 274))
stand.move(to: NSPoint(x: 372, y: 274))
stand.line(to: NSPoint(x: 652, y: 274))
stand.stroke()

// Chevron prompt « > »
let prompt = NSBezierPath()
prompt.lineWidth = 48
prompt.lineCapStyle = .round
prompt.lineJoinStyle = .round
prompt.move(to: NSPoint(x: 350, y: 632))
prompt.line(to: NSPoint(x: 458, y: 560))
prompt.line(to: NSPoint(x: 350, y: 488))
prompt.stroke()

// Curseur « _ »
let cursor = NSBezierPath()
cursor.lineWidth = 48
cursor.lineCapStyle = .round
cursor.move(to: NSPoint(x: 506, y: 488))
cursor.line(to: NSPoint(x: 656, y: 488))
cursor.stroke()

NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
'''

swift_file = "/tmp/mdosbox_gen_icon.swift"
with open(swift_file, "w") as f:
    f.write(SWIFT_RENDER)

env = os.environ.copy()
env["CLANG_MODULE_CACHE_PATH"] = "/tmp/mdosbox-cache/clang"
env["SWIFT_MODULECACHE_PATH"] = "/tmp/mdosbox-cache/swift"
os.makedirs("/tmp/mdosbox-cache/clang", exist_ok=True)
os.makedirs("/tmp/mdosbox-cache/swift", exist_ok=True)

subprocess.check_call(["swift", swift_file, PNG_1024], env=env)

if os.path.exists(ICONSET):
    subprocess.check_call(["rm", "-rf", ICONSET])
os.makedirs(ICONSET, exist_ok=True)

import struct

chunks = []
icns_map = [
    (b"icp4", 16),
    (b"icp5", 32),
    (b"icp6", 64),
    (b"ic07", 128),
    (b"ic08", 256),
    (b"ic09", 512),
    (b"ic10", 1024),
    (b"ic11", 32),
    (b"ic12", 64),
    (b"ic13", 256),
    (b"ic14", 512),
]
png_by_px = {}
for px in sorted({p for _, p in icns_map}):
    out = os.path.join(ICONSET, f"size_{px}.png")
    subprocess.check_call(["sips", "-z", str(px), str(px), PNG_1024, "--out", out], stdout=subprocess.DEVNULL)
    with open(out, "rb") as f:
        png_by_px[px] = f.read()

for ostype, px in icns_map:
    data = png_by_px[px]
    chunks.append(ostype + struct.pack(">I", len(data) + 8) + data)

body = b"".join(chunks)
with open(ICNS, "wb") as f:
    f.write(b"icns" + struct.pack(">I", len(body) + 8) + body)

subprocess.check_call(["rm", "-rf", ICONSET])
print(f"OK : {PNG_1024} et {ICNS}")
