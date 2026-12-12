import CoreLocation
import Foundation

/// WiFi Air France à bord (liaison Starlink). Deux services, sans authentification :
/// - le routeur de bord, `wifi.airfrance.com/starlinkrouter/`, donne la position GPS précise
///   (`diagnostics`) et les identifiants de l'appareil (`sandbox-client`) ;
/// - le portail `freewifi.airfrance.com/ach/api/` (hébergé sur Internet, derrière Akamai) donne
///   le vol, une fois ces identifiants fournis. Sans eux il répond 200 mais à vide.
/// Akamai refuse l'empreinte TLS de curl : seul `URLSession` passe.
final class AirFranceDataSource: TrainDataSource {

    let descriptor = TrainProviderDescriptor(
        id: "airfrance",
        displayName: "Air France",
        // SSID non relevé : la détection passe par la sonde.
        ssids: [],
        accentHex: 0x002157,
        features: [.journey, .speed, .position],
        // `wifi.airfrance.com` résout vers une adresse publique : pas de contrôle d'hôte privé,
        // la sonde valide donc le contenu de la réponse.
        apiHost: "wifi.airfrance.com",
        symbolName: "airplane"
    )

    private let routerBase = "https://wifi.airfrance.com/starlinkrouter/"
    private let portalBase = "https://freewifi.airfrance.com/ach/api/"
    private let timeout: TimeInterval = 8

    private struct Fix {
        let latitude: Double
        let longitude: Double
        let date: Date
    }

    private let lock = NSLock()
    private var lastFix: Fix?

    func probe(completion: @escaping (Bool) -> Void) {
        APIBody.fetch(url: URL(string: routerBase + "diagnostics")!, timeout: timeout) { json in
            completion(AirFranceDataSource.looksLikeDiagnostics(json))
        }
    }

    /// Le routeur n'existe qu'à bord, et son JSON a une forme reconnaissable.
    static func looksLikeDiagnostics(_ json: [String: Any]?) -> Bool {
        guard let json else { return false }
        return json["dish"] is [String: Any] && json["router"] is [String: Any]
    }

    func fetch(completion: @escaping (TrainSnapshot?) -> Void) {
        var diagnostics: [String: Any]?
        var identity: [String: Any]?

        let group = DispatchGroup()
        group.enter()
        APIBody.fetch(url: URL(string: routerBase + "diagnostics")!, timeout: timeout) { diagnostics = $0; group.leave() }
        group.enter()
        APIBody.fetch(url: URL(string: routerBase + "sandbox-client")!, timeout: timeout) { identity = $0; group.leave() }

        group.notify(queue: .global(qos: .utility)) { [weak self] in
            guard let self, AirFranceDataSource.looksLikeDiagnostics(diagnostics) else {
                completion(nil)
                return
            }
            let diagnostics = diagnostics ?? [:]
            guard let clientId = identity?["clientId"] as? String,
                  let routerId = identity?["routerId"] as? String,
                  let query = self.query(clientId: clientId, routerId: routerId)
            else {
                completion(self.makeSnapshot(diagnostics: diagnostics, flight: nil, status: nil))
                return
            }

            var flight: [String: Any]?
            var status: [String: Any]?
            let portal = DispatchGroup()
            portal.enter()
            APIBody.fetch(url: URL(string: self.portalBase + "flightdata?" + query)!, timeout: self.timeout) { flight = $0; portal.leave() }
            portal.enter()
            APIBody.fetch(url: URL(string: self.portalBase + "payload/flightstatusdetails?" + query)!, timeout: self.timeout) { status = $0; portal.leave() }
            portal.notify(queue: .global(qos: .utility)) {
                completion(self.makeSnapshot(diagnostics: diagnostics, flight: flight, status: status))
            }
        }
    }

    private func query(clientId: String, routerId: String) -> String? {
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+"))
        guard let client = clientId.addingPercentEncoding(withAllowedCharacters: allowed),
              let router = routerId.addingPercentEncoding(withAllowedCharacters: allowed)
        else { return nil }
        return "cb=1&clientId=\(client)&routerId=\(router)"
    }

    // MARK: - Instantané

