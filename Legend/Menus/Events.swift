//
//  Events.swift
//  Legend
//
//  Users Menu → Events: the board's bulletin board of events and Get-Togethers, brought over from Rep Crew's Events.swift.
//  REM: his feedback, build 57 (2026-11-02, as navyd1ver): Events "not functional" → "bring events over".
//  REM: Rep Crew, his idea 2026-10-24: events "like on a grocery store bulletin board and interested crew members could put
//  in their apple calendars". Get-Togethers (2026-10-29): a place picked from Apple Maps (no location permission; nothing
//  about where you are is read), a map with Directions, and Going / Not Going.
//  REM: Add to Calendar uses Apple's own event editor (iPhone/iPad), so Legend never asks for calendar access.
//  Posting: Security Levels → Post Events (11). Your own: edit or delete. Others': moderators take them down.
//  Posters: REM 11-28 his "Bring everything from repcrew accountability over" — an event can carry a poster, from Photos or
//  from the Media Library (Crew Media, My Media, Clip Art). Rep Crew's idea, Legend's own Apple-standard pickers.

import MapKit
import PhotosUI
import SwiftUI
#if os(iOS)
import EventKit
import EventKitUI
#endif

struct EventsBoard: View {
    @EnvironmentObject private var session: Session
    @State private var events: [Board.BoardEvent]?
    @State private var problem: String?
    @State private var posting = false

    var body: some View {
        MenuFrame(page: "Events") {
            #if !os(tvOS)
            if session.can(.postEvents) {
                Section {
                    Button { posting = true } label: { MenuRow(title: "Post an Event", icon: "plus.circle.fill") }
                }
            }
            #endif
            if let events {
                let upcoming = events.filter { !$0.isPast }
                let past = events.filter(\.isPast).reversed()
                Section {
                    if upcoming.isEmpty { EmptyLine("Nothing coming up.", icon: "calendar") }
                    ForEach(upcoming) { event in link(event) }
                } header: { header("Coming up") }
                if !past.isEmpty {
                    Section {
                        ForEach(Array(past)) { event in link(event) }
                    } header: { header("Past") }
                }
            } else if problem == nil {
                Section { ProgressView() }
            }
            if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
        }
        .refreshable { await load() }
        .task { await load() }
        #if !os(tvOS)
        .sheet(isPresented: $posting, onDismiss: { Task { await load() } }) {
            PostEventView(editing: nil).environmentObject(session)
        }
        #endif
    }

    private func link(_ event: Board.BoardEvent) -> some View {
        NavigationLink { EventDetail(event: event) { Task { await load() } } } label: {
            HStack(spacing: 12) {
                if let poster = event.details.poster {
                    MediaThumb(id: poster).frame(width: 56, height: 56).accessibilityHidden(true)
                } else {
                    Image(systemName: event.details.getTogether ? "person.3.fill" : "calendar")
                        .font(AppFont.heading).frame(width: 30)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.details.title).font(AppFont.bodyBold)
                    Text(EventDetail.whenText(event.details)).font(AppFont.body).foregroundStyle(.secondary)
                    if !event.details.location.isEmpty {
                        Text(event.details.location).font(AppFont.body).foregroundStyle(.secondary)
                    }
                }
            }
            .opacity(event.isPast ? 0.6 : 1)
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(AppFont.bodyBold).foregroundStyle(.primary).textCase(nil)
    }

    private func load() async {
        guard let key = session.myKey else { return }
        do {
            events = try await Board.events(myKey: key).filter { !session.hidden.contains($0.author) }
            problem = nil
        } catch {
            problem = Board.explain(error)
        }
    }
}

