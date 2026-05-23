import SwiftUI

struct ComposerView: View {
    @Binding var newTitle: String

    var body: some View {
        ReminderComposerInput(title: $newTitle, sectionID: nil)
    }
}

struct SectionComposerView: View {
    let sectionID: String?

    @State private var title = ""

    var body: some View {
        ReminderComposerInput(title: $title, sectionID: sectionID)
    }
}

private struct ReminderComposerInput: View {
    @Environment(TodoViewModel.self) private var model
    @Binding var title: String
    let sectionID: String?

    @State private var notes = ""
    @State private var tags = ""
    @State private var location = ""
    @State private var hasDueDate = false
    @State private var dueDate = Date()
    @State private var isFlagged = false
    @State private var isExpanded = false
    @FocusState private var focusedField: ComposerField?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Circle()
                    .stroke(.tertiary, lineWidth: 1.4)
                    .frame(width: 19, height: 19)
                    .padding(.top, 3)

                VStack(alignment: .leading, spacing: 8) {
                    TextField("新建提醒事项", text: $title, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.body.weight(.medium))
                        .lineLimit(1...4)
                        .focused($focusedField, equals: .title)
                        .disabled(!model.canAddTodoInCurrentScope)
                        .onSubmit {
                            Task { await save() }
                        }

                    Button {
                        Task { await save() }
                    } label: {
                        Label("添加", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(!canSubmit)
                }
            }

            if shouldShowDetails {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("备注", text: $notes, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...3)
                        .focused($focusedField, equals: .notes)

                    TextField("备注标签", text: $tags)
                        .textFieldStyle(.plain)
                        .focused($focusedField, equals: .tags)

                    HStack(spacing: 8) {
                        Button {
                            hasDueDate.toggle()
                        } label: {
                            Label(dueDateTitle, systemImage: "calendar")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        if hasDueDate {
                            DatePicker(
                                "日期",
                                selection: $dueDate,
                                displayedComponents: [.date, .hourAndMinute]
                            )
                            .labelsHidden()
                            .controlSize(.small)
                            .frame(maxWidth: 210)
                        }
                    }

                    HStack(spacing: 8) {
                        Label("位置", systemImage: "location.fill")
                            .foregroundStyle(.secondary)

                        TextField("输入位置", text: $location)
                            .textFieldStyle(.plain)
                            .focused($focusedField, equals: .location)
                            .accessibilityLabel("位置")
                    }

                    Button {
                        isFlagged.toggle()
                    } label: {
                        Label("高优先级", systemImage: isFlagged ? "flag.fill" : "flag")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .foregroundStyle(isFlagged ? .red : .secondary)
                }
                .padding(.leading, 31)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 7)
        .listRowSeparator(.hidden)
        .contentShape(Rectangle())
        .onTapGesture {
            isExpanded = true
            focusedField = .title
        }
        .onChange(of: focusedField) { _, newValue in
            if newValue != nil {
                isExpanded = true
            }
        }
        .onChange(of: model.newTodoFocusToken) { _, _ in
            guard model.newTodoFocusSectionID == sectionID else { return }
            isExpanded = true
            focusedField = .title
        }
    }

    private var shouldShowDetails: Bool {
        isExpanded ||
            !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !tags.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            hasDueDate ||
            isFlagged
    }

    private var dueDateTitle: String {
        hasDueDate ? dueDate.formatted(date: .abbreviated, time: .shortened) : "添加日期"
    }

    private var canSubmit: Bool {
        model.canAddTodoInCurrentScope &&
            !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var composedNotes: String? {
        var parts: [String] = []
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTags = tags.trimmingCharacters(in: .whitespacesAndNewlines)

        if !trimmedNotes.isEmpty {
            parts.append(trimmedNotes)
        }

        if !trimmedTags.isEmpty {
            parts.append("标签：\(trimmedTags)")
        }

        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }

    private var normalizedLocation: String? {
        let trimmedLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedLocation.isEmpty ? nil : trimmedLocation
    }

    private func save() async {
        let didSave = await model.addTodo(
            title: title,
            sectionID: sectionID,
            notes: composedNotes,
            priority: isFlagged ? 1 : 0,
            dueDate: hasDueDate ? dueDate : nil,
            location: normalizedLocation
        )

        if didSave {
            title = ""
            notes = ""
            tags = ""
            location = ""
            hasDueDate = false
            dueDate = Date()
            isFlagged = false
            isExpanded = false
        }
    }
}

private enum ComposerField: Hashable {
    case title
    case notes
    case tags
    case location
}
