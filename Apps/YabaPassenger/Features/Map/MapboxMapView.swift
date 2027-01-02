import CoreLocation
import MapKit
import SwiftUI
import UIKit
import YabaCore
#if canImport(MapboxMaps)
import MapboxMaps
#endif

// MARK: - CoreLocation Manager (`DeviceLocationProvider.kt` parity)

@MainActor
public final class PassengerLocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published public private(set) var userCoordinate: CLLocationCoordinate2D?
    @Published public private(set) var horizontalAccuracyMeters: Double?
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus
    @Published public private(set) var isApproximateAccuracy: Bool = false
    @Published public private(set) var locationRevision: Int = 0

    private let manager = CLLocationManager()

    public override init() {
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
    }

    public func requestPermissionAndStart() {
        let status = manager.authorizationStatus
        authorizationStatus = status
        isApproximateAccuracy = (manager.accuracyAuthorization == .reducedAccuracy)
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if status == .authorizedWhenInUse || status == .authorizedAlways {
            manager.startUpdatingLocation()
            if userCoordinate == nil, let cached = manager.location {
                userCoordinate = cached.coordinate
                horizontalAccuracyMeters = cached.horizontalAccuracy >= 0 ? cached.horizontalAccuracy : nil
                locationRevision &+= 1
            }
        }
    }

    public nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        let reduced = manager.accuracyAuthorization == .reducedAccuracy
        let cached = manager.location
        Task { @MainActor in
            self.authorizationStatus = status
            self.isApproximateAccuracy = reduced
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                manager.startUpdatingLocation()
                if self.userCoordinate == nil, let cached {
                    self.userCoordinate = cached.coordinate
                    self.horizontalAccuracyMeters = cached.horizontalAccuracy >= 0 ? cached.horizontalAccuracy : nil
                    self.locationRevision &+= 1
                }
            }
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        let coord = latest.coordinate
        let accuracy = latest.horizontalAccuracy >= 0 ? latest.horizontalAccuracy : nil
        Task { @MainActor in
            self.userCoordinate = coord
            self.horizontalAccuracyMeters = accuracy
            self.locationRevision &+= 1
        }
    }
}

/// Shared synchronous bridge to read the live `MapView.mapboxMap.cameraState.center`
/// without triggering 60fps SwiftUI view re-renders while panning.
@MainActor
public final class YabaMapCameraTracker: ObservableObject {
    fileprivate var liveCenterProvider: (() -> CLLocationCoordinate2D?)?

    public init() {}

    public var currentCenter: CLLocationCoordinate2D? {
        liveCenterProvider?()
    }
}

// MARK: - Interactive MapboxMapView (`BaghdadInteractiveMap.kt` parity)

public struct MapboxMapView: UIViewRepresentable {
    @Environment(\.colorScheme) private var colorScheme

    public let cameraTarget: CLLocationCoordinate2D
    public let cameraZoom: Double
    public let cameraCommandId: Int
    public let pickupCoordinate: CLLocationCoordinate2D?
    public let secondStopCoordinate: CLLocationCoordinate2D?
    public let dropoffCoordinate: CLLocationCoordinate2D?
    public let anchorCoordinate: CLLocationCoordinate2D?
    public let assignedCaptainCoordinate: CLLocationCoordinate2D?
    public let assignedCaptainBearing: Double?
    public let assignedCaptainColorHex: String?
    public let assignedCaptainVehicleClass: String?
    public let assignedCaptainColorAr: String?
    public let nearbyCaptains: [NearbyCaptainMarker]
    public let showNearbyCars: Bool
    public let enable3dVehicles: Bool
    public let routeCoordinates: [CLLocationCoordinate2D]
    public let speedIntervals: [SpeedReadingInterval]
    public let isRoundTrip: Bool
    public let showTraffic: Bool
    public let show3dBuildings: Bool
    public let isDarkMapOverride: Bool?
    public let showRoutePins: Bool
    public let isSearchingCaptain: Bool
    public let topSafePadding: CGFloat
    public let bottomSafePadding: CGFloat
    public let cameraTracker: YabaMapCameraTracker?
    public let onDragStateChanged: (Bool) -> Void
    public let onCameraIdle: (CLLocationCoordinate2D) -> Void
    public let onCameraSettled: (CLLocationCoordinate2D, Bool) -> Void

