import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

/// Токены дизайна облака — 1:1 из /srv/sites/cloud/m/m.css.
enum C {
    static let bg = Color(hex: 0x0A182A)
    static let bar = Color(hex: 0x050E1C)
    static let card = Color(hex: 0x102744)
    static let card2 = Color(hex: 0x132F53)
    static let line = Color(hex: 0x102744)
    static let tx = Color(hex: 0xF0F2F4)
    static let tx2 = Color(hex: 0x6688B4)
    static let acc = Color(hex: 0x00D4FF)
    static let yel = Color(hex: 0xFFD95E)
    static let yel2 = Color(hex: 0xFFE58F)
    static let grn = Color(hex: 0x52C41A)
    static let red = Color(hex: 0xFF4D4F)
    static let tabText = Color(hex: 0xCED5DE)
    static let tabLine = Color(hex: 0x0C1C32)
    static let rowLine = Color(hex: 0x102744)
    static let info = Color(hex: 0x8CA2BE)
    static let menu = Color(hex: 0x122B4C)
    static let menuLine = Color(hex: 0x17365F)
    static let act = Color(hex: 0x15335B)
    static let toast = Color(hex: 0x16355E)
    static let loginBg = Color(hex: 0x07101D)
    static let loginPanel = Color(hex: 0x0A192C)
    static let loginLine = Color(hex: 0x262B35)
    static let loginTx2 = Color(hex: 0x98A1B0)
    static let loginAcc = Color(hex: 0x00B4D8)
}

/// Шрифты айдентики: Space Grotesk — заголовки, SF Pro — текст, JetBrains Mono — цифры/код.
enum F {
    static func head(_ size: CGFloat) -> Font { .custom("SpaceGrotesk-Bold", size: size) }
    static func headMedium(_ size: CGFloat) -> Font { .custom("SpaceGrotesk-Medium", size: size) }
    static func body(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(weight == .medium || weight == .semibold || weight == .bold ? "JetBrainsMono-Medium" : "JetBrainsMono-Regular", size: size)
    }
}

enum Size {
    static let tabBar: CGFloat = 62
    static let rowMin: CGFloat = 54
}

enum Format {
    static let sizeUnits = ["Б", "КБ", "МБ", "ГБ", "ТБ"]

    static func bytes(_ value: Int) -> String {
        var b = Double(max(0, value))
        var i = 0
        while b >= 1024 && i < sizeUnits.count - 1 {
            b /= 1024
            i += 1
        }
        let text = i == 0 ? String(Int(b.rounded())) : String(format: "%.1f", b)
        return text.replacingOccurrences(of: ".", with: ",") + " " + sizeUnits[i]
    }

    static func bytesComma(_ value: Int, digits: Int = 2) -> String {
        var b = Double(max(0, value))
        var i = 0
        while b >= 1024 && i < sizeUnits.count - 1 {
            b /= 1024
            i += 1
        }
        let text = i == 0 ? String(Int(b.rounded())) : String(format: "%.\(digits)f", b)
        return text.replacingOccurrences(of: ".", with: ",") + " " + sizeUnits[i]
    }

    static let serverDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Moscow")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    static let dayLong: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.timeZone = .current
        f.dateFormat = "d MMMM"
        return f
    }()

    static let dayLongYear: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.timeZone = .current
        f.dateFormat = "d MMMM yyyy"
        return f
    }()

    static let dateTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.timeZone = .current
        f.dateFormat = "d MMM yyyy, HH:mm"
        return f
    }()

    static func date(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return serverDate.date(from: raw)
    }

    static func dayLabel(_ raw: String?) -> String {
        guard let d = date(raw) else { return "—" }
        let sameYear = Calendar.current.component(.year, from: d) == Calendar.current.component(.year, from: Date())
        return sameYear ? dayLong.string(from: d) : dayLongYear.string(from: d)
    }

    static func dateTimeText(_ raw: String?) -> String {
        guard let d = date(raw) else { return "—" }
        return dateTime.string(from: d)
    }

    static func meta(_ item: FileItem) -> String {
        if item.isDir { return "" }
        var out = bytes(item.size)
        if let d = date(item.modifiedAt ?? item.createdAt) {
            out += " / " + dateTime.string(from: d)
        }
        return out
    }
}