struct EventDetail: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    let event: Board.BoardEvent
    let changed: () -> Void
    @State private var rsvps: [Board.RSVP] = []
    @State private var note: String?
    @State private var working = false
    @State private var editing = false
    @State private var addingToCalendar = false
    @State private var confirmingRemove = false

    private var isMine: Bool { event.author == session.myKey }
    private var myAnswer: Bool? { rsvps.first { $0.member == session.myKey }?.going }

    /// "Sat, Nov 7 · 9:00 – 11:00 AM", or both dates when it runs past one day.
    static func whenText(_ d: Board.EventDetails) -> String {
        if Calendar.current.isDate(d.startsAt, inSameDayAs: d.endsAt) {
            return d.startsAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) + " · "
                + (d.startsAt..<max(d.endsAt, d.startsAt)).formatted(.interval.hour().minute())
        }
        return d.startsAt.formatted(date: .abbreviated, time: .shortened) + " – " + d.endsAt.formatted(date: .abbreviated, time: .shortened)
    }

    var body: some View {
        MenuFrame(page: event.details.getTogether ? "Get-Together" : "Event") {
            if let poster = event.details.poster {
                Section {
                    MediaThumb(id: poster).frame(maxWidth: .infinity, minHeight: 240, maxHeight: 420)
                        .listRowInsets(EdgeInsets())
                        .accessibilityLabel("Poster for \(event.details.title)")
                }
            }
            Section {
                Text(event.details.title).font(AppFont.title).fixedSize(horizontal: false, vertical: true)
                Label(Self.whenText(event.details), systemImage: "calendar").font(AppFont.body)
                if !event.details.location.isEmpty {
                    Label(event.details.location, systemImage: "mappin.and.ellipse").font(AppFont.body)
                }
                Text("Posted by \(isMine ? "you" : event.handle)").font(AppFont.body).foregroundStyle(.secondary)
            }
            if let lat = event.details.latitude, let lon = event.details.longitude {
                let coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
                Section {
                    Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 800, longitudinalMeters: 800))) {
                        Marker(event.details.location.isEmpty ? event.details.title : event.details.location, coordinate: coordinate)
                    }
                    .frame(height: 220)
                    .listRowInsets(EdgeInsets())
                    .accessibilityLabel("Map of \(event.details.location)")
                    #if !os(tvOS)
                    Button { directions(coordinate) } label: {
                        Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill").font(AppFont.bodyBold)
                    }
                    #endif
                }
            }
            if event.details.getTogether { rsvpSection }
            if !event.details.notes.isEmpty {
                Section {
                    Text(event.details.notes).font(AppFont.body).fixedSize(horizontal: false, vertical: true)
                } header: { Text("Details").font(AppFont.bodyBold).textCase(nil) }
            }
            #if os(iOS)
            if !event.isPast {
                Section {
                    Button { addingToCalendar = true } label: {
                        Label("Add to Calendar", systemImage: "calendar.badge.plus").font(AppFont.bodyBold)
                    }
                } footer: {
                    Text("You pick the calendar and can change anything before you add it.").font(AppFont.body)
                }
            }
            #endif
            if isMine || session.can(.moderateMedia) {
                Section {
                    #if !os(tvOS)
                    if isMine {
                        Button { editing = true } label: { Label("Edit Event", systemImage: "pencil").font(AppFont.bodyBold) }
                    }
                    #endif
                    Button(role: .destructive) { confirmingRemove = true } label: {
                        Label { Text(isMine ? "Delete Event" : "Take Down Event") } icon: { Image(systemName: "trash").foregroundStyle(.red) }
                            .font(AppFont.bodyBold)
                    }
                    .disabled(working)
                }
            }
            if let note { Section { Text(note).font(AppFont.body) } }
        }
        .task { if event.details.getTogether { await loadRSVPs() } }
        #if !os(tvOS)
        .sheet(isPresented: $editing) {
            PostEventView(editing: event) { changed(); dismiss() }.environmentObject(session)
        }
        #endif
        #if os(iOS)
        .sheet(isPresented: $addingToCalendar) {
            CalendarEventEditor(details: event.details) { added in
                addingToCalendar = false
                if added { note = "Added to your calendar." }
            }
            .ignoresSafeArea()
        }
        #endif
        .confirmationDialog(isMine ? "Delete this event?" : "Take this event down for everyone?", isPresented: $confirmingRemove,
                            titleVisibility: .visible) {
            Button(isMine ? "Delete Event" : "Take Down Event", role: .destructive) { Task { await remove() } }
        }
    }

    @ViewBuilder private var rsvpSection: some View {
        let going = rsvps.filter(\.going)
        Section {
            if !event.isPast {
                Button { Task { await answer(true) } } label: {
                    Label("Going", systemImage: myAnswer == true ? "checkmark.circle.fill" : "circle").font(AppFont.bodyBold)
                }
                .disabled(working)
                Button { Task { await answer(false) } } label: {
                    Label("Not Going", systemImage: myAnswer == false ? "xmark.circle.fill" : "circle").font(AppFont.bodyBold)
                }
                .disabled(working)
            }
            if going.isEmpty {
                EmptyLine("No one has said they're going yet.", icon: "person.badge.clock")
            }
            ForEach(going) { person in
                HStack(spacing: 10) {
                    CallerAvatar(key: person.member, size: 32)
                    Text(person.member == session.myKey ? "You" : person.handle).font(AppFont.body)
                }
            }
        } header: {
            Text(going.isEmpty ? "Who's coming" : "Who's coming · \(going.count)").font(AppFont.bodyBold).textCase(nil)
        } footer: {
            Text("Your answer shows to everyone who opens this Get-Together. You can change it any time.").font(AppFont.body)
        }
    }

    private func loadRSVPs() async {
        guard let key = session.myKey else { return }
        rsvps = ((try? await Board.rsvps(for: event.id, myKey: key)) ?? []).filter { !session.hidden.contains($0.member) }
    }

    private func answer(_ going: Bool) async {
        guard let key = session.myKey, let me = session.me else { return }
        working = true
        do {
            try await Board.setRSVP(going, for: event.id, handle: me.handle, myKey: key)
            session.log("%UN is \(going ? "going" : "not going") to \"\(event.details.title)\"")
            await loadRSVPs()
        } catch { note = Board.explain(error) }
        working = false
    }

    private func remove() async {
        guard let key = session.myKey else { return }
        working = true
        do {
            if isMine {
                try await Board.deleteEvent(event.id, poster: event.details.poster)
                session.log("%UN deleted their event \"\(event.details.title)\"")
            } else {
                try await Board.takeDown(event.id, true, myKey: key)
                session.log("%UN took down \(event.handle)'s event \"\(event.details.title)\"")
            }
            changed()
            dismiss()
        } catch { note = Board.explain(error) }
        working = false
    }

    #if !os(tvOS)
    private func directions(_ coordinate: CLLocationCoordinate2D) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = event.details.location.isEmpty ? event.details.title : event.details.location
        item.openInMaps()
    }
    #endif
}