    public init(
        cameraTarget: CLLocationCoordinate2D = GeoMath.baghdadCenter.coordinate,
        cameraZoom: Double = 13.5,
        cameraCommandId: Int = 0,
        pickupCoordinate: CLLocationCoordinate2D? = nil,
        secondStopCoordinate: CLLocationCoordinate2D? = nil,
        dropoffCoordinate: CLLocationCoordinate2D? = nil,
        anchorCoordinate: CLLocationCoordinate2D? = nil,
        assignedCaptainCoordinate: CLLocationCoordinate2D? = nil,
        assignedCaptainBearing: Double? = nil,
        assignedCaptainColorHex: String? = nil,
        assignedCaptainVehicleClass: String? = nil,
        assignedCaptainColorAr: String? = nil,
        nearbyCaptains: [NearbyCaptainMarker] = [],
        showNearbyCars: Bool = true,
        enable3dVehicles: Bool = true,
        routeCoordinates: [CLLocationCoordinate2D] = [],
        speedIntervals: [SpeedReadingInterval] = [],
        isRoundTrip: Bool = false,
        showTraffic: Bool = true,
        show3dBuildings: Bool = false,
        isDarkMapOverride: Bool? = false,
        showRoutePins: Bool = true,
        isSearchingCaptain: Bool = false,
        topSafePadding: CGFloat = 96,
        bottomSafePadding: CGFloat = 320,
        cameraTracker: YabaMapCameraTracker? = nil,
        onDragStateChanged: @escaping (Bool) -> Void = { _ in },
        onCameraIdle: @escaping (CLLocationCoordinate2D) -> Void = { _ in },
        onCameraSettled: @escaping (CLLocationCoordinate2D, Bool) -> Void = { _, _ in }
    ) {
        self.cameraTarget = cameraTarget
        self.cameraZoom = cameraZoom
        self.cameraCommandId = cameraCommandId
        self.pickupCoordinate = pickupCoordinate
        self.secondStopCoordinate = secondStopCoordinate
        self.dropoffCoordinate = dropoffCoordinate
        self.anchorCoordinate = anchorCoordinate
        self.assignedCaptainCoordinate = assignedCaptainCoordinate
        self.assignedCaptainBearing = assignedCaptainBearing
        self.assignedCaptainColorHex = assignedCaptainColorHex
        self.assignedCaptainVehicleClass = assignedCaptainVehicleClass
        self.assignedCaptainColorAr = assignedCaptainColorAr
        self.nearbyCaptains = nearbyCaptains
        self.showNearbyCars = showNearbyCars
        self.enable3dVehicles = enable3dVehicles
        self.routeCoordinates = routeCoordinates
        self.speedIntervals = speedIntervals
        self.isRoundTrip = isRoundTrip
        self.showTraffic = showTraffic
        self.show3dBuildings = show3dBuildings
        self.isDarkMapOverride = isDarkMapOverride
        self.showRoutePins = showRoutePins
        self.isSearchingCaptain = isSearchingCaptain
        self.topSafePadding = topSafePadding
        self.bottomSafePadding = bottomSafePadding
        self.cameraTracker = cameraTracker
        self.onDragStateChanged = onDragStateChanged
        self.onCameraIdle = onCameraIdle
        self.onCameraSettled = onCameraSettled
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    private var effectiveDark: Bool {
        isDarkMapOverride ?? (colorScheme == .dark)
    }

    #if canImport(MapboxMaps)
    private static func ensureMapboxTokenConfigured() -> Bool {
        let current = MapboxOptions.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !current.isEmpty && !current.contains("$(") {
            return true
        }
        let plistToken = (Bundle.main.object(forInfoDictionaryKey: "MBXAccessToken") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let envToken = (ProcessInfo.processInfo.environment["MAPBOX_ACCESS_TOKEN"]
            ?? ProcessInfo.processInfo.environment["MBXAccessToken"])?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let resolved = [plistToken, envToken]
            .compactMap({ $0 })
            .first(where: { !$0.isEmpty && !$0.contains("$(") && !$0.contains("YOUR_") && !$0.contains("REPLACE_WITH") }) {
            MapboxOptions.accessToken = resolved
            return true
        }
        return false
    }

    private static func validatedCoordinate(_ coord: CLLocationCoordinate2D?) -> CLLocationCoordinate2D? {
        guard let coord,
              CLLocationCoordinate2DIsValid(coord),
              coord.latitude.isFinite,
              coord.longitude.isFinite,
              (-85.0...85.0).contains(coord.latitude),
              (-180.0...180.0).contains(coord.longitude),
              !(abs(coord.latitude) < 0.0001 && abs(coord.longitude) < 0.0001) else {
            return nil
        }
        return coord
    }

    private static func validatedZoom(_ zoom: Double) -> Double {
        guard zoom.isFinite, zoom > 0 else { return 14.0 }
        return min(20.0, max(3.0, zoom))
    }

    public static func visibleCenterInsets(
        top: CGFloat,
        bottom: CGFloat,
        horizontal: CGFloat = 0,
        viewportHeight: CGFloat
    ) -> UIEdgeInsets {
        guard top.isFinite, bottom.isFinite, horizontal.isFinite, viewportHeight >= 220 else {
            return .zero
        }
        let safeTop = min(max(0, top), viewportHeight * 0.25)
        let safeBottom = min(max(0, bottom), viewportHeight * 0.42)
        return UIEdgeInsets(top: safeTop, left: horizontal, bottom: safeBottom, right: horizontal)
    }

    private static func clampedInsets(top: CGFloat, bottom: CGFloat, horizontal: CGFloat = 0, height: CGFloat) -> UIEdgeInsets {
        visibleCenterInsets(top: top, bottom: bottom, horizontal: horizontal, viewportHeight: height)
    }

    private static func visuallyShiftedCoordinate(
        _ coord: CLLocationCoordinate2D,
        zoom: Double,
        topPadding: CGFloat,
        bottomPadding: CGFloat,
        viewportHeight: CGFloat
    ) -> CLLocationCoordinate2D {
        guard viewportHeight >= 220, topPadding.isFinite, bottomPadding.isFinite else { return coord }
        let safeTop = min(max(0, topPadding), viewportHeight * 0.22)
        let safeBottom = min(max(0, bottomPadding), viewportHeight * 0.42)
        let shiftPoints = (safeBottom - safeTop) * 0.5
        guard shiftPoints.isFinite, abs(shiftPoints) > 4 else { return coord }
        let degPerPoint = (360.0 / (512.0 * pow(2.0, zoom))) * max(0.2, cos(coord.latitude * .pi / 180.0))
        let shiftedLat = coord.latitude - (Double(shiftPoints) * degPerPoint)
        guard shiftedLat.isFinite, (-85.0...85.0).contains(shiftedLat) else { return coord }
        return CLLocationCoordinate2D(latitude: shiftedLat, longitude: coord.longitude)
    }

    public func makeUIView(context: Context) -> UIView {
        let isDark = effectiveDark
        // Guard against Mapbox v11 fatal assertion when accessToken is empty/slow to fetch.
        guard Self.ensureMapboxTokenConfigured() else {
            let fallback = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            fallback.backgroundColor = UIColor(hex: isDark ? 0x141E1C : 0xF6F8F7)
            return fallback
        }

        let initialFrame = CGRect(x: 0, y: 0, width: 390, height: 844)
        let container = SafeMapContainerView(frame: initialFrame)
        container.backgroundColor = UIColor(hex: isDark ? 0x141E1C : 0xF6F8F7)

        let safeZoom = Self.validatedZoom(cameraZoom)
        let safeTarget = Self.validatedCoordinate(cameraTarget) ?? GeoMath.baghdadCenter.coordinate
        let pitch: CGFloat = show3dBuildings && safeZoom >= 14.0 ? 35.0 : 0.0
        let initialCenter = showRoutePins
            ? Self.visuallyShiftedCoordinate(safeTarget, zoom: safeZoom, topPadding: topSafePadding, bottomPadding: bottomSafePadding, viewportHeight: initialFrame.height)
            : safeTarget
        let initialPadding: UIEdgeInsets = showRoutePins
            ? UIEdgeInsets.zero
            : Self.clampedInsets(top: topSafePadding, bottom: bottomSafePadding, height: initialFrame.height)
        let initialCamera = CameraOptions(center: initialCenter, padding: initialPadding, zoom: safeZoom, pitch: pitch)
        let initOptions = MapInitOptions(
            cameraOptions: initialCamera,
            styleURI: isDark ? .dark : .streets
        )
        let mapView = MapView(frame: initialFrame, mapInitOptions: initOptions)
        mapView.backgroundColor = container.backgroundColor
        // Never use `.puck2D()` / `Puck2DConfiguration.makeDefault(...)`, which force-unwraps
        // internal Mapbox bundle images (`PuckType.swift:150`) in Release builds.
        var puckConfig = Puck2DConfiguration()
        puckConfig.topImage = YabaMapMarkerImages.userPuckTop()
        puckConfig.bearingImage = YabaMapMarkerImages.userPuckBearing()
        puckConfig.shadowImage = YabaMapMarkerImages.userPuckShadow()
        puckConfig.showsAccuracyRing = true
        puckConfig.opacity = 1.0
        mapView.location.options.puckType = .puck2D(puckConfig)
        // Match Android `BaghdadInteractiveMap.kt` (`scaleBar = {}, compass = {}`): hide built-in top
        // ornaments so they never collide with the iOS status bar clock/Dynamic Island or top bar.
        mapView.ornaments.options.scaleBar.visibility = .hidden
        mapView.ornaments.options.compass.visibility = .hidden
        mapView.gestures.delegate = context.coordinator

        container.attach(mapView: mapView)

        let routeCasingManager = mapView.annotations.makePolylineAnnotationManager(id: "yaba-route-casing")
        routeCasingManager.lineCap = .round
        let routeLineManager = mapView.annotations.makePolylineAnnotationManager(id: "yaba-route-line")
        routeLineManager.lineCap = .round
        let returnRouteLineManager = mapView.annotations.makePolylineAnnotationManager(id: "yaba-return-route-line")
        returnRouteLineManager.lineCap = .round
        let nearbyCarManager = mapView.annotations.makePointAnnotationManager(id: "yaba-nearby-cars")
        nearbyCarManager.iconAllowOverlap = true
        let pinManager = mapView.annotations.makePointAnnotationManager(id: "yaba-pins")
        pinManager.iconAllowOverlap = true
        pinManager.textAllowOverlap = false
        let captainManager = mapView.annotations.makePointAnnotationManager(id: "yaba-assigned-captain")
        captainManager.iconAllowOverlap = true

        context.coordinator.configure(
            container: container,
            mapView: mapView,
            routeCasingManager: routeCasingManager,
            routeLineManager: routeLineManager,
            returnRouteLineManager: returnRouteLineManager,
            nearbyCarManager: nearbyCarManager,
            pinManager: pinManager,
            captainManager: captainManager,
            isDark: isDark
        )
        return container
    }

    public func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
        guard let container = uiView as? SafeMapContainerView,
              let mapView = container.mapView else { return }
        let isDark = effectiveDark
        context.coordinator.syncStyleIfNeeded(isDark: isDark, mapView: mapView)
        context.coordinator.syncCameraIfNeeded(mapView: mapView)
        context.coordinator.syncPaddingIfNeeded(mapView: mapView)
        context.coordinator.syncRouteAndPins(isDark: isDark)
        context.coordinator.syncCars()
        context.coordinator.syncSearchingPulse()
    }
    #else
    public func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        map.showsUserLocation = true
        map.delegate = context.coordinator
        let region = MKCoordinateRegion(
            center: cameraTarget,
            span: MKCoordinateSpan(latitudeDelta: 0.045, longitudeDelta: 0.045)
        )
        map.setRegion(region, animated: false)
        context.coordinator.mkMapView = map
        cameraTracker?.liveCenterProvider = { [weak map] in
            map?.centerCoordinate
        }
        return map
    }

