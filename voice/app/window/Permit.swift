import AppKit
import AVFoundation
import Contacts
import CoreBluetooth
import CoreLocation
import EventKit
import Photos

/// Everything that macOS can allow this app, each by one name. The first three it cannot work without. The names are also for Claude, who can open
/// each of them when somebody asks for it. Turning it on is always up to the user, because macOS lets no app do that.
enum Permit: String, CaseIterable {
    case microphone, sound, apps, files, screen, contacts, calendar, reminders, photos, camera, location, bluetooth

    enum State { case on, off, notAsked }
    /// macOS asks for these by itself, and only once.
    static let small: [Permit] = [.contacts, .calendar, .reminders, .photos, .camera, .location, .bluetooth]

    nonisolated(unsafe) static var pretended: [Permit: State]?  // in tests
    nonisolated(unsafe) static var opened: [Permit] = []  // in tests: what was asked for

    var state: State {
        if let all = Self.pretended, let one = all[self] { return one }
        switch self {
        case .microphone: return Self.media(.audio)
        case .sound: return SoundAccess.state
        case .apps: return MacAccess.click.isAllowed ? .on : .off
        case .files: return MacAccess.files.isAllowed ? .on : .off
        case .screen: return MacAccess.screen.isAllowed ? .on : .off
        case .camera: return Self.media(.video)
        case .contacts:
            let status = CNContactStore.authorizationStatus(for: .contacts)
            return status == .notDetermined ? .notAsked : status == .denied || status == .restricted ? .off : .on
        case .calendar: return Self.events(.event)
        case .reminders: return Self.events(.reminder)
        case .photos:
            let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            return status == .notDetermined ? .notAsked : status == .authorized || status == .limited ? .on : .off
        case .location:
            let status = Self.places.authorizationStatus
            return status == .notDetermined ? .notAsked : status == .denied || status == .restricted ? .off : .on
        case .bluetooth: return CBCentralManager.authorization == .notDetermined ? .notAsked : CBCentralManager.authorization == .allowedAlways ? .on : .off
        }
    }
    private static func media(_ type: AVMediaType) -> State {
        let status = AVCaptureDevice.authorizationStatus(for: type)
        return status == .authorized ? .on : status == .notDetermined ? .notAsked : .off
    }
    private static func events(_ type: EKEntityType) -> State {
        let status = EKEventStore.authorizationStatus(for: type)
        return status == .notDetermined ? .notAsked : status == .fullAccess ? .on : .off
    }

    /// The question of macOS while it still asks, and after that the list with the switch.
    @MainActor func ask() async {
        let state = state
        guard state != .on else { return }
        Self.opened.append(self)
        guard Self.pretended == nil else { return }
        switch self {
        case .apps: return MacAccess.click.ask()
        case .files: return MacAccess.files.ask()
        case .screen: return MacAccess.screen.ask()
        case _ where state == .off:
            if self == .sound { SoundAccess.ask() }
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(page)")!)
        case .microphone: _ = await AVCaptureDevice.requestAccess(for: .audio)
        case .sound: SoundAccess.ask()
        case .contacts: _ = try? await CNContactStore().requestAccess(for: .contacts)
        case .calendar: _ = try? await EKEventStore().requestFullAccessToEvents()
        case .reminders: _ = try? await EKEventStore().requestFullAccessToReminders()
        case .photos: _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        case .camera: _ = await AVCaptureDevice.requestAccess(for: .video)
        case .location: Self.places.requestWhenInUseAuthorization()
        case .bluetooth: Self.radio = CBCentralManager()
        }
    }
    private static let places = CLLocationManager()
    @MainActor private static var radio: CBCentralManager?  // the question only stays while it is there

    /// What macOS asks for each on its own. It does so once, so let it do that now and not in the middle of the work.
    @MainActor static func askTheSmall() async {
        for one in small where one.state == .notAsked { await one.ask() }
        await MacAccess.takePicture()
    }

    private var page: String {
        switch self {
        case .sound, .screen: "ScreenCapture"  // the sound has its own part at the end of that list
        case .calendar: "Calendars"
        case .location: "LocationServices"
        case .apps: "Accessibility"
        case .files: "AllFiles"
        default: rawValue.capitalized
        }
    }

    /// How Claude sees them: "on: microphone, sound; off: files".
    static var told: String {
        let all = allCases.map { ($0.rawValue, $0.state) }
        return [("on", State.on), ("off", .off), ("not asked yet", .notAsked)].compactMap { title, state in
            let names = all.filter { $0.1 == state }.map(\.0)
            return names.isEmpty ? nil : "\(title): \(names.joined(separator: ", "))"
        }.joined(separator: "; ")
    }
}