    private func makeSnapshot(diagnostics: [String: Any],
                              flight: [String: Any]?,
                              status: [String: Any]?,
                              now: Date = Date()) -> TrainSnapshot {
        let location = (diagnostics["dish"] as? [String: Any])?["location"] as? [String: Any]
        let latitude = APIValue.double(location?["latitude"])
        let longitude = APIValue.double(location?["longitude"])
        let altitude = APIValue.double(location?["altitudeMeters"])

        let motion = motion(latitude: latitude, longitude: longitude, diagnostics: diagnostics, now: now)
        let speedKmh = motion?.speedKmh ?? 0

        var raw: [String: Any] = ["diagnostics": diagnostics]
        if let flight { raw["flightdata"] = flight }
        if let status { raw["flightstatusdetails"] = status }

        var state = TrainViewState(provider: descriptor, trainNumber: nil, headerSubtitle: nil,
                                   speedKmh: speedKmh)
        state.metrics = metrics(latitude: latitude, longitude: longitude, altitude: altitude,
                                heading: motion?.headingDeg, speedKmh: speedKmh, status: status, flight: flight)

        // Sans vol identifié (portail injoignable, ou avion au sol sans plan de vol), on ne
        // montre que ce que donne le routeur.
        guard let status, let origin = status["origin"] as? [String: Any],
              let destination = status["destination"] as? [String: Any],
              let flightNumber = (flight?["flight"] as? [String: Any])?["number"] as? String,
              !flightNumber.isEmpty
        else {
            let text = altitude.map { "\(descriptor.displayName) · \(Int($0.rounded())) m" } ?? descriptor.displayName
            return TrainSnapshot(viewState: state, badge: StatusBadge(text: text, progress: nil), rawPayloads: raw)
        }

        let flightInfo = flight?["flight"] as? [String: Any]
        let departureDate = (APIValue.double(flightInfo?["departureTimeUTC"])).map { Date(timeIntervalSince1970: $0 / 1000) }
        let arrivalDate = (APIValue.double(flightInfo?["arrivalTimeUTC"])).map { Date(timeIntervalSince1970: $0 / 1000) }

        let progress = AirFranceDataSource.progress(status: status, flight: flightInfo)
        let phase = ((flightInfo?["phase"] as? String) ?? (status["flightStatus"] as? String) ?? "").uppercased()
        let landed = phase.contains("LAND") || phase.contains("ARRIV") || progress >= 1
        let airborne = !landed && (phase == "AIRBORNE" || phase == "IN_FLIGHT" || progress > 0)

        // 0 = au sol au départ, 1 = en vol ou posé à destination.
        let stoppedIndex: Int? = landed ? 1 : (airborne ? nil : 0)
        let nextStopIndex = stoppedIndex ?? 1

        let originCity = origin["city"] as? String ?? origin["name"] as? String ?? "—"
        let destinationCity = destination["city"] as? String ?? destination["name"] as? String ?? "—"
        let departureDelay = AirFranceDataSource.delayMinutes(
            scheduled: status["localDepartureTime"], estimated: status["estimatedLocalDepartureTime"])
        let arrivalDelay = AirFranceDataSource.delayMinutes(
            scheduled: status["localArrivalTime"], estimated: status["estimatedLocalArrivalTime"])

        func row(id: String, city: String, code: String?, scheduled: Any?, estimated: Any?,
                 date: Date?, delay: Int, index: Int) -> StopRow {
            StopRow(
                id: id,
                label: code.map { "\(city) (\($0))" } ?? city,
                theoricTime: scheduled as? String ?? "",
                realTime: estimated as? String ?? (scheduled as? String ?? ""),
                arrivalDate: date,
                delayMin: delay,
                status: index < nextStopIndex ? .passed : (index == nextStopIndex ? .current : .upcoming)
            )
        }
        let stops = [
            row(id: origin["code"] as? String ?? "origin", city: originCity, code: origin["code"] as? String,
                scheduled: status["localDepartureTime"], estimated: status["estimatedLocalDepartureTime"],
                date: departureDate, delay: departureDelay, index: 0),
            row(id: destination["code"] as? String ?? "destination", city: destinationCity,
                code: destination["code"] as? String,
                scheduled: status["localArrivalTime"], estimated: status["estimatedLocalArrivalTime"],
                date: arrivalDate, delay: arrivalDelay, index: 1)
        ]

        state.headerSubtitle = "\(flightNumber) · \(originCity) → \(destinationCity)"
        state.stops = stops
        state.globalProgress = progress
        state.delayMin = arrivalDelay
        state.arrivalOptions = stops.map { ArrivalOption(id: $0.id, label: $0.label) }
        state.selectedArrivalId = stops[1].id

        let badge = StatusBadge(
            text: destinationCity,
            destination: destinationCity,
            arrivalDate: arrivalDate,
            progress: progress,
            delayMin: arrivalDelay
        )
        let journey = JourneyContext(nextStopIndex: nextStopIndex,
                                     selectedArrivalIndex: 1,
                                     isStoppedAtStation: stoppedIndex != nil)
        return TrainSnapshot(viewState: state, badge: badge, rawPayloads: raw, journey: journey)
    }

