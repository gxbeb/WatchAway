import AppKit
let fm = FileManager.default
try fm.createDirectory(atPath:"WatchAway.iconset",withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
 for scale in [1,2] {
 let n = size*scale
 let b = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
 NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:b)!
 NSGraphicsContext.current!.cgContext.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
 func box(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ r:Int)->NSBezierPath { NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:CGFloat(r),yRadius:CGFloat(r)) }
 let dark=NSColor(srgbRed:0.03,green:0.10,blue:0.19,alpha:1)
 NSGradient(starting:NSColor(srgbRed:0.05,green:0.25,blue:0.32,alpha:1),ending:dark)!.draw(in:box(72,72,880,880,204),angle:-90)
 NSColor.systemMint.setFill(); box(367,177,290,670,64).fill(); box(283,280,458,464,128).fill()
 dark.setFill(); box(320,317,384,390,94).fill()
 NSColor.white.setFill(); box(405,396,214,159,33).fill()
 NSColor.white.setStroke(); let arc=box(448,475,128,158,64); arc.lineWidth=38; arc.stroke()
 dark.setFill(); box(491,452,42,59,21).fill()
 try b.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"WatchAway.iconset/icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
 }
}