#if os(iOS)
/// Apple's own Add Event screen, filled in. It runs outside the app, so it needs no calendar access.
private struct CalendarEventEditor: UIViewControllerRepresentable {
    let details: Board.EventDetails
    let finished: (Bool) -> Void
    private static let store = EKEventStore()

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let controller = EKEventEditViewController()
        controller.eventStore = Self.store
        let event = EKEvent(eventStore: Self.store)
        event.title = details.title
        event.startDate = details.startsAt
        event.endDate = details.endsAt
        event.location = details.location.isEmpty ? nil : details.location
        event.notes = details.notes.isEmpty ? nil : details.notes
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(finished: finished) }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let finished: (Bool) -> Void
        init(finished: @escaping (Bool) -> Void) { self.finished = finished }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            finished(action == .saved)
        }
    }
}
#endif

#if !os(tvOS)
/// Post or edit an event. A Get-Together picks its place from Apple Maps. (Apple TV reads events; it doesn't post them.)
struct PostEventView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    let editing: Board.BoardEvent?
    var saved: () -> Void = {}
    @State private var details = Board.EventDetails()
    @State private var working = false
    @State private var problem: String?
    @State private var searchingPlace = false
    /// A newly picked poster, not saved yet. `removingPoster` drops the saved one.
    @State private var posterData: Data?
    @State private var removingPoster = false
    @State private var posterPick: PhotosPickerItem?
    @State private var choosingMedia = false

    private var hasPoster: Bool { posterData != nil || (details.poster != nil && !removingPoster) }

    var body: some View {
        NavigationStack {
            Form {
                posterSection
                Section {
                    TextField("Title", text: $details.title).font(AppFont.body)
                    DatePicker("Starts", selection: $details.startsAt).font(AppFont.body)
                    DatePicker("Ends", selection: $details.endsAt, in: details.startsAt...).font(AppFont.body)
                }
                Section {
                    Toggle(isOn: $details.getTogether) { Text("Get-Together").font(AppFont.body) }
                    if details.getTogether {
                        Button { searchingPlace = true } label: {
                            Label(details.latitude == nil ? "Pick a Place from Maps" : "Change the Place", systemImage: "map").font(AppFont.bodyBold)
                        }
                    }
                    TextField("Place (optional)", text: $details.location).font(AppFont.body)
                } footer: {
                    Text("A Get-Together shows the place on a map and lets crew members say Going or Not Going.").font(AppFont.body)
                }
                Section {
                    TextField("Details (optional)", text: $details.notes, axis: .vertical).font(AppFont.body).lineLimit(3...10)
                }
                if let problem { Section { Text(problem).font(AppFont.body).foregroundStyle(.red) } }
            }
            .navigationTitle(editing == nil ? "Post an Event" : "Edit Event")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Post" : "Save") { Task { await post() } }
                        .disabled(working || details.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $searchingPlace) {
                PlaceSearch { item in
                    details.location = item.name ?? details.location
                    details.latitude = item.placemark.coordinate.latitude
                    details.longitude = item.placemark.coordinate.longitude
                }
            }
            .onAppear { if let editing { details = editing.details } }
            .onChange(of: posterPick) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    posterPick = nil
                    usePoster(data)
                }
            }
            .sheet(isPresented: $choosingMedia) {
                NavigationStack {
                    MediaLibraryScreen(page: "Choose a Poster", libraries: [.user, .clipArt]) { data in
                        choosingMedia = false
                        usePoster(data)
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { choosingMedia = false }.font(AppFont.body)
                        }
                    }
                }
                #if os(macOS)
                .frame(minWidth: 560, idealWidth: 640, minHeight: 560, idealHeight: 680)
                #endif
            }
        }
    }

    @ViewBuilder private var posterSection: some View {
        Section {
            if let posterData, let image = BoardImages.cgImage(from: posterData) {
                Image(decorative: image, scale: 1).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 260)
                    .accessibilityLabel("Poster")
            } else if let saved = details.poster, !removingPoster {
                MediaThumb(id: saved).frame(maxWidth: .infinity, minHeight: 160, maxHeight: 260)
                    .accessibilityLabel("Poster")
            }
            PhotosPicker(selection: $posterPick, matching: .images) {
                Label(hasPoster ? "Change Poster from Photos" : "Add Poster from Photos", systemImage: "photo.badge.plus")
                    .font(AppFont.bodyBold)
            }
            .disabled(working)
            Button { choosingMedia = true } label: {
                Label("Poster from Media Library", systemImage: "photo.stack").font(AppFont.bodyBold)
            }
            .disabled(working)
            if hasPoster {
                Button(role: .destructive) {
                    posterData = nil
                    removingPoster = details.poster != nil
                } label: {
                    Label { Text("Remove Poster") } icon: { Image(systemName: "trash").foregroundStyle(.red) }
                        .font(AppFont.bodyBold)
                }
                .disabled(working)
            }
        } header: {
            Text("Poster (optional)").font(AppFont.bodyBold).textCase(nil)
        } footer: {
            Text("A picture everyone sees on the event.").font(AppFont.body)
        }
    }

    private func usePoster(_ picked: Data?) {
        guard let picked, let data = BoardImages.prepared(picked) else {
            problem = "That file isn't a picture Rep Crew Accountability can read."
            return
        }
        problem = nil
        posterData = data
    }

    private func post() async {
        guard let key = session.myKey, let me = session.me else { return }
        working = true
        details.title = details.title.trimmingCharacters(in: .whitespaces)
        if details.endsAt < details.startsAt { details.endsAt = details.startsAt.addingTimeInterval(3_600) }
        let oldPoster = editing?.details.poster
        do {
            if let posterData {
                details.poster = try await Board.addPoster(posterData)
            } else if removingPoster {
                details.poster = nil
            }
            try await Board.saveEvent(id: editing?.id, details, handle: me.handle, myKey: key)
            // The old poster goes only after the event points at the new one (or none).
            if let oldPoster, oldPoster != details.poster { try? await Board.deleteMedia(oldPoster) }
            session.log(editing == nil ? "%UN posted an event: \"\(details.title)\"" : "%UN edited their event \"\(details.title)\"")
            saved()
            dismiss()
        } catch {
            // Nothing half-saved: a new poster the event never got to use is removed again.
            if let new = details.poster, new != oldPoster { try? await Board.deleteMedia(new) }
            details.poster = oldPoster
            problem = Board.explain(error)
        }
        working = false
    }
}

