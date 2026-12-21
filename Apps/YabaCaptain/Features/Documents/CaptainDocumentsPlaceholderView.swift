import SwiftUI
import YabaCore

struct CaptainDocumentsPlaceholderView: View {
    @EnvironmentObject private var store: CaptainStore

    var body: some View {
        CaptainDocumentsUploadSheet()
            .environmentObject(store)
    }
}