    public func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.syncMapKitCameraAndOverlays(map)
    }
    #endif

    // MARK: - Coordinator

    public final class Coordinator: NSObject {
        var parent: MapboxMapView
        private var lastCommandId: Int = -1
        private var lastIsDark: Bool?
        private var lastShowRoutePins: Bool?
        private var lastRouteSignature: String = ""
        private var lastRouteOverlayRenderKey: String = ""
        private var lastPinsRenderKey: String = ""
        private var lastCarsRenderKey: String = ""
        private var userInitiatedCameraMove: Bool = false
        private var isCameraInMotion: Bool = false
        private var lastSettledCenterKey: String = ""

        #if canImport(MapboxMaps)
        private weak var containerView: SafeMapContainerView?
        private weak var mapView: MapView?
        private var routeCasingManager: PolylineAnnotationManager?
        private var routeLineManager: PolylineAnnotationManager?
        private var returnRouteLineManager: PolylineAnnotationManager?
        private var nearbyCarManager: PointAnnotationManager?
        private var pinManager: PointAnnotationManager?
        private var captainManager: PointAnnotationManager?
        private var cancelables: [Cancelable] = []

        deinit {
            cancelables.forEach { $0.cancel() }
            cancelables.removeAll()
        }

        @MainActor
        fileprivate func configure(
            container: SafeMapContainerView,
            mapView: MapView,
            routeCasingManager: PolylineAnnotationManager,
            routeLineManager: PolylineAnnotationManager,
            returnRouteLineManager: PolylineAnnotationManager,
            nearbyCarManager: PointAnnotationManager,
            pinManager: PointAnnotationManager,
            captainManager: PointAnnotationManager,
            isDark: Bool
        ) {
            self.containerView = container
            self.mapView = mapView
            self.routeCasingManager = routeCasingManager
            self.routeLineManager = routeLineManager
            self.returnRouteLineManager = returnRouteLineManager
            self.nearbyCarManager = nearbyCarManager
            self.pinManager = pinManager
            self.captainManager = captainManager
            self.lastIsDark = isDark
            self.lastShowRoutePins = parent.showRoutePins
            self.lastCommandId = parent.cameraCommandId
            parent.cameraTracker?.liveCenterProvider = { [weak mapView] in
                mapView?.mapboxMap.cameraState.center
            }

            let styleToken = mapView.mapboxMap.onStyleLoaded.observe { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, let mv = self.mapView else { return }
                    try? mv.mapboxMap.localizeLabels(into: Locale(identifier: "ar"))
                    self.syncSearchingPulse()
                }
            }
            cancelables.append(styleToken)

            // Only reposition the UIKit searching pulse on camera changes (zero SwiftUI state writes during drag).
            let cameraToken = mapView.mapboxMap.onCameraChanged.observe { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.parent.isSearchingCaptain else { return }
                    self.syncSearchingPulse()
                }
            }
            cancelables.append(cameraToken)

            let token = mapView.mapboxMap.onMapIdle.observe { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, let mv = self.mapView else { return }
                    let center = mv.mapboxMap.cameraState.center
                    self.isCameraInMotion = false
                    if !self.parent.showRoutePins {
                        self.parent.onDragStateChanged(false)
                    }
                    self.syncSearchingPulse()
                    self.emitCameraSettledIfNeeded(center: center)
                }
            }
            cancelables.append(token)
        }

        @MainActor
        func syncSearchingPulse() {
            let safePickup = MapboxMapView.validatedCoordinate(parent.pickupCoordinate)
            containerView?.updateSearchingPulse(
                isActive: parent.isSearchingCaptain && parent.showRoutePins,
                pickup: safePickup,
                mapView: mapView
            )
        }

        @MainActor
        private func emitCameraSettledIfNeeded(center: CLLocationCoordinate2D) {
            guard let safeCenter = MapboxMapView.validatedCoordinate(center) else { return }
            let key = String(format: "%.5f,%.5f", safeCenter.latitude, safeCenter.longitude)
            if lastSettledCenterKey == key {
                return
            }
            let wasUser = userInitiatedCameraMove
            userInitiatedCameraMove = false
            lastSettledCenterKey = key
            parent.onCameraIdle(safeCenter)
            parent.onCameraSettled(safeCenter, wasUser)
        }

        func syncStyleIfNeeded(isDark: Bool, mapView: MapView) {
            guard lastIsDark != isDark else { return }
            lastIsDark = isDark
            lastRouteOverlayRenderKey = ""
            lastPinsRenderKey = ""
            lastCarsRenderKey = ""
            mapView.mapboxMap.loadStyle(isDark ? .dark : .streets)
        }

        func syncCameraIfNeeded(mapView: MapView) {
            guard lastCommandId != parent.cameraCommandId else { return }
            lastCommandId = parent.cameraCommandId
            lastShowRoutePins = parent.showRoutePins
            guard let safeTarget = MapboxMapView.validatedCoordinate(parent.cameraTarget) else { return }
            let safeZoom = MapboxMapView.validatedZoom(parent.cameraZoom)
            userInitiatedCameraMove = false
            lastSettledCenterKey = ""
            let pitch: CGFloat = parent.show3dBuildings && safeZoom >= 14.0 ? 35.0 : 0.0
            let mapHeight = mapView.bounds.height >= 220 ? mapView.bounds.height : UIScreen.main.bounds.height
            let center: CLLocationCoordinate2D
            let padding: UIEdgeInsets
            if parent.showRoutePins {
                center = MapboxMapView.visuallyShiftedCoordinate(
                    safeTarget,
                    zoom: safeZoom,
                    topPadding: parent.topSafePadding,
                    bottomPadding: parent.bottomSafePadding,
                    viewportHeight: mapHeight
                )
                padding = .zero
            } else {
                center = safeTarget
                padding = MapboxMapView.visibleCenterInsets(
                    top: parent.topSafePadding,
                    bottom: parent.bottomSafePadding,
                    viewportHeight: mapHeight
                )
            }
            let options = CameraOptions(center: center, padding: padding, zoom: safeZoom, pitch: pitch)
            mapView.camera.ease(to: options, duration: 0.45)
        }

        func syncPaddingIfNeeded(mapView: MapView) {
            guard !isCameraInMotion else { return }
            let mapHeight = mapView.bounds.height >= 220 ? mapView.bounds.height : UIScreen.main.bounds.height
            let desiredPadding: UIEdgeInsets = parent.showRoutePins
                ? .zero
                : MapboxMapView.visibleCenterInsets(
                    top: parent.topSafePadding,
                    bottom: parent.bottomSafePadding,
                    viewportHeight: mapHeight
                )
            let currentPadding = mapView.mapboxMap.cameraState.padding
            let modeFlipped = (lastShowRoutePins != parent.showRoutePins)
            let paddingChanged = abs(desiredPadding.top - currentPadding.top) > 6
                || abs(desiredPadding.bottom - currentPadding.bottom) > 6
            guard modeFlipped || (!parent.showRoutePins && paddingChanged) else {
                lastShowRoutePins = parent.showRoutePins
                return
            }
            lastShowRoutePins = parent.showRoutePins
            if !parent.showRoutePins,
               let currentCenter = MapboxMapView.validatedCoordinate(mapView.mapboxMap.cameraState.center) {
                mapView.mapboxMap.setCamera(to: CameraOptions(center: currentCenter, padding: desiredPadding))
            } else if parent.showRoutePins && modeFlipped {
                mapView.mapboxMap.setCamera(to: CameraOptions(padding: .zero))
            }
        }

        func syncRouteAndPins(isDark: Bool) {
            // 1. Continuous Smooth Route Polyline + Traffic Overlay (`YabaGoogleMapStyles.kt` parity)
            let validRouteCoords = parent.routeCoordinates.compactMap { MapboxMapView.validatedCoordinate($0) }
            let routeSignature = Self.routeSignature(for: validRouteCoords)
            let speedKey = parent.showTraffic
                ? parent.speedIntervals.map { "\($0.startIndex)-\($0.endIndex)-\($0.speed)" }.joined(separator: "|")
                : "notraffic"
            let routeRenderKey = "\(routeSignature):\(parent.isRoundTrip):\(isDark):\(speedKey)"

            if lastRouteOverlayRenderKey != routeRenderKey {
                lastRouteOverlayRenderKey = routeRenderKey
                // Always clear previous polylines before drawing new ones to avoid stale overlap.
                routeCasingManager?.annotations = []
                routeLineManager?.annotations = []
                returnRouteLineManager?.annotations = []

                if validRouteCoords.count >= 2 {
                    let safeDropoff = MapboxMapView.validatedCoordinate(parent.dropoffCoordinate)
                    let (outboundCoords, returnCoords) = Self.splitRoundTripCoordinates(
                        validRouteCoords,
                        isRoundTrip: parent.isRoundTrip,
                        dropoff: safeDropoff
                    )
                    let primaryCoords = outboundCoords.count >= 2 ? outboundCoords : validRouteCoords

                    var casing = PolylineAnnotation(lineCoordinates: primaryCoords)
                    casing.lineColor = StyleColor(isDark ? UIColor(hex: 0x0A1412) : UIColor.white)
                    casing.lineWidth = 9.0
                    routeCasingManager?.annotations = [casing]

                    var baseRoute = PolylineAnnotation(lineCoordinates: primaryCoords)
                    baseRoute.lineColor = StyleColor(isDark ? UIColor(hex: 0x22C55E) : UIColor(hex: 0x0F4D3F))
                    baseRoute.lineWidth = 5.5

                    var routeLines: [PolylineAnnotation] = [baseRoute]
                    if parent.showTraffic && !parent.speedIntervals.isEmpty && primaryCoords.count >= 2 {
                        let upper = primaryCoords.count - 1
                        for interval in parent.speedIntervals {
                            let startIdx = max(0, min(upper, interval.startIndex))
                            let endIdx = max(0, min(upper, interval.endIndex))
                            guard endIdx > startIdx else { continue }
                            let speedUpper = interval.speed.uppercased()
                            guard speedUpper == "SLOW" || speedUpper == "TRAFFIC_JAM" || speedUpper == "NORMAL" else { continue }
                            let slice = Array(primaryCoords[startIdx...endIdx])
                            var seg = PolylineAnnotation(lineCoordinates: slice)
                            seg.lineColor = StyleColor(Self.trafficColor(for: speedUpper, isDark: isDark))
                            seg.lineWidth = 5.5
                            routeLines.append(seg)
                        }
                    }
                    routeLineManager?.annotations = routeLines

                    if returnCoords.count >= 2 && Self.pathsDiverge(outbound: primaryCoords, returnLeg: returnCoords, thresholdMeters: 25.0) {
                        let dashSegments = Self.dashedLineSegments(for: returnCoords, dashMeters: 35.0, gapMeters: 28.0)
                        let dashColor = UIColor(hex: isDark ? 0x34D399 : 0x166552).withAlphaComponent(0.55)
                        returnRouteLineManager?.annotations = dashSegments.map { coords in
                            var dash = PolylineAnnotation(lineCoordinates: coords)
                            dash.lineColor = StyleColor(dashColor)
                            dash.lineWidth = 3.2
                            return dash
                        }
                    }

                    if lastRouteSignature != routeSignature, let mv = mapView {
                        lastRouteSignature = routeSignature
                        if !parent.isSearchingCaptain {
                            userInitiatedCameraMove = false
                            let mapHeight = mv.bounds.height >= 220 ? mv.bounds.height : UIScreen.main.bounds.height
                            let fitted = Self.cameraFitting(
                                coordinates: validRouteCoords,
                                topPadding: parent.topSafePadding,
                                bottomPadding: parent.bottomSafePadding,
                                viewportHeight: mapHeight
                            )
                            mv.camera.ease(to: fitted, duration: 0.5)
                        }
                    }
                } else {
                    lastRouteSignature = ""
                }
            }

            // 2. Pickup, First Stop (1), Final Destination (2 / gold square), & Anchor Pins
            let safeAnchor = MapboxMapView.validatedCoordinate(parent.anchorCoordinate)
            let safePickup = MapboxMapView.validatedCoordinate(parent.pickupCoordinate)
            let safeSecondStop = MapboxMapView.validatedCoordinate(parent.secondStopCoordinate)
            let safeDropoff = MapboxMapView.validatedCoordinate(parent.dropoffCoordinate)
            let pinsKey = Self.pinsSignature(
                showRoutePins: parent.showRoutePins,
                isDark: isDark,
                anchor: safeAnchor,
                pickup: safePickup,
                secondStop: safeSecondStop,
                dropoff: safeDropoff
            )
            guard lastPinsRenderKey != pinsKey else { return }
            lastPinsRenderKey = pinsKey

            guard parent.showRoutePins else {
                pinManager?.annotations = []
                return
            }

            let isTwoStops = (safeSecondStop != nil)
            var pins: [PointAnnotation] = []
            if let anchor = safeAnchor {
                var aPin = PointAnnotation(coordinate: anchor)
                aPin.image = .init(image: YabaMapMarkerImages.anchorPin(), name: "yaba-anchor")
                aPin.iconAnchor = .bottom
                aPin.symbolSortKey = 1.0
                pins.append(aPin)
            }
            if let pickup = safePickup {
                var pPin = PointAnnotation(coordinate: pickup)
                pPin.image = .init(image: YabaMapMarkerImages.pickupPin(isDark: isDark), name: "yaba-pickup-\(isDark)")
                pPin.iconAnchor = .bottom
                pPin.symbolSortKey = 2.0
                pins.append(pPin)
            }
            if let firstStop = safeSecondStop {
                var sPin = PointAnnotation(coordinate: firstStop)
                sPin.image = .init(image: YabaMapMarkerImages.numberedStopPin(number: 1, fillHex: 0xB88A4B, ringHex: 0xFFFDF8), name: "yaba-stop-1")
                sPin.iconAnchor = .bottom
                sPin.symbolSortKey = 3.0
                pins.append(sPin)
            }
            if let dropoff = safeDropoff {
                var dPin = PointAnnotation(coordinate: dropoff)
                if isTwoStops {
                    dPin.image = .init(image: YabaMapMarkerImages.numberedStopPin(number: 2, fillHex: 0x0F5E4D, ringHex: 0xFFFDF8), name: "yaba-stop-2")
                } else {
                    dPin.image = .init(image: YabaMapMarkerImages.dropoffPin(), name: "yaba-dropoff")
                }
                dPin.iconAnchor = .bottom
                dPin.symbolSortKey = 4.0
                pins.append(dPin)
            }
            pinManager?.annotations = pins
        }

        @MainActor
        func syncCars() {
            let carsKey = Self.carsSignature(
                assignedCoord: parent.assignedCaptainCoordinate,
                assignedBearing: parent.assignedCaptainBearing,
                assignedClass: parent.assignedCaptainVehicleClass,
                assignedColor: parent.assignedCaptainColorHex,
                showNearby: parent.showNearbyCars,
                enable3d: parent.enable3dVehicles,
                nearby: parent.nearbyCaptains
            )
            guard lastCarsRenderKey != carsKey else { return }
            lastCarsRenderKey = carsKey

            // Assigned live captain car (`markers_3d/*.webp` 36-frame atlas + vector fallback)
            if let coord = parent.assignedCaptainCoordinate {
                var pin = PointAnnotation(coordinate: coord)
                let bearing = parent.assignedCaptainBearing ?? 0
                if parent.enable3dVehicles, let spriteImg = YabaBundleResources.vehicle3dFrameImage(
                    vehicleClass: parent.assignedCaptainVehicleClass,
                    bodyStyle: nil,
                    colorCode: parent.assignedCaptainColorHex,
                    colorAr: parent.assignedCaptainColorAr,
                    relativeBearingDegrees: bearing
                ) {
                    let frame = Vehicle3dSpriteResolver.frameIndex(relativeBearingDegrees: bearing)
                    let base = Vehicle3dSpriteResolver.atlasFileBaseName(
                        vehicleClass: parent.assignedCaptainVehicleClass,
                        bodyStyle: nil,
                        colorCode: parent.assignedCaptainColorHex,
                        colorAr: parent.assignedCaptainColorAr
                    )
                    pin.image = .init(image: spriteImg, name: "yaba-3d-\(base)-\(frame)")
                    pin.iconRotate = 0
                } else {
                    let colorKey = parent.assignedCaptainColorHex ?? "baghdad"
                    let img = YabaMapMarkerImages.sedanCar(colorHex: parent.assignedCaptainColorHex)
                    pin.image = .init(image: img, name: "yaba-captain-car-\(colorKey)")
                    pin.iconRotate = bearing
                }
                pin.iconAnchor = .center
                captainManager?.annotations = [pin]
                nearbyCarManager?.annotations = []
                return
            }

            captainManager?.annotations = []
            guard parent.showNearbyCars, !parent.nearbyCaptains.isEmpty else {
                nearbyCarManager?.annotations = []
                return
            }

            // Cap to 10 nearest 3D cars (`MAX_VISIBLE_NEARBY_3D = 10` in `BaghdadInteractiveMap.kt`)
            var markers: [PointAnnotation] = []
            for captain in parent.nearbyCaptains.prefix(10) {
                var pin = PointAnnotation(coordinate: CLLocationCoordinate2D(latitude: captain.lat, longitude: captain.lng))
                let bearing = captain.bearing ?? 0
                if parent.enable3dVehicles, let spriteImg = YabaBundleResources.vehicle3dFrameImage(
                    vehicleClass: captain.vehicleClass,
                    bodyStyle: nil,
                    colorCode: captain.verifiedColorCode,
                    colorAr: nil,
                    relativeBearingDegrees: bearing
                ) {
                    let frame = Vehicle3dSpriteResolver.frameIndex(relativeBearingDegrees: bearing)
                    let base = Vehicle3dSpriteResolver.atlasFileBaseName(
                        vehicleClass: captain.vehicleClass,
                        bodyStyle: nil,
                        colorCode: captain.verifiedColorCode,
                        colorAr: nil
                    )
                    pin.image = .init(image: spriteImg, name: "yaba-nearby-3d-\(base)-\(frame)")
                    pin.iconRotate = 0
                } else {
                    let colorKey = captain.verifiedColorCode ?? "default"
                    let img = YabaMapMarkerImages.sedanCar(colorHex: captain.verifiedColorCode, small: true)
                    pin.image = .init(image: img, name: "yaba-nearby-car-\(colorKey)")
                    pin.iconRotate = bearing
                }
                pin.iconAnchor = .center
                markers.append(pin)
            }
            nearbyCarManager?.annotations = markers
        }

        private static func trafficColor(for speed: String, isDark: Bool) -> UIColor {
            switch speed.uppercased() {
            case "NORMAL":
                return UIColor(hex: isDark ? 0x22C55E : 0x16A34A)
            case "SLOW":
                return UIColor(hex: isDark ? 0xFBBF24 : 0xF59E0B)
            case "TRAFFIC_JAM":
                return UIColor(hex: isDark ? 0xEF4444 : 0xDC2626)
            default:
                return UIColor(hex: isDark ? 0xF5D061 : 0x0F4D3F)
            }
        }

        private static func routeSignature(for coordinates: [CLLocationCoordinate2D]) -> String {
            guard let first = coordinates.first, let last = coordinates.last else { return "" }
            return String(
                format: "%d:%.5f,%.5f->%.5f,%.5f",
                coordinates.count,
                first.latitude,
                first.longitude,
                last.latitude,
                last.longitude
            )
        }

        private static func pinsSignature(
            showRoutePins: Bool,
            isDark: Bool,
            anchor: CLLocationCoordinate2D?,
            pickup: CLLocationCoordinate2D?,
            secondStop: CLLocationCoordinate2D?,
            dropoff: CLLocationCoordinate2D?
        ) -> String {
            func fmt(_ c: CLLocationCoordinate2D?) -> String {
                guard let c else { return "-" }
                return String(format: "%.5f,%.5f", c.latitude, c.longitude)
            }
            return "\(showRoutePins):\(isDark):\(fmt(anchor)):\(fmt(pickup)):\(fmt(secondStop)):\(fmt(dropoff))"
        }

        private static func carsSignature(
            assignedCoord: CLLocationCoordinate2D?,
            assignedBearing: Double?,
            assignedClass: String?,
            assignedColor: String?,
            showNearby: Bool,
            enable3d: Bool,
            nearby: [NearbyCaptainMarker]
        ) -> String {
            if let c = assignedCoord {
                let b = Int((assignedBearing ?? 0).rounded())
                return String(format: "A:%d:%.5f,%.5f:%d:%@:%@", enable3d ? 1 : 0, c.latitude, c.longitude, b, assignedClass ?? "", assignedColor ?? "")
            }
            guard showNearby, !nearby.isEmpty else { return "none:\(enable3d)" }
            let listKey = nearby.prefix(10).map {
                String(format: "%.4f,%.4f,%d", $0.lat, $0.lng, Int(($0.bearing ?? 0).rounded()))
            }.joined(separator: ";")
            return "N:\(enable3d):\(listKey)"
        }

        private static func cameraFitting(
            coordinates: [CLLocationCoordinate2D],
            topPadding: CGFloat,
            bottomPadding: CGFloat,
            viewportHeight: CGFloat
        ) -> CameraOptions {
            let lats = coordinates.map(\.latitude)
            let lngs = coordinates.map(\.longitude)
            let minLat = lats.min() ?? GeoMath.baghdadCenter.lat
            let maxLat = lats.max() ?? GeoMath.baghdadCenter.lat
            let minLng = lngs.min() ?? GeoMath.baghdadCenter.lng
            let maxLng = lngs.max() ?? GeoMath.baghdadCenter.lng

            let spanLat = max(maxLat - minLat, 0.005)
            let spanLng = max(maxLng - minLng, 0.005)
            let rawCenter = CLLocationCoordinate2D(
                latitude: (minLat + maxLat) / 2.0,
                longitude: (minLng + maxLng) / 2.0
            )
            let center = MapboxMapView.validatedCoordinate(rawCenter) ?? GeoMath.baghdadCenter.coordinate
            let paddedSpan = max(spanLat * 1.9, spanLng * 1.45, 0.012)
            let zoom = min(14.8, max(10.5, log2(360.0 / (paddedSpan * 2.0))))
            let insets = MapboxMapView.clampedInsets(
                top: topPadding,
                bottom: bottomPadding,
                horizontal: 36,
                height: viewportHeight
            )
            return CameraOptions(center: center, padding: insets, zoom: zoom)
        }

        private static func splitRoundTripCoordinates(
            _ coords: [CLLocationCoordinate2D],
            isRoundTrip: Bool,
            dropoff: CLLocationCoordinate2D?
        ) -> ([CLLocationCoordinate2D], [CLLocationCoordinate2D]) {
            guard isRoundTrip, coords.count >= 4, let dropoff else {
                return (coords, [])
            }
            var bestIdx = coords.count / 2
            var bestDist = Double.greatestFiniteMagnitude
            let dropLoc = CLLocation(latitude: dropoff.latitude, longitude: dropoff.longitude)
            for idx in 1..<(coords.count - 1) {
                let d = CLLocation(latitude: coords[idx].latitude, longitude: coords[idx].longitude).distance(from: dropLoc)
                if d < bestDist {
                    bestDist = d
                    bestIdx = idx
                }
            }
            guard bestDist < 120.0, bestIdx >= 1, bestIdx < coords.count - 1 else {
                return (coords, [])
            }
            return (Array(coords[0...bestIdx]), Array(coords[bestIdx...]))
        }

        private static func pathsDiverge(
            outbound: [CLLocationCoordinate2D],
            returnLeg: [CLLocationCoordinate2D],
            thresholdMeters: Double
        ) -> Bool {
            guard !outbound.isEmpty, returnLeg.count >= 2 else { return false }
            let step = max(1, returnLeg.count / 10)
            var idx = 0
            while idx < returnLeg.count {
                let pt = CLLocation(latitude: returnLeg[idx].latitude, longitude: returnLeg[idx].longitude)
                var minDist = Double.greatestFiniteMagnitude
                for outCoord in outbound {
                    let d = pt.distance(from: CLLocation(latitude: outCoord.latitude, longitude: outCoord.longitude))
                    if d < minDist { minDist = d }
                }
                if minDist >= thresholdMeters {
                    return true
                }
                idx += step
            }
            return false
        }

        private static func dashedLineSegments(
            for coords: [CLLocationCoordinate2D],
            dashMeters: Double,
            gapMeters: Double
        ) -> [[CLLocationCoordinate2D]] {
            guard coords.count >= 2 else { return [] }
            var segments: [[CLLocationCoordinate2D]] = []
            var drawing = true
            var remainingTarget = dashMeters
            var currentSegment: [CLLocationCoordinate2D] = [coords[0]]
            var prev = coords[0]

            for i in 1..<coords.count {
                var next = coords[i]
                while true {
                    let segLen = CLLocation(latitude: prev.latitude, longitude: prev.longitude)
                        .distance(from: CLLocation(latitude: next.latitude, longitude: next.longitude))
                    if segLen <= 0.5 {
                        prev = next
                        break
                    }
                    if segLen <= remainingTarget {
                        if drawing { currentSegment.append(next) }
                        remainingTarget -= segLen
                        prev = next
                        break
                    } else {
                        let frac = remainingTarget / segLen
                        let mid = CLLocationCoordinate2D(
                            latitude: prev.latitude + (next.latitude - prev.latitude) * frac,
                            longitude: prev.longitude + (next.longitude - prev.longitude) * frac
                        )
                        if drawing {
                            currentSegment.append(mid)
                            if currentSegment.count >= 2 { segments.append(currentSegment) }
                            currentSegment = []
                        } else {
                            currentSegment = [mid]
                        }
                        drawing.toggle()
                        remainingTarget = drawing ? dashMeters : gapMeters
                        prev = mid
                    }
                }
            }
            if drawing && currentSegment.count >= 2 {
                segments.append(currentSegment)
            }
            return segments
        }
        #else
        weak var mkMapView: MKMapView?

        func syncMapKitCameraAndOverlays(_ map: MKMapView) {
            if lastCommandId != parent.cameraCommandId {
                lastCommandId = parent.cameraCommandId
                let region = MKCoordinateRegion(
                    center: parent.cameraTarget,
                    span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)
                )
                map.setRegion(region, animated: true)
            }

            map.removeOverlays(map.overlays)
            if parent.routeCoordinates.count >= 2 {
                let polyline = MKPolyline(coordinates: parent.routeCoordinates, count: parent.routeCoordinates.count)
                map.addOverlay(polyline)
            }

            map.removeAnnotations(map.annotations)
            if parent.showRoutePins {
                if let pickup = parent.pickupCoordinate {
                    let ann = MKPointAnnotation()
                    ann.coordinate = pickup
                    ann.title = "نقطة الانطلاق"
                    map.addAnnotation(ann)
                }
                if let dropoff = parent.dropoffCoordinate {
                    let ann = MKPointAnnotation()
                    ann.coordinate = dropoff
                    ann.title = "الوجهة"
                    map.addAnnotation(ann)
                }
            }
            if let captainCoord = parent.assignedCaptainCoordinate {
                let ann = MKPointAnnotation()
                ann.coordinate = captainCoord
                ann.title = "الكابتن"
                map.addAnnotation(ann)
            }
        }
        #endif

        init(_ parent: MapboxMapView) {
            self.parent = parent
        }
    }
}

