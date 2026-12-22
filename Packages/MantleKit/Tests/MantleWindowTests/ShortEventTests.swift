import AppKit
import MantleCore
import MantleSDK
import SwiftUI
import Testing
@testable import ActivityFeature
@testable import CalendarFeature
@testable import LiveFeature
@testable import MantleWindow
@testable import TimerFeature

@MainActor
struct ShortEventTests {
    private func makeStage(_ module: any NotchModule) throws -> NotchStage {
        try NotchStage(background: LinearGradient(colors: [.indigo, .orange], startPoint: .leading, endPoint: .trailing), adding: [module])
    }

    private func expectEvent(from module: any NotchModule, in stage: NotchStage, named name: String) async throws {
        #expect(module.hasAlerts)
        #expect(stage.registry.alertingModule?.id == module.id)
        stage.model.setHasAlert(true)
        #expect(stage.model.presentation == .peek)
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "event-\(name)")
        // Turned off in Settings, the same event leaves the notch closed.
        stage.registry.setShowsAlerts(false, id: module.id)
        #expect(stage.registry.alertingModule == nil)
        stage.registry.setShowsAlerts(true, id: module.id)
        stage.model.setHasAlert(false)
    }

    @Test func aTimerThatEnds() async throws {
        let timer = TimerModule(), stage = try makeStage(timer)
        defer { stage.panel.close() }
        timer.begin(minutes: 25)
        #expect(timer.alertID == nil)
        timer.finish()
        try await expectEvent(from: timer, in: stage, named: "timer")
        timer.repeatTimer()
        #expect(timer.alertID == nil && timer.countdown.duration == 1500)
        timer.finish()
        timer.reset()
        #expect(timer.alertID == nil && timer.countdown.phase == .idle)
    }

    @Test func anEventAboutToStart() async throws {
        let calendar = CalendarModule(), stage = try makeStage(calendar)
        defer { stage.panel.close() }
        let start = Date.now.addingTimeInterval(600)
        var event = CalendarEvent(id: "1", title: "Design Review", start: start, end: start + 1800)
        event.link = URL(string: "https://zoom.us/j/1")
        calendar.show(Agenda(events: [event], leadTime: 600))
        #expect(calendar.alertID == nil, "Known when Mantle opens, so not news")
        calendar.reach(start - 600)
        try await expectEvent(from: calendar, in: stage, named: "calendar")
        calendar.reach(start + Agenda.graceTime)
        #expect(calendar.alertID == "1", "The end of the grace time is not news")
        calendar.stop()
        #expect(calendar.alertID == nil)
    }

    @Test func aRecordingThatEnds() async throws {
        let recording = RecordingModule(), stage = try makeStage(recording)
        defer { stage.panel.close() }
        recording.update(isRecording: true, at: .now - 2)
        #expect(recording.alertID == nil, "It would be in the recording")
        recording.update(isRecording: false)
        #expect(recording.alertID == nil, "Too short to be one")
        recording.update(isRecording: true, at: .now - 134)
        recording.update(isRecording: false)
        try await expectEvent(from: recording, in: stage, named: "recording")
    }

    @Test func activitiesThatAskForIt() async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let activities = ActivityModule(defaults: defaults), stage = try makeStage(activities)
        defer { stage.panel.close() }
        var activity = Activity(id: "a", title: "website", subtitle: "Claude is working", symbolName: "sparkles", progress: .indeterminate)
        activities.publish(activity, source: "agent")
        #expect(activities.alertID == nil)
        activity.subtitle = "Claude needs your permission"
        activity.symbolName = "exclamationmark.bubble.fill"
        activity.progress = nil
        activity.priority = .high
        activity.opensNotch = true
        activities.publish(activity, source: "agent")
        try await expectEvent(from: activities, in: stage, named: "activity")
        activities.end("a", source: "agent")
        #expect(activities.alertID == nil)
    }

    @Test func oneAppCannotKeepOpeningTheNotch() throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let activities = ActivityModule(defaults: defaults), start = Date.now
        for source in ["agent", "other"] {
            activities.publish(Activity(id: "a", title: "website", symbolName: "sparkles"), source: source)
        }
        activities.announce(.init(source: "agent", activity: "a"), at: start)
        #expect(activities.alertID == "1")
        activities.announce(.init(source: "agent", activity: "a"), at: start + 4)
        #expect(activities.alertID == "1")
        activities.announce(.init(source: "other", activity: "a"), at: start + 4)
        #expect(activities.alertID == "2")
        activities.announce(.init(source: "agent", activity: "a"), at: start + 5)
        #expect(activities.alertID == "3")
    }
}
