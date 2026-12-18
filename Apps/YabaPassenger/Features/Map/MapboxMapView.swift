import CoreLocation
import MapKit
import SwiftUI
import UIKit
import YabaCore
#if canImport(MapboxMaps)
import MapboxMaps
#endif

// MARK: - CoreLocation Manager

@MainActor
public final class PassengerLocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published public private(set) var userCoordinate: CLLocationCoordinate2D?
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus

    private let manager = CLLocationManager()

    public override init() {
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    public func requestPermissionAndStart() {
        let status = manager.authorizationStatus
        authorizationStatus = status
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if status == .authorizedWhenInUse || status == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }

    public nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                manager.startUpdatingLocation()
            }
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        let coord = latest.coordinate
        Task { @MainActor in
            self.userCoordinate = coord
        }
    }
}

// MARK: - Interactive MapboxMapView (`UIViewRepresentable`)

public struct MapboxMapView: UIViewRepresentable {
    @Environment(\.colorScheme) private var colorScheme

    public let cameraTarget: CLLocationCoordinate2D
    public let cameraZoom: Double
    public let cameraCommandId: Int
    public let pickupCoordinate: CLLocationCoordinate2D?
    public let dropoffCoordinate: CLLocationCoordinate2D?
    public let routeCoordinates: [CLLocationCoordinate2D]
    public let showRoutePins: Bool
    public let onDragStateChanged: (Bool) -> UnitOrVoid
    public let onCameraIdle: (CLLocationCoordinate2D) -> Void

    public typealias UnitOrVoid = Void

