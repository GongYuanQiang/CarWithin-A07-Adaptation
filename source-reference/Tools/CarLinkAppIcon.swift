import Foundation
import ImageIO

// 云构建只缩小项目已有图标，产物供 CarLink 应用详情使用，不读取任何身份文件。
let sourceURL = URL(fileURLWithPath: CommandLine.arguments[1])
let targetURL = URL(fileURLWithPath: CommandLine.arguments[2])
guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: 128,
        kCGImageSourceCreateThumbnailWithTransform: true
      ] as CFDictionary),
      let destination = CGImageDestinationCreateWithURL(targetURL as CFURL, "public.png" as CFString, 1, nil)
else { fatalError("Cannot create CarLink application icon") }
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination),
      let bytes = try? Data(contentsOf: targetURL), bytes.count <= 65_536
else { fatalError("CarLink application icon exceeds 64 KiB") }
print("CarLink application icon: \(image.width)x\(image.height), \(bytes.count) bytes")
