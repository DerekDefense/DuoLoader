import Foundation

/// Works out which file in a newer release is the one they meant.
enum Choosing {
    enum Answer: Equatable {
        case one(Build)
        case ask([Build])
        case none
    }

    /// "PPSSPP-iOS-v2.0.2.ipa" in release v2.0.2 becomes "ppsspp-ios-#.ipa", which v2.0.3's file becomes as well.
    static func shape(_ file: String, tag: String?, loosely: Bool = false) -> String {
        var name = file.lowercased()
        if let tag = tag?.lowercased(), !tag.isEmpty {
            name = name.replacingOccurrences(of: tag, with: "#")
            if tag.hasPrefix("v"), tag.count > 1 { name = name.replacingOccurrences(of: String(tag.dropFirst()), with: "#") }
        }
        name = name.replacingOccurrences(of: #"v?\d+(\.\d+)+"#, with: "#", options: .regularExpression)            // 2.0.2
        name = name.replacingOccurrences(of: #"(?<![a-z0-9])(?=[a-f0-9]*\d)[a-f0-9]{7,40}(?![a-z0-9])"#, with: "#", options: .regularExpression) // a commit or a date
        name = name.replacingOccurrences(of: "v#", with: "#")
        if loosely { name = name.replacingOccurrences(of: #"\d+"#, with: "#", options: .regularExpression) }
        return name.replacingOccurrences(of: #"#([-_. (]*#)+"#, with: "#", options: .regularExpression)
    }

    static func pick(from files: [Build], chosen: String, chosenTag: String?, wasOnly: Bool) -> Answer {
        guard !files.isEmpty else { return .none }
        for loosely in [false, true] {
            let wanted = shape(chosen, tag: chosenTag, loosely: loosely)
            let same = files.filter { shape($0.file, tag: $0.tag, loosely: loosely) == wanted }
            if same.count == 1 { return .one(same[0]) }
            // The same shape twice, such as an iOS 17 and an iOS 18 file. An identical name still settles it.
            if same.count > 1 { return same.filter { $0.file == chosen }.count == 1 ? .one(same.first { $0.file == chosen }!) : .ask(same) }
        }
        // It was the only file, and there is again only one. The identifier inside is checked before it goes anywhere.
        return wasOnly && files.count == 1 ? .one(files[0]) : .ask(files)
    }

    /// The numbers at the front of a tag's version. "v2.1-beta.3" gives 2.1.
    static func number(_ tag: String?) -> String? {
        guard let tag, let found = tag.range(of: #"\d+(\.\d+)+"#, options: .regularExpression) else { return nil }
        return String(tag[found])
    }

    /// Whether `new` should be offered to someone who has `old`. A late fix for an old line, 1.9.5 after 2.0, isn't.
    static func isNewer(_ new: Build, than old: Build) -> Bool {
        guard !new.isSame(as: old), new.date > old.date else { return false }
        if let a = number(new.tag), let b = number(old.tag), isVersion(a, below: b) { return false }
        return true
    }
}
