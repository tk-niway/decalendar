import SwiftUI

/// メインカレンダー(F4)。月表示と週表示を切り替える。年月のすぐ右に月送り・週送りのボタン、右端に月表示・週表示の切り替えを常に表示する。
struct MainCalendarView: View {
    let model: AppModel

    @Environment(\.fontScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 幅が足りないときは、年月とボタンを 2 行に分ける。
            // 1 行に収まるかは、いちばん長くなる年月で決める(切り替えや月送りでボタンが行を移らないように)。
            ViewThatFits(in: .horizontal) {
                ZStack(alignment: .leading) {
                    HStack(spacing: 12) {
                        widthSamples
                        MainNavigationButtons(model: model)
                        Spacer(minLength: 0)
                        MainViewModeToggle(model: model)
                    }
                    .hidden()
                    HStack(spacing: 12) {
                        titleText(title)
                        navigationButtons
                        Spacer(minLength: 0)
                        viewModeToggle
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .appFont(.title2, weight: .bold)
                    HStack(spacing: 12) {
                        navigationButtons
                        Spacer(minLength: 0)
                        viewModeToggle
                    }
                }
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

    /// 年月の見出しの幅を測る候補(週表示の、月・日が 2 桁のとき)。全部を重ねて、いちばん広いものを幅にする。
    /// 英語は月の名前の幅が違うので、12 か月分と年をまたぐ形を重ねる。
    private var widthSamples: some View {
        ZStack(alignment: .leading) {
            ForEach(DateUtil.weekTitleWidthSamples(), id: \.self) { sample in
                titleText(sample)
            }
        }
    }

    private func titleText(_ text: String) -> some View {
        Text(text)
            .appFont(.title2, weight: .bold)
            .fixedSize()
    }

    // 通常時は透明にして場所だけ取り、同じ位置にボタン用の小さなウインドウを重ねる。
    private var navigationButtons: some View {
        MainNavigationButtons(model: model)
            .floatingControlAnchor(.main, isPeeking: model.isPeeking)
    }

    private var viewModeToggle: some View {
        MainViewModeToggle(model: model)
            .floatingControlAnchor(.viewMode, isPeeking: model.isPeeking)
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