#if canImport(MapboxMaps)
/// Protects `MapView` (Metal surface) from Mapbox v11 `size is empty` assertions during zero-frame SwiftUI transitions,
/// and hosts the UIKit-locked searching radar ring directly over the pickup coordinate.
fileprivate final class SafeMapContainerView: UIView {
    private(set) weak var mapView: MapView?
    private let pulseView = SearchingPulseRingView(frame: CGRect(x: 0, y: 0, width: 156, height: 156))

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        pulseView.isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func attach(mapView: MapView) {
        self.mapView = mapView
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        if bounds.width >= 1, bounds.height >= 1 {
            mapView.frame = bounds
        }
        addSubview(mapView)
        addSubview(pulseView)
    }

    func updateSearchingPulse(isActive: Bool, pickup: CLLocationCoordinate2D?, mapView: MapView?) {
        guard isActive,
              let pickup,
              CLLocationCoordinate2DIsValid(pickup),
              let mapView,
              bounds.width >= 1,
              bounds.height >= 1 else {
            pulseView.isHidden = true
            pulseView.stopAnimating()
            return
        }
        let pt = mapView.mapboxMap.point(for: pickup)
        guard pt.x.isFinite, pt.y.isFinite else {
            pulseView.isHidden = true
            pulseView.stopAnimating()
            return
        }
        pulseView.center = CGPoint(x: pt.x, y: pt.y - 16)
        if pulseView.isHidden {
            pulseView.isHidden = false
        }
        pulseView.startAnimatingIfNeeded()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let mapView, bounds.width >= 1, bounds.height >= 1 else { return }
        if mapView.frame != bounds {
            mapView.frame = bounds
        }
    }
}

