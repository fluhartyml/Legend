//
//  ContactCards.swift
//  Legend
//
//  Save someone to your contacts as one card, and invite one person to a challenge from your contacts.
//
//  REM: amber 257 (checklist #47, Rep Crew 0154be9), settled 2026-11-08: Rep Crew's features merge into Legend, "legend
//  REM: bbs is the tie breaker". His Rep Crew words, 2026-10-23: "export … to apple contacts" · "i want it to be one contact
//  REM: and not all contacts".
//  REM: Save: one card holding only what they chose to show (handle, real name, Show my email, the FaceTime/iMessage
//  REM: address, their picture), shared as a vCard so the system shows it to add. Claude's call over Rep Crew's
//  REM: CNContactViewController: a vCard needs no Contacts access, so there's no new permission to ask for or to put
//  REM: under Settings (his settings_can_always_take_back_a_permission rule), and it works on the Mac too.
//  REM: Invite: Apple's contact picker hands the app only the one phone number or email picked, and asks for no
//  REM: permission. Then Messages (a number) or Mail (an email) opens with the invite. iPhone and iPad.
//  REM: Apple TV has no Contacts framework, so none of this is on tvOS.
//

#if !os(tvOS)
import Contacts
import ImageIO
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import ContactsUI
import MessageUI
import UIKit
#endif

/// One caller as a vCard.
struct ContactCard: Transferable {
    let caller: Caller
    let picture: CGImage?

    var fileName: String {
        let name = caller.handle.trimmingCharacters(in: .whitespacesAndNewlines)
        return (name.isEmpty ? "Contact" : name) + ".vcf"
    }

    func vCard() -> Data {
        let card = CNMutableContact()
        let real = caller.publicRealName.trimmingCharacters(in: .whitespacesAndNewlines)
        if real.isEmpty {
            card.givenName = caller.handle
        } else {
            var parts = real.split(separator: " ").map(String.init)
            card.familyName = parts.count > 1 ? parts.removeLast() : ""
            card.givenName = parts.joined(separator: " ")
            card.nickname = caller.handle
        }
        var emails: [String] = []
        if let email = caller.publicEmail?.trimmingCharacters(in: .whitespaces), !email.isEmpty { emails.append(email) }
        if let address = caller.contactAddress?.trimmingCharacters(in: .whitespaces), !address.isEmpty {
            if address.contains("@") {
                if !emails.contains(address) { emails.append(address) }
            } else {
                card.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: address))]
            }
        }
        card.emailAddresses = emails.map { CNLabeledValue(label: CNLabelHome, value: $0 as NSString) }
        if let picture { card.imageData = Self.jpeg(picture) }
        return (try? CNContactVCardSerialization.data(with: [card])) ?? Data()
    }

    /// The picture as JPEG, for the card.
    static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(target) ? data as Data : nil
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .vCard) { card in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(card.fileName)
            try card.vCard().write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

/// Save to Contacts, on another caller's page.
struct SaveContactButton: View {
    @ObservedObject private var pictures = CallerPictures.shared
    let caller: Caller

    var body: some View {
        Section {
            ShareLink(item: ContactCard(caller: caller, picture: pictures.avatars[caller.id]),
                      preview: SharePreview(caller.handle, image: Image(systemName: "person.crop.circle"))) {
                Label("Save to Contacts", systemImage: "person.crop.circle.badge.plus").font(AppFont.bodyBold)
            }
            .tint(ButtonBlue.text)
            .accessibilityIdentifier("saveContact")
        } footer: {
            Text("One card with only what \(caller.handle) shows on \(Client.place).").font(AppFont.body)
        }
    }
}

#if os(iOS)
/// Pick one person from your contacts, then Messages or Mail opens with the invite.
@MainActor
final class InvitePresenter: NSObject, CNContactPickerDelegate, MFMessageComposeViewControllerDelegate {
    static let shared = InvitePresenter()
    private var text = ""
    private var subject = ""

    private static func topScreen() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    func invite(text: String, subject: String) {
        guard let top = Self.topScreen() else { return }
        self.text = text
        self.subject = subject
        let canText = MFMessageComposeViewController.canSendText()
        let picker = CNContactPickerViewController()
        picker.delegate = self
        picker.displayedPropertyKeys = canText ? [CNContactPhoneNumbersKey, CNContactEmailAddressesKey] : [CNContactEmailAddressesKey]
        picker.predicateForEnablingContact = canText
            ? NSPredicate(format: "phoneNumbers.@count > 0 OR emailAddresses.@count > 0")
            : NSPredicate(format: "emailAddresses.@count > 0")
        top.present(picker, animated: true)
    }

    nonisolated func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
        let phone = (contactProperty.value as? CNPhoneNumber)?.stringValue
        let email = contactProperty.value as? String
        // The picker closes itself after a pick; Messages waits until it's gone.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.6))
            if let phone { self.message(to: phone) } else if let email { self.mail(to: email) }
        }
    }

    private func message(to phone: String) {
        guard MFMessageComposeViewController.canSendText(), let top = Self.topScreen() else { return }
        let compose = MFMessageComposeViewController()
        compose.recipients = [phone]
        compose.body = text
        compose.messageComposeDelegate = self
        top.present(compose, animated: true)
    }

    /// Whatever mail app this device uses opens, addressed.
    private func mail(to address: String) {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = address
        parts.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: text)]
        if let url = parts.url { UIApplication.shared.open(url) }
    }

    nonisolated func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
        Task { @MainActor in controller.dismiss(animated: true) }
    }
}
#endif
#endif
