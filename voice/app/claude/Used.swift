import AppKit

/// The apps that are really used on this Mac, the last one first. Claude gets them when he starts, so that the first request already goes
/// to the right one. Only names, and no apps that were never opened: most Macs have a mail app that nobody uses.
enum Used {
    static let most = 30, days = 60

    /// Spotlight knows when an app was used last. This asks for no permission, and looks only where apps belong.
    static func apps() -> [String] {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0 != .current }.compactMap(\.bundleURL?.path)
        let last = kMDItemLastUsedDate as String
        guard let query = MDQueryCreate(nil, "kMDItemContentType == 'com.apple.application-bundle' && \(last) > $time.today(-\(days))" as CFString, nil, [last] as CFArray) else { return list([], running) }
        MDQuerySetSearchScope(query, ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"] as CFArray, 0)
        MDQuerySetSortOptionFlagsForAttribute(query, last as CFString, kMDQueryReverseSortOrderFlag.rawValue)
        MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue))
        let used = (0..<MDQueryGetResultCount(query)).compactMap { MDItemCopyAttribute(unsafeBitCast(MDQueryGetResultAtIndex(query, $0), to: MDItem.self), kMDItemPath) as? String }
        return list(used, running)
    }
    /// A running one that Spotlight does not know, like one in Downloads, comes first. * is for those that run. A name is no place for a text.
    static func list(_ used: [String], _ running: [String]) -> [String] {
        let own = Bundle.main.bundlePath
        return (running.filter { !used.contains($0) } + used).filter { $0 != own && !$0.hasSuffix("/Finder.app") }.compactMap { path in
            let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            return name.count > 40 || name.contains(where: \.isNewline) ? nil : name + (running.contains(path) ? "*" : "")
        }.prefix(most).map { $0 }
    }
}
