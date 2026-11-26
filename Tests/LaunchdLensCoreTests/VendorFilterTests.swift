import Testing
@testable import LaunchdLensCore

private func job(args: [String], program: String? = nil) -> JobDefinition {
    JobDefinition(label: "com.example.x", plistPath: "/x.plist", program: program, programArguments: args)
}

@Test func appBundleExecutableIsVendor() {
    #expect(VendorFilter.isVendor(job(args: ["/Users/example/Library/Example/Updater.app/Contents/MacOS/updater", "--check"])))
    #expect(VendorFilter.isVendor(job(args: [], program: "/Applications/Example.app/Contents/Helpers/agent")))
}

@Test func libraryPathIsVendor() {
    #expect(VendorFilter.isVendor(job(args: ["/Library/PrivilegedHelperTools/com.example.helper"])))
}

@Test func ownScriptsAreNotVendor() {
    #expect(!VendorFilter.isVendor(job(args: ["/bin/bash", "/Users/example/bin/backup.sh"])))
    #expect(!VendorFilter.isVendor(job(args: ["/Users/example/Library/bin/tool"])))   // ~/Library is not /Library/
}

@Test func noExecutableIsNotVendor() {
    #expect(!VendorFilter.isVendor(job(args: [])))
}

@Test func emptyPlaceholderIsVendor() {
    var placeholder = job(args: [])
    placeholder.isInvalid = true
    placeholder.isEmptyPlaceholder = true
    #expect(VendorFilter.isVendor(placeholder))
}

@Test func otherInvalidPlistsAreNotVendor() {
    var invalid = job(args: [])
    invalid.isInvalid = true
    #expect(!VendorFilter.isVendor(invalid))
}
