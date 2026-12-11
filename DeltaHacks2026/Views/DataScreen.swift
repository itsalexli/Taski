import SwiftUI

/// Party analytics. All values are demo constants, so there is no ViewModel.
struct DataScreen: View {
    private let partyMembers = [
        PartyMember(name: "Jeff", tasksCompleted: 12, moneyEarned: Decimal(units: 145_075, scale: 2)),
        PartyMember(name: "Liyu", tasksCompleted: 8, moneyEarned: Decimal(units: 98_050, scale: 2)),
        PartyMember(name: "Timothy", tasksCompleted: 15, moneyEarned: Decimal(units: 189_025, scale: 2))
    ]

    private let stats = [
        PartyStat(title: "Tasks Completed", value: "35", icon: "checkmark.circle.fill"),
        PartyStat(title: "Amount Earned", value: "$4,321.50", icon: "dollarsign.circle.fill"),
        PartyStat(title: "Active Bids", value: "8", icon: "hand.raised.fill"),
        PartyStat(title: "Success Rate", value: "94%", icon: "chart.line.uptrend.xyaxis"),
        PartyStat(title: "Avg Task Value", value: "$123.47", icon: "chart.bar.fill"),
        PartyStat(title: "Total Hours", value: "127", icon: "clock.fill"),
        PartyStat(title: "Win Streak", value: "12", icon: "flame.fill"),
        PartyStat(title: "Response Time", value: "2.3h", icon: "timer")
    ]

    private let gridSpacing: CGFloat = 15
    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: 2)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(caption: "Analytics", title: "Party Stats")

            ScrollView {
                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 15) {
                        ForEach(partyMembers) { member in
                            PartyMemberCard(member: member)
                        }
                    }

                    VStack(alignment: .leading, spacing: 15) {
                        Text("Overall Statistics")
                            .font(.headline)
                            .foregroundStyle(.white)

                        LazyVGrid(columns: gridColumns, spacing: gridSpacing) {
                            ForEach(stats) { stat in
                                StatCard(stat: stat)
                            }
                        }
                    }
                }
                .padding(.horizontal, 25)
                .padding(.top, 10)

                TabBarSpacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 15)
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}

struct PartyMember: Identifiable {
    let id = UUID()
    let name: String
    let tasksCompleted: Int
    let moneyEarned: Decimal
}

struct PartyStat: Identifiable {
    var id: String { title }
    let title: String
    let value: String
    let icon: String
}

private struct PartyMemberCard: View {
    let member: PartyMember

    var body: some View {
        HStack(spacing: 15) {
            avatar

            VStack(alignment: .leading, spacing: 8) {
                Text(member.name)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                HStack(spacing: 20) {
                    memberStat(label: "Tasks", icon: "checkmark.circle.fill", valueColor: .white) {
                        Text(member.tasksCompleted, format: .number)
                    }
                    memberStat(label: "Earned", icon: "dollarsign.circle.fill", valueColor: .green) {
                        Text(member.moneyEarned.formatted(.usd))
                    }
                }
            }

            Spacer()
        }
        .padding(15)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(
                            LinearGradient(colors: [.white.opacity(0.3), .clear], startPoint: .leading, endPoint: .trailing),
                            lineWidth: 1
                        )
                )
        )
        .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [.green.opacity(0.6), .mint.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 70, height: 70)
            Text(String(member.name.prefix(1)))
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .overlay(Circle().stroke(.white.opacity(0.3), lineWidth: 2))
        .shadow(color: .green.opacity(0.3), radius: 8, x: 0, y: 4)
    }

    private func memberStat(label: String, icon: String, valueColor: Color, value: () -> Text) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(.green)
                value()
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(valueColor)
            }
        }
    }
}

private struct StatCard: View {
    let stat: PartyStat

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: stat.icon)
                    .font(.system(size: 20))
                    .foregroundStyle(.green)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(stat.value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(stat.title)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(15)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.3), lineWidth: 1))
        )
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
}

#Preview {
    DataScreen()
}