    public init(
        cameraTarget: CLLocationCoordinate2D = GeoMath.baghdadCenter.coordinate,
        cameraZoom: Double = 13.5,
        cameraCommandId: Int = 0,
        pickupCoordinate: CLLocationCoordinate2D? = nil,
        dropoffCoordinate: CLLocationCoordinate2D? = nil,
        routeCoordinates: [CLLocationCoordinate2D] = [],
        showRoutePins: Bool = true,
        onDragStateChanged: @escaping (Bool) -> Void = { _ in },
        onCameraIdle: @escaping (CLLocationCoordinate2D) -> Void = { _ in }
    ) {
        self.cameraTarget = cameraTarget
        self.cameraZoom = cameraZoom
        self.cameraCommandId = cameraCommandId
        self.pickupCoordinate = pickupCoordinate
        self.dropoffCoordinate = dropoffCoordinate
        self.routeCoordinates = routeCoordinates
        self.showRoutePins = showRoutePins
        self.onDragStateChanged = onDragStateChanged
        self.onCameraIdle = onCameraIdle
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    #if canImport(MapboxMaps)
    public func makeUIView(context: Context) -> MapView {
        let initialCamera = CameraOptions(center: cameraTarget, zoom: cameraZoom)
        let initOptions = MapInitOptions(cameraOptions: initialCamera)
        let mapView = MapView(frame: .zero, mapInitOptions: initOptions)

        let isDark = colorScheme == .dark
        mapView.mapboxMap.loadStyle(isDark ? .dark : .streets)
        mapView.location.options.puckType = .puck2D()
        mapView.gestures.delegate = context.coordinator

        let routeCasingManager = mapView.annotations.makePolylineAnnotationManager(id: "yaba-route-casing")
        let routeLineManager = mapView.annotations.makePolylineAnnotationManager(id: "yaba-route-line")
        let pinManager = mapView.annotations.makePointAnnotationManager(id: "yaba-pins")

        context.coordinator.configure(
            mapView: mapView,
            routeCasingManager: routeCasingManager,
            routeLineManager: routeLineManager,
            pinManager: pinManager,
            isDark: isDark
        )
        return mapView
    }

    public func updateUIView(_ mapView: MapView, context: Context) {
        context.coordinator.parent = self
        let isDark = colorScheme == .dark
        context.coordinator.syncStyleIfNeeded(isDark: isDark, mapView: mapView)
        context.coordinator.syncCameraIfNeeded(mapView: mapView)
        context.coordinator.syncRouteAndPins(isDark: isDark)
    }
    #else
    // Fallback when compiling on a target without MapboxMaps binary linked.
    public func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.showsUserLocation = true
        map.delegate = context.coordinator
        let region = MKCoordinateRegion(
            center: cameraTarget,
            span: MKCoordinateSpan(latitudeDelta: 0.045, longitudeDelta: 0.045)
        )
        map.setRegion(region, animated: false)
        context.coordinator.mkMapView = map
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
        private var lastRouteCount: Int = -1

        #if canImport(MapboxMaps)
        private weak var mapView: MapView?
        private var routeCasingManager: PolylineAnnotationManager?
        private var routeLineManager: PolylineAnnotationManager?
        private var pinManager: PointAnnotationManager?
        private var cancelables: [Cancelable] = []

        func configure(
            mapView: MapView,
            routeCasingManager: PolylineAnnotationManager,
            routeLineManager: PolylineAnnotationManager,
            pinManager: PointAnnotationManager,
            isDark: Bool
        ) {
            self.mapView = mapView
            self.routeCasingManager = routeCasingManager
            self.routeLineManager = routeLineManager
            self.pinManager = pinManager
            self.lastIsDark = isDark
            self.lastCommandId = parent.cameraCommandId

            let token = mapView.mapboxMap.onMapIdle.observe { [weak self] _ in
                guard let self, let mv = self.mapView else { return }
                let center = mv.mapboxMap.cameraState.center
                DispatchQueue.main.async {
                    self.parent.onDragStateChanged(false)
                    self.parent.onCameraIdle(center)
                }
            }
            cancelables.append(token)
        }

        func syncStyleIfNeeded(isDark: Bool, mapView: MapView) {
            guard lastIsDark != isDark else { return }
            lastIsDark = isDark
            mapView.mapboxMap.loadStyle(isDark ? .dark : .streets)
        }

        func syncCameraIfNeeded(mapView: MapView) {
            guard lastCommandId != parent.cameraCommandId else { return }
            lastCommandId = parent.cameraCommandId
            let options = CameraOptions(center: parent.cameraTarget, zoom: parent.cameraZoom)
            mapView.camera.ease(to: options, duration: 0.45)
        }

        func syncRouteAndPins(isDark: Bool) {
            // 1. Route Polyline + Casing
            if parent.routeCoordinates.count >= 2 {
                var casing = PolylineAnnotation(lineCoordinates: parent.routeCoordinates)
                casing.lineColor = StyleColor(isDark ? UIColor(hex: 0x0A1412) : UIColor.white)
                casing.lineWidth = 9.0

                var primary = PolylineAnnotation(lineCoordinates: parent.routeCoordinates)
                primary.lineColor = StyleColor(isDark ? UIColor(hex: 0x5CE1FF) : UIColor(hex: 0x1AB3D9))
                primary.lineWidth = 5.5

                routeCasingManager?.annotations = [casing]
                routeLineManager?.annotations = [primary]

                if lastRouteCount != parent.routeCoordinates.count, let mv = mapView {
                    lastRouteCount = parent.routeCoordinates.count
                    let fitted = Self.cameraFitting(coordinates: parent.routeCoordinates)
                    mv.camera.ease(to: fitted, duration: 0.5)
                }
            } else {
                lastRouteCount = 0
                routeCasingManager?.annotations = []
                routeLineManager?.annotations = []
            }

            // 2. Branded Pickup & Dropoff Pins
            guard parent.showRoutePins else {
                pinManager?.annotations = []
                return
            }

            var pins: [PointAnnotation] = []
            if let pickup = parent.pickupCoordinate {
                var pPin = PointAnnotation(coordinate: pickup)
                pPin.image = .init(image: YabaMapMarkerImages.pickupPin(isDark: isDark), name: "yaba-pickup-\(isDark)")
                pPin.iconAnchor = .bottom
                pins.append(pPin)
            }
            if let dropoff = parent.dropoffCoordinate {
                var dPin = PointAnnotation(coordinate: dropoff)
                dPin.image = .init(image: YabaMapMarkerImages.dropoffPin(), name: "yaba-dropoff")
                dPin.iconAnchor = .bottom
                pins.append(dPin)
            }
            pinManager?.annotations = pins
        }

        private static func cameraFitting(coordinates: [CLLocationCoordinate2D]) -> CameraOptions {
            let lats = coordinates.map(\.latitude)
            let lngs = coordinates.map(\.longitude)
            let minLat = lats.min() ?? GeoMath.baghdadCenter.lat
            let maxLat = lats.max() ?? GeoMath.baghdadCenter.lat
            let minLng = lngs.min() ?? GeoMath.baghdadCenter.lng
            let maxLng = lngs.max() ?? GeoMath.baghdadCenter.lng

            let center = CLLocationCoordinate2D(
                latitude: (minLat + maxLat) / 2.0,
                longitude: (minLng + maxLng) / 2.0
            )
            let span = max(maxLat - minLat, maxLng - minLng, 0.008)
            let zoom = min(15.2, max(10.5, log2(360.0 / (span * 2.4))))
            return CameraOptions(center: center, zoom: zoom)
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
        }
        #endif

        init(_ parent: MapboxMapView) {
            self.parent = parent
        }
    }
}