private final class SearchingPulseRingView: UIView {
    /// Three emerald radar rings and a soft glow, all around the pickup pin.
    private let rings = [CAShapeLayer(), CAShapeLayer(), CAShapeLayer()]
    private let glow = CAShapeLayer()
    private var isAnimating = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        setupLayers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    private func setupLayers() {
        let emerald = UIColor(hex: 0x16A37A)
        glow.fillColor = emerald.withAlphaComponent(0.30).cgColor
        glow.shadowColor = emerald.cgColor
        glow.shadowOpacity = 0.9
        glow.shadowRadius = 10
        glow.shadowOffset = .zero
        glow.opacity = 0
        layer.addSublayer(glow)
        for ring in rings {
            ring.fillColor = emerald.withAlphaComponent(0.20).cgColor
            ring.strokeColor = emerald.cgColor
            ring.lineWidth = 2.0
            ring.opacity = 0
            layer.addSublayer(ring)
        }
        layoutRings()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutRings()
    }

    private func layoutRings() {
        let path = UIBezierPath(ovalIn: bounds.insetBy(dx: 8, dy: 8)).cgPath
        for ring in rings {
            ring.frame = bounds
            ring.path = path
        }
        glow.frame = bounds
        glow.path = UIBezierPath(ovalIn: bounds.insetBy(dx: bounds.width * 0.36, dy: bounds.height * 0.36)).cgPath
    }

