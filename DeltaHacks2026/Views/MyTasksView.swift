import SwiftUI

struct MyTasksView: View {
    @State private var viewModel: MyTasksViewModel
    @State private var isShowingCamera = false
    @State private var capturedImage: UIImage?

    init(wallet: any WalletServicing) {
        _viewModel = State(initialValue: MyTasksViewModel(wallet: wallet))
    }

    var body: some View {
        ZStack {
            content
                .blur(radius: viewModel.selectedTask == nil ? 0 : 10)
                .disabled(viewModel.selectedTask != nil)

            if viewModel.isProcessing {
                ProcessingOverlay(message: viewModel.statusMessage)
            }

            if let task = viewModel.selectedTask {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture { closePopup() }

                TaskActionPopup(
                    task: task,
                    isVerifying: viewModel.isVerifying,
                    onClose: closePopup,
                    onDiscard: { withAnimation(.spring()) { viewModel.discardSelectedTask() } },
                    onVerify: { isShowingCamera = true }
                )
            }
        }
        .onAppear { viewModel.loadTasks() }
        .sheet(isPresented: $isShowingCamera, onDismiss: verifyCapturedImage) {
            ImagePicker(image: $capturedImage)
        }
        .alert("Verification Failed", isPresented: isShowingFailure) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.verificationFailureMessage ?? "")
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            ScreenHeader(caption: "My Tasks", title: "Active & Complete") {
                WalletBadge(sol: viewModel.walletBalanceSOL)
                RefreshButton { Task { await viewModel.refreshBalances() } }
            }

            ScrollView {
                VStack(spacing: 20) {
                    if viewModel.tasks.isEmpty {
                        Text("No tasks yet.")
                            .foregroundStyle(.white.opacity(0.5))
                            .padding(.top, 50)
                    } else {
                        ForEach(viewModel.tasks) { task in
                            TaskRow(task: task)
                                .onTapGesture { viewModel.select(task: task) }
                        }
                    }
                    TabBarSpacer()
                }
                .padding(.horizontal, 25)
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 15)
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private var isShowingFailure: Binding<Bool> {
        Binding(
            get: { viewModel.verificationFailureMessage != nil },
            set: { isShowing in
                if !isShowing { viewModel.dismissVerificationFailure() }
            }
        )
    }

    private func closePopup() {
        withAnimation(.spring()) { viewModel.closeSelection() }
    }

    /// Runs when the camera sheet closes; does nothing if no photo was taken.
    private func verifyCapturedImage() {
        guard let image = capturedImage else { return }
        capturedImage = nil
        viewModel.verifySelectedTask(photoJPEG: image.verificationJPEGData())
    }
}

private struct TaskActionPopup: View {
    let task: TaskItem
    let isVerifying: Bool
    let onClose: () -> Void
    let onDiscard: () -> Void
    let onVerify: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            header
            Divider().background(.white.opacity(0.5))
            HStack {
                Text("Task Value: \(task.price.storedText)")
                    .foregroundStyle(.green)
                    .bold()
                Spacer()
            }
            buttons
        }
        .disabled(isVerifying)
        .padding(25)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30))
        .overlay(RoundedRectangle(cornerRadius: 30).stroke(.white.opacity(0.2), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 20, x: 0, y: 10)
        .padding(.horizontal, 30)
        .overlay {
            if isVerifying { analyzingBanner }
        }
    }

    private var header: some View {
        HStack {
            Text(task.title)
                .font(.title2)
                .bold()
                .foregroundStyle(.white)
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(8)
                    .background(.white.opacity(0.1), in: Circle())
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 15) {
            Button(action: onDiscard) {
                Text("Discard")
                    .font(.headline)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(.red, lineWidth: 2))
            }

            Button(action: onVerify) {
                HStack {
                    if isVerifying {
                        ProgressView().tint(.black)
                    } else {
                        Image(systemName: "camera.fill")
                        Text("Verify & Complete")
                    }
                }
                .font(.headline)
                .bold()
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding()
                .background(LinearGradient(colors: [.green, .mint], startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 15))
                .shadow(color: .green.opacity(0.4), radius: 10, x: 0, y: 5)
            }
        }
    }

    /// Floats above the popup so it stays visible while the photo is analysed.
    private var analyzingBanner: some View {
        VStack(spacing: 10) {
            Text("Analyzing with Gemini...")
                .font(.headline)
                .foregroundStyle(.white)
            Text("Please wait")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 15))
        .offset(y: -150)
    }
}

#Preview {
    ZStack {
        Color.black
        MyTasksView(wallet: SolanaService())
    }
}
