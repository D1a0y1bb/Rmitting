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
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: ComposerMetrics.textSpacing) {
                Circle()
                    .stroke(.tertiary, lineWidth: 1.4)
                    .frame(width: ComposerMetrics.controlSize, height: ComposerMetrics.controlSize)

                TextField("新建提醒事项", text: $title, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.body.weight(.medium))
                    .lineLimit(1...4)
                    .focused($focusedField, equals: .title)
                    .disabled(!model.canAddTodoInCurrentScope)
                    .onSubmit {
                        Task { await save() }
                    }
                    .offset(y: ComposerMetrics.titleVisualOffset)
                    .frame(minHeight: ComposerMetrics.controlSize, alignment: .center)
            }

            if shouldShowDetails {
                VStack(alignment: .leading, spacing: 9) {
                    TextField("备注", text: $notes, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...3)
                        .focused($focusedField, equals: .notes)

                    TextField("添加标签", text: $tags)
                        .textFieldStyle(.plain)
                        .focused($focusedField, equals: .tags)

                    VStack(alignment: .leading, spacing: 6) {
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

                    HStack(spacing: 9) {
                        Label("位置", systemImage: "location.fill")
                            .foregroundStyle(.secondary)

                        TextField("添加位置", text: $location)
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
                .padding(.leading, ComposerMetrics.detailsLeadingPadding)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, ComposerMetrics.verticalPadding)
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

private enum ComposerMetrics {
    static let controlSize: CGFloat = 17
    static let textSpacing: CGFloat = 10
    static let titleVisualOffset: CGFloat = 2
    static let detailsLeadingPadding: CGFloat = 27
    static let verticalPadding: CGFloat = 4
}

private enum ComposerField: Hashable {
    case title
    case notes
    case tags
    case location
}