    func startAnimatingIfNeeded() {
        guard !isAnimating else { return }
        isAnimating = true
        if UIAccessibility.isReduceMotionEnabled {
            for (index, ring) in rings.enumerated() {
                let scale = 0.4 + 0.3 * CGFloat(index)
                ring.transform = CATransform3DMakeScale(scale, scale, 1)
                ring.opacity = 0.30 - 0.10 * Float(index)
            }
            glow.opacity = 0.8
            return
        }
        for (index, ring) in rings.enumerated() {
            ring.transform = CATransform3DIdentity
            addPulseAnimation(to: ring, delay: Self.cycle * Double(index) / Double(rings.count))
        }
        let breathe = CABasicAnimation(keyPath: "opacity")
        breathe.fromValue = 0.45
        breathe.toValue = 1.0
        breathe.duration = 1.1
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        breathe.isRemovedOnCompletion = false
        glow.add(breathe, forKey: "yabaRadarGlow")
    }

    func stopAnimating() {
        guard isAnimating else { return }
        isAnimating = false
        for target in rings + [glow] {
            target.removeAllAnimations()
            target.opacity = 0
        }
    }

    private static let cycle: CFTimeInterval = 2.7

    private func addPulseAnimation(to target: CAShapeLayer, delay: CFTimeInterval) {
        target.removeAllAnimations()

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.22
        scale.toValue = 1.0

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.45
        fade.toValue = 0.0

        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = Self.cycle
        group.repeatCount = .infinity
        group.beginTime = CACurrentMediaTime() + delay
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = false
        target.add(group, forKey: "yabaRadarPulse")
    }
}

