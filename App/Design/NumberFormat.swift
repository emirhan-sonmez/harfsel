import Foundation

extension Int {
    var trFormatted: String {
        formatted(.number.locale(Locale(identifier: "tr_TR")))
    }
}
