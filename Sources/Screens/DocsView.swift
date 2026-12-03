import SwiftUI

private struct DocKind: Identifiable {
    let kind: String
    let title: String
    let icon: String
    let color: Color
    var id: String { kind }
}

enum DocsRoute: Equatable {
    case kind(String, String)
    case personal
    case personalType(String, String)
}

struct DocsView: View {
    @Binding var hideTabs: Bool
    let actions: RootActions

    @EnvironmentObject private var app: AppModel

    @State private var counts: CountsResponse?
    @State private var query = ""
    @State private var results: [FileItem] = []
    @State private var searching = false
    @State private var searchTask: Task<Void, Never>?
    @State private var route: DocsRoute?
    @State private var kindItems: [FileItem] = []
    @State private var loadingKind = false
    @State private var docTypes: DocTypesResponse?
    @State private var typeItems: [FileItem] = []
    @State private var preview: PreviewTarget?
    @State private var showTrash = false
    @State private var unlockPassword = ""
    @State private var showUnlock = false

    private let dock: [DocKind] = [
        .init(kind: "pdf", title: "PDF", icon: "ic_k_pdf", color: Color(hex: 0xFF5A4F)),
        .init(kind: "word", title: "Word", icon: "ic_k_doc", color: C.acc),
        .init(kind: "xls", title: "Excel", icon: "ic_k_xls", color: Color(hex: 0x19B394)),
        .init(kind: "ppt", title: "Презентации", icon: "ic_k_doc", color: Color(hex: 0xF5A623)),
        .init(kind: "txt", title: "Текст", icon: "ic_k_doc", color: Color(hex: 0x859CBB)),
        .init(kind: "zip", title: "Архивы", icon: "ic_k_zip", color: Color(hex: 0xF5A623)),
    ]

    var body: some View {
        VStack(spacing: 0) {
            switch route {
            case .none:
                main
            case .kind(let kind, let title):
                kindList(kind: kind, title: title)
            case .personal:
                personal
            case .personalType(let id, let name):
                personalType(id: id, name: name)
            }
        }
        .background(C.bg)
        .task { await loadCounts() }
        .onChange(of: route) { _, value in hideTabs = value != nil }
        .onAppear { hideTabs = route != nil }
        .onReceive(NotificationCenter.default.publisher(for: .cloudFilesChanged)) { _ in
            Task { await loadCounts() }
        }
        .fullScreenCover(item: $preview) { target in
            PreviewView(items: target.items, index: target.index, actions: actions) {
                preview = nil
            }
        }
        .overlay {
            if showTrash {
                TrashView(onClose: { showTrash = false })
            }
        }
        .alert("Раздел закрыт паролем", isPresented: $showUnlock) {
            SecureField("Пароль", text: $unlockPassword)
            Button("Открыть") {
                let password = unlockPassword
                unlockPassword = ""
                Task {
                    do {
                        try await app.api.docsUnlock(password: password)
                        await loadDocTypes()
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) { unlockPassword = "" }
        }
    }

    // MARK: - Главный экран

    private var main: some View {
        VStack(spacing: 0) {
            TopBar(title: "Документы") {
                AvatarButton(user: app.user) { actions.profile() }
            } right: {
                PillButton(icon: "ic_more", square: true) {
                    actions.menu(MenuSpec(items: [
                        MenuSheet.Item(icon: "ic_trash", title: "Корзина") { showTrash = true },
                        MenuSheet.Item(icon: "ic_gear", title: "Настройки") { actions.profile() },
                    ]))
                }
            }

            HStack(spacing: 10) {
                Icon("ic_search", size: 20, color: C.tx2)
                TextField("", text: $query, prompt: Text("Поиск").foregroundColor(C.tx2))
                    .font(F.body(16))
                    .foregroundStyle(C.tx)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(C.card)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 4)

            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        personalTile
                        ForEach(dock.filter { (counts?.counts[$0.kind] ?? 0) > 0 }) { item in
                            docTile(item.title, count: counts?.counts[item.kind] ?? 0, icon: item.icon, color: item.color, cover: counts?.covers[item.kind]) {
                                route = .kind(item.kind, item.title)
                                Task { await loadKind(item.kind) }
                            }
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 20)
                }
            } else {
                searchResults
            }
        }
        .onChange(of: query) { _, value in scheduleSearch(value) }
    }

