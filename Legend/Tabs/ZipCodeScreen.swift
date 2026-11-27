//
//  ZipCodeScreen.swift
//  Legend
//
//  Profile → ZIP Code: your 5-digit ZIP, typed, or (iPhone and iPad) read once from where you are.
//  REM: his words, 2026-11-01: "can geolocation ask specifically for your Zip code that one time without keeping
//  geolocation access of the user because i dont want to 'follow' them or have location activitys". Apple's
//  LocationButton gives the location ONCE, with no standing permission; Legend turns it into a ZIP and keeps only that.
//  REM: his: "mac is not dependable … the user can type their zip code on the mac" · "the plus 4 is too precise anyways"
//  · "the 4 digit extended number is optional probably never asked with the exception of offering a dash with four
//  spaces". So: five digits, then an optional dash and four blanks nobody is asked to fill.
// REM: his words (Legend 175 TestFlight, LF-002/004/005/006): "Find legend and replace with rep crew accountability" · "Adjust the nomenclature from bbs to rep crew acountability" · "if i say sysop that is interchangable with head coach and co sysop is interchangable with coach" · say users, never callers. Wording only; code names stay.

import CoreLocation
import SwiftUI
#if os(iOS)
import CoreLocationUI
#endif

struct ZipCodeScreen: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @StateObject private var finder = ZipFinder()
    @State private var five = ""
    @State private var four = ""
    @State private var working = false
    @State private var note: String?
    /// Blueprint 5.4 (D-009): the place a five-digit ZIP names, shown so the person can confirm it. Never saved.
    @State private var place: String?
    @State private var lookedUp = false

    private var zip: String? {
        guard five.count == 5 else { return nil }
        return four.count == 4 ? "\(five)-\(four)" : five
    }

    var body: some View {
        MenuFrame(page: "ZIP Code") {
            Section {
                HStack(spacing: 8) {
                    TextField("ZIP", text: $five)
                        .font(AppFont.heading).monospacedDigit()
                        .phoneKeyboard(.numberPad)
                        // REM: his "yes add it" (2026-11-02): the keyboard offers your own ZIP from your contact card.
                        .textContentType(.postalCode)
                        .frame(maxWidth: 110)
                        .onChange(of: five) { _, new in five = String(new.filter(\.isNumber).prefix(5)) }
                    Text("-").font(AppFont.heading)
                    TextField("____", text: $four)
                        .font(AppFont.heading).monospacedDigit()
                        .phoneKeyboard(.numberPad)
                        .frame(maxWidth: 90)
                        .onChange(of: four) { _, new in four = String(new.filter(\.isNumber).prefix(4)) }
                }
                #if os(iOS)
                LocationButton(.currentLocation) { finder.find() }
                    .font(AppFont.body)
                    .labelStyle(.titleAndIcon)
                    .symbolVariant(.fill)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .disabled(finder.finding)
                #endif
                if finder.finding { ProgressView() }
                // Blueprint 5.4: show the place found; Confirm saves only the ZIP. Michael 2026-10-26: "zip codes would
                // also sort crew members to closer 'tribes'". No exact location is kept, and the place name isn't saved.
                if five.count == 5 {
                    if let place {
                        Label(place, systemImage: "mappin.and.ellipse").font(AppFont.bodyBold)
                            .accessibilityIdentifier("zipPlace")
                    } else if lookedUp {
                        Text("Couldn't find a place for that ZIP. Check the numbers.").font(AppFont.body).foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                    }
                }
            } header: {
                Text("Your ZIP code").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                #if os(iOS)
                Text("Type it, or tap Current Location once to fill it in. Rep Crew Accountability keeps only the ZIP, never where you are. The four after the dash are optional.")
                    .font(AppFont.body)
                #else
                Text("Rep Crew Accountability keeps only the ZIP. The four after the dash are optional.").font(AppFont.body)
                #endif
            }
            Section {
                Button { Task { await save(zip) } } label: {
                    HStack {
                        Text(place != nil ? "Confirm ZIP Code" : "Save ZIP Code").font(AppFont.bodyBold)
                        Spacer()
                        if working { ProgressView() }
                    }
                }
                .disabled(working || zip == nil || zip == session.me?.zip)
                if session.me?.zip != nil {
                    Button { Task { await save(nil) } } label: {
                        Text("Remove My ZIP Code").font(AppFont.body)
                    }
                    .disabled(working)
                }
            } footer: {
                Text(finder.problem ?? note ?? "The head coach can put crew members in groups by ZIP.").font(AppFont.body)
            }
        }
        .task(id: five) {
            place = nil
            lookedUp = false
            guard five.count == 5 else { return }
            try? await Task.sleep(for: .milliseconds(400))   // wait for typing to settle
            guard !Task.isCancelled else { return }
            place = await ZipFinder.place(for: five)
            lookedUp = true
        }
        .onAppear {
            let saved = session.me?.zip ?? ""
            five = String(saved.prefix(5))
            four = saved.count == 10 ? String(saved.suffix(4)) : ""
        }
        .onChange(of: finder.found) { _, found in
            guard let found else { return }
            five = String(found.prefix(5))
            four = ""
            // REM: his feedback, build 56 (2026-11-02): "After the zip code was filled why did I have to press save
            // zipcode? Why didn't it save automatically by saying zipcode saved and automatically < ?" A ZIP read
            // from location saves itself, says so, and goes back. A typed ZIP still uses Save ZIP Code.
            Task {
                await save(five, fromLocation: true)
                guard note == "Saved." else { return }
                note = "ZIP code saved."
                try? await Task.sleep(for: .seconds(1.2))
                dismiss()
            }
        }
    }

    private func save(_ value: String?, fromLocation: Bool = false) async {
        working = true
        note = nil
        do {
            try await session.setZip(value, fromLocation: fromLocation)
            note = value == nil ? "Removed." : "Saved."
            if value == nil { five = ""; four = "" }
        } catch {
            note = Board.explain(error)
        }
        working = false
    }
}

