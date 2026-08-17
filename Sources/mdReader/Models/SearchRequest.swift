import Foundation

struct SearchRequest: Equatable {
    enum Direction {
        case forward
        case backward
    }

    var query = ""
    var direction: Direction = .forward
    var sequence = 0
}
