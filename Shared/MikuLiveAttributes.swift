import ActivityKit
import Foundation

struct MikuLiveAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var status: String
        var trackTitle: String
        var mood: Int
    }
    var name: String
}
