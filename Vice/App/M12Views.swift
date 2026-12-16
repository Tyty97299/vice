import UIKit

// M12 world-depth overlays: interior fade, health/ambience HUD, the BUSTED
// and WASTED screens, and the street-event choice picker. All views are pure
// UIKit on top of the Metal view and read the renderer snapshot.

final class InteriorFadeView: UIView {
    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .black
        alpha = 0.0
        isHidden = true
        isUserInteractionEnabled = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        titleLabel.font = UIFont.systemFont(ofSize: 20, weight: .heavy)
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.92)
        addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(alpha: Float, title: String) {
        let clean = alpha.isFinite ? min(max(alpha, 0.0), 1.0) : 0.0
        if clean <= 0.002 {
            isHidden = true
            self.alpha = 0.0
            return
        }
        isHidden = false
        self.alpha = CGFloat(clean)
        titleLabel.text = title
        titleLabel.alpha = clean > 0.5 ? 1.0 : 0.0
    }
}

final class M12StatusHUDView: UIView {
    private let card = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let interiorLabel = M7Style.label("", size: 8.5, weight: .heavy, color: M7Style.cyan, alignment: .center)
    private let messageLabel = M7Style.label("", size: 10.5, weight: .bold, color: .white, lines: 2, alignment: .center)
    private let healthLabel = M7Style.label("HP 100", size: 8.5, weight: .heavy, color: M7Style.mint, mono: true)
    private let healthBar = UIProgressView(progressViewStyle: .bar)
    private var lastMessage = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        card.cornerRadius = 15
        addSubview(card)
        healthBar.translatesAutoresizingMaskIntoConstraints = false
        healthBar.trackTintColor = UIColor.white.withAlphaComponent(0.14)
        healthBar.progressTintColor = M7Style.mint
        healthBar.layer.cornerRadius = 3
        healthBar.clipsToBounds = true
        healthBar.heightAnchor.constraint(equalToConstant: 6).isActive = true
        healthBar.widthAnchor.constraint(equalToConstant: 92).isActive = true
        let healthRow = UIStackView(arrangedSubviews: [healthLabel, healthBar])
        healthRow.axis = .horizontal
        healthRow.alignment = .center
        healthRow.spacing = 6
        let stack = UIStackView(arrangedSubviews: [interiorLabel, healthRow, messageLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 4
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.widthAnchor.constraint(greaterThanOrEqualToConstant: 170),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8),
            bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stats: WorldStats, toastOverride: String? = nil) {
        let health = stats.playerHealth.isFinite ? min(max(stats.playerHealth, 0.0), PlayerDownRules.maxHealth) : 0.0
        let healthFraction = health / PlayerDownRules.maxHealth
        healthBar.progress = healthFraction
        healthBar.progressTintColor = healthFraction > 0.5 ? M7Style.mint : (healthFraction > 0.25 ? M7Style.gold : M7Style.coral)
        healthLabel.text = "HP \(Int(health.rounded()))"
        healthLabel.textColor = healthFraction > 0.5 ? M7Style.mint : (healthFraction > 0.25 ? M7Style.gold : M7Style.coral)
        if let id = stats.interiorActiveID, stats.interiorPhase != .outside {
            interiorLabel.text = "\(stats.interiorName) · \(stats.interiorSoundTitle)"
            interiorLabel.isHidden = false
        } else {
            interiorLabel.isHidden = true
        }
        let message = toastOverride ?? stats.m12Message
        messageLabel.text = message
        messageLabel.isHidden = message.isEmpty
        lastMessage = message
    }
}