/// Цвета типов файлов — из m.css (.c-doc, .c-xls, …).
enum KindColor {
    static func color(_ kind: String) -> Color {
        switch kind {
        case "doc", "txt": return C.acc
        case "xls": return Color(hex: 0x19B394)
        case "pdf": return Color(hex: 0xFF5A4F)
        case "vid": return Color(hex: 0xC084FC)
        case "zip": return Color(hex: 0xF5A623)
        case "mus": return Color(hex: 0xF472B6)
        case "img": return C.acc
        default: return Color(hex: 0x859CBB)
        }
    }

    static func icon(_ kind: String) -> String {
        switch kind {
        case "doc", "txt": return "ic_k_doc"
        case "xls": return "ic_k_xls"
        case "pdf": return "ic_k_pdf"
        case "vid": return "ic_k_vid"
        case "zip": return "ic_k_zip"
        case "mus": return "ic_k_mus"
        case "img": return "ic_k_img"
        default: return "ic_k_gen"
        }
    }
}

/// Иконка из набора облака (PDF-ассеты, template tint).
struct Icon: View {
    let name: String
    var size: CGFloat = 24
    var color: Color = C.tx

    init(_ name: String, size: CGFloat = 24, color: Color = C.tx) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(color)
    }
}

/// Строка файла/папки — повторяет .row из m.css.
struct FileRow: View {
    let item: FileItem
    var showInfo: Bool = true
    var selected: Bool = false
    var sizeText: String? = nil
    var onInfo: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 14) {
            iconView
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(F.body(16))
                    .foregroundStyle(C.tx)
                    .lineLimit(1)
                if let snippet = item.snippet, !snippet.isEmpty {
                    Text("…\(snippet)…")
                        .font(F.body(13))
                        .foregroundStyle(C.tx2)
                        .lineLimit(1)
                } else if !item.isDir {
                    Text(sizeText ?? Format.meta(item))
                        .font(F.body(13))
                        .foregroundStyle(C.tx2)
                        .lineLimit(1)
                } else if let sizeText {
                    Text(sizeText)
                        .font(F.body(13))
                        .foregroundStyle(C.tx2)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if showInfo {
                Button {
                    onInfo?()
                } label: {
                    Icon("ic_info", size: 24, color: C.info)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
            }
            if selected {
                ZStack {
                    Circle().fill(C.acc)
                    Icon("ic_chevr", size: 14, color: C.bar)
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 26, height: 26)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 9)
        .frame(minHeight: Size.rowMin)
        .background(C.bg)
        .overlay(alignment: .bottom) {
            Rectangle().fill(C.rowLine).frame(height: 1).padding(.leading, 68)
        }
    }

    @ViewBuilder private var iconView: some View {
        if item.isDir {
            Image("folder").renderingMode(.original).resizable().scaledToFit().frame(width: 36, height: 36)
        } else if let thumb = item.thumb {
            RemoteImage(path: thumb, size: 120)
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .background(C.card)
        } else {
            let kind = item.kind
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(C.card)
                Icon(KindColor.icon(kind), size: 21, color: KindColor.color(kind))
            }
        }
    }
}

/// Пользователь из window.M.user на странице /m/.
struct CloudUser: Codable, Equatable {
    var username: String
    var role: String?
    var isAdmin: Bool?
    var name: String?
    var email: String?

    enum CodingKeys: String, CodingKey {
        case username, role, isAdmin, name, email
    }

    var displayName: String { (name?.isEmpty == false ? name! : username) }
    var initials: String {
        let source = displayName.trimmingCharacters(in: .whitespaces)
        let parts = source.split(separator: " ")
        if parts.count >= 2, let a = parts[0].first, let b = parts[1].first {
            return String(a).uppercased() + String(b).uppercased()
        }
        return String(source.prefix(1)).uppercased()
    }
}
