import UIKit
import simd

// M7 HUD and overlay building blocks: money formatting, shared glass styling,
// the top-right cash pill with "+$X" popup, and the mission panel with brief,
// timer bar and result banner.

enum HUDMoney {
    static func text(_ amount: Int) -> String {
        let sign = amount < 0 ? "-$" : "$"
        let value = amount < 0 ? -amount : amount
        let digits = Array(String(value))
        var grouped = ""
        for (index, character) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 { grouped.append(",") }
            grouped.append(character)
        }
        return sign + grouped
    }

    static func signed(_ amount: Int) -> String {
        amount > 0 ? "+" + text(amount) : text(amount)
    }
}

/// M21 UI art loaded from the bundled Marisol asset folder. Falls back to an
/// asset-catalog image when the folder copy is absent.
enum M21UIAssets {
    static func image(_ name: String) -> UIImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "M21Assets/source"),
           let image = UIImage(contentsOfFile: url.path) {
            return image
        }
        return UIImage(named: name)
    }
}

enum M7Style {
    static let cyan = UIColor(red: 0.42, green: 0.88, blue: 1.0, alpha: 1.0)
    static let gold = UIColor(red: 1.0, green: 0.80, blue: 0.30, alpha: 1.0)
    static let mint = UIColor(red: 0.45, green: 1.0, blue: 0.76, alpha: 1.0)
    static let coral = UIColor(red: 1.0, green: 0.42, blue: 0.46, alpha: 1.0)
    static let violet = UIColor(red: 0.72, green: 0.58, blue: 1.0, alpha: 1.0)
    static let ink = UIColor(red: 0.02, green: 0.06, blue: 0.11, alpha: 1.0)
    static let secondaryText = UIColor(white: 1.0, alpha: CGFloat(M19HUDTokens.textSecondaryAlpha))

    static func label(
        _ text: String = "",
        size: CGFloat,
        weight: UIFont.Weight = .regular,
        color: UIColor = .white,
        mono: Bool = false,
        lines: Int = 1,
        alignment: NSTextAlignment = .left
    ) -> UILabel {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = text
        label.font = mono
            ? UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : UIFont.systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.numberOfLines = lines
        label.textAlignment = alignment
        label.lineBreakMode = lines == 1 ? .byTruncatingTail : .byWordWrapping
        return label
    }

    static func button(
        _ title: String,
        accent: UIColor = M7Style.cyan,
        height: CGFloat = 34,
        width: CGFloat? = nil,
        filled: Bool = false
    ) -> UIButton {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(title, for: .normal)
        button.setTitleColor(filled ? M7Style.ink : .white, for: .normal)
        button.setTitleColor(UIColor(white: 1.0, alpha: 0.34), for: .disabled)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 11, weight: .heavy)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.68
        button.backgroundColor = filled
            ? accent.withAlphaComponent(0.92)
            : accent.withAlphaComponent(CGFloat(M19HUDTokens.buttonFillAlpha))
        button.layer.cornerRadius = min(height * 0.5, 17)
        button.layer.cornerCurve = .continuous
        button.layer.borderWidth = CGFloat(M19HUDTokens.buttonBorderWidth)
        button.layer.borderColor = accent.withAlphaComponent(CGFloat(M19HUDTokens.buttonBorderAlpha)).cgColor
        button.heightAnchor.constraint(equalToConstant: height).isActive = true
        if let width = width {
            button.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
        return button
    }

    static func color(for accent: SIMD3<Float>) -> UIColor {
        UIColor(
            red: CGFloat(min(max(accent.x, 0.0), 1.0)),
            green: CGFloat(min(max(accent.y, 0.0), 1.0)),
            blue: CGFloat(min(max(accent.z, 0.0), 1.0)),
            alpha: 1.0
        )
    }

