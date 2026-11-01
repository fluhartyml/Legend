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

import CoreLocation
import SwiftUI
#if os(iOS)
import CoreLocationUI
#endif

struct ZipCodeScreen: View {
    @EnvironmentObject private var session: Session
    @StateObject private var finder = ZipFinder()
    @State private var five = ""
    @State private var four = ""
    @State private var working = false
    @State private var note: String?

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
            } header: {
                Text("Your ZIP code").font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
            } footer: {
                #if os(iOS)
                Text("Type it, or tap Current Location once to fill it in. Legend keeps only the ZIP, never where you are. The four after the dash are optional.")
                    .font(AppFont.body)
                #else
                Text("Legend keeps only the ZIP. The four after the dash are optional.").font(AppFont.body)
                #endif
            }
            Section {
                Button { Task { await save(zip) } } label: {
                    HStack {
                        Text("Save ZIP Code").font(AppFont.bodyBold)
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
                Text(finder.problem ?? note ?? "The Sysop can group users by ZIP into conferences.").font(AppFont.body)
            }
        }
        .onAppear {
            let saved = session.me?.zip ?? ""
            five = String(saved.prefix(5))
            four = saved.count == 10 ? String(saved.suffix(4)) : ""
        }
        .onChange(of: finder.found) { _, found in
            guard let found else { return }
            five = String(found.prefix(5))
            note = "Filled in from your location. Save to keep it."
        }
    }

    private func save(_ value: String?) async {
        working = true
        note = nil
        do {
            try await session.setZip(value)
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
        manager.requestLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in await self.name(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.finding = false
            self.problem = "Couldn't read your location. You can type your ZIP instead."
        }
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
