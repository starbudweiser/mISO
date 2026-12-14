import mISOCore
import SwiftUI
import UniformTypeIdentifiers

/// Vue racine de la fenêtre principale : barre de titre unifiée 52 px + corps actif + bandeau d'erreur éventuel.
struct MainWindowView: View {
    @ObservedObject var state: AppState
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TitleBarView(state: state, onOpenSettings: onOpenSettings)

            if let err = state.errorMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Socle.C.dangerSoft)
                    Text(err)
                        .socle(Socle.T.body)
                        .foregroundStyle(Socle.C.dangerSoft)
                        .lineLimit(2)
                    Spacer()
                    Button {
                        state.errorMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Socle.C.dangerSoft)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Socle.C.dangerBg)
                .overlay(alignment: .bottom) { Rectangle().fill(Socle.C.dangerBorder).frame(height: 1) }
            }

            Group {
                switch state.activeTab {
                case .library:
                    HStack(spacing: 0) {
                        SidebarView(state: state)
                        LibraryView(state: state)
                        InspectorView(state: state)
                    }
                case .create:
                    CreateImageView(state: state)
                case .convert:
                    ConvertExtractView(state: state)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(Socle.C.bg)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            loadDroppedURLs(providers) { urls in
                state.handleDroppedOrOpenedURLs(urls, autoMount: true)
            }
            return true
        }
    }
}