/// Reads the location once (after the LocationButton tap) and turns it into a ZIP. Nothing is kept but the ZIP.
@MainActor
final class ZipFinder: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var found: String?
    @Published private(set) var finding = false
    @Published private(set) var problem: String?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        // REM: a ZIP doesn't need GPS precision; the coarsest reading that names a ZIP is enough.
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func find() {
        finding = true
        problem = nil
        // REM: his feedback, build 56 (2026-11-02): "When i tapped location it asked location permission i approved
        // and it cleared my screen but the zip code did not populate until i presented location again it should have
        // done that with one tap of location". The first tap's reading was asked for before the permission answer
        // came back and got lost; now it waits for the answer, then reads.
        switch manager.authorizationStatus {
        case .notDetermined: waitingForPermission = true
        default: manager.requestLocation()
        }
    }

    private var waitingForPermission = false

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard self.waitingForPermission else { return }
            switch self.manager.authorizationStatus {
            case .notDetermined: return
            case .authorizedWhenInUse, .authorizedAlways:
                self.waitingForPermission = false
                self.manager.requestLocation()
            default:
                self.waitingForPermission = false
                self.finding = false
                self.problem = "Location wasn't allowed. You can type your ZIP instead."
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in await self.name(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            // While the permission question is still up, a failure is only "not yet": wait for the answer.
            if self.waitingForPermission { return }
            self.finding = false
            self.problem = "Couldn't read your location. You can type your ZIP instead."
        }
    }

    /// Blueprint 5.4: the town and state a five-digit US ZIP names ("Cincinnati, OH"), or nil. Apple's geocoder.
    /// REM: "from memory, not tested yet" per the 2026-10-26 thread: an answer whose ZIP doesn't match is thrown out,
    /// REM: so a near miss never shows the wrong town.
    static func place(for zip: String) async -> String? {
        guard let mark = try? await CLGeocoder().geocodeAddressString("\(zip), United States").first else { return nil }
        if let found = mark.postalCode, !found.hasPrefix(zip) { return nil }
        let parts = [mark.locality, mark.administrativeArea].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    private func name(_ location: CLLocation) async {
        defer { finding = false }
        let zip = try? await CLGeocoder().reverseGeocodeLocation(location).first?.postalCode
        // REM: Apple's answer may be 5 digits or more; only the first 5 are used (his "the plus 4 is too precise").
        if let zip, zip.count >= 5 {
            found = String(zip.filter(\.isNumber).prefix(5))
        } else {
            problem = "Couldn't find a ZIP for where you are. You can type it instead."
        }
    }
}