extension MapboxMapView.Coordinator: GestureManagerDelegate {
    public nonisolated func gestureManager(_ gestureManager: GestureManager, didBegin gestureType: GestureType) {
        if gestureType != .singleTap {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.userInitiatedCameraMove = true
                self.lastSettledCenterKey = ""
                if !self.isCameraInMotion {
                    self.isCameraInMotion = true
                    if !self.parent.showRoutePins {
                        self.parent.onDragStateChanged(true)
                    }
                }
            }
        }
    }

    public nonisolated func gestureManager(_ gestureManager: GestureManager, didEnd gestureType: GestureType, willAnimate: Bool) {
        if !willAnimate, gestureType != .singleTap {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isCameraInMotion = false
                if !self.parent.showRoutePins {
                    self.parent.onDragStateChanged(false)
                }
                if let mv = self.mapView {
                    let center = mv.mapboxMap.cameraState.center
                    self.emitCameraSettledIfNeeded(center: center)
                }
            }
        }
    }

    public nonisolated func gestureManager(_ gestureManager: GestureManager, didEndAnimatingFor gestureType: GestureType) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isCameraInMotion = false
            if !self.parent.showRoutePins {
                self.parent.onDragStateChanged(false)
            }
            if let mv = self.mapView {
                let center = mv.mapboxMap.cameraState.center
                self.emitCameraSettledIfNeeded(center: center)
            }
        }
    }
}
#else
extension MapboxMapView.Coordinator: MKMapViewDelegate {
    public func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
        parent.onDragStateChanged(true)
    }

    public func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        parent.onDragStateChanged(false)
        parent.onCameraIdle(mapView.centerCoordinate)
        parent.onCameraSettled(mapView.centerCoordinate, true)
    }

    public func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let polyline = overlay as? MKPolyline {
            let renderer = MKPolylineRenderer(polyline: polyline)
            renderer.strokeColor = UIColor(hex: 0x1AB3D9)
            renderer.lineWidth = 5
            return renderer
        }
        return MKOverlayRenderer(overlay: overlay)
    }
}
#endif

// MARK: - Branded Pin & Car Bitmap Generators (`YabaGoogleMarkers.kt` parity)

