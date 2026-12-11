import Foundation

enum Countdown {
    /// "01d : 04h : 09m : 30s" until `end`, or all zeros once it has passed.
    static func text(from start: Date, to end: Date) -> String {
        guard start < end else { return "00d : 00h : 00m : 00s" }
        let parts = Calendar.current.dateComponents([.day, .hour, .minute, .second], from: start, to: end)
        return String(format: "%02dd : %02dh : %02dm : %02ds",
                      parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
    }
}
