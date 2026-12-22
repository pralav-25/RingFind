import SwiftUI

struct Guide: View {
    @Environment(\.dismiss) private var dismiss

    @State private var direct = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    Text("Search with the Action button").font(.largeTitle.bold()).tracking(-1)
                    Picker("Search mode", selection: $direct) {
                        Text("Direct").tag(true)
                        Text("Manual").tag(false)
                    }.pickerStyle(.segmented)
                    if direct {
                        Text("One hold sends the full screenshot to Google Lens, including any visible messages or notifications. You approve this once on first use.")
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Choose what to send each time. You can share the full image or draw around just one item.")
                    }
                    step(1, "Add the shortcut", "Save the file to Files, open it there and tap Add Shortcut. Check the actions in Shortcuts before using it.")
                    if let url = Bundle.main.url(forResource: direct ? "RingFind Direct" : "RingFind", withExtension: "shortcut") {
                        ShareLink(item: url) {
                            Label(direct ? "Save RingFind Direct" : "Save RingFind", systemImage: "square.and.arrow.down")
                        }.buttonStyle(PillStyle())
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Take Screenshot", systemImage: "camera.viewfinder")
                        Image(systemName: "arrow.down").font(.footnote).foregroundStyle(.secondary)
                        Label(direct ? "Share with Apps → RingFind" : "Share", systemImage: "square.and.arrow.up")
                    }
                    .font(.body.weight(.medium))
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Ink.panel, in: RoundedRectangle(cornerRadius: 18))
                    if direct {
                        Text("Select RingFind in Share with Apps if the destination is empty. If iOS doesn’t offer it, use the Manual shortcut.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    step(2, "Assign the Action button", direct
                         ? "In Settings → Action Button, choose Shortcut → RingFind Direct."
                         : "In Settings → Action Button, choose Shortcut → RingFind.")
                    Text("This changes the current assignment. Without an Action button, try Settings → Accessibility → Touch → Back Tap.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if direct {
                        step(3, "Approve the first search", "Hold the button on a screen with nothing private. Review any iOS prompts. In RingFind Direct, tap Allow and send full image. This also covers pictures shared to RingFind Direct manually.")
                        step(4, "Hold to search", "Future runs send the screenshot immediately. Use the controls Google provides, then swipe down or tap ×. Google may show a verification page.")
                        step(5, "Turn it off", "Use the gear on the results sheet to turn off automatic uploads. To stop the shortcut without another search, change your Action button assignment.")
                    } else {
                        step(3, "Hold, then tap RingFind", "Choose the RingFind action in the share sheet. Draw around an item to send the framed crop when you lift, or use the full-image button.")
                        step(4, "Swipe down to finish", "Pull down from the results handle or tap ×. Tap the crop icon to try a different selection.")
                    }
                    Button("Done") { dismiss() }.buttonStyle(PillStyle())
                }.padding(22).frame(maxWidth: 540)
            }
            .background(Ink.background)
            .navigationTitle("Setup").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }.tint(Ink.mint)
    }
    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(String(number)).font(.subheadline.bold()).foregroundStyle(Ink.background)
                .frame(width: 27, height: 27).background(Ink.mint, in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(detail).font(.body).foregroundStyle(.secondary)
            }.fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }
}
