import Foundation

enum Config {
    private static let values: [String: String] = {
        guard let url = Bundle.main.url(forResource: "Config", withExtension: "plist", subdirectory: "Local"),
              let data = try? Data(contentsOf: url),
              let values = try? PropertyListDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return values
    }()

    static let newsKey = values["NEWS-API"] ?? ""
    static let finnhubKey = values["FINNHUB-KEY"] ?? ""
}
