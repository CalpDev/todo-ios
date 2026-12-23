import SwiftUI
import WidgetKit

@main
struct PlanWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextTaskWidget()
        TodayWidget()
        CountdownWidget()
    }
}
