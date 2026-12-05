import Foundation

extension Notification.Name {
  static let microphonePreferencesDidChange = Notification.Name("fr.lalfred.dictate.microphonePreferencesDidChange")
}

/// How the user wants the microphone to be chosen when a dictation starts.
nonisolated struct MicrophonePreferences: Codable, Equatable, Sendable {
  enum Mode: String, Codable, Sendable {
    case systemDefault
    case priorityList
  }

  /// One physical microphone, known under one uid per USB port it has been plugged into.
  struct RememberedMicrophone: Codable, Equatable, Sendable, Identifiable {
    /// Never empty; the first one identifies the entry.
    var uids: [String]
    var name: String
    /// Missing in lists saved before it was remembered.
    var modelUID: String?

    var id: String { uids[0] }

    private enum CodingKeys: String, CodingKey {
      case uids, name, modelUID
    }
  }

  var mode: Mode = .systemDefault
  /// Most preferred first. Used in `priorityList` mode.
  var priority: [RememberedMicrophone] = []
  /// In `systemDefault` mode, uses the Mac's microphone instead of a Bluetooth default input, which
  /// would switch the headphones to their lower quality call mode.
  var avoidBluetoothMicrophone = true

  /// Remembers the ports of known microphones, then appends the microphones not remembered yet.
  func remembering(_ devices: [InputDevice]) -> MicrophonePreferences {
    var updated = rememberingPorts(of: devices)
    let rememberedUIDs = Set(updated.priority.flatMap(\.uids))
    updated.priority += devices.filter { !rememberedUIDs.contains($0.uid) }.map(RememberedMicrophone.init)
    return updated
  }

  /// Adds a device seen on a new port to the entry of its model that has no other port connected,
  /// so two identical microphones connected together stay two entries.
  func rememberingPorts(of devices: [InputDevice]) -> MicrophonePreferences {
    let connectedUIDs = Set(devices.map(\.uid))
    var updated = self
    updated.priority = Self.mergingLegacyDuplicates(priority, connectedUIDs: connectedUIDs)
    for device in devices {
      guard let index = updated.entryIndex(for: device, connectedUIDs: connectedUIDs) else { continue }
      updated.priority[index].remember(device)
    }
    return updated
  }

  private func entryIndex(for device: InputDevice, connectedUIDs: Set<String>) -> Int? {
    priority.firstIndex { $0.uids.contains(device.uid) }
      ?? priority.firstIndex { $0.isSameModel(as: device) && !$0.isConnected(among: connectedUIDs) }
  }

  /// Lists saved before ports were remembered hold one entry per port: those merge into the first
  /// one, unless both are connected.
  private static func mergingLegacyDuplicates(
    _ priority: [RememberedMicrophone],
    connectedUIDs: Set<String>
  ) -> [RememberedMicrophone] {
    priority.reduce(into: []) { kept, microphone in
      guard let index = kept.firstIndex(where: { $0.isLegacyDuplicate(of: microphone, connectedUIDs: connectedUIDs) }) else {
        kept.append(microphone)
        return
      }
      kept[index].uids += microphone.uids
    }
  }

  func moving(id: RememberedMicrophone.ID, by offset: Int) -> MicrophonePreferences {
    guard let index = priority.firstIndex(where: { $0.id == id }) else { return self }
    return moving(id: id, toIndex: index + offset)
  }

  /// Moves the microphone so it ends up at `destination` in the list, clamped to the list's bounds.
  func moving(id: RememberedMicrophone.ID, toIndex destination: Int) -> MicrophonePreferences {
    guard let index = priority.firstIndex(where: { $0.id == id }) else { return self }
    var updated = self
    let microphone = updated.priority.remove(at: index)
    updated.priority.insert(microphone, at: min(max(destination, 0), updated.priority.count))
    return updated
  }

  func removing(id: RememberedMicrophone.ID) -> MicrophonePreferences {
    var updated = self
    updated.priority.removeAll { $0.id == id }
    return updated
  }
}

extension MicrophonePreferences.RememberedMicrophone {
  private enum LegacyCodingKeys: String, CodingKey {
    case uid
  }

  init(_ device: InputDevice) {
    self.init(uids: [device.uid], name: device.name, modelUID: device.modelUID)
  }

  /// Reads lists saved with a single `uid` per microphone.
  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let uids = try container.decodeIfPresent([String].self, forKey: .uids)
      ?? [decoder.container(keyedBy: LegacyCodingKeys.self).decode(String.self, forKey: .uid)]
    guard !uids.isEmpty else {
      throw DecodingError.dataCorruptedError(forKey: .uids, in: container, debugDescription: "A microphone needs a uid")
    }
    self.init(
      uids: uids,
      name: try container.decode(String.self, forKey: .name),
      modelUID: try container.decodeIfPresent(String.self, forKey: .modelUID)
    )
  }

  func isConnected(among connectedUIDs: Set<String>) -> Bool {
    uids.contains(where: connectedUIDs.contains)
  }

  func connectedDevice(among devices: [InputDevice]) -> InputDevice? {
    devices.first { uids.contains($0.uid) }
  }

  /// By model when both know it, otherwise by name, for entries saved before the model was.
  func isSameModel(as device: InputDevice) -> Bool {
    guard let modelUID, let deviceModelUID = device.modelUID else { return name == device.name }
    return modelUID == deviceModelUID
  }

  /// Entries saved before the model was remembered, so identical microphones remembered since stay apart.
  func isLegacyDuplicate(of other: Self, connectedUIDs: Set<String>) -> Bool {
    let isLegacy = modelUID == nil || other.modelUID == nil
    let areBothConnected = isConnected(among: connectedUIDs) && other.isConnected(among: connectedUIDs)
    return isLegacy && !areBothConnected && name == other.name
  }

  mutating func remember(_ device: InputDevice) {
    name = device.name
    modelUID = device.modelUID ?? modelUID
    guard !uids.contains(device.uid) else { return }
    uids.append(device.uid)
  }
}

struct MicrophonePreferencesStore {
  private let store: UserDefaultsCodableStore<MicrophonePreferences>

  init(defaults: UserDefaults = .standard) {
    store = UserDefaultsCodableStore(key: AppDefaultsKey.microphonePreferences, userDefaults: defaults)
  }

  func load() -> MicrophonePreferences {
    store.load() ?? MicrophonePreferences()
  }

  func save(_ preferences: MicrophonePreferences) {
    guard preferences != load() else { return }
    store.save(preferences)
    NotificationCenter.default.post(name: .microphonePreferencesDidChange, object: nil)
  }
}
