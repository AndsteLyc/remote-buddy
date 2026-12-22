import Foundation
import Testing
@testable import RemoteBuddy

@Suite("G9N9N mic-toggle hold-voice mode")
@MainActor
struct G9N9NMicToggleHoldVoiceTests {
    @Test func micToggleHoldVoiceShortTapTogglesMicrophoneWithoutVoiceShortcut() async throws {
        let fixture = try makeChromecastSmartToggleFixture(voiceButtonMode: .micToggleHoldVoice)
        let (model, bridge, clock, flushAudio, _, writtenCommands, keyEdges) = fixture
        bridge.audioStallTimeout = nil
        defer {
            model.started = false
            bridge.stop()
        }

        bridge.simulateControlPacketForTesting(Data([0x04, 0x03, 0x02, 0x01]))
        await flushAudio()
        #expect(model.isStreaming)
        #expect(model.voiceSession.isActive)
        #expect(!model.voiceKeyLatch.isHeld)
        #expect(keyEdges().isEmpty)
        model.bluetoothBridge(bridge, didDecode: [250, -240, 180])
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 3)

        clock.advance(to: 1_250)
        bridge.simulateControlPacketForTesting(Data([0x00]))
        await flushAudio()
        #expect(model.smartToggle.isAwaitingReopen)
        #expect(keyEdges().isEmpty)

