public enum VendorFilter {
    /// Vendor updaters live inside an `.app` bundle or under `/Library/`.
    /// Only the executable path is checked, not later arguments.
    public static func isVendor(_ job: JobDefinition) -> Bool {
        guard let path = job.executablePath else { return false }
        return path.contains(".app/") || path.hasPrefix("/Library/")
    }
}
