public enum NotificationContent {
    public static func make(for report: JobReport) -> (title: String, body: String) {
        let status = report.status.displayName
        let body = report.hint.map { "\(status). \($0.full)" } ?? status
        return (report.label, body)
    }
}
