import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var viewModel: AppViewModel

    var body: some View {
        SettingsContent(camera: viewModel.cameraService)
    }
}

private struct SettingsContent: View {
    @EnvironmentObject var viewModel: AppViewModel
    @ObservedObject var camera: CameraTetherService

    var body: some View {
        NavigationStack {
            Form {
                // MARK: - Google Drive
                Section {
                    TextField("iOS Client ID (.apps.googleusercontent.com)", text: $viewModel.settings.googleClientID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: viewModel.settings.googleClientID) { _, _ in
                            viewModel.saveSettings()
                        }

                    TextField("Carpeta raíz en Drive", text: $viewModel.settings.driveRootAppFolderName)
                        .onChange(of: viewModel.settings.driveRootAppFolderName) { _, _ in
                            viewModel.saveSettings()
                        }

                    if viewModel.isSignedInGoogle {
                        HStack {
                            Label(viewModel.googleEmail ?? "Conectado a Google Drive", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Spacer()
                            Button("Salir", role: .destructive) {
                                viewModel.signOutGoogle()
                            }
                        }
                    } else {
                        Button {
                            Task { await viewModel.signInWithGoogle() }
                        } label: {
                            HStack {
                                if viewModel.isAuthenticatingGoogle {
                                    ProgressView()
                                } else {
                                    Image(systemName: "person.badge.key.fill")
                                }
                                Text("Iniciar sesión con Google Drive")
                            }
                        }
                        .disabled(viewModel.settings.googleClientID.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text("Google Drive (Gratis)")
                } footer: {
                    Text("Crea tu iOS OAuth Client ID gratis en Google Cloud Console y agrega el URL Scheme invertido en Info.plist (ver GUIA_CONFIGURACION.md).")
                }

                // MARK: - Branded QR Page
                Section {
                    TextField("https://tuusuario.github.io/galeria/", text: $viewModel.settings.qrTemplateBaseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: viewModel.settings.qrTemplateBaseURL) { _, _ in
                            viewModel.saveSettings()
                        }
                } header: {
                    Text("Plantilla Web para QR (GitHub Pages)")
                } footer: {
                    Text("URL de tu página gratuita con tu logo, vista previa y botón 'Descargar foto'. Si se deja vacía, el QR apunta directo a Google Drive.")
                }

                // MARK: - Canon SELPHY AirPrint
                Section {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Impresora AirPrint")
                            Text(viewModel.settings.savedPrinterName ?? "Preguntar cada vez")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Elegir Selphy") {
                            viewModel.selectAirPrintPrinter()
                        }
                        .buttonStyle(.bordered)
                    }

                    if viewModel.settings.savedPrinterURL != nil {
                        Button("Olvidar impresora guardada", role: .destructive) {
                            viewModel.settings.savedPrinterURL = nil
                            viewModel.settings.savedPrinterName = nil
                            viewModel.saveSettings()
                        }
                    }
                } header: {
                    Text("Impresión AirPrint (Canon SELPHY CP1500)")
                } footer: {
                    Text("Tip: Conecta la Canon SELPHY al Punto de Acceso (Hotspot) de tu iPhone para tener datos móviles (Google Drive) y AirPrint al mismo tiempo.")
                }

                // MARK: - Camera & Image Processing
                Section {
                    Toggle("Procesar automáticamente fotos de cámara USB", isOn: $viewModel.settings.autoProcessCameraPhotos)
                        .onChange(of: viewModel.settings.autoProcessCameraPhotos) { _, _ in viewModel.saveSettings() }

                    Toggle("Ignorar archivos RAW (usar solo JPG)", isOn: $viewModel.settings.ignoreRawFiles)
                        .onChange(of: viewModel.settings.ignoreRawFiles) { _, _ in viewModel.saveSettings() }

                    Toggle("Guardar copia con marco en Fotos del iPhone", isOn: $viewModel.settings.saveToPhotosLibrary)
                        .onChange(of: viewModel.settings.saveToPhotosLibrary) { _, _ in viewModel.saveSettings() }

                    Picker("Ajuste del marco", selection: $viewModel.settings.frameFitMode) {
                        ForEach(FrameFitMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .onChange(of: viewModel.settings.frameFitMode) { _, _ in viewModel.saveSettings() }

                    VStack(alignment: .leading) {
                        Text("Calidad JPG subida: \(Int(viewModel.settings.jpegQuality * 100))%")
                            .font(.subheadline)
                        Slider(value: $viewModel.settings.jpegQuality, in: 0.65...1.0, step: 0.05) {
                            Text("Calidad")
                        }
                        .onChange(of: viewModel.settings.jpegQuality) { _, _ in viewModel.saveSettings() }
                    }
                } header: {
                    Text("Cámara USB y Procesamiento")
                }

                // MARK: - USB Diagnostic Log
                Section {
                    if camera.logs.isEmpty {
                        Text("Sin eventos USB registrados todavía.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(camera.logs.prefix(15)) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.message)
                                    .font(.caption)
                                Text(entry.timestamp, style: .time)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Diagnóstico USB (Nikon / Canon / Sony)")
                }
            }
            .navigationTitle("Ajustes")
        }
    }
}
