import CoreAudio
import Foundation
import Testing
@testable import L_Alfred

struct MicrophonePreferencesTests {
  private typealias Devices = AudioTestDevices

  @Test func codableRoundTrip() throws {
    var preferences = MicrophonePreferences().remembering([Devices.usbMic, Devices.airPods])
    preferences.mode = .priorityList
    preferences.avoidBluetoothMicrophone = false
    let decoded = try JSONDecoder().decode(MicrophonePreferences.self, from: JSONEncoder().encode(preferences))
    #expect(decoded == preferences)
  }

  @Test func rememberingAppendsNewMicrophonesOnceAndRefreshesNames() {
    let renamed = InputDevice(id: 9, uid: "usb", name: "Yeti X", modelUID: nil, transport: .other, isInternalMic: false, isAlive: true)
    let preferences = MicrophonePreferences()
      .remembering([Devices.usbMic, Devices.airPods])
      .remembering([Devices.airPods, renamed, Devices.internalMic])
    #expect(preferences.priority.map(\.uid) == ["usb", "airpods", "internal"])
    #expect(preferences.priority.first?.name == "Yeti X")
  }

  @Test func movingReordersWithinBounds() {
    let preferences = MicrophonePreferences().remembering([Devices.usbMic, Devices.airPods, Devices.internalMic])
    #expect(preferences.moving(uid: "internal", by: -1).priority.map(\.uid) == ["usb", "internal", "airpods"])
    #expect(preferences.moving(uid: "usb", by: -1).priority.map(\.uid) == ["usb", "airpods", "internal"])
    #expect(preferences.moving(uid: "usb", by: 5).priority.map(\.uid) == ["airpods", "internal", "usb"])
  }

  @Test func movingToIndexPlacesTheMicrophoneThere() {
    let preferences = MicrophonePreferences().remembering([Devices.usbMic, Devices.airPods, Devices.internalMic])
    #expect(preferences.moving(uid: "internal", toIndex: 0).priority.map(\.uid) == ["internal", "usb", "airpods"])
    #expect(preferences.moving(uid: "usb", toIndex: 2).priority.map(\.uid) == ["airpods", "internal", "usb"])
    #expect(preferences.moving(uid: "usb", toIndex: 1).priority.map(\.uid) == ["airpods", "usb", "internal"])
    #expect(preferences.moving(uid: "airpods", toIndex: 1) == preferences)
  }

  @Test func movingToIndexClampsAndIgnoresUnknownMicrophones() {
    let preferences = MicrophonePreferences().remembering([Devices.usbMic, Devices.airPods, Devices.internalMic])
    #expect(preferences.moving(uid: "airpods", toIndex: -3).priority.map(\.uid) == ["airpods", "usb", "internal"])
    #expect(preferences.moving(uid: "airpods", toIndex: 9).priority.map(\.uid) == ["usb", "internal", "airpods"])
    #expect(preferences.moving(uid: "unknown", toIndex: 0) == preferences)
  }

  @Test func removingForgetsTheMicrophone() {
    let preferences = MicrophonePreferences().remembering([Devices.usbMic, Devices.airPods])
    #expect(preferences.removing(uid: "usb").priority.map(\.uid) == ["airpods"])
  }

  private static let dualSenseModel = "DualSense Wireless Controller:054C:0CE6"

  private func dualSense(port: String, id: AudioDeviceID = 7) -> InputDevice {
    InputDevice(
      id: id,
      uid: "AppleUSBAudioEngine:Sony Interactive Entertainment:DualSense Wireless Controller:\(port):2",
      name: "DualSense Wireless Controller",
      modelUID: Self.dualSenseModel,
      transport: .usb,
      isInternalMic: false,
      isAlive: true
    )
  }

  @Test func portChangeRebindsTheRememberedEntryInPlace() {
    let firstPort = dualSense(port: "2110000")
    let otherPort = dualSense(port: "2120000")
    let preferences = MicrophonePreferences()
      .remembering([firstPort, Devices.internalMic])
      .remembering([otherPort, Devices.internalMic])
    #expect(preferences.priority.map(\.uid) == [otherPort.uid, "internal"])
  }

  @Test func twoIdenticalConnectedMicrophonesStayDistinct() {
    let first = dualSense(port: "2110000", id: 7)
    let second = dualSense(port: "2120000", id: 8)
    let preferences = MicrophonePreferences().remembering([first]).remembering([first, second])
    #expect(preferences.priority.map(\.uid) == [first.uid, second.uid])
    #expect(preferences.remembering([first, second]) == preferences)
  }

  @Test func legacyEntryMergesByNameOnlyWhenDisconnected() {
    let legacy = MicrophonePreferences.RememberedMicrophone(uid: "old-port", name: "DualSense Wireless Controller")
    var preferences = MicrophonePreferences()
    preferences.priority = [legacy, MicrophonePreferences.RememberedMicrophone(Devices.internalMic)]
    let moved = dualSense(port: "2120000")

    let rebound = preferences.remembering([moved])
    #expect(rebound.priority.map(\.uid) == [moved.uid, "internal"])
    #expect(rebound.priority.first?.modelUID == Self.dualSenseModel)

    let legacyStillConnected = InputDevice(
      id: 9, uid: "old-port", name: legacy.name, modelUID: nil, transport: .usb, isInternalMic: false, isAlive: true
    )
    #expect(preferences.remembering([legacyStillConnected, moved]).priority.map(\.uid) == ["old-port", "internal", moved.uid])
  }

  @Test func savedDuplicatesCollapseIntoTheHigherPriorityPositionWithTheConnectedUID() {
    let connected = dualSense(port: "2120000")
    var preferences = MicrophonePreferences()
    preferences.priority = [
      MicrophonePreferences.RememberedMicrophone(uid: "old-port", name: "DualSense Wireless Controller"),
      MicrophonePreferences.RememberedMicrophone(Devices.internalMic),
      MicrophonePreferences.RememberedMicrophone(connected),
    ]
    #expect(preferences.remembering([connected]).priority.map(\.uid) == [connected.uid, "internal"])
    #expect(preferences.remembering([]).priority.map(\.uid) == ["old-port", "internal"])
  }

  @Test func listSavedWithoutModelDecodes() throws {
    let json = #"{"mode":"priorityList","priority":[{"uid":"usb","name":"Yeti"}],"avoidBluetoothMicrophone":true}"#
    let decoded = try JSONDecoder().decode(MicrophonePreferences.self, from: Data(json.utf8))
    #expect(decoded.priority == [MicrophonePreferences.RememberedMicrophone(uid: "usb", name: "Yeti", modelUID: nil)])
  }
}