    static func timeText(_ seconds: Float) -> String {
        let total = max(0, Int(ceil(seconds.isFinite ? seconds : 0.0)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Frosted glass card with a diagonal sheen and a gradient rim, giving the
/// phone and shop panels their liquid-glass look.
final class M7GlassCardView: UIView {
    let blurView: UIVisualEffectView
    private let sheenLayer = CAGradientLayer()
    private let rimLayer = CAGradientLayer()
    private let rimMask = CAShapeLayer()
    var cornerRadius: CGFloat = 30 {
        didSet { refreshCornerRadius() }
    }

    init(frame: CGRect = .zero, style: UIBlurEffect.Style = .systemUltraThinMaterialDark) {
        blurView = UIVisualEffectView(effect: UIBlurEffect(style: style))
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        layer.shadowColor = UIColor(red: 0.30, green: 0.70, blue: 1.0, alpha: 1.0).cgColor
        layer.shadowOpacity = 0.24
        layer.shadowRadius = 24
        layer.shadowOffset = CGSize(width: 0, height: 10)

        blurView.translatesAutoresizingMaskIntoConstraints = false
        blurView.isUserInteractionEnabled = true
        addSubview(blurView)
        viceActivateConstraints([
            blurView.leadingAnchor.constraint(equalTo: leadingAnchor),
            blurView.trailingAnchor.constraint(equalTo: trailingAnchor),
            blurView.topAnchor.constraint(equalTo: topAnchor),
            blurView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        blurView.layer.cornerCurve = .continuous
        blurView.clipsToBounds = true

        sheenLayer.colors = [
            UIColor.white.withAlphaComponent(CGFloat(M19HUDTokens.cardFillAlpha)).cgColor,
            UIColor.white.withAlphaComponent(0.045).cgColor,
            UIColor.clear.cgColor
        ]
        sheenLayer.locations = [0.0, 0.30, 1.0]
        sheenLayer.startPoint = CGPoint(x: 0.10, y: 0.0)
        sheenLayer.endPoint = CGPoint(x: 0.90, y: 1.0)
        sheenLayer.masksToBounds = true
        layer.addSublayer(sheenLayer)

        rimLayer.colors = [
            UIColor.white.withAlphaComponent(0.88).cgColor,
            UIColor(red: 0.55, green: 0.86, blue: 1.0, alpha: 0.46).cgColor,
            UIColor.white.withAlphaComponent(CGFloat(M19HUDTokens.cardBorderAlpha)).cgColor
        ]
        rimLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        rimLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        rimMask.fillColor = UIColor.clear.cgColor
        rimMask.strokeColor = UIColor.white.cgColor
        rimMask.lineWidth = CGFloat(M19HUDTokens.cardBorderWidth)
        rimLayer.mask = rimMask
        layer.addSublayer(rimLayer)
        refreshCornerRadius()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sheenLayer.frame = bounds
        sheenLayer.cornerRadius = cornerRadius
        rimLayer.frame = bounds
        let inset: CGFloat = 0.8
        rimMask.path = UIBezierPath(
            roundedRect: bounds.insetBy(dx: inset, dy: inset),
            cornerRadius: max(cornerRadius - inset, 0.0)
        ).cgPath
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: cornerRadius).cgPath
        CATransaction.commit()
    }

    private func refreshCornerRadius() {
        blurView.layer.cornerRadius = cornerRadius
        sheenLayer.cornerRadius = cornerRadius
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: cornerRadius).cgPath
        setNeedsLayout()
    }
}

/// Top-right cash balance with a floating "+$X" popup on every gain.
final class CashHUDView: UIView {
    private let card = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let cashIcon = UIImageView(image: M21UIAssets.image("M21IconCash"))
    private let bankIcon = UIImageView(image: M21UIAssets.image("M21IconBank"))
    private let amountLabel = M7Style.label("$0", size: 17, weight: .heavy, color: M7Style.mint, mono: true, alignment: .right)
    private let bankLabel = M7Style.label("BANK $0", size: 9.5, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let popupLabel = M7Style.label("", size: 14, weight: .heavy, color: M7Style.mint, mono: true, alignment: .right)
    private var lastCash: Int? = nil
    private var lastBank: Int? = nil
    private var lastPopupSerial = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        addSubview(card)
        card.cornerRadius = 15
        card.isUserInteractionEnabled = false

        for icon in [cashIcon, bankIcon] {
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.contentMode = .scaleAspectFit
            card.addSubview(icon)
        }
        let bankRow = UIStackView(arrangedSubviews: [bankIcon, bankLabel])
        bankRow.translatesAutoresizingMaskIntoConstraints = false
        bankRow.axis = .horizontal
        bankRow.alignment = .center
        bankRow.spacing = 4
        bankRow.isUserInteractionEnabled = false
        cashIcon.removeFromSuperview()
        bankIcon.removeFromSuperview()
        card.addSubview(cashIcon)
        card.addSubview(bankRow)
        addSubview(popupLabel)

        let stack = UIStackView(arrangedSubviews: [amountLabel, bankRow])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .trailing
        stack.spacing = 1
        stack.isUserInteractionEnabled = false
        bankRow.removeFromSuperview()
        card.addSubview(stack)

        viceActivateConstraints([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),

            cashIcon.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            cashIcon.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            cashIcon.widthAnchor.constraint(equalToConstant: 19),
            cashIcon.heightAnchor.constraint(equalToConstant: 19),

            bankIcon.widthAnchor.constraint(equalToConstant: 11),
            bankIcon.heightAnchor.constraint(equalToConstant: 11),

            stack.leadingAnchor.constraint(equalTo: cashIcon.trailingAnchor, constant: 7),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: card.centerYAnchor),

            popupLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            popupLabel.topAnchor.constraint(equalTo: bottomAnchor, constant: 2)
        ])
        popupLabel.alpha = 0.0
        popupLabel.layer.zPosition = 5
        isAccessibilityElement = true
        accessibilityLabel = "Cash $0, bank $0"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(cash: Int, bank: Int, popupSerial: Int, popupAmount: Int) {
        if lastCash != cash || lastBank != bank {
            let firstUpdate = lastCash == nil
            lastCash = cash
            lastBank = bank
            amountLabel.text = HUDMoney.text(cash)
            amountLabel.textColor = cash > 0 ? M7Style.mint : .white
            bankLabel.text = "BANK " + HUDMoney.text(bank)
            accessibilityLabel = "Cash \(HUDMoney.text(cash)), bank \(HUDMoney.text(bank))"
            if !firstUpdate {
                amountLabel.transform = CGAffineTransform(scaleX: 1.12, y: 1.12)
                UIView.animate(
                    withDuration: 0.28, delay: 0.0,
                    usingSpringWithDamping: 0.55, initialSpringVelocity: 0.4,
                    options: [.allowUserInteraction]
                ) {
                    self.amountLabel.transform = .identity
                }
            }
        }
        if popupSerial != lastPopupSerial {
            lastPopupSerial = popupSerial
            if popupAmount != 0 {
                showPopup(popupAmount)
            }
        }
    }

    private func showPopup(_ amount: Int) {
        popupLabel.layer.removeAllAnimations()
        popupLabel.text = HUDMoney.signed(amount)
        popupLabel.textColor = amount > 0 ? M7Style.mint : M7Style.coral
        popupLabel.alpha = 1.0
        popupLabel.transform = CGAffineTransform(translationX: 0, y: 4)
        UIView.animate(
            withDuration: 1.05, delay: 0.0,
            options: [.curveEaseOut, .allowUserInteraction]
        ) {
            self.popupLabel.transform = CGAffineTransform(translationX: 0, y: -26)
            self.popupLabel.alpha = 0.0
        }
    }
}

private final class M7ProgressBar: UIView {
    let fillView = UIView()
    var progress: Float = 0.0 {
        didSet { setNeedsLayout() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.white.withAlphaComponent(0.14)
        layer.cornerRadius = 2.0
        clipsToBounds = true
        fillView.backgroundColor = M7Style.gold
        addSubview(fillView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let fraction = CGFloat(min(max(progress.isFinite ? progress : 0.0, 0.0), 1.0))
        fillView.frame = CGRect(x: 0.0, y: 0.0, width: bounds.width * fraction, height: bounds.height)
    }
}

/// Mission panel on the left with title, brief, objective and timer bar, plus
/// a centre result banner shown when a job succeeds or fails.
final class MissionHUDView: UIView {
    // M15: mission text is one short centered line that fades in and out.
    private let panel = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let lineLabel = M7Style.label("", size: 11, weight: .heavy, color: .white, lines: 1, alignment: .center)
    private let banner = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let bannerTitle = M7Style.label("", size: 17, weight: .heavy, color: M7Style.mint, alignment: .center)
    private let bannerDetail = M7Style.label("", size: 11, weight: .medium, color: UIColor(white: 1.0, alpha: 0.86), lines: 2, alignment: .center)

    private var lastBannerSerial = 0
    private var bannerToken = 0
    private var lastLineText = ""
    private var lastLineKey = ""
    private var lastLineTimerSecond = Int.min
    private var lineMaxWidth: Float = 310
    private var lastFadeKey = ""
    private var fadeToken = 0
    private var panelTopConstraint: NSLayoutConstraint!
    private var panelMaxWidthConstraint: NSLayoutConstraint!

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = .clear

        panel.cornerRadius = 13
        panel.isUserInteractionEnabled = false
        panel.alpha = 0.0
        panel.isHidden = true
        addSubview(panel)
        lineLabel.adjustsFontSizeToFitWidth = true
        lineLabel.minimumScaleFactor = 0.72
        panel.addSubview(lineLabel)

        panelTopConstraint = panel.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 88)
        panelMaxWidthConstraint = panel.widthAnchor.constraint(lessThanOrEqualToConstant: 310)
        viceActivateConstraints([
            panel.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor),
            panelTopConstraint,
            panel.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 16),
            panel.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -16),
            panelMaxWidthConstraint,
            panel.heightAnchor.constraint(equalToConstant: 28),
            lineLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 12),
            lineLabel.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -12),
            lineLabel.centerYAnchor.constraint(equalTo: panel.centerYAnchor)
        ])

        banner.cornerRadius = 22
        banner.isUserInteractionEnabled = false
        banner.isHidden = true
        banner.alpha = 0.0
        addSubview(banner)
        let bannerStack = UIStackView(arrangedSubviews: [bannerTitle, bannerDetail])
        bannerStack.translatesAutoresizingMaskIntoConstraints = false
        bannerStack.axis = .vertical
        bannerStack.alignment = .fill
        bannerStack.spacing = 4
        banner.addSubview(bannerStack)
        viceActivateConstraints([
            banner.centerXAnchor.constraint(equalTo: centerXAnchor),
            banner.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -8),
            banner.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 40),
            banner.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -40),
            banner.widthAnchor.constraint(equalToConstant: 380),

            bannerStack.leadingAnchor.constraint(equalTo: banner.leadingAnchor, constant: 22),
            bannerStack.trailingAnchor.constraint(equalTo: banner.trailingAnchor, constant: -22),
            bannerStack.topAnchor.constraint(equalTo: banner.topAnchor, constant: 14),
            bannerStack.bottomAnchor.constraint(equalTo: banner.bottomAnchor, constant: -14)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// M15: places the single mission line between the wanted stars and the
    /// health / armour bars and keeps it clear of the touch controls.
    func applyLayout(topOffset: Float, maxWidth: Float) {
        guard panelTopConstraint != nil, panelMaxWidthConstraint != nil else { return }
        panelTopConstraint.constant = CGFloat(max(topOffset, 8))
        panelMaxWidthConstraint.constant = CGFloat(max(maxWidth, 180))
        lineMaxWidth = max(maxWidth, 180)
    }

    func update(stats: WorldStats) {
        if let kind = stats.missionActiveKind {
            let accent = M7Style.color(for: kind.accent)
            let key = kind.title + "|" + stats.missionObjective
            let timerSecond = max(Int(stats.missionTimeRemaining.rounded(.up)), 0)
            if key != lastLineKey || timerSecond != lastLineTimerSecond {
                lastLineKey = key
                lastLineTimerSecond = timerSecond
                let timerText = M7Style.timeText(stats.missionTimeRemaining)
                let line = M15HUDPolicy.missionLineText(
                    title: kind.title,
                    objective: stats.missionObjective,
                    timer: timerText,
                    maxCharacters: M18ReviewRules.missionLineMaxCharacters(panelWidth: lineMaxWidth)
                )
                if line != lastLineText {
                    lastLineText = line
                    lineLabel.text = line
                }
            }
            lineLabel.textColor = accent
            if key != lastFadeKey {
                lastFadeKey = key
                fadeToken += 1
                let token = fadeToken
                panel.layer.removeAllAnimations()
                lineLabel.layer.removeAllAnimations()
                panel.isHidden = false
                panel.alpha = 0.0
                lineLabel.alpha = 0.0
                UIView.animate(withDuration: Double(M15HUDPolicy.missionFadeSeconds), delay: 0.0,
                               options: [.curveEaseOut, .allowUserInteraction]) {
                    self.panel.alpha = 1.0
                    self.lineLabel.alpha = 1.0
                }
                _ = token
            }
        } else if !lastFadeKey.isEmpty {
            lastFadeKey = ""
            lastLineText = ""
            lastLineKey = ""
            lastLineTimerSecond = Int.min
            let token = fadeToken + 1
            fadeToken = token
            UIView.animate(withDuration: Double(M15HUDPolicy.missionFadeSeconds), delay: 0.0,
                           options: [.curveEaseIn, .allowUserInteraction]) {
                self.panel.alpha = 0.0
                self.lineLabel.alpha = 0.0
            } completion: { _ in
                if self.fadeToken == token && self.lastFadeKey.isEmpty {
                    self.panel.isHidden = true
                    self.lineLabel.text = ""
                }
            }
        }
        if stats.missionBannerSerial != lastBannerSerial {
            lastBannerSerial = stats.missionBannerSerial
            if !stats.missionBannerTitle.isEmpty {
                showBanner(
                    title: stats.missionBannerTitle,
                    detail: stats.missionBannerDetail,
                    success: stats.missionBannerSuccess
                )
            }
        }
    }

    private func showBanner(title: String, detail: String, success: Bool) {
        bannerToken += 1
        let token = bannerToken
        bannerTitle.text = title
        bannerTitle.textColor = success ? M7Style.mint : M7Style.coral
        bannerDetail.text = detail
        banner.isHidden = false
        banner.alpha = 0.0
        banner.transform = CGAffineTransform(scaleX: 0.94, y: 0.94)
        UIView.animate(
            withDuration: 0.22, delay: 0.0,
            options: [.curveEaseOut, .allowUserInteraction]
        ) {
            self.banner.alpha = 1.0
            self.banner.transform = .identity
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.2) { [weak self] in
            guard let self = self, self.bannerToken == token else { return }
            UIView.animate(withDuration: 0.35, animations: {
                self.banner.alpha = 0.0
            }, completion: { _ in
                if self.bannerToken == token { self.banner.isHidden = true }
            })
        }
    }
}