/// Search Apple Maps for a place. Nothing about where you are is read.
/// REM: ⛔ 11-28 his "yes fix 1 through 5" (HIG survey item 5): Apple's search bar (.searchable) with Apple Maps' live
/// REM: suggestions as you type (MKLocalSearchCompleter), the way Maps does it. (Was: a text box + a Search button.)
private struct PlaceSearch: View {
    @Environment(\.dismiss) private var dismiss
    let picked: (MKMapItem) -> Void
    @StateObject private var completer = PlaceCompleter()
    @State private var query = ""
    @State private var opening = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            List {
                if opening { ProgressView() }
                if let problem { Text(problem).font(AppFont.body).foregroundStyle(.red) }
                ForEach(completer.results, id: \.self) { result in
                    Button {
                        Task { await open(result) }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.title).font(AppFont.bodyBold)
                            if !result.subtitle.isEmpty { Text(result.subtitle).font(AppFont.body).foregroundStyle(.secondary) }
                        }
                    }
                    .disabled(opening)
                }
            }
            .overlay {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    ContentUnavailableView("Search for a Place", systemImage: "mappin.and.ellipse",
                                           description: Text("Type a place's name or address."))
                } else if completer.results.isEmpty && !opening {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, placement: Self.searchPlacement, prompt: "Place or address")
            .onChange(of: query) { _, text in problem = nil; completer.update(text) }
            .navigationTitle("Pick a Place")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    #if os(iOS)
    private static let searchPlacement = SearchFieldPlacement.navigationBarDrawer(displayMode: .always)
    #else
    private static let searchPlacement = SearchFieldPlacement.automatic
    #endif

    private func open(_ result: MKLocalSearchCompletion) async {
        opening = true
        defer { opening = false }
        let items = (try? await MKLocalSearch(request: MKLocalSearch.Request(completion: result)).start())?.mapItems ?? []
        if let item = items.first {
            picked(item); dismiss()
        } else {
            problem = "Apple Maps couldn't open that place. Try another."
        }
    }
}

/// Apple Maps' type-ahead suggestions for PlaceSearch.
@MainActor private final class PlaceCompleter: NSObject, ObservableObject, @preconcurrency MKLocalSearchCompleterDelegate {
    @Published private(set) var results: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func update(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { results = [] } else { completer.queryFragment = trimmed }
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { results = completer.results }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) { results = [] }
}
#endif
