import SwiftUI

struct DonateView: View {
    @Environment(\.dismiss) private var dismiss

    private static let paypalBase = "https://paypal.me/resopath"
    private static let websiteURL = URL(string: "https://www.scifi-and-beyond.com")!

    private static let amounts: [(label: String, value: String)] = [
        ("2 EUR", "2EUR"),
        ("5 EUR", "5EUR"),
        ("10 EUR", "10EUR"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            VStack(alignment: .leading, spacing: 8) {
                Text("If you find this app useful, consider supporting its development with a small donation.")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    ForEach(Self.amounts, id: \.value) { amount in
                        Link(destination: URL(string: "\(Self.paypalBase)/\(amount.value)")!) {
                            Text(amount.label)
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("All proceeds are used exclusively to fund the continued development of this app and")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Link("scifi-and-beyond.com", destination: Self.websiteURL)
                        .font(.caption)
                }

                Text("Donations are voluntary and non-refundable. This is not a commercial transaction. No goods or services are provided in return. Donations may not be tax-deductible.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    private var header: some View {
        HStack {
            Text("Support This Project")
                .font(.title3.weight(.semibold))
            Spacer()
            Button("Done") { dismiss() }
                .keyboardShortcut(.defaultAction)
        }
    }
}

#Preview {
    DonateView()
}