// MARK: - M10 performance overlay

/// Compact liquid-glass panel toggled from Graphics settings. Shows frame
/// time, draw calls, triangle count and memory so the owner can report real
/// device numbers. Updated only when a new metrics sample arrives.
final class PerformanceOverlayView: UIView {
    private let card = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let headerLabel = M7Style.label("PERFORMANCE", size: 8.5, weight: .heavy, color: M7Style.cyan)
    private let bodyLabel = M7Style.label("", size: 10, weight: .semibold, color: .white, mono: true, lines: 4)

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        isHidden = true

        card.cornerRadius = 16
        card.isUserInteractionEnabled = false
        addSubview(card)
        card.addSubview(headerLabel)
        card.addSubview(bodyLabel)
        bodyLabel.numberOfLines = 4
        headerLabel.attributedText = NSAttributedString(
            string: "PERFORMANCE",
            attributes: [
                .font: UIFont.systemFont(ofSize: 8.5, weight: .heavy),
                .foregroundColor: M7Style.cyan,
                .kern: 1.4
            ]
        )
        viceActivateConstraints([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),

            headerLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            headerLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            headerLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),

            bodyLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            bodyLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            bodyLabel.topAnchor.constraint(equalTo: headerLabel.bottomAnchor, constant: 3),
            bodyLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ model: PerformanceOverlayModel) {
        let lines = model.lines
        let text = lines.joined(separator: "\n")
        if bodyLabel.text != text {
            bodyLabel.text = text
        }
        accessibilityLabel = "Performance " + lines.joined(separator: ", ")
    }
}

