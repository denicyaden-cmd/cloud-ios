import SwiftUI

struct FolderPicker: View {
    let title: String
    let okTitle: String
    var exclude: Set<Int> = []
    let onClose: () -> Void
    let onPick: (Int) -> Void

    @EnvironmentObject private var app: AppModel
    @State private var stack: [FolderRef] = []
    @State private var items: [FileItem] = []
    @State private var loading = false
    @State private var showNewFolder = false
    @State private var newName = ""

    private var currentId: Int { stack.last?.id ?? 0 }
    private var currentName: String { stack.last?.name ?? "Облако" }
    private var currentBlocked: Bool { exclude.contains(currentId) }

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    if stack.isEmpty {
                        Color.clear.frame(width: 38, height: 38)
                    } else {
                        Button { stack.removeLast(); reload() } label: {
                            Icon("ic_back", size: 19, color: C.tx)
                                .frame(width: 34, height: 34)
                                .background(C.card)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Text(currentName)
                        .font(F.body(17, .semibold))
                        .foregroundStyle(C.tx)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                    Button { showNewFolder = true } label: {
                        Icon("ic_plus", size: 19, color: C.tx)
                            .frame(width: 34, height: 34)
                            .background(C.card)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 58)
                .background(C.bar.ignoresSafeArea(edges: .top))

                if loading && items.isEmpty {
                    Spacer()
                    ProgressView().tint(C.acc)
                    Spacer()
                } else if items.isEmpty {
                    Spacer()
                    Text("Здесь нет вложенных папок")
                        .font(F.body(16))
                        .foregroundStyle(C.tx2)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(items) { item in
                                let blocked = exclude.contains(item.id)
                                Button {
                                    stack.append(FolderRef(id: item.id, name: item.name))
                                    reload()
                                } label: {
                                    HStack(spacing: 14) {
                                        Image("folder")
                                            .renderingMode(.original)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 36, height: 36)
                                        Text(item.name)
                                            .font(F.body(16))
                                            .foregroundStyle(C.tx)
                                            .lineLimit(1)
                                        Spacer()
                                        Icon("ic_chevr", size: 22, color: C.info)
                                    }
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 9)
                                    .frame(minHeight: Size.rowMin)
                                    .contentShape(Rectangle())
                                    .opacity(blocked ? 0.35 : 1)
                                }
                                .buttonStyle(.plain)
                                .disabled(blocked)
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(C.rowLine).frame(height: 1).padding(.leading, 68)
                                }
                            }
                        }
                        .padding(.bottom, 20)
                    }
                }

                HStack {
                    Button("Отменить", action: onClose)
                        .font(F.body(17))
                        .foregroundStyle(C.acc)
                    Spacer()
                    Button(okTitle) { onPick(currentId) }
                        .font(F.body(17))
                        .foregroundStyle(C.acc)
                        .disabled(currentBlocked)
                        .opacity(currentBlocked ? 0.35 : 1)
                }
                .padding(.horizontal, 20)
                .padding(.top, 13)
                .padding(.bottom, 13)
                .background(C.bar.ignoresSafeArea(edges: .bottom))
            }
        }
        .task { reload() }
        .alert("Новая папка", isPresented: $showNewFolder) {
            TextField("Название", text: $newName)
            Button("Создать") {
                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                newName = ""
                guard !name.isEmpty else { return }
                Task {
                    do {
                        try await app.api.mkdir(parentId: currentId, name: name)
                        reload()
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) { newName = "" }
        }
    }

    private func reload() {
        Task {
            loading = true
            do {
                let response = try await app.api.list(folderId: currentId)
                items = response.items.filter(\.isDir)
            } catch {
                app.report(error)
            }
            loading = false
        }
    }
}
