import CoreLocation
import MapKit
import SwiftUI
import UIKit
import YabaCore
#if canImport(MapboxMaps)
import MapboxMaps
#endif

/// Stable MKMapView wrapper for YabaCaptain supporting:
/// - Day/Night map style (`overrideUserInterfaceStyle` + optional Mapbox tile overlay when token exists)
/// - 2D / 3D camera pitch (`0°` vs `58°` with buildings)
/// - Zoom in / out deltas & explicit recenter without recreating map or causing white-screen flashes during drag
/// - Custom double-ring Captain Car pin + nearby radar pins + active trip markers
struct CaptainInteractiveMapView: UIViewRepresentable {
    let captainCoordinate: CLLocationCoordinate2D
    var captainHeading: Double = 0
    var mapPublicToken: String? = nil
    let isDarkMap: Bool
    let is3DEnabled: Bool
    let isOnline: Bool
    let radarRequests: [RadarRequestItem]
    let selectedRequestId: String?
    let hotspots: [DemandHotspotZone]
    let activeTrip: ActiveTripSummary?
    let recenterNonce: Int
    let zoomDeltaNonce: Int
    let zoomStep: Double
    let onSelectRadarRequest: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelectRadarRequest: onSelectRadarRequest)
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        map.delegate = context.coordinator
        map.showsUserLocation = false
        map.showsCompass = false
        map.showsScale = false
        map.showsBuildings = is3DEnabled
        map.isPitchEnabled = true
        map.isRotateEnabled = true
        map.backgroundColor = UIColor(red: isDarkMap ? 0.08 : 0.96, green: isDarkMap ? 0.12 : 0.95, blue: isDarkMap ? 0.11 : 0.92, alpha: 1.0)
        map.overrideUserInterfaceStyle = isDarkMap ? .dark : .light

        let safeCoord = validatedCoord(captainCoordinate)
        let camera = MKMapCamera(
            lookingAtCenter: safeCoord,
            fromDistance: is3DEnabled ? 850 : 1400,
            pitch: is3DEnabled ? 58 : 0,
            heading: 0
        )
        map.setCamera(camera, animated: false)
        context.coordinator.applyAppearance(
            on: map,
            isDark: isDarkMap,
            is3D: is3DEnabled,
            remoteToken: mapPublicToken,
            animated: false,
            applyCameraPitch: false
        )
        context.coordinator.syncAnnotations(
            on: map,
            captainCoordinate: safeCoord,
            requests: radarRequests,
            hotspots: hotspots,
            activeTrip: activeTrip
        )
        context.coordinator.lastRecenterNonce = recenterNonce
        context.coordinator.lastZoomDeltaNonce = zoomDeltaNonce
        return map
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let coord = context.coordinator
        coord.onSelectRadarRequest = onSelectRadarRequest

        // Never reset camera during user pan/drag; apply style & camera changes ONLY when explicit controls change.
        if coord.lastIsDark != isDarkMap || coord.lastIs3D != is3DEnabled || coord.lastRemoteToken != mapPublicToken {
            coord.applyAppearance(on: mapView, isDark: isDarkMap, is3D: is3DEnabled, remoteToken: mapPublicToken, animated: true)
        }

        let safeCoord = validatedCoord(captainCoordinate)
        if coord.lastRecenterNonce != recenterNonce {
            coord.lastRecenterNonce = recenterNonce
            let currentDist = max(350, min(8000, mapView.camera.centerCoordinateDistance))
            let cam = MKMapCamera(
                lookingAtCenter: safeCoord,
                fromDistance: currentDist,
                pitch: is3DEnabled ? 58 : 0,
                heading: mapView.camera.heading
            )
            mapView.setCamera(cam, animated: true)
        }

        if coord.lastZoomDeltaNonce != zoomDeltaNonce {
            coord.lastZoomDeltaNonce = zoomDeltaNonce
            let current = mapView.camera.copy() as? MKMapCamera ?? MKMapCamera()
            let factor = zoomStep > 0 ? 0.68 : 1.45
            current.centerCoordinateDistance = max(250, min(40_000, current.centerCoordinateDistance * factor))
            mapView.setCamera(current, animated: true)
        }

        coord.syncAnnotations(
            on: mapView,
            captainCoordinate: safeCoord,
            captainHeading: captainHeading,
            requests: radarRequests,
            hotspots: hotspots,
            activeTrip: activeTrip
        )
    }

    private func validatedCoord(_ raw: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        guard CLLocationCoordinate2DIsValid(raw),
              raw.latitude.isFinite, raw.longitude.isFinite,
              abs(raw.latitude) > 0.001 || abs(raw.longitude) > 0.001 else {
            return GeoMath.baghdadCenter.coordinate
        }
        return raw
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, MKMapViewDelegate {
        var onSelectRadarRequest: (String) -> Void
        var lastIsDark: Bool?
        var lastIs3D: Bool?
        var lastRemoteToken: String?
        var lastRecenterNonce: Int = 0
        var lastZoomDeltaNonce: Int = 0

        private var captainAnnotation: CaptainVehicleAnnotation?
        private var currentRequestIds: [String] = []
        private var currentHotspotIds: [String] = []
        private var currentTripId: String?
        private var currentRouteSignature: String = ""
        private var activeDirections: MKDirections?
        private var lastCaptainHeading: Double = 0
        private var activeTileOverlay: MKTileOverlay?
        private var annotationBuildTask: Task<Void, Never>?
        private var lastPinUpdateAt: Date = .distantPast
        private static let cachedMapboxTokenValue: String? = resolvedMapboxToken()
        private static let cachedCarPuckImage: UIImage = makeCaptainCarPuckImage()
        private static var cachedPinImages: [String: UIImage] = [:]

        init(onSelectRadarRequest: @escaping (String) -> Void) {
            self.onSelectRadarRequest = onSelectRadarRequest
        }

        func applyAppearance(
            on mapView: MKMapView,
            isDark: Bool,
            is3D: Bool,
            remoteToken: String? = nil,
            animated: Bool,
            applyCameraPitch: Bool = true
        ) {
            let darkChanged = (lastIsDark != isDark)
            let tokenChanged = (lastRemoteToken != remoteToken)
            let pitchChanged = (lastIs3D != is3D)
            lastIsDark = isDark
            lastIs3D = is3D
            lastRemoteToken = remoteToken

            mapView.overrideUserInterfaceStyle = isDark ? .dark : .light
            if pitchChanged || mapView.preferredConfiguration is MKStandardMapConfiguration == false {
                let config = MKStandardMapConfiguration(elevationStyle: is3D ? .realistic : .flat)
                config.showsTraffic = false
                config.pointOfInterestFilter = .excludingAll
                mapView.preferredConfiguration = config
                mapView.showsBuildings = is3D
            }

            if darkChanged || tokenChanged {
                if let existing = activeTileOverlay {
                    mapView.removeOverlay(existing)
                    activeTileOverlay = nil
                }
                if let token = Self.resolvedMapboxToken(explicitToken: remoteToken) ?? Self.cachedMapboxTokenValue {
                    let styleId = isDark ? "mapbox/dark-v11" : "mapbox/streets-v12"
                    let template = "https://api.mapbox.com/styles/v1/\(styleId)/tiles/256/{z}/{x}/{y}@2x?access_token=\(token)"
                    let overlay = MKTileOverlay(urlTemplate: template)
                    // Keep Apple Maps base layer intact underneath so transient Mapbox tile delays never blank the screen.
                    overlay.canReplaceMapContent = false
                    overlay.maximumZ = 20
                    mapView.addOverlay(overlay, level: .aboveLabels)
                    activeTileOverlay = overlay
                }
            }

            if applyCameraPitch && pitchChanged {
                let cam = mapView.camera.copy() as? MKMapCamera ?? MKMapCamera()
                cam.pitch = is3D ? 58 : 0
                if !cam.centerCoordinateDistance.isFinite || cam.centerCoordinateDistance <= 0 {
                    cam.centerCoordinateDistance = 900
                } else if is3D && cam.centerCoordinateDistance > 1600 {
                    cam.centerCoordinateDistance = 900
                }
                if CLLocationCoordinate2DIsValid(cam.centerCoordinate) {
                    mapView.setCamera(cam, animated: animated)
                }
            }
        }

        func syncAnnotations(
            on mapView: MKMapView,
            captainCoordinate: CLLocationCoordinate2D,
            captainHeading: Double = 0,
            requests: [RadarRequestItem],
            hotspots: [DemandHotspotZone],
            activeTrip: ActiveTripSummary?
        ) {
            lastCaptainHeading = captainHeading
            let now = Date()
            if let existingCap = captainAnnotation {
                if abs(existingCap.coordinate.latitude - captainCoordinate.latitude) > 0.00001
                    || abs(existingCap.coordinate.longitude - captainCoordinate.longitude) > 0.00001,
                   now.timeIntervalSince(lastPinUpdateAt) >= 0.15 {
                    lastPinUpdateAt = now
                    existingCap.coordinate = captainCoordinate
                }
                if let capView = mapView.view(for: existingCap) {
                    UIView.animate(withDuration: 0.25) {
                        capView.transform = CGAffineTransform(rotationAngle: CGFloat(captainHeading * .pi / 180.0))
                    }
                }
            } else {
                lastPinUpdateAt = now
                let cap = CaptainVehicleAnnotation(coordinate: captainCoordinate)
                captainAnnotation = cap
                mapView.addAnnotation(cap)
            }

            let newReqIds = requests.map(\.tripId)
            let newHotIds = hotspots.map(\.zoneId)
            let newTripId = activeTrip?.tripId
            let newRouteSig = activeTrip.map { "\($0.tripId):\($0.stage.rawValue)" } ?? ""

            if newReqIds != currentRequestIds || newHotIds != currentHotspotIds || newTripId != currentTripId || newRouteSig != currentRouteSignature {
                currentRequestIds = newReqIds
                currentHotspotIds = newHotIds
                currentTripId = newTripId
                currentRouteSignature = newRouteSig
                activeDirections?.cancel()
                activeDirections = nil
                annotationBuildTask?.cancel()

                // Offload annotation/polyline preparation off the Main Thread
                let reqSnapshot = requests
                let hotSnapshot = Array(hotspots.prefix(15))
                let tripSnapshot = activeTrip
                let capCoord = captainCoordinate
                annotationBuildTask = Task.detached(priority: .userInitiated) { [weak self, weak mapView] in
                    var builtAnnotations: [(CLLocationCoordinate2D, String?, CaptainMarkerAnnotation.Kind)] = []
                    var builtCircles: [(CLLocationCoordinate2D, CLLocationDistance, String)] = []
                    var routeRequestCoords: (origin: CLLocationCoordinate2D, dest: CLLocationCoordinate2D, pick: CLLocationCoordinate2D, drop: CLLocationCoordinate2D)?

                    if let trip = tripSnapshot {
                        let pLat = trip.pickup.lat
                        let pLng = trip.pickup.lng
                        if pLat != 0 || pLng != 0 {
                            let pickCoord = CLLocationCoordinate2D(latitude: pLat, longitude: pLng)
                            builtAnnotations.append((pickCoord, trip.pickup.addressAr, .pickup))
                            let dLat = trip.dropoff.lat
                            let dLng = trip.dropoff.lng
                            if dLat != 0 || dLng != 0 {
                                let dropCoord = CLLocationCoordinate2D(latitude: dLat, longitude: dLng)
                                builtAnnotations.append((dropCoord, trip.dropoff.addressAr, .dropoff))
                                let originCoord = (trip.stage == .accepted || trip.stage == .arrived) ? capCoord : pickCoord
                                let destCoord = (trip.stage == .accepted || trip.stage == .arrived) ? pickCoord : dropCoord
                                routeRequestCoords = (originCoord, destCoord, pickCoord, dropCoord)
                            }
                        }
                    } else {
                        for req in reqSnapshot {
                            builtAnnotations.append((
                                CLLocationCoordinate2D(latitude: req.approxLat, longitude: req.approxLng),
                                req.pickupArea ?? req.classNameAr,
                                .radarRequest(tripId: req.tripId)
                            ))
                        }
                        for zone in hotSnapshot {
                            let center = CLLocationCoordinate2D(latitude: zone.lat, longitude: zone.lng)
                            builtAnnotations.append((center, "\(zone.zoneNameAr) (\(zone.waitingRequestsCount))", .hotspot(rank: zone.rank)))
                            let radius = CLLocationDistance(min(1200, max(380, 350 + zone.waitingRequestsCount * 45)))
                            builtCircles.append((center, radius, "\(zone.waitingRequestsCount)"))
                        }
                    }

                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        guard let self, let mapView, !Task.isCancelled else { return }
                        let toRemove = mapView.annotations.filter { !($0 is CaptainVehicleAnnotation) }
                        mapView.removeAnnotations(toRemove)
                        let dynamicOverlays = mapView.overlays.filter { $0 is MKPolyline || $0 is MKCircle }
                        mapView.removeOverlays(dynamicOverlays)

                        for (coord, title, kind) in builtAnnotations {
                            mapView.addAnnotation(CaptainMarkerAnnotation(coordinate: coord, title: title, kind: kind))
                        }
                        for (center, radius, title) in builtCircles {
                            let circle = MKCircle(center: center, radius: radius)
                            circle.title = title
                            mapView.addOverlay(circle, level: .aboveRoads)
                        }
                        if let rc = routeRequestCoords {
                            self.drawStreetRoute(on: mapView, from: rc.origin, to: rc.dest, fallbackPickup: rc.pick, fallbackDropoff: rc.drop)
                        }
                    }
                }
            }
        }

        private func drawStreetRoute(
            on mapView: MKMapView,
            from origin: CLLocationCoordinate2D,
            to destination: CLLocationCoordinate2D,
            fallbackPickup: CLLocationCoordinate2D,
            fallbackDropoff: CLLocationCoordinate2D
        ) {
            let req = MKDirections.Request()
            req.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
            req.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination))
            req.transportType = .automobile
            let directions = MKDirections(request: req)
            activeDirections = directions
            directions.calculate { [weak self, weak mapView] response, _ in
                guard let mapView else { return }
                let existing = mapView.overlays.filter { $0 is MKPolyline }
                mapView.removeOverlays(existing)
                if let route = response?.routes.first {
                    mapView.addOverlay(route.polyline, level: .aboveRoads)
                } else if self != nil {
                    let coords = [fallbackPickup, fallbackDropoff]
                    mapView.addOverlay(MKPolyline(coordinates: coords, count: 2), level: .aboveRoads)
                }
            }
        }

        private static func resolvedMapboxToken(explicitToken: String? = nil) -> String? {
            if let candidate = explicitToken?.trimmingCharacters(in: .whitespacesAndNewlines),
               candidate.hasPrefix("pk."),
               !candidate.contains("YOUR_") {
                return candidate
            }
            guard let raw = Bundle.main.object(forInfoDictionaryKey: "MBXAccessToken") as? String else {
                return nil
            }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            // Security Gate: strictly accept public `pk.` tokens ONLY; never allow secret `sk.` tokens in client.
            guard !trimmed.isEmpty,
                  trimmed.hasPrefix("pk."),
                  !trimmed.contains("YOUR_") else {
                return nil
            }
            return trimmed
        }

        // MARK: - MKMapViewDelegate

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tile = overlay as? MKTileOverlay {
                return MKTileOverlayRenderer(tileOverlay: tile)
            }
            if let circle = overlay as? MKCircle {
                let renderer = MKCircleRenderer(circle: circle)
                let count = Int(circle.title ?? "1") ?? 1
                let isHighSurge = count >= 5
                let baseColor = isHighSurge
                    ? UIColor(red: 0.96, green: 0.62, blue: 0.04, alpha: 1.0)
                    : UIColor(red: 0.0, green: 0.71, blue: 0.65, alpha: 1.0)
                renderer.fillColor = baseColor.withAlphaComponent(isHighSurge ? 0.20 : 0.14)
                renderer.strokeColor = baseColor.withAlphaComponent(0.52)
                renderer.lineWidth = 1.5
                return renderer
            }
            if let polyline = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: polyline)
                renderer.strokeColor = UIColor(red: 0.08, green: 0.52, blue: 0.35, alpha: 0.92)
                renderer.lineWidth = 5
                renderer.lineCap = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is CaptainVehicleAnnotation {
                let id = "captain_vehicle_puck"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                    ?? MKAnnotationView(annotation: annotation, reuseIdentifier: id)
                view.annotation = annotation
                view.image = Self.cachedCarPuckImage
                view.canShowCallout = false
                view.centerOffset = .zero
                return view
            }

            if let marker = annotation as? CaptainMarkerAnnotation {
                let id = "captain_pin_marker"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                    ?? MKAnnotationView(annotation: marker, reuseIdentifier: id)
                view.annotation = marker
                view.canShowCallout = true
                view.image = Self.cachedPinImage(kind: marker.kind)
                view.centerOffset = CGPoint(x: 0, y: -14)
                return view
            }
            return nil
        }

        private static func cachedPinImage(kind: CaptainMarkerAnnotation.Kind) -> UIImage {
            let key: String
            switch kind {
            case .radarRequest: key = "radar"
            case .hotspot(let rank): key = "hotspot_\(rank)"
            case .pickup: key = "pickup"
            case .dropoff: key = "dropoff"
            }
            if let existing = cachedPinImages[key] {
                return existing
            }
            let rendered = makePinImage(kind: kind)
            cachedPinImages[key] = rendered
            return rendered
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            if let marker = view.annotation as? CaptainMarkerAnnotation,
               case .radarRequest(let tripId) = marker.kind {
                onSelectRadarRequest(tripId)
            }
        }

        private static func makeCaptainCarPuckImage() -> UIImage {
            let size = CGSize(width: 68, height: 68)
            let renderer = UIGraphicsImageRenderer(size: size)
            return renderer.image { ctx in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)

                // Soft outer translucent champagne halo
                UIColor(red: 0.95, green: 0.90, blue: 0.82, alpha: 0.28).setFill()
                UIBezierPath(ovalIn: CGRect(x: 4, y: 4, width: 60, height: 60)).fill()

                UIColor(red: 0.85, green: 0.77, blue: 0.61, alpha: 0.75).setStroke()
                let ring = UIBezierPath(ovalIn: CGRect(x: 4, y: 4, width: 60, height: 60))
                ring.lineWidth = 1.6
                ring.stroke()

                // Blue GPS core dot
                UIColor(red: 0.11, green: 0.45, blue: 0.96, alpha: 0.9).setFill()
                UIBezierPath(ovalIn: CGRect(x: 16, y: 16, width: 36, height: 36)).fill()

                // White stylized top-down car chassis
                let carRect = CGRect(x: center.x - 10, y: center.y - 16, width: 20, height: 32)
                let carBody = UIBezierPath(roundedRect: carRect, cornerRadius: 6)
                UIColor.white.setFill()
                carBody.fill()
                UIColor(red: 0.15, green: 0.15, blue: 0.16, alpha: 1.0).setStroke()
                carBody.lineWidth = 1.2
                carBody.stroke()

                // Windshield + rear glass
                UIColor(red: 0.16, green: 0.22, blue: 0.26, alpha: 1.0).setFill()
                UIBezierPath(roundedRect: CGRect(x: center.x - 7, y: center.y - 9, width: 14, height: 7), cornerRadius: 2).fill()
                UIBezierPath(roundedRect: CGRect(x: center.x - 6, y: center.y + 4, width: 12, height: 5), cornerRadius: 2).fill()

                // Tail lights
                UIColor(red: 0.86, green: 0.15, blue: 0.15, alpha: 1.0).setFill()
                UIBezierPath(roundedRect: CGRect(x: center.x - 8, y: center.y + 13, width: 5, height: 2.5), cornerRadius: 1).fill()
                UIBezierPath(roundedRect: CGRect(x: center.x + 3, y: center.y + 13, width: 5, height: 2.5), cornerRadius: 1).fill()

                _ = ctx
            }
        }

        private static func makePinImage(kind: CaptainMarkerAnnotation.Kind) -> UIImage {
            let size = CGSize(width: 34, height: 34)
            let renderer = UIGraphicsImageRenderer(size: size)
            return renderer.image { _ in
                let fill: UIColor
                let label: String
                switch kind {
                case .radarRequest:
                    fill = UIColor(red: 0.95, green: 0.90, blue: 0.82, alpha: 1.0)
                    label = "•"
                case .hotspot(let rank):
                    fill = UIColor(red: 0.98, green: 0.75, blue: 0.14, alpha: 1.0)
                    label = "\(rank)"
                case .pickup:
                    fill = UIColor(red: 0.08, green: 0.52, blue: 0.35, alpha: 1.0)
                    label = "P"
                case .dropoff:
                    fill = UIColor(red: 0.72, green: 0.54, blue: 0.29, alpha: 1.0)
                    label = "D"
                }

                UIColor(white: 0.08, alpha: 1.0).setStroke()
                let circle = UIBezierPath(ovalIn: CGRect(x: 3, y: 3, width: 28, height: 28))
                fill.setFill()
                circle.fill()
                circle.lineWidth = 2.2
                circle.stroke()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: YabaTypography.uiFont(size: 13, weight: .bold),
                .foregroundColor: UIColor(white: 0.08, alpha: 1.0)
            ]
                let ns = label as NSString
                let textSize = ns.size(withAttributes: attrs)
                ns.draw(
                    at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2),
                    withAttributes: attrs
                )
            }
        }
    }
}

final class CaptainVehicleAnnotation: NSObject, MKAnnotation {
    dynamic var coordinate: CLLocationCoordinate2D
    init(coordinate: CLLocationCoordinate2D) {
        self.coordinate = coordinate
    }
}

final class CaptainMarkerAnnotation: NSObject, MKAnnotation {
    enum Kind {
        case radarRequest(tripId: String)
        case hotspot(rank: Int)
        case pickup
        case dropoff
    }

    let coordinate: CLLocationCoordinate2D
    let title: String?
    let kind: Kind

    init(coordinate: CLLocationCoordinate2D, title: String?, kind: Kind) {
        self.coordinate = coordinate
        self.title = title
        self.kind = kind
    }
}