// MARK: - M10 loading screen

/// Simple dark loading screen shown over the first frames. The city streams
/// in behind it, so the first frame appears quickly and no touch reaches the
/// game until loading finishes.
final class LoadingOverlayView: UIView {
    private let card = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let progressBar = M7ProgressBar(frame: .zero)

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor(red: 0.012, green: 0.020, blue: 0.040, alpha: 0.94)
        isUserInteractionEnabled = true
        accessibilityViewIsModal = true
        accessibilityIdentifier = "loading_overlay"

        card.cornerRadius = 26
        addSubview(card)

        let titleLabel = UILabel()
        titleLabel.attributedText = NSAttributedString(
            string: "VICE",
            attributes: [
                .font: UIFont.systemFont(ofSize: 32, weight: .heavy),
                .foregroundColor: UIColor.white,
                .kern: 8.0
            ]
        )
        titleLabel.textAlignment = .center
        let subLabel = M7Style.label(
            "MARISOL · WANTED", size: 10, weight: .bold,
            color: UIColor(white: 1.0, alpha: 0.72), alignment: .center
        )
        let statusLabel = M7Style.label(
            "LOADING CITY", size: 11, weight: .heavy, color: M7Style.cyan,
            alignment: .center
        )
        statusLabel.attributedText = NSAttributedString(
            string: "LOADING CITY",
            attributes: [
                .font: UIFont.systemFont(ofSize: 11, weight: .heavy),
                .foregroundColor: M7Style.cyan,
                .kern: 2.2
            ]
        )
        progressBar.fillView.backgroundColor = M7Style.cyan
        progressBar.heightAnchor.constraint(equalToConstant: 4).isActive = true
        let tipLabel = M7Style.label(
            M18ReviewRules.loadingTip(),
            size: 10, weight: .medium, color: UIColor(white: 1.0, alpha: 0.76),
            lines: 2, alignment: .center
        )
        let versionLabel = M7Style.label(
            M13Version.settingsLabel, size: 8.5, weight: .semibold,
            color: UIColor(white: 1.0, alpha: 0.52), alignment: .center
        )

