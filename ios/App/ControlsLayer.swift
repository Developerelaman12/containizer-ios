import SwiftUI

/// The buttons over a game and the tools to change them.
struct ControlsLayer: View {
    let session: Session
    /// Gets the chosen key; nil while the list of keys is closed.
    @State private var use: ((Int) -> Void)?

    var body: some View {
        // The editor tells about its steps only through this number.
        let _ = session.edits
        ZStack {
            Surface(session: session, editor: session.editor)
            // Out of the way of the finger.
            if let editor = session.editor, !editor.moving { panel(editor) }
            if let use { KeyList(choose: { self.use = nil; use($0) }, close: { self.use = nil }) }
        }
    }

    private func panel(_ editor: PadEditor) -> some View {
        let pad = editor.pad
        let below = pad.map { session.controls.circle($0).y < session.controls.height / 2 } ?? false
        return HStack(spacing: 0) {
            if let pad {
                button(tr("Клавиша: \(Keys.name(pad.key))", "Key: \(Keys.name(pad.key))")) { use = editor.setKey }
                if pad.key == Keys.spot {
                    button(editor.aiming ? tr("Коснитесь места", "Touch the place") : tr("Выбрать место", "Choose the place")) { editor.aim() }
                }
                button("−", spoken: tr("Меньше", "Smaller")) { editor.resize(-4) }
                button("+", spoken: tr("Больше", "Larger")) { editor.resize(4) }
                switch pad.only {
                case nil: button(tr("Видна всегда", "Always shown")) { editor.showOnly(.pointer) }
                case .pointer: button(tr("Видна в «Палец»", "Shown in Point")) { editor.showOnly(.camera) }
                case .camera, .aim: button(tr("Видна в «Обзор»", "Shown in Look")) { editor.showOnly(nil) }
                }
                button(tr("Удалить", "Delete")) { editor.remove() }
            } else {
                button(tr("Добавить", "Add")) { use = editor.add }
                button(editor.canReturn ? tr("Вернуть", "Undo") : tr("Сбросить", "Reset")) { if editor.canReturn { editor.undoReset() } else { session.resetPads() } }
            }
            Button(tr("Готово", "Done"), action: session.endEditing)
                .font(.face(.bold, 14)).foregroundStyle(.black).padding(.horizontal, 18).frame(height: 48)
                .background(Color.brand, in: Capsule.round)
        }
        .padding(4).background(Color.panel, in: Capsule.round)
        .padding(8).padding(.bottom, below ? 14 : 0)
        .frame(maxHeight: .infinity, alignment: below ? .bottom : .top)
    }

    private func button(_ text: String, spoken: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.face(.bold, text.count == 1 ? 24 : 14)).foregroundStyle(.white).fixedSize()
                .padding(.horizontal, 12).frame(minWidth: 48, minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(spoken ?? text)
    }
}

/// Every key that a button may press.
private struct KeyList: View {
    let choose: (Int) -> Void
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(tr("Что нажимает кнопка?", "What does the button press?")).font(.face(.bold, 18))
                    Spacer()
                    Button(tr("Назад", "Back"), action: close).buttonStyle(Key()).frame(width: 96)
                }
                ForEach(Keys.sections, id: \.title) { section in
                    Text(section.title).font(.face(.bold, 14)).opacity(0.7).padding(.top, 10)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 8), spacing: 4) {
                        ForEach(section.codes, id: \.self) { code in Button(Keys.name(code)) { choose(code) }.buttonStyle(Key()) }
                    }
                }
            }
            .foregroundStyle(.white).padding(.horizontal, 60).padding(.vertical, 14)
        }
        .background(Color.ink)
    }
}

private struct Surface: UIViewRepresentable {
    let session: Session
    let editor: PadEditor?

    func makeUIView(context: Context) -> ControlsView {
        ControlsView(session.controls, aspect: { [weak session] in session?.aspect ?? 16.0 / 9 }, onMenu: { [weak session] in session?.openMenu() })
    }

    func updateUIView(_ view: ControlsView, context: Context) {
        view.editor = editor
        view.setNeedsDisplay()
    }
}

/// Draws `Controls` over the game and gives them the fingers.
final class ControlsView: UIView {
    /// Gets the fingers instead of the game while the player changes the controls.
    var editor: PadEditor?
    private let controls: Controls
    private let aspect: () -> Double
    private let onMenu: () -> Void
    private var fingers: [UITouch: Int] = [:]
    private var lastFinger = 0
    private var drawn = -1
    private var laidOut = (size: CGSize.zero, insets: UIEdgeInsets.zero)

