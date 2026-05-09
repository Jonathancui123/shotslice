import SwiftUI
import PhotosUI

struct ContentView: View {
    @StateObject private var viewModel = ProcessingViewModel()
    @State private var showingDebugSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemBackground)
                    .ignoresSafeArea()

                VStack(spacing: 24) {
                    // App title and description
                    VStack(spacing: 8) {
                        Text("ShotSlice")
                            .font(.largeTitle)
                            .fontWeight(.bold)

                        Text("Create highlight reels from your training videos")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 20)

                    Spacer()

                    // Main content area
                    if viewModel.isProcessing {
                        ProcessingView(
                            step: viewModel.currentStep,
                            progress: viewModel.progress,
                            message: viewModel.statusMessage,
                            onCancel: {
                                viewModel.cancelProcessing()
                            }
                        )
                    } else if viewModel.isComplete {
                        SummaryView(
                            detections: viewModel.detections,
                            onSave: {
                                Task {
                                    await viewModel.saveVideo()
                                }
                            },
                            onReset: {
                                viewModel.reset()
                            },
                            isSaving: viewModel.isSaving,
                            saveError: viewModel.saveError,
                            saveSuccess: viewModel.saveSuccess
                        )
                    } else {
                        // Video selection
                        VStack(spacing: 20) {
                            if viewModel.isLoadingVideo {
                                // Loading video state
                                VStack(spacing: 16) {
                                    ProgressView()
                                        .scaleEffect(1.5)

                                    Text("Loading video...")
                                        .font(.headline)

                                    Text("This may take a few minutes...")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                                .padding()
                            } else if let selectedVideoURL = viewModel.selectedVideoURL {
                                // Video selected
                                VStack(spacing: 12) {
                                    Image(systemName: "video.fill")
                                        .font(.system(size: 48))
                                        .foregroundColor(.blue)

                                    Text(selectedVideoURL.lastPathComponent)
                                        .font(.headline)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)

                                    Button("Choose Different Video") {
                                        viewModel.showingPicker = true
                                    }
                                    .font(.subheadline)
                                }
                                .padding()

                                Button(action: {
                                    Task {
                                        await viewModel.processVideo()
                                    }
                                }) {
                                    Label("Process Video", systemImage: "wand.and.stars")
                                        .font(.headline)
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(Color.blue)
                                        .foregroundColor(.white)
                                        .cornerRadius(12)
                                }
                                .padding(.horizontal, 40)
                            } else {
                                // No video selected
                                VStack(spacing: 16) {
                                    Image(systemName: "photo.on.rectangle.angled")
                                        .font(.system(size: 64))
                                        .foregroundColor(.secondary)

                                    Text("Select a video from your camera roll to get started")
                                        .font(.body)
                                        .foregroundColor(.secondary)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal)

                                    Button(action: {
                                        viewModel.showingPicker = true
                                    }) {
                                        Label("Select Video", systemImage: "plus.circle.fill")
                                            .font(.headline)
                                            .frame(maxWidth: .infinity)
                                            .padding()
                                            .background(Color.blue)
                                            .foregroundColor(.white)
                                            .cornerRadius(12)
                                    }
                                    .padding(.horizontal, 40)
                                }
                            }
                        }
                    }

                    Spacer()

                    // Error display
                    if let error = viewModel.error {
                        VStack(spacing: 8) {
                            Text("Error")
                                .font(.headline)
                                .foregroundColor(.red)

                            Text(error)
                                .font(.body)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)

                            Button("Dismiss") {
                                viewModel.error = nil
                            }
                            .font(.subheadline)
                            .padding(.top, 4)
                        }
                        .padding()
                        .background(Color.red.opacity(0.1))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }

                    // Keywords info
                    VStack(spacing: 4) {
                        Text("Detecting keywords:")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Text("MAKE • RIGHT • LEFT • LONG • SHORT")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(.secondary)
                    }
                    .padding(.bottom, 20)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingDebugSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showingDebugSettings) {
                DebugSettingsView()
            }
            .photosPicker(
                isPresented: $viewModel.showingPicker,
                selection: $viewModel.selectedItem,
                matching: .videos
            )
            .onChange(of: viewModel.selectedItem) { newItem in
                Task {
                    await viewModel.loadVideo(from: newItem)
                }
            }
        }
    }
}

// MARK: - Preview

#Preview {
    ContentView()
}