    private var personalTile: some View {
        Button {
            route = .personal
            Task { await loadDocTypes() }
        } label: {
            ZStack(alignment: .bottomLeading) {
                Color(hex: 0x102746)
                Icon("ic_idcard", size: 64, color: Color(hex: 0x4DE3FF))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                HStack(alignment: .firstTextBaseline) {
                    Text("Личные")
                        .font(F.body(16, .semibold))
                        .foregroundStyle(.white)
                    Text("документы")
                        .font(F.body(15))
                        .foregroundStyle(.white)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 9)
            }
            .aspectRatio(1 / 1.25, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    private func docTile(_ title: String, count: Int, icon: String, color: Color, cover: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                if let cover {
                    RemoteImage(path: cover, size: 400)
                        .opacity(0.9)
                } else {
                    Color(hex: 0x102746)
                }
                Icon(icon, size: 64, color: color)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                HStack {
                    Text(title)
                        .font(F.body(16, .semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("\(count)")
                        .font(F.body(15))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 9)
            }
            .aspectRatio(1 / 1.25, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    private var searchResults: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if results.isEmpty && searching {
                    Text("Ищу в тексте документов…")
                        .font(F.body(16))
                        .foregroundStyle(C.tx2)
                        .padding(.vertical, 40)
                } else if results.isEmpty {
                    Text("Ничего не найдено")
                        .font(F.body(16))
                        .foregroundStyle(C.tx2)
                        .padding(.vertical, 40)
                }
                ForEach(results) { item in
                    Button {
                        open(item, list: results)
                    } label: {
                        FileRow(item: item)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 20)
        }
    }

    // MARK: - Подборки документов

    private func kindList(kind: String, title: String) -> some View {
        VStack(spacing: 0) {
            TopBar(title: title) {
                PillButton(icon: "ic_back", square: true) { route = nil }
            } right: {
                Color.clear.frame(width: 34, height: 34)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    if kindItems.isEmpty && !loadingKind {
                        Text("Пусто")
                            .font(F.body(16))
                            .foregroundStyle(C.tx2)
                            .padding(.vertical, 40)
                    }
                    ForEach(kindItems) { item in
                        Button {
                            open(item, list: kindItems)
                        } label: {
                            FileRow(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 20)
            }
        }
    }

    private var personal: some View {
        VStack(spacing: 0) {
            TopBar(title: "Личные документы") {
                PillButton(icon: "ic_back", square: true) { route = nil }
            } right: {
                Color.clear.frame(width: 34, height: 34)
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(docTypes?.types?.filter { ($0.count ?? 0) > 0 } ?? []) { type in
                        Button {
                            route = .personalType(type.id, type.name)
                            Task { await loadPersonalType(type.id) }
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                if let cover = type.covers?.first {
                                    RemoteImage(path: cover, size: 400)
                                } else {
                                    Color(hex: 0x102746)
                                    Text(type.icon ?? "📄")
                                        .font(.system(size: 52))
                                }
                                LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                                HStack {
                                    Text(type.name)
                                        .font(F.body(16, .semibold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text("\(type.count ?? 0)")
                                        .font(F.body(15))
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 12)
                                .padding(.bottom, 9)
                            }
                            .aspectRatio(1 / 1.25, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .padding(.bottom, 20)

                if let types = docTypes {
                    if types.enabled == false {
                        Text("Раздел выключен в «Ядре».")
                            .font(F.body(16))
                            .foregroundStyle(C.tx2)
                            .padding(.vertical, 40)
                    } else if types.locked == true {
                        VStack(spacing: 14) {
                            Icon("ic_lockc", size: 56, color: C.tx2)
                            Text("Раздел закрыт паролем")
                                .font(F.body(16))
                                .foregroundStyle(C.tx2)
                            Button("Открыть") { showUnlock = true }
                                .font(F.body(16, .semibold))
                                .foregroundStyle(C.bar)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 8)
                                .background(C.acc)
                                .clipShape(Capsule())
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                    } else if (types.types?.isEmpty ?? true) {
                        Text("Пока ничего не найдено.\nСервер читает файлы по ночам и сам раскладывает документы.")
                            .font(F.body(16))
                            .foregroundStyle(C.tx2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 30)
                    }
                }
            }
        }
    }

    private func personalType(id: String, name: String) -> some View {
        VStack(spacing: 0) {
            TopBar(title: name) {
                PillButton(icon: "ic_back", square: true) {
                    route = .personal
                    Task { await loadDocTypes() }
                }
            } right: {
                Color.clear.frame(width: 34, height: 34)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    if typeItems.isEmpty {
                        Text("Пусто")
                            .font(F.body(16))
                            .foregroundStyle(C.tx2)
                            .padding(.vertical, 40)
                    }
                    ForEach(typeItems) { item in
                        Button {
                            open(item, list: typeItems)
                        } label: {
                            FileRow(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 20)
            }
        }
    }

    // MARK: - Загрузка

    private func loadCounts() async {
        counts = try? await app.api.libraryCounts()
    }

    private func loadKind(_ kind: String) async {
        loadingKind = true
        do {
            let response = try await app.api.library(kind: kind, limit: 2000)
            kindItems = response.items
        } catch { app.report(error) }
        loadingKind = false
    }

    private func loadDocTypes() async {
        do {
            docTypes = try await app.api.docTypes()
        } catch { app.report(error) }
    }

    private func loadPersonalType(_ id: String) async {
        do {
            typeItems = try await app.api.docList(type: id).items
        } catch { app.report(error) }
    }

    private func scheduleSearch(_ value: String) {
        searchTask?.cancel()
        let text = value.trimmingCharacters(in: .whitespaces)
        if text.isEmpty {
            results = []
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await runSearch(text)
        }
    }

    private func runSearch(_ text: String) async {
        searching = true
        do {
            let names = try await app.api.search(text, mode: "names", limit: 120)
            guard query.trimmingCharacters(in: .whitespaces) == text else { return }
            results = names.items
            let full = try await app.api.search(text, mode: "text", limit: 120)
            guard query.trimmingCharacters(in: .whitespaces) == text else { return }
            var seen = Set(names.items.map(\.id))
            var merged = names.items
            for item in full.items where !seen.contains(item.id) {
                seen.insert(item.id)
                merged.append(item)
            }
            results = merged
        } catch {
            app.report(error)
        }
        searching = false
    }

    private func open(_ item: FileItem, list: [FileItem]) {
        if item.isDir {
            route = .kind("docs", "Документы")
            Task { await loadKind("docs") }
            return
        }
        let index = list.firstIndex(where: { $0.id == item.id }) ?? 0
        preview = PreviewTarget(items: list, index: index)
    }
}
