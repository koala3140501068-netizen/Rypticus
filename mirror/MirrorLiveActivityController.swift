import Foundation

#if canImport(ActivityKit)
import ActivityKit
#endif

enum MirrorLiveActivityController {
    static func startWeatherIntervention() {
        #if canImport(ActivityKit)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
        }

        Task {
            let weather = await MirrorWeatherProvider().currentSnapshot()
            let attributes = MirrorActivityAttributes(sessionID: UUID().uuidString)
            let state = MirrorActivityAttributes.ContentState(
                temperatureText: weather.temperatureText,
                weatherSymbolName: weather.symbolName
            )

            do {
                _ = try Activity.request(
                    attributes: attributes,
                    content: ActivityContent(state: state, staleDate: nil)
                )
            } catch {
                print("启动 Live Activity 失败：\(error)")
            }
        }
        #endif
    }

    static func updateWeatherIntervention() {
        #if canImport(ActivityKit)
        Task {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                return
            }

            let weather = await MirrorWeatherProvider().currentSnapshot()
            let state = MirrorActivityAttributes.ContentState(
                temperatureText: weather.temperatureText,
                weatherSymbolName: weather.symbolName
            )

            let activities = Activity<MirrorActivityAttributes>.activities

            if activities.isEmpty {
                let attributes = MirrorActivityAttributes(sessionID: UUID().uuidString)

                do {
                    _ = try Activity.request(
                        attributes: attributes,
                        content: ActivityContent(state: state, staleDate: nil)
                    )
                } catch {
                    print("启动天气 Live Activity 失败：\(error)")
                }

                return
            }

            for activity in activities {
                await activity.update(ActivityContent(state: state, staleDate: nil))
            }
        }
        #endif
    }
}