        clock.advance(to: 1_370)
        #expect(writtenCommands() == [Data([0x0C, 0x00])])
        clock.advance(to: 1_400)
        bridge.simulateControlPacketForTesting(Data([0x04, 0x00, 0x02, 0x00]))
        await flushAudio()
        guard case .handsFreeActive = model.smartToggle.phase else {
            Issue.record("Expected handsFreeActive after a short mic-toggle press")
            return
        }
        #expect(model.isStreaming)
        #expect(!model.voiceKeyLatch.isHeld)
        #expect(keyEdges().isEmpty)
        #expect(!model.voiceSession.commandAudio.isWaiting)
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 0)
        model.bluetoothBridge(bridge, didDecode: [250, -240, 180])
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 0)

        clock.advance(to: 5_000)
        bridge.simulateControlPacketForTesting(Data([0x08]))
        guard case .closing = model.smartToggle.phase else {
            Issue.record("Expected closing after the second short press")
            return
        }
        #expect(writtenCommands() == [Data([0x0C, 0x00]), Data([0x0D, 0x00])])
        bridge.simulateControlPacketForTesting(Data([0x00]))
        await flushAudio()
        #expect(!model.smartToggle.isActive)
        #expect(!model.voiceSession.isActive)
        #expect(!model.isStreaming)
        #expect(keyEdges().isEmpty)
    }

    @Test func micToggleHoldVoiceLongHoldSubmitsVoiceShortcutAtThresholdAndReleasesOnStop() async throws {
        let fixture = try makeChromecastSmartToggleFixture(voiceButtonMode: .micToggleHoldVoice)
        let (model, bridge, clock, flushAudio, _, writtenCommands, keyEdges) = fixture
        defer {
            model.started = false
            bridge.stop()
        }

        bridge.simulateControlPacketForTesting(Data([0x04, 0x03, 0x02, 0x01]))
        await flushAudio()
        model.bluetoothBridge(bridge, didDecode: [250, -240, 180])
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 3)
        clock.advance(to: 1_399)
        #expect(keyEdges().isEmpty)
        #expect(!model.voiceKeyLatch.isHeld)

        clock.advance(to: 1_400)
        #expect(keyEdges() == [true])
        #expect(model.voiceKeyLatch.isHeld)
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 0)

        clock.advance(to: 1_850)
        bridge.simulateControlPacketForTesting(Data([0x00]))
        await flushAudio()
        #expect(writtenCommands().isEmpty)
        #expect(!model.smartToggle.isActive)
        #expect(!model.voiceSession.isActive)
        #expect(!model.isStreaming)
        #expect(keyEdges() == [true, false])
    }

    @Test func micToggleHoldVoiceFlushesCommandBufferedAudioAfterDelayedActivation() async throws {
        let fixture = try makeChromecastSmartToggleFixture(voiceButtonMode: .micToggleHoldVoice)
        let (model, bridge, clock, flushAudio, _, _, keyEdges) = fixture
        var pendingFocus: ((ApplicationFocusResult) -> Void)?
        let controller = ApplicationIntegrationController(
            settings: model.settings,
            frontmost: { ("com.deepseek.dsh", 4242) },
            focusWithResync: { _, _, _, done in
                pendingFocus = done
                return ScheduledOperation {}
            }
        )
        controller.start()
        model.applicationIntegrationController = controller
        defer {
            controller.stop()
            model.started = false
            bridge.stop()
        }

        bridge.simulateControlPacketForTesting(Data([0x04, 0x03, 0x02, 0x01]))
        await flushAudio()
        model.bluetoothBridge(bridge, didDecode: [250, -240, 180])
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 3)
        clock.advance(to: 1_700)
        #expect(model.voiceKeyActivationInProgress)
        #expect(keyEdges().isEmpty)
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 3)

        model.bluetoothBridge(bridge, didDecode: [250, -240, 180])
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 6)

        let focus = try #require(pendingFocus)
        pendingFocus = nil
        focus(.focused)
        #expect(keyEdges() == [true])
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 0)
    }

    @Test func micToggleHoldVoiceUsesShorterHoldThresholdOnlyForThatMode() {
        let id = UUID()
        var micToggleHoldVoice = G9N9NSmartToggleState()
        micToggleHoldVoice.beginPhysicalPress(
            bridgeID: id,
            at: 10.0,
            holdThreshold: G9N9NSmartToggleState.micToggleHoldVoiceThreshold
        )
        #expect(G9N9NSmartToggleState.micToggleHoldVoiceThreshold == 0.4)
        #expect(micToggleHoldVoice.shouldReopenOnPhysicalStop(
            bridgeID: id, stopReason: .remoteNotification, localCloseRequested: false,
            hasReceivedAudio: true, at: 10.39
        ))
        #expect(!micToggleHoldVoice.shouldReopenOnPhysicalStop(
            bridgeID: id, stopReason: .remoteNotification, localCloseRequested: false,
            hasReceivedAudio: true, at: 10.40
        ))

        var original = G9N9NSmartToggleState()
        original.beginPhysicalPress(bridgeID: id, at: 10.0)
        #expect(original.shouldReopenOnPhysicalStop(
            bridgeID: id, stopReason: .remoteNotification, localCloseRequested: false,
            hasReceivedAudio: true, at: 10.69
        ))
        #expect(!original.shouldReopenOnPhysicalStop(
            bridgeID: id, stopReason: .remoteNotification, localCloseRequested: false,
            hasReceivedAudio: true, at: 10.71
        ))
    }

    @Test func micToggleHoldVoiceKeepsEarlyAudioBufferedWhenAudioBecomesReadyDuringThreshold() async throws {
        let fixture = try makeChromecastSmartToggleFixture(voiceButtonMode: .micToggleHoldVoice)
        let (model, bridge, clock, flushAudio, _, _, keyEdges) = fixture
        let micDevice = AudioDeviceInfo(
            id: 202, uid: model.settings.selectedAudioDeviceUID, name: "Test Remote Buddy Mic"
        )
        defer {
            model.started = false
            bridge.stop()
        }

        // Reproduce the real-world path where audio output is not ready yet
        // when the voice press arrives (after idle release).
        model.audio.output.updateOutputState {
            $0.ready = false
            $0.healthy = false
            $0.engineRunning = false
            $0.playerPlaying = false
        }
        var pendingConfigure: ((Bool) -> Void)?
        model.configureVirtualAudioOutput(reason: "test_inflight_audio") { _, done in
            pendingConfigure = done
        }

        bridge.simulateControlPacketForTesting(Data([0x04, 0x03, 0x02, 0x01]))
        await flushAudio()
        model.audio.output.simulateReadyForTesting(device: micDevice)
        pendingConfigure?(true)
        for _ in 0..<8 {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        // The audio-ready callback used to flush into a microphone nobody
        // was recording from yet. It must leave the buffer for voice activation.
        model.bluetoothBridge(bridge, didDecode: [250, -240, 180])
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 3)
        #expect(keyEdges().isEmpty)

        clock.advance(to: 1_400)
        #expect(keyEdges() == [true])
        #expect(model.voiceSession.commandAudio.bufferedSampleCount == 0)
    }
}
