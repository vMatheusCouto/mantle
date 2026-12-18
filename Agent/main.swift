import Foundation
import MantleRelay

// Started by launchd when an app first sends an activity.
let relay = ActivityRelay.forLaunchd()
relay.start()
dispatchMain()