        let stack = UIStackView(arrangedSubviews: [titleLabel, subLabel, statusLabel, progressBar, tipLabel, versionLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 8
        stack.setCustomSpacing(4, after: titleLabel)
        stack.setCustomSpacing(14, after: subLabel)
        stack.setCustomSpacing(12, after: progressBar)
        card.addSubview(stack)

        viceActivateConstraints([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 24),
            card.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -24),
            card.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: 10),
            card.bottomAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.bottomAnchor, constant: -10),

            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -26),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18)
        ])
        let preferredWidth = card.widthAnchor.constraint(equalToConstant: 420)
        preferredWidth.priority = UILayoutPriority(750)
        preferredWidth.isActive = true
        setProgress(0.08)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setProgress(_ value: Float) {
        let clamped = min(max(value.isFinite ? value : 0.0, 0.0), 1.0)
        if abs(progressBar.progress - clamped) > 0.005 {
            progressBar.progress = clamped
        }
    }
}

// MARK: - M10 first-run controls card

/// Short controls card shown once after the first load and re-openable from
/// PHONE -> SETTINGS -> HOW TO PLAY.
final class FirstRunCardView: UIView {
    var onDismiss: (() -> Void)?

    private let card = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let moveTitleLabel = M7Style.label("LEFT STICK", size: 9, weight: .heavy, color: M7Style.cyan)
    private let moveDetailLabel = M7Style.label(
        "Use the left stick to move. Hold RUN to jog, SPRINT to dash, JUMP to vault.",
        size: 10, weight: .medium, color: UIColor(white: 1.0, alpha: 0.86), lines: 2
    )
    private let gotItButton = M7Style.button("GOT IT", accent: M7Style.cyan, height: 44, width: 164, filled: true)

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.black.withAlphaComponent(0.84)
        isHidden = true
        isUserInteractionEnabled = true
        accessibilityViewIsModal = true

