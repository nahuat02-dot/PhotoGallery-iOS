import SwiftUI

struct ContentView: View {
    @EnvironmentObject var viewModel: AppViewModel

    var body: some View {
        TabView {
            LiveSessionView()
                .tabItem {
                    Label("En Vivo", systemImage: "camera.aperture")
                }

            EventsView()
                .tabItem {
                    Label("Eventos", systemImage: "photo.on.rectangle.angled")
                }

            EventGalleryView()
                .tabItem {
                    Label("Galería", systemImage: "square.grid.2x2")
                }

            SettingsView()
                .tabItem {
                    Label("Ajustes", systemImage: "gearshape")
                }
        }
        .sheet(item: $viewModel.presentedPhotoForQR) { photo in
            if let event = viewModel.activeEvent {
                IndividualPhotoQRModal(photo: photo, event: event)
                    .environmentObject(viewModel)
            }
        }
        .sheet(isPresented: $viewModel.showEventFolderQR) {
            if let event = viewModel.activeEvent {
                EventFolderQRModal(event: event)
            }
        }
    }
}
