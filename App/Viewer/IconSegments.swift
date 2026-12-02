import AppKit
import SwiftUI

/// Segments showing only icons, sharing the width they're given equally,
/// with each segment's name as its tooltip. SwiftUI's segmented picker keeps
/// icon segments as narrow as the icons.
struct IconSegments<Value: Hashable>: NSViewRepresentable {
    struct Segment {
        let value: Value
        let name: String
        let symbol: String
    }

    let segments: [Segment]
    @Binding var selection: Value

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl()
        control.segmentCount = segments.count
        control.trackingMode = .selectOne
        control.segmentDistribution = .fillEqually
        control.target = context.coordinator
        control.action = #selector(Coordinator.changed(_:))
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        for (index, segment) in segments.enumerated() {
            control.setImage(
                NSImage(
                    systemSymbolName: segment.symbol,
                    accessibilityDescription: segment.name),
                forSegment: index)
            control.setToolTip(segment.name, forSegment: index)
        }
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.parent = self
        control.selectedSegment =
            segments.firstIndex { $0.value == selection } ?? -1
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor final class Coordinator: NSObject {
        var parent: IconSegments

        init(_ parent: IconSegments) {
            self.parent = parent
        }

        @objc func changed(_ control: NSSegmentedControl) {
            guard parent.segments.indices.contains(control.selectedSegment)
            else { return }
            parent.selection = parent.segments[control.selectedSegment].value
        }
    }
}