        card.cornerRadius = 26
        addSubview(card)

        let titleLabel = UILabel()
        titleLabel.attributedText = NSAttributedString(
            string: "WELCOME TO VICE",
            attributes: [
                .font: UIFont.systemFont(ofSize: 20, weight: .heavy),
                .foregroundColor: UIColor.white,
                .kern: 2.4
            ]
        )
        let quickControls = "\(M13Version.marketing) · QUICK CONTROLS"
        let subtitleLabel = M7Style.label(
            quickControls, size: 9, weight: .heavy, color: M7Style.cyan
        )
        subtitleLabel.attributedText = NSAttributedString(
            string: quickControls,
            attributes: [
                .font: UIFont.systemFont(ofSize: 9, weight: .heavy),
                .foregroundColor: M7Style.cyan,
                .kern: 1.4
            ]
        )
        let headerStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        headerStack.axis = .vertical
        headerStack.alignment = .leading
        headerStack.spacing = 3

        let leftColumn = UIStackView(arrangedSubviews: [
            makeRow("DRAG TO LOOK", "Swipe the view to look around. Pinch to zoom."),
            makeRow(moveTitleLabel, moveDetailLabel),
            makeRow("USE", "Tap USE near shops and counters."),
            makeRow("FIGHT", M18ReviewRules.firstRunFightDetail())
        ])
        leftColumn.axis = .vertical
        leftColumn.alignment = .fill
        leftColumn.spacing = 8

