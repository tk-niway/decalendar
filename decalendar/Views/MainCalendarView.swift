import SwiftUI

/// メインカレンダー(F4)。月表示と週表示を切り替える。年月のすぐ右に月送り・週送りのボタンを常に表示する。
struct MainCalendarView: View {
    let model: AppModel

    @Environment(\.fontScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(title)
                    .appFont(.title2, weight: .bold)
                // 通常時は透明にして場所だけ取り、同じ位置にボタン用の小さなウインドウを重ねる。
                MainNavigationButtons(model: model)
                    .floatingControlAnchor(.main, isInteractive: model.isInteractive)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 32 * scale)

            switch model.settings.displayMode {
            case .month:
                MonthView(model: model)
            case .week:
                WeekView(model: model)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .panelBackground(opacity: model.settings.backgroundOpacity)
    }

    private var title: String {
        switch model.settings.displayMode {
        case .month:
            DateUtil.monthTitle(model.focusDate)
        case .week:
            DateUtil.weekTitle(DateUtil.weekDays(containing: model.focusDate))
        }
    }
}
