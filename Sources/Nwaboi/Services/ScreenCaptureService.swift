import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

enum ScreenCaptureServiceError: LocalizedError {
    case permissionDenied
    case noDisplay

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Screen Recording permission is not granted."
        case .noDisplay:
            return "No shareable display was found."
        }
    }
}

@MainActor
final class ScreenCaptureService {
    func captureDisplayImage(excludingOwnApplication: Bool = true) async throws -> CGImage {
        guard CGPreflightScreenCaptureAccess() else {
            throw ScreenCaptureServiceError.permissionDenied
        }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else {
            throw ScreenCaptureServiceError.noDisplay
        }

        let ownProcessIdentifier = ProcessInfo.processInfo.processIdentifier
        let ownApplication = content.applications.first { application in
            application.processID == ownProcessIdentifier
        }

        let filter: SCContentFilter
        if excludingOwnApplication, let ownApplication {
            filter = SCContentFilter(display: display, excludingApplications: [ownApplication], exceptingWindows: [])
        } else {
            filter = SCContentFilter(display: display, excludingWindows: [])
        }

        let configuration = SCStreamConfiguration()
        configuration.width = display.width
        configuration.height = display.height
        configuration.showsCursor = true
        configuration.captureResolution = .best

        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }

    func captureScreen(maxDimension: CGFloat = 1280) async throws -> CapturedScreen {
        let image = try await captureDisplayImage()
        let pngData = try pngData(from: image, maxDimension: maxDimension)

        return CapturedScreen(
            width: image.width,
            height: image.height,
            pngData: pngData
        )
    }

    func captureComputerScreen() async throws -> CapturedScreen {
        let image = try await captureDisplayImage()
        let targetSize = NSScreen.main?.frame.size ?? CGSize(width: image.width, height: image.height)
        let pngData = try pngData(from: image, targetSize: targetSize)

        return CapturedScreen(
            width: Int(targetSize.width),
            height: Int(targetSize.height),
            pngData: pngData
        )
    }

    private func pngData(from image: CGImage, maxDimension: CGFloat) throws -> Data {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let scale = min(1, maxDimension / max(width, height))
        let targetSize = NSSize(width: width * scale, height: height * scale)

        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(targetSize.width),
            pixelsHigh: Int(targetSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )

        guard let bitmap else {
            throw ScreenCaptureServiceError.noDisplay
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSImage(cgImage: image, size: targetSize).draw(in: NSRect(origin: .zero, size: targetSize))
        NSGraphicsContext.restoreGraphicsState()

        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw ScreenCaptureServiceError.noDisplay
        }

        return data
    }

    private func pngData(from image: CGImage, targetSize: CGSize) throws -> Data {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: max(1, Int(targetSize.width)),
            pixelsHigh: max(1, Int(targetSize.height)),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )

        guard let bitmap else {
            throw ScreenCaptureServiceError.noDisplay
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSImage(cgImage: image, size: targetSize).draw(in: NSRect(origin: .zero, size: targetSize))
        NSGraphicsContext.restoreGraphicsState()

        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw ScreenCaptureServiceError.noDisplay
        }

        return data
    }
}