final class M12DownOverlayView: UIView {
    private let card = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let titleLabel = UILabel()
    private let subtitleLabel = M7Style.label("", size: 11, weight: .heavy, color: M7Style.cyan, alignment: .center)
    private let detailLabel = M7Style.label("", size: 11, weight: .medium, color: UIColor(white: 1.0, alpha: 0.86), lines: 3, alignment: .center)
    private let timerBar = UIProgressView(progressViewStyle: .bar)
    private let timerLabel = M7Style.label("", size: 9, weight: .semibold, color: UIColor(white: 1.0, alpha: 0.66), mono: true, alignment: .center)
    private var lastSerial = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.black.withAlphaComponent(0.76)
        isHidden = true
        isUserInteractionEnabled = true
        card.cornerRadius = 26
        addSubview(card)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.textAlignment = .center
        titleLabel.font = UIFont.systemFont(ofSize: 42, weight: .black)
        titleLabel.textColor = M7Style.coral
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        timerBar.translatesAutoresizingMaskIntoConstraints = false
        timerBar.trackTintColor = UIColor.white.withAlphaComponent(0.14)
        timerBar.progressTintColor = M7Style.coral
        timerBar.layer.cornerRadius = 3
        timerBar.clipsToBounds = true
        timerBar.heightAnchor.constraint(equalToConstant: 5).isActive = true
        let stack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel, detailLabel, timerBar, timerLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 8
        stack.setCustomSpacing(4, after: titleLabel)
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 30),
            card.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -30),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 430),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -26),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20)
        ])
        let preferred = card.widthAnchor.constraint(equalToConstant: 390)
        preferred.priority = UILayoutPriority(750)
        preferred.isActive = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stats: WorldStats) {
        if !stats.playerDownActive {
            if !isHidden {
                isHidden = true
            }
            return
        }
        if isHidden {
            isHidden = false
        }
        if stats.playerDownSerial != lastSerial {
            lastSerial = stats.playerDownSerial
            titleLabel.text = stats.playerDownTitle
            titleLabel.textColor = stats.playerDownKind == .busted ? M7Style.coral : M7Style.gold
            subtitleLabel.text = "RESPAWN · \(stats.playerDownSubtitle)"
            detailLabel.text = stats.playerDownDetail
            timerBar.progressTintColor = stats.playerDownKind == .busted ? M7Style.coral : M7Style.gold
            UIView.animate(withDuration: 0.16, delay: 0.0, options: [.curveEaseOut, .allowUserInteraction]) {
                self.card.transform = CGAffineTransform(scaleX: 1.03, y: 1.03)
            } completion: { _ in
                UIView.animate(withDuration: 0.18, delay: 0.0, options: [.curveEaseOut, .allowUserInteraction]) {
                    self.card.transform = .identity
                }
            }
        }
        timerBar.progress = min(max(stats.playerDownFraction, 0.0), 1.0)
        timerLabel.text = String(format: "RESPAWNING IN %.1f s", max(stats.playerDownRemaining, 0.0))
    }
}

final class M12EventPickerView: UIView {
    var onChoose: ((StreetEventChoice) -> Void)?
    var onDismiss: (() -> Void)?
    private let card = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let titleLabel = M7Style.label("", size: 19, weight: .heavy, color: .white)
    private let bodyLabel = M7Style.label("", size: 11, weight: .medium, color: UIColor(white: 1.0, alpha: 0.86), lines: 3)
    private let closeButton = M7Style.button("CLOSE", accent: .white, height: 28, width: 70)
    private let choicesStack = UIStackView()
    private(set) var isShowing = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.black.withAlphaComponent(0.52)
        isHidden = true
        isUserInteractionEnabled = true
        card.cornerRadius = 24
        addSubview(card)
        let header = UIStackView(arrangedSubviews: [titleLabel, closeButton])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 10
        choicesStack.axis = .vertical
        choicesStack.alignment = .fill
        choicesStack.spacing = 8
        let stack = UIStackView(arrangedSubviews: [header, bodyLabel, choicesStack])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 34),
            card.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -34),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 440),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18)
        ])
        let preferred = card.widthAnchor.constraint(equalToConstant: 380)
        preferred.priority = UILayoutPriority(750)
        preferred.isActive = true
        closeButton.addAction(UIAction { [weak self] _ in
            self?.hide()
            self?.onDismiss?()
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(title: String, body: String, choices: [StreetEventChoice], accent: UIColor = M7Style.gold) {
        titleLabel.text = title
        bodyLabel.text = body
        for view in choicesStack.arrangedSubviews {
            choicesStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for choice in choices {
            let filled = choice == choices.first
            let button = M7Style.button(choice.title, accent: accent, height: 40, filled: filled)
            button.addAction(UIAction { [weak self] _ in
                self?.onChoose?(choice)
            }, for: .touchUpInside)
            choicesStack.addArrangedSubview(button)
        }
        isShowing = true
        isHidden = false
        alpha = 0.0
        UIView.animate(withDuration: 0.16, delay: 0.0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.alpha = 1.0
        }
    }

    func hide() {
        isShowing = false
        isHidden = true
        alpha = 1.0
    }
}
