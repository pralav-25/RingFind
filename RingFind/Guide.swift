import SwiftUI

struct Guide: View {
    @Environment(\.dismiss) private var dismiss
    @State private var direct = true
    private var name: String { direct ? "RingFind Direct" : "RingFind" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Picker("Search mode", selection: $direct) {
                        Text("Direct").tag(true)
                        Text("Manual").tag(false)
                    }.pickerStyle(.segmented)
                    VStack(alignment: .leading, spacing: 7) {
                        Label(direct ? "Search the screen" : "Choose an area",
                              systemImage: direct ? "viewfinder" : "hand.draw")
                            .font(.headline).foregroundStyle(Color.accentColor)
                        Text(direct
                             ? "After you approve once, each hold sends the entire screenshot to Google Lens, including visible notifications."
                             : "Pick RingFind from the share sheet, then circle an item. Lifting your finger sends the framed area to Google Lens.")
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        step(1, "Add the shortcut", "Save to Files, open the saved shortcut and tap Add Shortcut.")
                        if let url = Bundle.main.url(forResource: name, withExtension: "shortcut") {
                            ShareLink(item: url) {
                                Label("Save " + name, systemImage: "square.and.arrow.down")
                            }.buttonStyle(PillStyle())
                        }
                        step(2, "Check the actions", direct
                             ? "In Shortcuts, check that Take Screenshot feeds into Share with Apps. Select RingFind as the destination."
                             : "In Shortcuts, check that Take Screenshot feeds into Share.")
                        step(3, "Assign the button", "Go to Settings → Action Button → Shortcut and choose \(name).")
                        step(4, "Try it out", direct
                             ? "Hold the Action button on a nonprivate screen. Review the preview before allowing automatic uploads. Swipe down from the handle to close."
                             : "Hold the Action button, then choose RingFind in the actions list below the apps.")
                    }
                    Divider()
                    Label("No Action button? Use Settings → Accessibility → Touch → Back Tap and choose \(name).", systemImage: "hand.tap")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 500, alignment: .leading).padding(22)
            }
            .navigationTitle("Action button")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Image(systemName: "checkmark") }.accessibilityLabel("Done") }
            }
        }
    }

    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Text("\(number)").font(.subheadline.bold()).foregroundStyle(Color.accentColor)
                .frame(width: 30, height: 30).background(Color.accentColor.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }.accessibilityElement(children: .combine)
    }
}

struct SharingGuide: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    entry("crop", "Photos and manual search",
                          "When you lift your finger, Google Lens receives the rectangle around your selection, including its corners. Send full image shares the whole picture.")
                    entry("viewfinder", "RingFind Direct",
                          "After one approval, Google Lens receives each full screenshot or photo you share with Direct. Avoid sensitive screens and visible notifications.")
                    entry("gearshape", "Stop automatic uploads",
                          "In Direct results, open the gear and choose Turn off automatic uploads. You can also unassign the shortcut in Settings → Action Button.")
                    entry("lock", "On your iPhone",
                          "RingFind doesn’t save screenshots to Photos or keep a search history. Google processes the images you send.")
                }
                .frame(maxWidth: 500, alignment: .leading).padding(22)
            }
            .navigationTitle("Privacy and sharing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Image(systemName: "checkmark") }.accessibilityLabel("Done") }
            }
        }
    }

    private func entry(_ icon: String, _ title: String, _ copy: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: icon).font(.headline).foregroundStyle(Color.accentColor)
            Text(copy).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }
}
