import Foundation

extension Notification.Name {
    static let configDidChange = Notification.Name("local.micdock.configDidChange")
    static let audioSnapshotDidChange = Notification.Name("local.micdock.audioSnapshotDidChange")
    static let switchStateDidChange = Notification.Name("local.micdock.switchStateDidChange")
}

final class ConfigStore {
    static let shared = ConfigStore()

    private let defaultsKey = "local.micdock.appConfig.v1"
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private(set) var config: AppConfig {
        didSet {
            guard oldValue != config else { return }
            persist()
            NotificationCenter.default.post(name: .configDidChange, object: self)
        }
    }

    private init() {
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let loaded = try? decoder.decode(AppConfig.self, from: data) {
            self.config = loaded
        } else {
            self.config = AppConfig()
        }
    }

    private func persist() {
        guard let data = try? encoder.encode(config) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }

    func update(_ block: (inout AppConfig) -> Void) {
        var copy = config
        block(&copy)
        config = copy
    }

    func registerSeenEndpoints(_ endpoints: [InputEndpoint]) {
        update { cfg in
            var known = cfg.knownDevices
            var priority = cfg.priorityOrder

            for ep in endpoints {
                var meta = known[ep.id] ?? DeviceMetadata(
                    lastKnownName: ep.effectiveName,
                    categoryRaw: ep.category.rawValue,
                    customAlias: cfg.deviceAliases[ep.id],
                    isHidden: cfg.hiddenEndpointIDs.contains(ep.id)
                )
                meta.lastKnownName = ep.effectiveName
                meta.categoryRaw = ep.category.rawValue
                meta.customAlias = cfg.deviceAliases[ep.id]
                meta.isHidden = cfg.hiddenEndpointIDs.contains(ep.id)
                known[ep.id] = meta

                if !priority.contains(ep.id) {
                    // Insert new devices ordered by sensible category default rank
                    let insertIndex = priority.firstIndex { existingID in
                        let existingCat = known[existingID]?.category ?? .other
                        return ep.category.defaultPriorityRank < existingCat.defaultPriorityRank
                    } ?? priority.endIndex
                    priority.insert(ep.id, at: insertIndex)
                }
            }

            cfg.knownDevices = known
            cfg.priorityOrder = priority
        }
    }

    func displayName(for endpoint: InputEndpoint) -> String {
        if let alias = config.deviceAliases[endpoint.id]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !alias.isEmpty {
            return alias
        }
        return endpoint.effectiveName
    }

    func displayName(for endpointID: String, fallback: String? = nil) -> String {
        if let alias = config.deviceAliases[endpointID]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !alias.isEmpty {
            return alias
        }
        if let known = config.knownDevices[endpointID]?.lastKnownName, !known.isEmpty {
            return known
        }
        return fallback ?? endpointID
    }

    func isHidden(_ endpointID: String) -> Bool {
        config.hiddenEndpointIDs.contains(endpointID)
    }

    func setHidden(_ endpointID: String, hidden: Bool) {
        update { cfg in
            if hidden {
                cfg.hiddenEndpointIDs.insert(endpointID)
            } else {
                cfg.hiddenEndpointIDs.remove(endpointID)
            }
            if var meta = cfg.knownDevices[endpointID] {
                meta.isHidden = hidden
                cfg.knownDevices[endpointID] = meta
            }
        }
    }

    func setAlias(_ endpointID: String, alias: String?) {
        let trimmed = alias?.trimmingCharacters(in: .whitespacesAndNewlines)
        update { cfg in
            if let trimmed, !trimmed.isEmpty {
                cfg.deviceAliases[endpointID] = trimmed
            } else {
                cfg.deviceAliases.removeValue(forKey: endpointID)
            }
            if var meta = cfg.knownDevices[endpointID] {
                meta.customAlias = (trimmed?.isEmpty == false) ? trimmed : nil
                cfg.knownDevices[endpointID] = meta
            }
        }
    }

    func setCustomIcon(_ endpointID: String, iconKey: String?) {
        update { cfg in
            if let iconKey, !iconKey.isEmpty {
                cfg.customDeviceIcons[endpointID] = iconKey
            } else {
                cfg.customDeviceIcons.removeValue(forKey: endpointID)
            }
        }
    }

    func unhideAll() {
        update { cfg in
            cfg.hiddenEndpointIDs.removeAll()
            for key in cfg.knownDevices.keys {
                cfg.knownDevices[key]?.isHidden = false
            }
        }
    }

    func movePriorityToTop(_ endpointID: String) {
        update { cfg in
            cfg.priorityOrder.removeAll { $0 == endpointID }
            cfg.priorityOrder.insert(endpointID, at: 0)
        }
    }

    func setPriorityOrder(_ order: [String]) {
        update { cfg in
            cfg.priorityOrder = order
        }
    }

    func priorityRank(for endpointID: String) -> Int {
        if let idx = config.priorityOrder.firstIndex(of: endpointID) {
            return idx
        }
        let cat = config.knownDevices[endpointID]?.category ?? .other
        return 1000 + cat.defaultPriorityRank
    }

    func appendSwitchLog(from: String, to: String, reason: String) {
        let entry = SwitchLogEntry(timestamp: Date(), fromName: from, toName: to, reason: reason)
        update { cfg in
            cfg.switchLogs.insert(entry, at: 0)
            if cfg.switchLogs.count > 50 {
                cfg.switchLogs = Array(cfg.switchLogs.prefix(50))
            }
        }
    }

    func clearLogs() {
        update { cfg in
            cfg.switchLogs.removeAll()
        }
    }

    func upsertRule(_ rule: AppMicRule) {
        update { cfg in
            if let idx = cfg.appRules.firstIndex(where: { $0.id == rule.id || $0.bundleID == rule.bundleID }) {
                cfg.appRules[idx] = rule
            } else {
                cfg.appRules.append(rule)
            }
        }
    }

    func removeRule(id: UUID) {
        update { cfg in
            cfg.appRules.removeAll { $0.id == id }
        }
    }

    func setSoftMutedVolume(_ volume: Float?, for deviceUID: String) {
        update { cfg in
            if let volume {
                cfg.softMutedVolumes[deviceUID] = volume
            } else {
                cfg.softMutedVolumes.removeValue(forKey: deviceUID)
            }
        }
    }
}
