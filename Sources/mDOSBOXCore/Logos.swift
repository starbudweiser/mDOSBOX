import AppKit

/// Images du logo mDOSBOX (Resources/Logos), chargées depuis le bundle du module ou de l'appli.
public enum Logos {
    nonisolated(unsafe) private static let cache = NSCache<NSString, NSImage>()

    public static func image(_ name: String) -> NSImage? {
        if let cached = cache.object(forKey: name as NSString) { return cached }
        let urls: [URL?] = [
            Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Logos"),
            Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Logos"),
            Bundle.main.resourceURL?.appendingPathComponent("Logos/\(name).png"),
        ]
        for case let url? in urls {
            if let img = NSImage(contentsOf: url) {
                cache.setObject(img, forKey: name as NSString)
                return img
            }
        }
        return nil
    }
}
