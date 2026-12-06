import CoreGraphics

/// 使い方の案内の手順。
enum UsageGuideStep: Int, CaseIterable {
    /// カレンダーを最前面に出す。
    case bringToFront = 1
    /// 大きさを変える。
    case resize
    /// 動かす。
    case move
    /// ピンのボタンで壁紙に固定する。
    case pin
    /// 終わり(覚えておくこと)。
    case done
}

/// 使い方の案内の進み方。画面を使わず、入力を受けて、今の手順と添える文を決める。
struct UsageGuideFlow: Equatable {
    enum Input: Equatable {
        /// メニューの「使い方…」と、起動のときの自動の開始。途中でも最初からやり直す。
        /// pinVisible は「この配置で壁紙に戻す」が出ているか。
        case start(isPeeking: Bool, frame: CGRect, pinVisible: Bool)
        /// 最前面表示になった(この時点では配置を変えていないので、ピンは出ていない)。
        case didBeginPeek(frame: CGRect)
        /// ウインドウの枠が変わった。byUser は使う人の操作か。
        /// pinVisible は、この変化を仮の配置に反映した後の「この配置で壁紙に戻す」の有無。
        case frameChanged(CGRect, byUser: Bool, pinVisible: Bool)
        /// 枠以外(仕切りの幅)で、ピンが出たか消えたか。
        case pinVisibilityChanged(Bool)
        /// 壁紙に戻った。byPin は「この配置で壁紙に戻す」で戻そうとしたか。
        /// keptLayout はそのとき配置を保存できたか(byPin が false なら常に false)。
        case didEndPeek(byPin: Bool, keptLayout: Bool)
        case skip
        case close
    }

    enum Effect: Equatable {
        case none
        /// 完了、またはスキップで終えた(自動で出す印を消す)。
        case finished
    }

    /// 今の手順。案内していないときは nil。
    private(set) var step: UsageGuideStep?
    /// 手順 1 に「配置は元に戻りました…」を添えるか。
    private(set) var showsRevertNote = false
    var isRunning: Bool { step != nil }

    /// 手順を始めたときの枠に、OS の変化の分を足したもの。
    /// 「今の枠 − 基準」が、使う人の操作で変わった量の合計になる。
    private var baseline: CGRect = .zero
    /// 最後に受け取った枠。基準を決め直すときは、必ず基準と同じ値にする。
    /// 壁紙表示の間の枠の変化は届かないので、基準と一緒に置き直さないと、次の最前面表示で基準がずれる。
    private var lastFrame: CGRect = .zero
    /// 「この配置で壁紙に戻す」が出ているか。
    private var isPinVisible = false

    @discardableResult
    mutating func handle(_ input: Input) -> Effect {
        switch input {
        case .start(let isPeeking, let frame, let pinVisible):
            step = isPeeking ? .resize : .bringToFront
            showsRevertNote = false
            reset(to: frame)
            isPinVisible = pinVisible
            return .none

        case .skip:
            guard step != nil else { return .none }
            step = nil
            showsRevertNote = false
            return .finished

        case .close:
            guard step == .done else { return .none }
            step = nil
            return .finished

        case .didBeginPeek(let frame):
            guard step == .bringToFront else { return .none }
            step = .resize
            showsRevertNote = false
            reset(to: frame)
            isPinVisible = false
            return .none

        case .frameChanged(let frame, let byUser, let pinVisible):
            frameChanged(frame, byUser: byUser, pinVisible: pinVisible)
            return .none

        case .pinVisibilityChanged(let visible):
            switch step {
            case .resize, .move:
                isPinVisible = visible
            case .pin:
                isPinVisible = visible
                if !visible {
                    step = .move
                    baseline = lastFrame
                }
            default:
                break
            }
            return .none

        case .didEndPeek(let byPin, let keptLayout):
            switch step {
            case .resize, .move, .pin:
                if byPin && keptLayout {
                    step = .done
                } else {
                    step = .bringToFront
                    showsRevertNote = !byPin
                }
            default:
                break
            }
            return .none
        }
    }

    // MARK: - 枠の変化

    private mutating func frameChanged(_ frame: CGRect, byUser: Bool, pinVisible: Bool) {
        switch step {
        case .resize:
            if byUser, FrameTolerance.sizeDiffers(frame, baseline) {
                step = .move
                reset(to: frame)
            } else {
                // OS の変化の分は、基準もずらす。使う人の変化は、基準に足されたままにする。
                if !byUser { shiftBaseline(to: frame) }
                lastFrame = frame
            }
            isPinVisible = pinVisible

        case .move:
            if !byUser || frame.size != lastFrame.size {
                // OS の変化と、大きさの変化(辺のドラッグ)は、数えない。
                shiftBaseline(to: frame)
                lastFrame = frame
            } else if FrameTolerance.originDiffers(frame, baseline) {
                if pinVisible { step = .pin }
                reset(to: frame)
            } else {
                lastFrame = frame
            }
            isPinVisible = pinVisible

        case .pin:
            if !pinVisible {
                step = .move
                reset(to: frame)
            } else {
                if !byUser { shiftBaseline(to: frame) }
                lastFrame = frame
            }
            isPinVisible = pinVisible

        case .bringToFront, .done:
            lastFrame = frame

        case nil:
            break
        }
    }

    private mutating func reset(to frame: CGRect) {
        baseline = frame
        lastFrame = frame
    }

    /// 基準を、前の枠から今の枠への変化の分だけずらす。
    private mutating func shiftBaseline(to frame: CGRect) {
        baseline = CGRect(
            x: baseline.minX + frame.minX - lastFrame.minX,
            y: baseline.minY + frame.minY - lastFrame.minY,
            width: baseline.width + frame.width - lastFrame.width,
            height: baseline.height + frame.height - lastFrame.height
        )
    }
}
