import Foundation

extension BridgeAppModel {
    /// In mic-toggle/hold-voice mode a press starts the microphone stream without
    /// touching the configured voice input tool. If the press is still held at
    /// this mode's 0.4s threshold, submit the voice shortcut for a normal
    /// hold-to-talk recognition session.
    func scheduleG9N9NMicToggleHoldVoiceActivation(
        bridge: BluetoothRemoteBridge,
        identifier: UUID,
        startedAt: TimeInterval
    ) {
        smartToggle.voiceActivationTimer?.cancel()
        smartToggle.voiceActivationTimer = nil
        smartToggle.voiceActivationGeneration &+= 1
        let generation = smartToggle.voiceActivationGeneration
        let elapsed = max(0, bridge.nowUptime() - startedAt)
        let delay = max(0, smartToggle.state.activeHoldThreshold - elapsed)
        AppLogger.shared.write(
            "G9N9N MIC_TOGGLE_HOLD_VOICE scheduled delay_ms=\(Int((delay * 1_000).rounded())) generation=\(generation)"
        )
        smartToggle.voiceActivationTimer = scheduleSmartToggle(delay) { [weak self, weak bridge] in
            guard let self, let bridge,
                  self.smartToggle.voiceActivationGeneration == generation,
                  self.smartToggle.ownerBridgeID == identifier,
                  case let .physicalPressed(ownerID, _, releasedAt) = self.smartToggle.phase,
                  ownerID == identifier, releasedAt == nil,
                  self.voiceSession.isActive,
                  self.voiceSession.activeDeviceIdentifier == identifier
            else { return }
            self.smartToggle.voiceActivationTimer = nil
            let forceSoftware = self.requiresOrderedVoiceFn ||
                (bridge.identifiedModel?.isATVVRemote == true && !self.settings.effectiveVoiceTapModeEnabled)
            let submitted = self.updateVoiceKeyState(
                streaming: true,
                forceSoftware: forceSoftware,
                preserveCommandAudioBuffer: true
            ) { [weak self, weak bridge] activated in
                guard let self, let bridge, activated,
                      self.voiceSession.isActive,
                      self.voiceSession.activeDeviceIdentifier == identifier
                else { return }
                self.flushPendingCommandVoiceAudio(for: bridge)
            }
            AppLogger.shared.write(
                "G9N9N MIC_TOGGLE_HOLD_VOICE submitted=\(submitted) generation=\(generation)"
            )
        }
    }
}