#if canImport(MapboxMaps)
extension MapboxMapView.Coordinator: GestureManagerDelegate {
    public func gestureManager(_ gestureManager: GestureManager, didBegin gestureType: GestureType) {
        if gestureType == .pan {
            DispatchQueue.main.async {
                self.parent.onDragStateChanged(true)
            }
        }
    }

    public func gestureManager(_ gestureManager: GestureManager, didEnd gestureType: GestureType, willAnimate: Bool) {
        if gestureType == .pan && !willAnimate {
            DispatchQueue.main.async {
                self.parent.onDragStateChanged(false)
            }
        }
    }

    public func gestureManager(_ gestureManager: GestureManager, didEndAnimatingFor gestureType: GestureType) {}
}
#else
extension MapboxMapView.Coordinator: MKMapViewDelegate {
    public func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
        parent.onDragStateChanged(true)
    }

    public func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        parent.onDragStateChanged(false)
        parent.onCameraIdle(mapView.centerCoordinate)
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

// MARK: - Branded Pin Bitmap Generators (mirrors `YabaGoogleMarkers.kt`)

private enum YabaMapMarkerImages {
    static func pickupPin(isDark: Bool) -> UIImage {
        let size = CGSize(width: 40, height: 52)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let cx: CGFloat = 20
            let headCy: CGFloat = 18
            let tipY: CGFloat = 49
            let primary = UIColor(hex: isDark ? 0x16A34A : 0x0F4D3F)

            // Tip
            cg.setFillColor(primary.cgColor)
            cg.move(to: CGPoint(x: cx - 9, y: headCy + 6))
            cg.addLine(to: CGPoint(x: cx + 9, y: headCy + 6))
            cg.addLine(to: CGPoint(x: cx, y: tipY))
            cg.closePath()
            cg.fillPath()

            // Ivory halo
            cg.setFillColor(UIColor(hex: 0xFFFDF8).cgColor)
            cg.fillEllipse(in: CGRect(x: cx - 15.5, y: headCy - 15.5, width: 31, height: 31))

            // Core disc
            cg.setFillColor(primary.cgColor)
            cg.fillEllipse(in: CGRect(x: cx - 12.8, y: headCy - 12.8, width: 25.6, height: 25.6))

            // Inner beige dot
            cg.setFillColor(UIColor(hex: 0xF5EBD4).cgColor)
            cg.fillEllipse(in: CGRect(x: cx - 4.8, y: headCy - 4.8, width: 9.6, height: 9.6))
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

            // Stem
            cg.setFillColor(UIColor(hex: 0x1E293B).cgColor)
            cg.fill(CGRect(x: cx - 2.2, y: boxTop + boxSize - 2, width: 4.4, height: 21))

            // White outer border
            let outer = UIBezierPath(
                roundedRect: CGRect(x: boxLeft - 2, y: boxTop - 2, width: boxSize + 4, height: boxSize + 4),
                cornerRadius: 8.5
            )
            UIColor.white.setFill()
            outer.fill()

            // Gold head
            let head = UIBezierPath(
                roundedRect: CGRect(x: boxLeft, y: boxTop, width: boxSize, height: boxSize),
                cornerRadius: 7
            )
            UIColor(hex: 0xB88A4B).setFill()
            head.fill()

            // Inner dark square
            let inner = UIBezierPath(
                roundedRect: CGRect(x: cx - 4.6, y: boxTop + boxSize / 2 - 4.6, width: 9.2, height: 9.2),
                cornerRadius: 1.8
            )
            UIColor(hex: 0x141918).setFill()
            inner.fill()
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
