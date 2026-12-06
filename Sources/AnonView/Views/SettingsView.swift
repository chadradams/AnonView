#if canImport(SwiftUI)
import SwiftUI

enum AppTheme: String {
    case system
    case light
    case dark

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

public struct SettingsView: View {
    @AppStorage("appTheme") private var appTheme: AppTheme = .system
    @State private var blurNSFW = NSFWFilterService().blurNSFWImages
    @AppStorage("videoAudioEnabledByDefault") private var videoAudioEnabledByDefault = false
    private let filterService = NSFWFilterService()
    private let cacheManager: CacheManager

    public init(cacheManager: CacheManager = .shared) {
        self.cacheManager = cacheManager
    }

    public var body: some View {
        Form {
            Picker("Theme", selection: $appTheme) {
                Text("System").tag(AppTheme.system)
                Text("Light").tag(AppTheme.light)
                Text("Dark").tag(AppTheme.dark)
            }

            Toggle("Blur NSFW Images", isOn: $blurNSFW)
                .onChange(of: blurNSFW) { _, newValue in
                    filterService.blurNSFWImages = newValue
                }

            Toggle("Play Video Audio by Default", isOn: $videoAudioEnabledByDefault)

            Button(role: .destructive) {
                try? cacheManager.clear()
            } label: {
                Label("Clear Cache", systemImage: "trash")
            }

            NavigationLink {
                AboutView()
            } label: {
                Label("About", systemImage: "info.circle")
            }

            NavigationLink {
                LicensesView()
            } label: {
                Label("Licenses", systemImage: "doc.text")
            }
        }
        .navigationTitle("Settings")
    }
}

private struct AboutView: View {
    var body: some View {
        List {
            Section("Author") {
                Text("Chad Adams")
                if let url = URL(string: "https://github.com/chadradams") {
                    Link("GitHub", destination: url)
                }
                if let url = URL(string: "https://www.linkedin.com/in/chadradams") {
                    Link("LinkedIn", destination: url)
                }
            }
        }
        .navigationTitle("About")
    }
}

private struct LicensesView: View {
    var body: some View {
        List {
            Section("VLCKit") {
                Text("AnonView uses VLCKit and libVLC for video playback.")
                Text("VLCKit copyright © 2007–2026 Felix Paul Kühne, Pierre d’Herbemont, Carola Nitz, Soomin Lee, Thomas Guillem and contributors.")
                Text("libVLC copyright © 1996–2026 VideoLAN and VLC authors.")
                Text("VLCKit is licensed under the GNU Lesser General Public License, version 2.1 or later.")
                NavigationLink("View LGPL 2.1 License") {
                    VLCLicenseTextView()
                }
                if let url = URL(string: "https://github.com/videolan/vlckit/tree/b6c74182c7b73b497b0072ac6730a290508881ec") {
                    Link("VLCKit Source Code", destination: url)
                }
                if let url = URL(string: "https://code.videolan.org/videolan/vlc") {
                    Link("VLC Source Code", destination: url)
                }
            }
        }
        .navigationTitle("Licenses")
    }
}

private struct VLCLicenseTextView: View {
    private var licenseText: String? {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "VLCKit-LGPL-2.1", withExtension: "txt") else {
            return nil
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    var body: some View {
        ScrollView {
            if let licenseText {
                Text(verbatim: licenseText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            } else {
                Text("License text unavailable.")
                    .padding()
            }
        }
        .navigationTitle("LGPL 2.1")
    }
}

#Preview("Settings") {
    NavigationStack {
        SettingsView()
    }
}
#endif
