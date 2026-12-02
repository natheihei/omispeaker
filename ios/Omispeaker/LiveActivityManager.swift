import ActivityKit
import UIKit

/// Keeps one Live Activity in step with the speaker's status.
///
/// iOS only lets an app *start* a Live Activity while it's in the foreground,
/// and ends any activity after 8 hours. So: start it when the app is open and
/// docked, update it from the background when the status changes, end it when
/// the phone is undocked. If it was ended by the system it comes back the next
/// time the app is opened.
@MainActor
final class LiveActivityManager {
    typealias State = SpeakerActivityAttributes.ContentState

    private var activity: Activity<SpeakerActivityAttributes>?
    private var lastState: State?
    /// The latest update or end, so callers can wait for it to reach the system.
    private var pending: Task<Void, Never>?

    init() {
        // Adopt an activity left over from a previous launch; end any extras.
        let existing = Activity<SpeakerActivityAttributes>.activities
        activity = existing.first
        for extra in existing.dropFirst() {
            Self.end(id: extra.id)
        }
    }

    /// Waits until the latest update or end has been handed to the system.
    func finishUpdates() async {
        await pending?.value
    }

    /// Shows `state`, or ends the activity when `state` is nil (not docked).
    func show(_ state: State?) {
        if let activity, activity.activityState == .ended || activity.activityState == .dismissed {
            self.activity = nil
            lastState = nil
        }

        guard let state else {
            if let activity {
                self.activity = nil
                lastState = nil
                pending = Self.end(id: activity.id)
            }
            return
        }

        if let activity {
            guard state != lastState else { return }
            lastState = state
            pending = Self.update(id: activity.id, to: state)
        } else {
            guard UIApplication.shared.applicationState == .active,
                  ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            do {
                activity = try Activity.request(
                    attributes: SpeakerActivityAttributes(),
                    content: ActivityContent(state: state, staleDate: nil))
                lastState = state
            } catch {
                // Live Activities turned off for the app, or too many running; try again later.
            }
        }
    }

    // `Activity` isn't Sendable, so the background task looks it up by ID
    // rather than capturing the main-actor reference.

    @discardableResult
    private nonisolated static func update(id: String, to state: State) -> Task<Void, Never> {
        Task {
            await lookUp(id)?.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    @discardableResult
    private nonisolated static func end(id: String) -> Task<Void, Never> {
        Task {
            await lookUp(id)?.end(nil, dismissalPolicy: .immediate)
        }
    }

    private nonisolated static func lookUp(_ id: String) -> Activity<SpeakerActivityAttributes>? {
        Activity<SpeakerActivityAttributes>.activities.first { $0.id == id }
    }
}