    /// Avancement 0…1. `completionPercentage` est une chaîne ; à défaut, le temps de vol écoulé
    /// rapporté au temps total.
    private static func progress(status: [String: Any], flight: [String: Any]?) -> Double {
        if let percent = APIValue.double(status["completionPercentage"]) { return max(0, min(1, percent / 100)) }
        let elapsed = APIValue.double(flight?["flightProgressTime"]) ?? 0
        let remaining = APIValue.double(flight?["timeToDestination"]) ?? 0
        return elapsed + remaining > 0 ? elapsed / (elapsed + remaining) : 0
    }

    /// Retard en minutes entre deux heures locales « HH:mm » (une même journée, au tour de
    /// minuit près) ; 0 si le vol est en avance ou à l'heure.
    private static func delayMinutes(scheduled: Any?, estimated: Any?) -> Int {
        func minutes(_ value: Any?) -> Int? {
            guard let text = value as? String else { return nil }
            let parts = text.split(separator: ":").compactMap { Int($0) }
            return parts.count >= 2 ? parts[0] * 60 + parts[1] : nil
        }
        guard let planned = minutes(scheduled), let expected = minutes(estimated) else { return 0 }
        var delta = (expected - planned) % 1440
        if delta > 720 { delta -= 1440 }
        if delta < -720 { delta += 1440 }
        return max(0, delta)
    }

    // MARK: - Mouvement

    /// L'API ne donne pas la vitesse (`horizontalVelocity` reste à 0) : on la déduit de deux
    /// positions successives, datées par l'âge du dernier relevé de l'antenne.
    private func motion(latitude: Double?, longitude: Double?, diagnostics: [String: Any],
                        now: Date) -> (speedKmh: Int, headingDeg: Double?)? {
        guard let latitude, let longitude else { return nil }
        let age = (APIValue.double((diagnostics["dish"] as? [String: Any])?["lastUpdateRelativeNs"]) ?? 0) / 1e9
        let fix = Fix(latitude: latitude, longitude: longitude, date: now.addingTimeInterval(-age))

        lock.lock()
        let previous = lastFix
        // On ne remplace le relevé de référence que s'il a bougé dans le temps : deux appels
        // rapprochés recevraient la même mesure et donneraient une vitesse nulle.
        if previous == nil || fix.date.timeIntervalSince(previous!.date) >= 5 { lastFix = fix }
        lock.unlock()

        guard let previous, fix.date.timeIntervalSince(previous.date) >= 5,
              fix.date.timeIntervalSince(previous.date) <= 600 else { return nil }

        let from = CLLocation(latitude: previous.latitude, longitude: previous.longitude)
        let to = CLLocation(latitude: latitude, longitude: longitude)
        let meters = to.distance(from: from)
        let seconds = fix.date.timeIntervalSince(previous.date)
        let speed = Int((meters / seconds * 3.6).rounded())

        // Sous ~200 m le cap est du bruit.
        var heading: Double?
        if meters > 200 {
            let dLon = (longitude - previous.longitude) * .pi / 180
            let lat1 = previous.latitude * .pi / 180, lat2 = latitude * .pi / 180
            let y = sin(dLon) * cos(lat2)
            let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
            heading = (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        }
        return (speed, heading)
    }

    // MARK: - Métriques

    private func metrics(latitude: Double?, longitude: Double?, altitude: Double?, heading: Double?,
                         speedKmh: Int, status: [String: Any]?, flight: [String: Any]?) -> [MetricRow] {
        var rows: [MetricRow] = []

        if let latitude, let longitude {
            let text = String(format: "%.4f° %@ · %.4f° %@",
                              abs(latitude), latitude >= 0 ? "N" : "S",
                              abs(longitude), longitude >= 0 ? "E" : "O")
            rows.append(MetricRow(id: "position", symbol: "location.fill", text: text))
        }
        if let altitude, altitude > 0 {
            let feet = Int((altitude * 3.28084 / 100).rounded()) * 100
            rows.append(MetricRow(id: "altitude", symbol: "arrow.up",
                                  text: "\(Int(altitude.rounded())) m · \(feet) ft", span: .half))
        }
        if let heading, speedKmh > 0 {
            rows.append(MetricRow(id: "heading", symbol: "location.north.fill",
                                  text: "Cap \(Int(heading.rounded()))°", span: .half))
        }

        var identity: [String] = []
        if let name = (status?["aircraft"] as? [String: Any])?["name"] as? String {
            identity.append(name.replacingOccurrences(of: " PASSENGER", with: "").capitalized)
        }
        if let tail = status?["tail"] as? String, !tail.isEmpty { identity.append(tail) }
        identity.append("vitesse déduite de la position")
        rows.append(.footnote(identity.joined(separator: " · ")))
        return rows
    }
}
