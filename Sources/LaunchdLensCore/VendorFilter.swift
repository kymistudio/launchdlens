public enum VendorFilter {
    /// Vendor updaters live inside an `.app` bundle or under `/Library/`.
    /// Only the executable path is checked, not later arguments.
    /// Empty `{}` plists are vendor placeholders too (hidden, never notified).
    public static func isVendor(_ job: JobDefinition) -> Bool {
        if job.isEmptyPlaceholder { return true }
        guard let path = job.executablePath else { return false }
        return path.contains(".app/") || path.hasPrefix("/Library/")
    }
}
