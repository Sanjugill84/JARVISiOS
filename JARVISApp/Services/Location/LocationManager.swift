import Foundation
import CoreLocation
import Combine
import OSLog
import UserNotifications

@MainActor
public final class LocationManager: NSObject, ObservableObject {
    public static let shared = LocationManager()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "LocationManager")

    private let locationManager = CLLocationManager()
    private var geofences: [CLCircularRegion] = []

    @Published public private(set) var currentLocation: CLLocation?
    @Published public private(set) var currentHeading: CLHeading?
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published public private(set) var isUpdatingLocation = false
    @Published public private(set) var lastError: Error?

    // Geofence events
    @Published public private(set) var geofenceEvents: [GeofenceEvent] = []

    // Settings
    @Published public var desiredAccuracy: CLLocationAccuracy = kCLLocationAccuracyBest
    @Published public var distanceFilter: CLLocationDistance = 10
    @Published public var backgroundUpdatesEnabled = true
    @Published public var geofenceEnabled = true

    // Geofences
    @Published public var monitoredRegions: [CLCircularRegion] = []

    // Callbacks
    public var onLocationUpdate: ((CLLocation) -> Void)?
    public var onHeadingUpdate: ((CLHeading) -> Void)?
    public var onGeofenceEvent: ((GeofenceEvent) -> Void)?
    public var onAuthorizationChange: ((CLAuthorizationStatus) -> Void)?
    public var onError: ((Error) -> Void)?

    private override init() {
        super.init()
        setupLocationManager()
    }

    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = desiredAccuracy
        locationManager.distanceFilter = distanceFilter
        locationManager.allowsBackgroundLocationUpdates = backgroundUpdatesEnabled
        locationManager.pausesLocationUpdatesAutomatically = false
        locationManager.showsBackgroundLocationIndicator = true

        // Request authorization
        requestAuthorization()
    }

    // MARK: - Authorization

    public func requestAuthorization() {
        let status = locationManager.authorizationStatus
        authorizationStatus = status

        switch status {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
            // Also request always for background
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                if CLLocationManager.authorizationStatus() == .authorizedWhenInUse {
                    self.locationManager.requestAlwaysAuthorization()
                }
            }
        case .authorizedWhenInUse:
            // Request always for background
            locationManager.requestAlwaysAuthorization()
        case .authorizedAlways:
            startUpdatingLocation()
        case .denied, .restricted:
            logger.warning("Location access denied or restricted")
        @unknown default:
            break
        }
    }

    // MARK: - Location Updates

    public func startUpdatingLocation() {
        guard authorizationStatus == .authorizedAlways || authorizationStatus == .authorizedWhenInUse else {
            requestAuthorization()
            return
        }

        locationManager.startUpdatingLocation()
        isUpdatingLocation = true
        logger.info("Started location updates")
    }

    public func stopUpdatingLocation() {
        locationManager.stopUpdatingLocation()
        isUpdatingLocation = false
        logger.info("Stopped location updates")
    }

    public func requestLocation() {
        locationManager.requestLocation()
    }

    // MARK: - Heading

    public func startUpdatingHeading() {
        guard CLLocationManager.headingAvailable() else {
            logger.warning("Heading not available on this device")
            return
        }
        locationManager.startUpdatingHeading()
    }

    public func stopUpdatingHeading() {
        locationManager.stopUpdatingHeading()
    }

    // MARK: - Geofencing

    public func addGeofence(center: CLLocationCoordinate2D, radius: CLLocationDistance, identifier: String, notifyOnEntry: Bool = true, notifyOnExit: Bool = true) {
        let region = CLCircularRegion(center: center, radius: min(max(radius, 100), 10000), identifier: identifier)
        region.notifyOnEntry = notifyOnEntry
        region.notifyOnExit = notifyOnExit

        if CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) {
            locationManager.startMonitoring(for: region)
            geofences.append(region)
            monitoredRegions.append(region)
            logger.info("Added geofence: \(identifier) at \(center), radius: \(radius)m")
        } else {
            logger.warning("Geofencing not available")
        }
    }

    public func removeGeofence(identifier: String) {
        if let region = geofences.first(where: { $0.identifier == identifier }) {
            locationManager.stopMonitoring(for: region)
            geofences.removeAll { $0.identifier == identifier }
            monitoredRegions.removeAll { $0.identifier == identifier }
            logger.info("Removed geofence: \(identifier)")
        }
    }

    public func removeAllGeofences() {
        for region in geofences {
            locationManager.stopMonitoring(for: region)
        }
        geofences.removeAll()
        monitoredRegions.removeAll()
    }

    public func getMonitoredRegions() -> [CLCircularRegion] {
        return locationManager.monitoredRegions.compactMap { $0 as? CLCircularRegion }
    }

    // MARK: - Reverse Geocoding

    public func reverseGeocode(location: CLLocation) async throws -> CLPlacemark? {
        let geocoder = CLGeocoder()
        let placemarks = try await geocoder.reverseGeocodeLocation(location)
        return placemarks.first
    }

    public func geocodeAddress(_ address: String) async throws -> [CLPlacemark] {
        let geocoder = CLGeocoder()
        return try await geocoder.geocodeAddressString(address)
    }

    // MARK: - Proactive Features

    public func checkSignificantLocations() async -> [CLVisit] {
        // Note: CLVisit requires "Visits" capability and user permission
        return []
    }

    public func monitorSignificantLocationChanges() {
        locationManager.startMonitoringSignificantLocationChanges()
    }

    public func stopMonitoringSignificantLocationChanges() {
        locationManager.stopMonitoringSignificantLocationChanges()
    }

    // MARK: - Settings

    public func updateAccuracy(_ accuracy: CLLocationAccuracy) {
        desiredAccuracy = accuracy
        locationManager.desiredAccuracy = accuracy
    }

    public func updateDistanceFilter(_ filter: CLLocationDistance) {
        distanceFilter = filter
        locationManager.distanceFilter = filter
    }

    public func setBackgroundUpdates(_ enabled: Bool) {
        backgroundUpdatesEnabled = enabled
        locationManager.allowsBackgroundLocationUpdates = enabled
    }

    // MARK: - Cleanup

    public func stopAll() {
        stopUpdatingLocation()
        stopUpdatingHeading()
        removeAllGeofences()
    }

    deinit {
        stopAll()
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationManager: CLLocationManagerDelegate {

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.authorizationStatus = manager.authorizationStatus
            self.onAuthorizationChange?(manager.authorizationStatus)

            if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse {
                self.startUpdatingLocation()
            } else {
                self.stopUpdatingLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }

        Task { @MainActor in
            self.currentLocation = location
            self.onLocationUpdate?(location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.lastError = error
            self.onError?(error)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        Task { @MainActor in
            self.currentHeading = newHeading
            self.onHeadingUpdate?(newHeading)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard let circularRegion = region as? CLCircularRegion else { return }

        let event = GeofenceEvent(
            identifier: region.identifier,
            type: .entry,
            coordinate: circularRegion.center,
            radius: circularRegion.radius,
            timestamp: Date()
        )

        Task { @MainActor in
            self.geofenceEvents.append(event)
            if self.geofenceEvents.count > 100 {
                self.geofenceEvents.removeFirst()
            }
            self.onGeofenceEvent?(event)

            // Send notification
            self.sendGeofenceNotification(event: event, action: "entered")
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        guard let circularRegion = region as? CLCircularRegion else { return }

        let event = GeofenceEvent(
            identifier: region.identifier,
            type: .exit,
            coordinate: circularRegion.center,
            radius: circularRegion.radius,
            timestamp: Date()
        )

        Task { @MainActor in
            self.geofenceEvents.append(event)
            if self.geofenceEvents.count > 100 {
                self.geofenceEvents.removeFirst()
            }
            self.onGeofenceEvent?(event)

            // Send notification
            self.sendGeofenceNotification(event: event, action: "exited")
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        Task { @MainActor in
            self.lastError = error
            self.logger.error("Geofence monitoring failed: \(error.localizedDescription)")
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didStartMonitoringFor region: CLRegion) {
        Task { @MainActor in
            self.logger.info("Started monitoring region: \(region.identifier)")
        }
    }

    private func sendGeofenceNotification(event: GeofenceEvent, action: String) {
        let content = UNMutableNotificationContent()
        content.title = "JARVIS Location"
        content.body = "You \(action) \(event.identifier)"
        content.sound = .default
        content.categoryIdentifier = "GEOFENCE"

        let request = UNNotificationRequest(
            identifier: "geofence-\(event.identifier)-\(event.timestamp.timeIntervalSince1970)",
            content: content,
            trigger: nil // Immediate delivery
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                self.logger.error("Failed to schedule geofence notification: \(error)")
            }
        }
    }
}

// MARK: - Geofence Event

public struct GeofenceEvent: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let identifier: String
    public let type: EventType
    public let coordinate: CLLocationCoordinate2D
    public let radius: CLLocationDistance
    public let timestamp: Date

    public init(identifier: String, type: EventType, coordinate: CLLocationCoordinate2D, radius: CLLocationDistance, timestamp: Date = Date()) {
        self.id = UUID()
        self.identifier = identifier
        self.type = type
        self.coordinate = coordinate
        self.radius = radius
        self.timestamp = timestamp
    }
}

public enum GeofenceEventType: String, Codable, CaseIterable, Sendable {
    case entry = "entry"
    case exit = "exit"
}

// Extension to make CLLocationCoordinate2D Codable
extension CLLocationCoordinate2D: @retroactive Codable {
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(latitude, forKey: .latitude)
        try container.encode(longitude, forKey: .longitude)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let latitude = try container.decode(CLLocationDegrees.self, forKey: .latitude)
        let longitude = try container.decode(CLLocationDegrees.self, forKey: .longitude)
        self.init(latitude: latitude, longitude: longitude)
    }

    private enum CodingKeys: String, CodingKey {
        case latitude, longitude
    }
}

// Extension to make CLCircularRegion Codable
extension CLCircularRegion: @retroactive Codable {
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(identifier, forKey: .identifier)
        try container.encode(center.latitude, forKey: .latitude)
        try container.encode(center.longitude, forKey: .longitude)
        try container.encode(radius, forKey: .radius)
        try container.encode(notifyOnEntry, forKey: .notifyOnEntry)
        try container.encode(notifyOnExit, forKey: .notifyOnExit)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let identifier = try container.decode(String.self, forKey: .identifier)
        let latitude = try container.decode(CLLocationDegrees.self, forKey: .latitude)
        let longitude = try container.decode(CLLocationDegrees.self, forKey: .longitude)
        let center = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let radius = try container.decode(CLLocationDistance.self, forKey: .radius)
        let notifyOnEntry = try container.decode(Bool.self, forKey: .notifyOnEntry)
        let notifyOnExit = try container.decode(Bool.self, forKey: .notifyOnExit)

        self.init(center: center, radius: radius, identifier: identifier)
        self.notifyOnEntry = notifyOnEntry
        self.notifyOnExit = notifyOnExit
    }

    private enum CodingKeys: String, CodingKey {
        case identifier, latitude, longitude, radius, notifyOnEntry, notifyOnExit
    }
}