// Feed RGB frames via stdin. Each output frame has a four-float face box and an 8-bit matte.
import Foundation
import Vision
import CoreVideo
let w = 896, h = 512
let input = FileHandle.standardInput
let output = FileHandle.standardOutput
let segment = VNGeneratePersonSegmentationRequest()
segment.qualityLevel = .balanced
segment.outputPixelFormat = kCVPixelFormatType_OneComponent8
let face = VNDetectFaceRectanglesRequest()
var n = 0
while true {
    var frame = Data()
    while frame.count < w*h*3 {
        guard let data = try input.read(upToCount:w*h*3-frame.count), !data.isEmpty else {
            exit(frame.isEmpty ? 0 : 1)
        }
        frame.append(data)
    }
    try autoreleasepool {
        let cg = CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:24,bytesPerRow:3*w,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:0),
            provider:CGDataProvider(data:frame as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
        let handler = VNImageRequestHandler(cgImage:cg)
        let detect = n % 6 == 0
        try handler.perform(detect ? [segment,face] : [segment])
        var box = CGRect.zero
        if detect {
            for obs in face.results ?? [] {
                let b = obs.boundingBox
                if abs(b.midX-0.5)<0.2 && b.height>box.height { box = b }
            }
        }
        let buf = segment.results!.first!.pixelBuffer
        CVPixelBufferLockBaseAddress(buf,.readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buf,.readOnly) }
        let cols = CVPixelBufferGetWidth(buf), rows = CVPixelBufferGetHeight(buf)
        let stride = CVPixelBufferGetBytesPerRow(buf)
        let ptr = CVPixelBufferGetBaseAddress(buf)!
        let values = [Float(box.midX),Float(1-box.midY),Float(box.width),Float(box.height),Float(cols),Float(rows)]
        output.write(values.withUnsafeBytes { Data($0) })
        if stride == cols { output.write(Data(bytes:ptr,count:cols*rows)) }
        else { for row in 0..<rows { output.write(Data(bytes:ptr+row*stride,count:cols)) } }
        n += 1
    }
}
