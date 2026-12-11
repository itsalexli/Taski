import SwiftUI

/// Sheet for publishing a new task. Funding and listing go through the marketplace's
/// ViewModel; only the form draft lives here.
struct AddTaskView: View {
    let viewModel: MarketplaceViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var priceText = ""
    @State private var dueDate = Date().addingTimeInterval(AddTaskView.defaultDuration)
    @State private var status = FormStatus.editing

    private static let defaultDuration: TimeInterval = 86_400
    private let sheetHeightFraction = 0.65

    private enum FormStatus {
        case editing, saving, insufficientVault
    }

    private var priceUSD: Decimal? { Money.parse(text: priceText) }
    private var canPublish: Bool { !title.isEmpty && !priceText.isEmpty && status != .saving }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 25) {
                Text("New Task Offering")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 40)

                Divider().background(.white.opacity(0.3))

                VStack(alignment: .leading, spacing: 20) {
                    titleField
                    priceField
                    dueDateField
                }

                Spacer()

                buttons
                    .padding(.bottom, 20)
            }
            .padding(.horizontal, 25)
        }
        .presentationDetents([.fraction(sheetHeightFraction)])
        .presentationDragIndicator(.visible)
    }

    private var titleField: some View {
        FormSection(label: "Task Title") {
            TextField("e.g. Clean Garage", text: $title)
                .padding()
                .foregroundStyle(.white)
                .formFieldBackground(isError: false)
        }
    }

    private var priceField: some View {
        FormSection(label: "Price (USD)") {
            AmountField(text: $priceText, fontSize: 20)
                .onChange(of: priceText) { _, newValue in
                    priceText = Money.filterAmountInput(text: newValue)
                }
                .padding()
                .formFieldBackground(isError: status == .insufficientVault)

            if status == .insufficientVault {
                Text("Insufficient funds in Team Vault.")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if let priceUSD {
                Text("≈ \(Money.sol(usd: priceUSD), format: .number.precision(.fractionLength(4))) SOL")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
        }
    }

    private var dueDateField: some View {
        FormSection(label: "Due Date") {
            DatePicker("", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.compact)
                .labelsHidden()
                .colorScheme(.dark)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .formFieldBackground(isError: false)
        }
    }

    private var buttons: some View {
        HStack(spacing: 15) {
            Button { dismiss() } label: {
                Text("Cancel")
                    .foregroundStyle(.white)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            }

            Button { publish() } label: {
                HStack {
                    if status == .saving { ProgressView().tint(.white) }
                    Text(status == .saving ? "Publishing..." : "Publish Task")
                        .bold()
                }
                .foregroundStyle(.white)
                .padding()
                .frame(maxWidth: .infinity)
                .background(canPublish ? .green : .green.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
            }
            .disabled(!canPublish)
        }
    }

    private func publish() {
        let price = priceUSD ?? 0
        status = .saving
        Task {
            switch await viewModel.publishTask(title: title, priceUSD: price, dueDate: dueDate) {
            case .insufficientVault:
                status = .insufficientVault
            case .published, .failed:
                // A failed create closes the sheet too, as before; the status line reports it.
                dismiss()
            }
        }
    }
}

private struct FormSection<Content: View>: View {
    let label: String
    let content: Content

    init(label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.caption).foregroundStyle(.gray)
            content
        }
    }
}

private extension View {
    func formFieldBackground(isError: Bool) -> some View {
        background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isError ? .red : .white.opacity(0.1), lineWidth: 1))
    }
}
