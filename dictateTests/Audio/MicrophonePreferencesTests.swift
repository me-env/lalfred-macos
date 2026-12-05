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
    #expect(preferences.priority.map(\.id) == ["usb", "airpods", "internal"])
    #expect(preferences.priority.first?.name == "Yeti X")
  }

  @Test func movingReordersWithinBounds() {
    let preferences = MicrophonePreferences().remembering([Devices.usbMic, Devices.airPods, Devices.internalMic])
    #expect(preferences.moving(id: "internal", by: -1).priority.map(\.id) == ["usb", "internal", "airpods"])
    #expect(preferences.moving(id: "usb", by: -1).priority.map(\.id) == ["usb", "airpods", "internal"])
    #expect(preferences.moving(id: "usb", by: 5).priority.map(\.id) == ["airpods", "internal", "usb"])
  }

  @Test func movingToIndexPlacesTheMicrophoneThere() {
    let preferences = MicrophonePreferences().remembering([Devices.usbMic, Devices.airPods, Devices.internalMic])
    #expect(preferences.moving(id: "internal", toIndex: 0).priority.map(\.id) == ["internal", "usb", "airpods"])
    #expect(preferences.moving(id: "usb", toIndex: 2).priority.map(\.id) == ["airpods", "internal", "usb"])
    #expect(preferences.moving(id: "usb", toIndex: 1).priority.map(\.id) == ["airpods", "usb", "internal"])
    #expect(preferences.moving(id: "airpods", toIndex: 1) == preferences)
  }

  @Test func movingToIndexClampsAndIgnoresUnknownMicrophones() {
    let preferences = MicrophonePreferences().remembering([Devices.usbMic, Devices.airPods, Devices.internalMic])
    #expect(preferences.moving(id: "airpods", toIndex: -3).priority.map(\.id) == ["airpods", "usb", "internal"])
    #expect(preferences.moving(id: "airpods", toIndex: 9).priority.map(\.id) == ["usb", "internal", "airpods"])
    #expect(preferences.moving(id: "unknown", toIndex: 0) == preferences)
  }

  @Test func removingForgetsTheMicrophone() {
    let preferences = MicrophonePreferences().remembering([Devices.usbMic, Devices.airPods])
    #expect(preferences.removing(id: "usb").priority.map(\.id) == ["airpods"])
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

  @Test func newPortIsAddedToTheSameEntry() {
    let firstPort = dualSense(port: "2110000")
    let otherPort = dualSense(port: "2120000")
    let preferences = MicrophonePreferences()
      .remembering([firstPort, Devices.internalMic])
      .remembering([otherPort, Devices.internalMic])
    #expect(preferences.priority.map(\.uids) == [[firstPort.uid, otherPort.uid], ["internal"]])
  }

  @Test func reconnectingOnTheOldPortMatchesTheSameEntry() {
    let firstPort = dualSense(port: "2110000")
    let otherPort = dualSense(port: "2120000")
    let preferences = MicrophonePreferences().remembering([firstPort]).remembering([otherPort])
    #expect(preferences.remembering([firstPort]) == preferences)
  }

  @Test func twoIdenticalConnectedMicrophonesStaySeparate() {
    let first = dualSense(port: "2110000", id: 7)
    let second = dualSense(port: "2120000", id: 8)
    let preferences = MicrophonePreferences().remembering([first]).remembering([first, second])
    #expect(preferences.priority.map(\.uids) == [[first.uid], [second.uid]])
    #expect(preferences.remembering([second]) == preferences)
  }

  @Test func listSavedWithASingleUIDDecodes() throws {
    let json = #"{"mode":"priorityList","priority":[{"uid":"usb","name":"Yeti","modelUID":"yeti-model"}],"avoidBluetoothMicrophone":true}"#
    let decoded = try JSONDecoder().decode(MicrophonePreferences.self, from: Data(json.utf8))
    #expect(decoded.priority == [MicrophonePreferences.RememberedMicrophone(uids: ["usb"], name: "Yeti", modelUID: "yeti-model")])
  }

  @Test func legacyDuplicatesMergeIntoTheHigherPriorityEntry() {
    let connected = dualSense(port: "2120000")
    var preferences = MicrophonePreferences()
    preferences.priority = [
      MicrophonePreferences.RememberedMicrophone(uids: ["old-port"], name: "DualSense Wireless Controller"),
      MicrophonePreferences.RememberedMicrophone(Devices.internalMic),
      MicrophonePreferences.RememberedMicrophone(uids: [connected.uid], name: "DualSense Wireless Controller"),
    ]
    #expect(preferences.remembering([connected]).priority.map(\.uids) == [["old-port", connected.uid], ["internal"]])
  }

  @Test func legacyDuplicatesBothConnectedStaySeparate() {
    let first = dualSense(port: "2110000", id: 7)
    let second = dualSense(port: "2120000", id: 8)
    var preferences = MicrophonePreferences()
    preferences.priority = [
      MicrophonePreferences.RememberedMicrophone(uids: [first.uid], name: "DualSense Wireless Controller"),
      MicrophonePreferences.RememberedMicrophone(uids: [second.uid], name: "DualSense Wireless Controller"),
    ]
    #expect(preferences.remembering([first, second]).priority.map(\.uids) == [[first.uid], [second.uid]])
  }

  @Test func connectedDeviceIsFoundByAnyOfTheEntryUIDs() {
    let otherPort = dualSense(port: "2120000")
    let microphone = MicrophonePreferences.RememberedMicrophone(uids: ["old-port", otherPort.uid], name: otherPort.name)
    #expect(microphone.connectedDevice(among: [Devices.internalMic, otherPort]) == otherPort)
    #expect(microphone.isConnected(among: [otherPort.uid]))
    #expect(!microphone.isConnected(among: ["internal"]))
  }
}