        let rightColumn = UIStackView(arrangedSubviews: [
            makeRow("CAR", "Tap GET IN / GET OUT to enter or leave a car."),
            makeRow("PHONE", M18ReviewRules.firstRunPhoneDetail()),
            makeRow("IN A CAR", "Hold HORN to beep. Hold HANDBRAKE to slow down or drift.")
        ])
        rightColumn.axis = .vertical
        rightColumn.alignment = .fill
        rightColumn.spacing = 8

        let columns = UIStackView(arrangedSubviews: [leftColumn, rightColumn])
        columns.axis = .horizontal
        columns.alignment = .top
        columns.distribution = .fillEqually
        columns.spacing = 24

        let hintLabel = M7Style.label(
            "Re-open this card any time: PHONE → SETTINGS → HOW TO PLAY.",
            size: 9, weight: .medium, color: UIColor(white: 1.0, alpha: 0.62), lines: 2
        )
        let footerSpacer = UIView()
        footerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let footer = UIStackView(arrangedSubviews: [hintLabel, footerSpacer, gotItButton])
        footer.axis = .horizontal
        footer.alignment = .center
        footer.spacing = 14

        let content = UIStackView(arrangedSubviews: [headerStack, columns, footer])
        content.translatesAutoresizingMaskIntoConstraints = false
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = 10
        card.addSubview(content)

        viceActivateConstraints([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 18),
            card.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -18),
            card.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: 8),
            card.bottomAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.bottomAnchor, constant: -8),

            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])
        let preferredWidth = card.widthAnchor.constraint(equalToConstant: 700)
        preferredWidth.priority = UILayoutPriority(750)
        preferredWidth.isActive = true

        gotItButton.accessibilityIdentifier = "first_run_got_it"
        gotItButton.addAction(UIAction { [weak self] _ in self?.onDismiss?() }, for: .touchUpInside)
        configure(leftHanded: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(leftHanded: Bool) {
        moveTitleLabel.text = leftHanded ? "RIGHT STICK" : "LEFT STICK"
        moveDetailLabel.text = leftHanded
            ? "Use the right stick to move. Hold RUN to jog, SPRINT to dash, JUMP to vault."
            : "Use the left stick to move. Hold RUN to jog, SPRINT to dash, JUMP to vault."
    }

    private func makeRow(_ title: String, _ detail: String) -> UIView {
        let titleLabel = M7Style.label(title, size: 9, weight: .heavy, color: M7Style.cyan)
        let detailLabel = M7Style.label(
            detail, size: 10, weight: .medium,
            color: UIColor(white: 1.0, alpha: 0.86), lines: 2
        )
        return makeRow(titleLabel, detailLabel)
    }

    private func makeRow(_ titleLabel: UILabel, _ detailLabel: UILabel) -> UIView {
        let stack = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 2
        return stack
    }
}
