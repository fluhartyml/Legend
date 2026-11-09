//
//  PictureViewer.swift
//  Legend
//
//  Tap someone's profile picture: it opens full size, look only. A screenshot, screen recording or AirPlay mirror
//  shows black where the picture is.
//
//  REM: amber 253 (checklist #43, Rep Crew ec6b9db), settled 2026-11-08: Rep Crew's features merge into Legend, "legend
//  REM: bbs is the tie breaker". His Rep Crew words, 2026-10-29: "if you tap the persons picture it should open up read
//  REM: only with screencpture disabled" · "the screenshot is blacked out like it is redacted" · "just the full sized the
//  REM: small circle is too small to be worth censoring". So the circle and banner stay as they were; only this is shielded.
//  REM: The blackout leans on how UIKit draws password fields (Apple has no public switch). If that layer can't be found,
//  REM: the picture stays hidden rather than showing unshielded: he asked for redacted, not best effort.
//  REM: iPhone, iPad and Apple TV only, Claude's call: on the Mac, a window's sharingType isn't honored by every capture
//  REM: path since macOS 15, so the Mac can't promise the blackout and doesn't offer the tap.
//  REM: The rest of Rep Crew's commit is already Legend's: the banner and picture are first on a profile (CallerHeader),
//  REM: and Find a Conference already lists and searches.
//

#if canImport(UIKit)
import SwiftUI
import UIKit

struct PictureViewer: View {
    @Environment(\.dismiss) private var dismiss
    let image: CGImage
    let name: String

    var body: some View {
        NavigationStack {
            ScreenshotShield {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
            } unavailable: {
                Text("This picture can't be shown on this version of the system.").font(AppFont.body).padding()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .navigationTitle(name)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.font(AppFont.bodyBold)
                        .accessibilityIdentifier("pictureDone")
                }
            }
        }
    }
}

/// Hosts SwiftUI content inside the layer UIKit uses for password fields, which screenshots, screen recordings and
/// AirPlay mirroring capture as black. `unavailable` shows if that layer can't be found.
struct ScreenshotShield<Content: View, Fallback: View>: View {
    @ViewBuilder let content: () -> Content
    @ViewBuilder let unavailable: () -> Fallback

    @State private var supported = ShieldView.isSupported

    var body: some View {
        if supported {
            ShieldView(content: content())
        } else {
            unavailable()
        }
    }

    private struct ShieldView: UIViewRepresentable {
        let content: Content

        /// The view a secure UITextField draws its text in; it's what capture leaves out.
        static func secureCanvas() -> UIView? {
            let field = UITextField()
            field.isSecureTextEntry = true
            field.layoutIfNeeded()
            return field.subviews.first ?? (field.layer.sublayers?.first?.delegate as? UIView)
        }

        static var isSupported: Bool { secureCanvas() != nil }

        func makeUIView(context: Context) -> UIView {
            let container = UIView()
            guard let canvas = Self.secureCanvas() else { return container }
            canvas.removeFromSuperview()
            canvas.subviews.forEach { $0.removeFromSuperview() }
            canvas.isUserInteractionEnabled = true
            canvas.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(canvas)
            let host = UIHostingController(rootView: content)
            host.view.backgroundColor = .clear
            host.view.translatesAutoresizingMaskIntoConstraints = false
            canvas.addSubview(host.view)
            context.coordinator.host = host
            NSLayoutConstraint.activate([
                canvas.topAnchor.constraint(equalTo: container.topAnchor),
                canvas.bottomAnchor.constraint(equalTo: container.bottomAnchor),
                canvas.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                canvas.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                host.view.topAnchor.constraint(equalTo: canvas.topAnchor),
                host.view.bottomAnchor.constraint(equalTo: canvas.bottomAnchor),
                host.view.leadingAnchor.constraint(equalTo: canvas.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: canvas.trailingAnchor),
            ])
            return container
        }

        func updateUIView(_ uiView: UIView, context: Context) {
            context.coordinator.host?.rootView = content
        }

        func makeCoordinator() -> Coordinator { Coordinator() }

        final class Coordinator {
            var host: UIHostingController<Content>?
        }
    }
}
#endif