private enum YabaMapMarkerImages {
    static func pickupPin(isDark: Bool) -> UIImage {
        let size = CGSize(width: 40, height: 52)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let cx: CGFloat = 20
            let headCy: CGFloat = 18
            let tipY: CGFloat = 49
            let primary = UIColor(hex: isDark ? 0x16A34A : 0x0F4D3F)

            cg.setFillColor(primary.cgColor)
            cg.move(to: CGPoint(x: cx - 9, y: headCy + 6))
            cg.addLine(to: CGPoint(x: cx + 9, y: headCy + 6))
            cg.addLine(to: CGPoint(x: cx, y: tipY))
            cg.closePath()
            cg.fillPath()

            cg.setFillColor(UIColor(hex: 0xFFFDF8).cgColor)
            cg.fillEllipse(in: CGRect(x: cx - 15.5, y: headCy - 15.5, width: 31, height: 31))

            cg.setFillColor(primary.cgColor)
            cg.fillEllipse(in: CGRect(x: cx - 12.8, y: headCy - 12.8, width: 25.6, height: 25.6))

            cg.setFillColor(UIColor(hex: 0xF5EBD4).cgColor)
            cg.fillEllipse(in: CGRect(x: cx - 4.8, y: headCy - 4.8, width: 9.6, height: 9.6))
        }
    }

    static func numberedStopPin(number: Int, fillHex: UInt32, ringHex: UInt32) -> UIImage {
        let size = CGSize(width: 40, height: 52)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let cx: CGFloat = 20
            let headCy: CGFloat = 18
            let tipY: CGFloat = 49
            let fillColor = UIColor(hex: fillHex)

            cg.setFillColor(fillColor.cgColor)
            cg.move(to: CGPoint(x: cx - 8.5, y: headCy + 6))
            cg.addLine(to: CGPoint(x: cx + 8.5, y: headCy + 6))
            cg.addLine(to: CGPoint(x: cx, y: tipY))
            cg.closePath()
            cg.fillPath()

            cg.setFillColor(UIColor(hex: ringHex).cgColor)
            cg.fillEllipse(in: CGRect(x: cx - 15.5, y: headCy - 15.5, width: 31, height: 31))

            cg.setFillColor(fillColor.cgColor)
            cg.fillEllipse(in: CGRect(x: cx - 12.8, y: headCy - 12.8, width: 25.6, height: 25.6))

            let attrs: [NSAttributedString.Key: Any] = [
                .font: YabaTypography.uiFont(size: 14, weight: .bold),
                .foregroundColor: UIColor.white
            ]
            let str = NSString(string: "\(number)")
            let textSize = str.size(withAttributes: attrs)
            str.draw(
                at: CGPoint(x: cx - textSize.width / 2, y: headCy - textSize.height / 2),
                withAttributes: attrs
            )
        }
    }

    static func dropoffPin() -> UIImage {
        let size = CGSize(width: 40, height: 52)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let cx: CGFloat = 20
            let boxSize: CGFloat = 26
            let boxLeft = cx - boxSize / 2
            let boxTop: CGFloat = 4

            cg.setFillColor(UIColor(hex: 0x1E293B).cgColor)
            cg.fill(CGRect(x: cx - 2.2, y: boxTop + boxSize - 2, width: 4.4, height: 21))

            let outer = UIBezierPath(
                roundedRect: CGRect(x: boxLeft - 2, y: boxTop - 2, width: boxSize + 4, height: boxSize + 4),
                cornerRadius: 8.5
            )
            UIColor.white.setFill()
            outer.fill()

            let head = UIBezierPath(
                roundedRect: CGRect(x: boxLeft, y: boxTop, width: boxSize, height: boxSize),
                cornerRadius: 7
            )
            UIColor(hex: 0xB88A4B).setFill()
            head.fill()

            let inner = UIBezierPath(
                roundedRect: CGRect(x: cx - 4.6, y: boxTop + boxSize / 2 - 4.6, width: 9.2, height: 9.2),
                cornerRadius: 1.8
            )
            UIColor(hex: 0x141918).setFill()
            inner.fill()
        }
    }

    static func userPuckTop() -> UIImage {
        let size = CGSize(width: 26, height: 26)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor.white.cgColor)
            cg.fillEllipse(in: CGRect(x: 1, y: 1, width: 24, height: 24))
            cg.setFillColor(UIColor(hex: 0x1D74F5).cgColor)
            cg.fillEllipse(in: CGRect(x: 4, y: 4, width: 18, height: 18))
        }
    }

    static func userPuckBearing() -> UIImage {
        let size = CGSize(width: 44, height: 44)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let cx = size.width / 2
            cg.setFillColor(UIColor(hex: 0x1D74F5).withAlphaComponent(0.9).cgColor)
            cg.move(to: CGPoint(x: cx, y: 2))
            cg.addLine(to: CGPoint(x: cx + 6.5, y: 11))
            cg.addLine(to: CGPoint(x: cx - 6.5, y: 11))
            cg.closePath()
            cg.fillPath()
        }
    }

    static func userPuckShadow() -> UIImage {
        let size = CGSize(width: 34, height: 34)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor.black.withAlphaComponent(0.18).cgColor)
            cg.fillEllipse(in: CGRect(x: 2, y: 3, width: 30, height: 30))
        }
    }

    static func anchorPin() -> UIImage {
        let size = CGSize(width: 34, height: 34)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(hex: 0xF5D061).cgColor)
            cg.fillEllipse(in: CGRect(x: 1, y: 1, width: 32, height: 32))
            cg.setFillColor(UIColor(hex: 0x0F4D3F).cgColor)
            cg.fillEllipse(in: CGRect(x: 4, y: 4, width: 26, height: 26))
        }
    }

    static func sedanCar(colorHex: String? = nil, small: Bool = false) -> UIImage {
        let w: CGFloat = small ? 28 : 36
        let h: CGFloat = small ? 48 : 60
        let size = CGSize(width: w, height: h)
        let bodyColor = Self.resolveCarColor(colorHex)

        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            // Drop shadow
            cg.setFillColor(UIColor.black.withAlphaComponent(0.24).cgColor)
            cg.fillEllipse(in: CGRect(x: 2, y: 3, width: w - 4, height: h - 4))

            // Chassis
            let bodyPath = UIBezierPath(roundedRect: CGRect(x: 4, y: 3, width: w - 8, height: h - 6), cornerRadius: w * 0.28)
            bodyColor.setFill()
            bodyPath.fill()
            UIColor(hex: 0x1E293B).setStroke()
            bodyPath.lineWidth = 1.5
            bodyPath.stroke()

            // Windshield & Rear glass
            let glass = UIBezierPath(roundedRect: CGRect(x: 7, y: h * 0.22, width: w - 14, height: h * 0.50), cornerRadius: 5)
            UIColor(hex: 0x0F172A).setFill()
            glass.fill()

            // Roof panel
            let roof = UIBezierPath(roundedRect: CGRect(x: 8.5, y: h * 0.36, width: w - 17, height: h * 0.24), cornerRadius: 3)
            bodyColor.setFill()
            roof.fill()

            // Headlights
            cg.setFillColor(UIColor(hex: 0xFEF08A).cgColor)
            cg.fillEllipse(in: CGRect(x: 6, y: 4, width: 4.5, height: 3.5))
            cg.fillEllipse(in: CGRect(x: w - 10.5, y: 4, width: 4.5, height: 3.5))
        }
    }

    private static func resolveCarColor(_ raw: String?) -> UIColor {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "white", "أبيض": return UIColor(hex: 0xF8FAFC)
        case "silver", "فضي": return UIColor(hex: 0xCBD5E1)
        case "black", "أسود": return UIColor(hex: 0x1E293B)
        case "yellow", "أصفر": return UIColor(hex: 0xFBBF24)
        case "red", "أحمر": return UIColor(hex: 0xEF4444)
        case "blue", "أزرق": return UIColor(hex: 0x3B82F6)
        case "charcoal", "رصاصي", "رمادي": return UIColor(hex: 0x475569)
        case "green", "أخضر": return UIColor(hex: 0x10B981)
        default: return UIColor(hex: 0x1AB3D9)
        }
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