    init(_ controls: Controls, aspect: @escaping () -> Double, onMenu: @escaping () -> Void) {
        (self.controls, self.aspect, self.onMenu) = (controls, aspect, onMenu)
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("made only in code") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let insets = window?.safeAreaInsets ?? .zero
        guard bounds.size != laidOut.size || insets != laidOut.insets else { return }
        laidOut = (bounds.size, insets)
        controls.resize(bounds.width, bounds.height, left: insets.left, right: insets.right)
        setNeedsDisplay()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        controls.picture = aspect()
        var menu = false
        for touch in touches {
            lastFinger += 1
            fingers[touch] = lastFinger
            let at = touch.location(in: self)
            if let editor { editor.down(lastFinger, at.x, at.y) }
            else if controls.down(lastFinger, at.x, at.y, touch.timestamp) { menu = true }
        }
        redraw()
        if menu { onMenu() }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let finger = fingers[touch] else { continue }
            // Everything between two frames counts for the camera, but a sum of it is enough.
            let at = touch.location(in: self)
            if let editor { editor.move(finger, at.x, at.y) } else { controls.move(finger, at.x, at.y) }
        }
        redraw()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let finger = fingers.removeValue(forKey: touch) else { continue }
            if let editor { editor.up(finger) } else { controls.up(finger, touch.timestamp) }
        }
        redraw()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        fingers.removeAll()
        if let editor { editor.stop() } else { controls.release() }
        redraw()
    }

    /// The camera moves without any change of the buttons, and then nothing is drawn next to the game.
    private func redraw() { if editor != nil || controls.changes != drawn { setNeedsDisplay() } }

    override func draw(_ rect: CGRect) {
        drawn = controls.changes
        if editor != nil { UIColor(white: 0, alpha: 0.6).setFill(); UIRectFill(rect) }
        let pressed = controls.pressed
        for pad in editor != nil ? controls.pads : controls.visible {
            let c = controls.circle(pad)
            if Keys.isStick(pad.key) {
                circle(c, false)
                let push = controls.push(pad)
                let knob = Circle(x: c.x + push.x * c.radius * 0.6, y: c.y + push.y * c.radius * 0.6, radius: c.radius * 0.39)
                circle(knob, push != (0, 0))
                if editor != nil || pad.key != Keys.stickWasd { label(Circle(x: c.x, y: c.y, radius: c.radius * 0.39), Keys.name(pad.key), false) }
            } else {
                circle(c, pressed.contains(pad.key))
                label(c, Keys.name(pad.key), pressed.contains(pad.key))
            }
        }
        if let editor {
            if let pad = editor.pad {
                let c = controls.circle(pad)
                UIColor(Color.brand).setStroke()
                ring(c, c.radius + 4, 4).stroke()
                if pad.key == Keys.spot {
                    // Where it clicks: a small target on the picture, tied to the button by a thin line.
                    let at = controls.spot(of: pad)
                    let line = UIBezierPath()
                    line.move(to: CGPoint(x: c.x, y: c.y))
                    line.addLine(to: CGPoint(x: at.x, y: at.y))
                    line.lineWidth = 1
                    line.stroke(with: .normal, alpha: 0.5)
                    ring(Circle(x: at.x, y: at.y, radius: 0), 12, 3).stroke()
                    UIColor(Color.brand).setFill()
                    UIBezierPath(ovalIn: CGRect(x: at.x - 3, y: at.y - 3, width: 6, height: 6)).fill()
                    if editor.aiming { label(Circle(x: controls.width / 2, y: 92, radius: 400), tr("Коснитесь места на экране, куда кнопка будет нажимать.", "Touch the place on the screen where the button will click."), false) }
                }
            } else {
                label(Circle(x: controls.width / 2, y: 92, radius: 400), tr("Тяните кнопку, чтобы передвинуть. Коснитесь, чтобы изменить.", "Drag a button to move it. Tap it to change it."), false)
            }
            return
        }
        if let at = controls.target {
            // Seen on a black and on a white picture.
            let place = Circle(x: at.x, y: at.y, radius: 0)
            UIColor(white: 0, alpha: 0.7).setStroke()
            ring(place, 13, 5).stroke()
            UIColor(Color.brand).setStroke()
            ring(place, 13, 2).stroke()
        }
        for (service, c) in controls.services where !controls.hidden || service == .hide {
            circle(c, false)
            label(c, name(service), false)
        }
    }

    private func label(_ c: Circle, _ text: String, _ down: Bool) {
        func size(_ points: CGFloat) -> (NSAttributedString, CGSize) {
            let string = NSAttributedString(string: text, attributes: [
                .font: UIFont.face(.bold, points), .foregroundColor: down ? UIColor.black : .white,
            ])
            return (string, string.size())
        }
        var (string, box) = size(14)
        let room = c.radius * 1.7
        if box.width > room { (string, box) = size(14 * room / box.width) }
        string.draw(at: CGPoint(x: c.x - box.width / 2, y: c.y - box.height / 2))
    }

    private func circle(_ c: Circle, _ down: Bool) {
        // Light enough to see the game, dark enough to see the button on a white picture.
        (down ? UIColor(white: 1, alpha: 0.9) : UIColor(white: 0, alpha: 0.35)).setFill()
        ring(c, c.radius, 0).fill()
        UIColor(white: 1, alpha: down ? 1 : 0.59).setStroke()
        ring(c, c.radius - 1, 2).stroke()
    }

    private func ring(_ c: Circle, _ radius: Double, _ width: CGFloat) -> UIBezierPath {
        let path = UIBezierPath(ovalIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
        path.lineWidth = width
        return path
    }

    private func name(_ service: Service) -> String {
        switch service {
        case .touch:
            switch controls.touch {
            case .pointer: return tr("Палец", "Point")
            case .camera: return tr("Обзор", "Look")
            case .aim: return tr("Прицел", "Aim")
            }
        case .hide: return controls.hidden ? tr("Кнопки", "Buttons") : tr("Скрыть", "Hide")
        case .menu: return tr("Меню", "Menu")
        }
    }
}
