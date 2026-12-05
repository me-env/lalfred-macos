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

  struct RememberedMicrophone: Codable, Equatable, Sendable {
    /// Changes when a USB microphone is plugged into another port.
    var uid: String
    var name: String
    /// Missing in lists saved before it was remembered.
    var modelUID: String?
  }

  var mode: Mode = .systemDefault
  /// Most preferred first. Used in `priorityList` mode.
  var priority: [RememberedMicrophone] = []
  /// In `systemDefault` mode, uses the Mac's microphone instead of a Bluetooth default input, which
  /// would switch the headphones to their lower quality call mode.
  var avoidBluetoothMicrophone = true

  /// Appends the devices not remembered yet, and refreshes the names of the others.
  func remembering(_ devices: [InputDevice]) -> MicrophonePreferences {
    var updated = rebinding(devices)
    for device in devices {
      if let index = updated.priority.firstIndex(where: { $0.uid == device.uid }) {
        updated.priority[index].name = device.name
        updated.priority[index].modelUID = device.modelUID ?? updated.priority[index].modelUID
      } else {
        updated.priority.append(RememberedMicrophone(device))
      }
    }
    return updated
  }

  /// Keeps one entry per physical microphone: one plugged into another USB port takes over the
  /// disconnected entry of its model, in place. Two connected microphones always stay distinct.
  func rebinding(_ devices: [InputDevice]) -> MicrophonePreferences {
    let connectedUIDs = Set(devices.map(\.uid))
    var updated = self
    updated.priority = Self.collapsingDuplicates(priority, connectedUIDs: connectedUIDs)
    return devices.reduce(updated) { $0.rebinding($1, connectedUIDs: connectedUIDs) }
  }

  private func rebinding(_ device: InputDevice, connectedUIDs: Set<String>) -> MicrophonePreferences {
    guard !priority.contains(where: { $0.uid == device.uid }),
          let index = priority.firstIndex(where: { !connectedUIDs.contains($0.uid) && $0.isSameModel(as: RememberedMicrophone(device)) }) else {
      return self
    }
    var updated = self
    updated.priority[index].uid = device.uid
    return updated
  }

  /// Merges later entries of the same model into the earlier one, unless both are connected.
  private static func collapsingDuplicates(
    _ priority: [RememberedMicrophone],
    connectedUIDs: Set<String>
  ) -> [RememberedMicrophone] {
    priority.reduce(into: []) { kept, microphone in
      guard let index = kept.firstIndex(where: { $0.isDuplicate(of: microphone, connectedUIDs: connectedUIDs) }) else {
        kept.append(microphone)
        return
      }
      kept[index] = kept[index].merging(microphone, connectedUIDs: connectedUIDs)
    }
  }

  func moving(uid: String, by offset: Int) -> MicrophonePreferences {
    guard let index = priority.firstIndex(where: { $0.uid == uid }) else { return self }
    return moving(uid: uid, toIndex: index + offset)
  }

  /// Moves the microphone so it ends up at `destination` in the list, clamped to the list's bounds.
  func moving(uid: String, toIndex destination: Int) -> MicrophonePreferences {
    guard let index = priority.firstIndex(where: { $0.uid == uid }) else { return self }
    var updated = self
    let microphone = updated.priority.remove(at: index)
    updated.priority.insert(microphone, at: min(max(destination, 0), updated.priority.count))
    return updated
  }

  func removing(uid: String) -> MicrophonePreferences {
    var updated = self
    updated.priority.removeAll { $0.uid == uid }
    return updated
  }
}

extension MicrophonePreferences.RememberedMicrophone {
  init(_ device: InputDevice) {
    self.init(uid: device.uid, name: device.name, modelUID: device.modelUID)
  }

  /// By model when both know it, otherwise by name, for entries saved before the model was.
  func isSameModel(as other: Self) -> Bool {
    guard let modelUID, let otherModelUID = other.modelUID else { return name == other.name }
    return modelUID == otherModelUID
  }

  func isDuplicate(of other: Self, connectedUIDs: Set<String>) -> Bool {
    let areBothConnected = connectedUIDs.contains(uid) && connectedUIDs.contains(other.uid)
    return !areBothConnected && isSameModel(as: other)
  }

  /// Keeps this entry's position, with the connected uid of the two.
  func merging(_ duplicate: Self, connectedUIDs: Set<String>) -> Self {
    var merged = self
    merged.modelUID = modelUID ?? duplicate.modelUID
    guard !connectedUIDs.contains(uid), connectedUIDs.contains(duplicate.uid) else { return merged }
    merged.uid = duplicate.uid
    merged.name = duplicate.name
    return merged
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
