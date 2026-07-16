// Dumps the icon macOS resolves for a .app bundle to a PNG — an end-to-end check
// that the built app really carries the new icon (not just the source assets).
// Usage: swift dump_app_icon.swift <app-path> <out.png>
import AppKit

let args = CommandLine.arguments
let icon = NSWorkspace.shared.icon(forFile: args[1])
icon.size = NSSize(width: 512, height: 512)
guard
    let tiff = icon.tiffRepresentation,
    let rep = NSBitmapImageRep(data: tiff),
    let png = rep.representation(using: .png, properties: [:])
else { fputs("failed to render icon\n", stderr); exit(1) }
try! png.write(to: URL(fileURLWithPath: args[2]))
print("wrote", args[2])
