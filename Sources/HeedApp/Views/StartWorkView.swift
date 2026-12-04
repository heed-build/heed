import HeedCore
import SwiftUI

/// The Start work dialog (design/screens/StartWork.png). Draws `AppModel.startWork`; keys reach the form through the
/// key router, never through a text field, so focus never leaves the window's one key path.
struct StartWorkView: View {
    @Environment(AppModel.self) private var model
    /// In its own panel over other apps: just the dialog, sized to its content, no backdrop.
    var standalone = false

    var body: some View {
        if standalone {
            if let form = model.startWork {
                let screen = NSScreen.main?.visibleFrame.height ?? 900
                dialog(form, promptCap: max(96, min(320, screen * 0.3)))
                    .frame(width: 780)
                    .shotRegion(.dialog)
                    .padding(30) // room for the shadow inside the transparent panel
            }
        } else if let form = model.startWork {
            GeometryReader { geometry in
                ZStack {
                    // A click on the backdrop cancels, as a click away from the floating panel does.
                    Theme.scrim.opacity(0.55)
                        // hover-exempt: backdrop: a click away cancels
                        .onTapGesture { model.cancelStartWork() }
                    // Up to the design's 780pt wide, never wider than the window; the prompt grows with what is typed
                    // up to a cap and scrolls past it, and the whole dialog scrolls only if the window is very short.
                    ListScroll {
                        dialog(form, promptCap: max(96, min(320, geometry.size.height * 0.35)))
                            .frame(width: min(780, max(geometry.size.width - 48, 360)))
                            .shotRegion(.dialog)
                            .axID("start-work")
                            .padding(.vertical, 24)
                            .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                            .contentShape(Rectangle())
                            // hover-exempt: backdrop: a click away cancels
                            .onTapGesture { model.cancelStartWork() }
                    }
                    .scrollIndicators(.never)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func dialog(_ form: StartWorkForm, promptCap: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(form.promotion != nil ? "Promote chat" : form.chat == nil ? "Start work" : "New chat")
                    .font(Theme.ui(20, weight: .semibold))
                Spacer()
                ModePill(
                    text: StartWorkFoot.pill(editing: form.editing),
                    color: form.editing ? Theme.done : Theme.inverse
                )
                .axID("start-work-mode")
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 14)

            if let promotion = form.promotion { promotionNote(promotion, form).padding(.horizontal, 24) }
            promptBox(form, cap: promptCap).padding(.horizontal, 24).padding(.bottom, 18)
                .shotRegion(.startWorkPrompt)
            VStack(spacing: 0) { fields(form) }.shotRegion(.startWorkChips)
            footer(form)
        }
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous).fill(Theme.section)
                .shadow(color: Theme.shadow(0.5), radius: 30)
        )
        // A click on the dialog where nothing answers it stays in the dialog: it never reaches the backdrop.
        .contentShape(Rectangle())
        // hover-exempt: shield: keeps a click in the dialog
        .onTapGesture {}
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous)
            .strokeBorder(Theme.hairline2))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous))
    }

    @ViewBuilder private func fields(_ form: StartWorkForm) -> some View {
        if form.fields.contains(.kind) { section("Kind", .kind, form) { kindField(form) } }
        section("Repo", .repo, form) { repoField(form) }
        if form.chat != nil {
            section("Folder", .worktree, form) { folderField(form) }
        } else {
            section("Worktree", .worktree, form) { worktreeField(form) }
        }
        section("Agent", .agent, form) { agentField(form) }
        if form.fields.contains(.model) || form.fields.contains(.effort) {
            section("Model", form.fields.contains(.model) ? .model : .effort, form, also: .effort) {
                modelField(form)
            }
        }
        section("Options", .options, form) { optionsField(form) }
        commandPreview(form)
    }

    private func promptBox(_ form: StartWorkForm, cap: CGFloat) -> some View {
        let active = form.field == .prompt
        // Grows with the text up to `cap`, then scrolls, kept at the end where the typing happens.
        return ListScroll {
            VStack(alignment: .leading, spacing: 10) {
                Group {
                    if form.prompt.isEmpty, !active {
                        Text(form.chat == nil ? "Describe the task…" : "Ask anything…").foregroundStyle(Theme.fg3)
                    } else {
                        CaretText(
                            input: active ? form.caret : EditableText(form.prompt), active: active && form.editing,
                            caret: Theme.done
                        )
                    }
                }
                .font(Theme.ui(16))
                .lineSpacing(4)
                .frame(maxWidth: .infinity, minHeight: form.attachments.isEmpty ? 64 : 24, alignment: .topLeading)
                if !form.links.isEmpty || !form.attachments.isEmpty { promptChips(form) }
            }
            .padding(16)
        }
        .defaultScrollAnchor(.bottom)
        .scrollBounceBehavior(.basedOnSize)
        .frame(minHeight: 92, maxHeight: cap)
        .fixedSize(horizontal: false, vertical: true)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.canvas.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(active ? Theme.fg4 : Theme.hairline, lineWidth: active ? 1.5 : 1))
        .contentShape(Rectangle())
        // hover-exempt: text field: a click starts typing
        .onTapGesture { model.clickStartWork { $0.focus(field: .prompt, edit: true) } }
    }

    /// The PRs and issues the prompt links, with their titles once fetched, and the big pastes kept beside it.
    private func promptChips(_ form: StartWorkForm) -> some View {
        FlowLayout {
            ForEach(form.links, id: \.url) { link in
                HStack(spacing: 7) {
                    Image(systemName: link.ref.isPull ? "arrow.triangle.pull" : "circle.dotted")
                        .font(.system(size: 11)).foregroundStyle(Theme.busy)
                    Text(link.label).font(Theme.ui(12)).foregroundStyle(Theme.busy)
                    Text("·").foregroundStyle(Theme.busy.opacity(0.6))
                    Text(form.linkTitles[link.url] ?? "…").font(Theme.ui(12)).foregroundStyle(Theme.busy).lineLimit(1)
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.busy.opacity(0.12)))
                .help(link.url)
            }
            ForEach(Array(form.attachments.enumerated()), id: \.element.id) { index, attachment in
                let focused = form.field == .prompt && !form.editing && form.attachmentCursor == index
                HStack(spacing: 7) {
                    Image(systemName: "doc").font(.system(size: 11)).foregroundStyle(Theme.fg3)
                    Text("Pasted \(attachment.kind.title) · \(attachment.lines) lines").font(Theme.ui(12))
                        .foregroundStyle(Theme.fg2)
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg3)
                        .contentShape(Rectangle())
                        .tap { model.clickStartWork { $0.dropAttachment(at: index) } }
                        .help("Drop it (x)")
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(focused ? Theme.busy : .clear, lineWidth: 1.5))
                .contentShape(Rectangle())
                .tap { model.clickStartWork { $0.inlineAttachment(at: index) } }
                .help("Sent as a file the agent reads. Click (or P) to put it back in the prompt; x drops it.")
            }
        }
    }

    private func section(
        _ title: String, _ field: StartWorkForm.Field, _ form: StartWorkForm, also: StartWorkForm.Field? = nil,
        @ViewBuilder content: () -> some View
    ) -> some View {
        let active = form.field == field || (also != nil && form.field == also)
        return HStack(alignment: .top, spacing: 0) {
            Text(title).font(Theme.ui(13)).foregroundStyle(active ? Theme.fg : Theme.fg3)
                .frame(width: 100, alignment: .leading)
                .padding(.top, 7)
            VStack(alignment: .leading, spacing: 8) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
        // A click on the section, not on one of its chips: that field has focus.
        .contentShape(Rectangle())
        // hover-exempt: section background: a click focuses its field
        .onTapGesture { model.clickStartWork { $0.focus(field: field) } }
    }

    private func repoField(_ form: StartWorkForm) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout {
                ForEach(Array(form.repoChoices.enumerated()), id: \.element.repo.id) { index, guess in
                    let selected = form.selectedRepos.contains(guess.repo.id)
                    let primary = form.selectedRepos.first == guess.repo.id
                    choice(
                        (selected && !primary ? "+ " : "") + guess.repo.repo.name
                            + (guess.repo.location.hostName.map { " @\($0)" } ?? ""),
                        detail: guess.confidence > 0 ? "\(guess.confidence)%" : nil,
                        selected: primary, secondary: selected && !primary,
                        focused: form.field == .repo && form.repoCursor == index,
                        org: guess.repo.repo
                    )
                    .axID("start-work-repo-\(index + 1)")
                    .tap { model.clickStartWork { $0.pickRepo(at: index) } }
                }
                // Typed repos that are not on this Mac yet: cloned when the work starts; a click drops one.
                ForEach(form.typedRepos, id: \.self) { slug in
                    choice("+ " + slug, detail: "clones", selected: false, secondary: true, focused: false)
                        .tap { model.clickStartWork { $0.dropTyped(slug) } }
                        .help(
                            "Not on this Mac yet: cloned into \(form.cloneRoot) when the work starts. Click to drop it."
                        )
                }
                if form.repoSearch == nil, !form.guesses.isEmpty {
                    choice(
                        "other repo…", detail: "/", selected: false,
                        focused: form.field == .repo && form.repoCursor == form.repoChoices.count
                    )
                    .opacity(0.85)
                    .tap { model.clickStartWork { $0.pickRepo(at: $0.repoChoices.count) } }
                }
                if form.promotion == nil {
                    choice(
                        "chat, no repo", selected: form.chat != nil,
                        focused: form.field == .repo && form.repoCursor == form.chatChipIndex
                    )
                    .tap { model.clickStartWork { $0.pickRepo(at: $0.chatChipIndex) } }
                }
            }
            if let search = form.repoSearch { repoSearch(search, note: form.searchNote, form: form) }
            FieldNoteView(note: form.cloneNote)
            if form.chat != nil {
                Text("A chat: the agent works in a folder, with no repo, worktree or branch.")
                    .foregroundStyle(Theme.fg3)
            } else if form.guesses.isEmpty {
                Text("No repos known yet: they appear once the repo scan finishes.").foregroundStyle(Theme.fg3)
            } else if let reason = form.guesses.first(where: { form.selectedRepos.first == $0.repo.id })?.reason,
                      !reason.isEmpty
            {
                Text(reason).foregroundStyle(Theme.fg3)
            }
        }
        .font(Theme.ui(12))
    }

    /// Any repo by name: what is typed, then the best matches (most recently worked in first), the cursor on one.
    private func repoSearch(_ search: Typeahead<RepoRecord>, note: FieldNote?, form: StartWorkForm) -> some View {
        let matches = search.matches
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Theme.fg3)
                CaretText(input: search.input).font(Theme.mono(12.5))
                Spacer()
                Text("\(matches.count) of \(search.items.count)").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.busy, lineWidth: 1.5))
            .padding(8)
            if !matches.isEmpty {
                Text("On this Mac").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 4)
            }
            ForEach(Array(matches.prefix(8).enumerated()), id: \.element.id) { index, record in
                HStack(spacing: 8) {
                    OrgTile(org: record.repo.org, color: record.repo.color, size: 14)
                    Text(record.repo.slug).font(Theme.ui(13)).lineLimit(1)
                    Spacer()
                    if let worked = form.lastWorkedText(record) {
                        Text(worked).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(index == search.cursor ? Theme.raised2 : .clear))
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
                .tap { model.clickStartWork { $0.pickSearchMatch(at: index) } }
            }
            if matches.count > 8 {
                Text("\(matches.count - 8) more: keep typing").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    .padding(.horizontal, 14).padding(.vertical, 5)
            }
            // Nothing heed knows matches: what is typed is read as any repo (owner/name, a GitHub URL, a path).
            if note != nil {
                FieldNoteView(note: note).padding(.horizontal, 14).padding(.vertical, 5)
            }
            Text("⌃n ⌃p move · ↩ pick · any repo: owner/name, a GitHub URL or a path · ⎋ close").font(Theme.ui(11.5))
                .foregroundStyle(Theme.fg3)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
        }
        .frame(maxWidth: 460, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline2))
        .axID("start-work-prompt")
    }

    private func worktreeField(_ form: StartWorkForm) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FlowLayout {
                HStack {
                    CaretText(
                        input: form.field == .worktree && form.editing ? form.caret : EditableText(form.name),
                        active: form.field == .worktree && form.editing, caret: Theme.done
                    )
                    .font(Theme.mono(12.5))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    Spacer(minLength: 12)
                    // The on-device model is thinking about a better name (and repo): the name may still change.
                    Text(form.thinking ? "thinking…" : "auto-named").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 14)
                .frame(width: 440, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.canvas.opacity(0.7)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        form.field == .worktree ? Theme.busy : Theme.hairline,
                        lineWidth: form.field == .worktree ? 1.5 : 1
                    ))
                .contentShape(Rectangle())
                // hover-exempt: text field: a click starts typing
                .onTapGesture { model.clickStartWork { $0.focus(field: .worktree, edit: true) } }
                if let primary = form.selectedRecords.first {
                    choice("from origin/\(form.plan.base(for: primary))", selected: false, focused: false)
                }
            }
            ForEach(form.selectedRecords) { record in
                Text(Paths.abbreviate(StartWork.worktreePath(
                    for: record, name: form.name, settings: model.settings, hosts: model.config.hosts
                )))
                .font(Theme.mono(11))
                .foregroundStyle(Theme.fg3)
                .lineLimit(1)
                .truncationMode(.middle)
            }
        }
    }

    /// A chat's folder: a scratch folder heed makes (its name editable) or one you pick (its path typed), and where
    /// it runs.
    private func folderField(_ form: StartWorkForm) -> some View {
        let chips = form.chatChips
        let cursor = form.chat?.cursor ?? 0
        let picked = form.chat?.kind == .folder
        let plan = form.plan.chat
        return VStack(alignment: .leading, spacing: 8) {
            FlowLayout {
                ForEach(Array(chips.enumerated()), id: \.offset) { index, chip in
                    choice(
                        chip.label, selected: chip.selected,
                        focused: form.field == .worktree && !form.editing && cursor == index
                    )
                    .tap { model.clickStartWork { $0.pickChatChip(index) } }
                    .padding(.leading, index == 2 ? 12 : 0)
                }
            }
            HStack {
                CaretText(
                    input: form.field == .worktree && form.editing
                        ? form.caret : EditableText(picked ? form.chat?.path ?? "" : form.name),
                    active: form.field == .worktree && form.editing, caret: Theme.done
                )
                .font(Theme.mono(12.5))
                .lineLimit(1)
                .truncationMode(.middle)
                Spacer(minLength: 12)
                Text(picked ? "path" : "auto-named").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
            }
            .padding(.horizontal, 14)
            .frame(width: 440, height: 36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.canvas.opacity(0.7)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    form.field == .worktree ? Theme.busy : Theme.hairline,
                    lineWidth: form.field == .worktree ? 1.5 : 1
                ))
            .contentShape(Rectangle())
            // hover-exempt: text field: a click starts typing
            .onTapGesture { model.clickStartWork { $0.focus(field: .worktree, edit: true) } }
            if let plan {
                Text(picked ? "The agent works in this folder with its normal permissions; heed never removes it."
                    :
                    "\(Paths.tilde(plan.path)) · an empty folder heed makes; with cleanup on, it is removed 30 days after the chat closes, unless pinned")
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.fg3)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func agentField(_ form: StartWorkForm) -> some View {
        FlowLayout {
            ForEach(Array(form.agents.enumerated()), id: \.offset) { index, agent in
                choice(
                    agent?.name ?? "none, shell only", selected: index == form.agentIndex,
                    focused: form.field == .agent && index == form.agentIndex
                )
                .axID("start-work-agent-\(index + 1)")
                .tap { model.clickStartWork { $0.pickAgent(at: index) } }
            }
        }
    }

    /// The agent's model and effort: chips that `h l` step through (a click opens the list), and the custom id typed
    /// in once Custom… is picked.
    @ViewBuilder private func modelField(_ form: StartWorkForm) -> some View {
        if let catalog = form.catalog {
            let efforts = ModelPicker.efforts(catalog, model: form.model, current: form.effort)
            VStack(alignment: .leading, spacing: 6) {
                FlowLayout {
                    if catalog.takesModel {
                        let option = ModelPicker.models(catalog).first { $0.tag == form.modelSelection }
                        DropdownMenu(
                            modelLabel(option, form), detail: option?.detail,
                            focused: form.field == .model && !form.editing
                        ) {
                            ForEach(ModelPicker.models(catalog), id: \.tag) { option in
                                Button(ModelMenuPicker.text(option)) {
                                    model.clickStartWork { $0.pickModel(option.tag) }
                                }
                            }
                        }
                    }
                    if form.customModel {
                        CaretText(
                            input: form.field == .model && form.editing ? form.caret : EditableText(form.model ?? ""),
                            active: form.field == .model && form.editing, caret: Theme.done
                        )
                        .font(Theme.mono(12.5))
                        .foregroundStyle(Theme.fg)
                        .frame(minWidth: 160, alignment: .leading)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Theme.canvas.opacity(0.7)))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(form.field == .model && form.editing ? Theme.busy : Theme.hairline))
                        .overlay(alignment: .leading) {
                            if (form.model ?? "").isEmpty, !(form.field == .model && form.editing) {
                                Text("model id").font(Theme.mono(12.5)).foregroundStyle(Theme.fg3).padding(
                                    .leading,
                                    10
                                )
                            }
                        }
                        .contentShape(Rectangle())
                        // hover-exempt: field: a click focuses the model field
                        .onTapGesture { model.clickStartWork { $0.focus(field: .model, edit: true) } }
                    }
                    if !efforts.isEmpty {
                        let picked = efforts.first { $0.tag == (form.effort ?? ModelPicker.defaultTag) }
                        DropdownMenu(
                            "effort: " + (picked?.label ?? form.effort ?? ""), focused: form.field == .effort
                        ) {
                            ForEach(efforts, id: \.tag) { effort in
                                Button(effort.label) { model.clickStartWork { $0.pickEffort(effort.tag) } }
                            }
                        }
                    }
                }
                if let problem = form.modelProblem, form.field == .model {
                    Text(problem).font(Theme.ui(11.5)).foregroundStyle(Theme.block)
                }
            }
        }
    }

    private func modelLabel(_ option: ModelPicker.Option?, _ form: StartWorkForm) -> String {
        option?.label ?? form.model ?? "agent's default"
    }

    private func optionsField(_ form: StartWorkForm) -> some View {
        FlowLayout(spacing: 20) {
            toggle(
                "Autostart agent with prompt",
                form.autostart,
                .autostart,
                form
            )
            toggle("Plan first", form.planFirst, .planFirst, form)
            toggle("Open shell split", form.shellSplit, .shellSplit, form)
            if form.options.contains(.copyFiles), let promotion = form.promotion {
                toggle(
                    "Copy its \(promotion.files.count) file\(promotion.files.count == 1 ? "" : "s") into the worktree",
                    promotion.copyFiles, .copyFiles, form
                )
            }
        }
    }

    /// What the new agent gets of the chat: its conversation resumed (claude to claude), or a handoff prompt.
    private func promotionNote(_ promotion: Promotion, _ form: StartWorkForm) -> some View {
        let resumed = promotion.resuming(with: form.agent) != nil
        let parts = [
            promotion.transcript.map { _ in "its transcript" },
            "\(promotion.prompts.count) prompt\(promotion.prompts.count == 1 ? "" : "s")",
            promotion.files
                .isEmpty ? nil : "\(promotion.files.count) file\(promotion.files.count == 1 ? "" : "s") listed",
        ].compactMap(\.self)
        return HStack(alignment: .top, spacing: 8) {
            ChatGlyph(size: 12).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("From the chat “\(promotion.chatTitle)”").font(Theme.ui(12.5, weight: .medium))
                Text(resumed
                    ? "claude resumes the chat's conversation in the new worktree; the chat closes into History."
                    : "\(form.agent?.name ?? "The agent") starts on a handoff prompt: "
                    + parts.joined(separator: ", ") + ". The chat closes into History.")
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.canvas.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
        .padding(.bottom, 12)
    }

    /// The exact command in a sunken well, over the options.
    private func commandPreview(_ form: StartWorkForm) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(runsWhere(form)).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("$").foregroundStyle(Theme.done)
                Text(form.plan.command?.posix ?? "(shell only)").lineLimit(4).truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
                if !form.attachments.isEmpty {
                    Text("+ \(form.attachments.count) file\(form.attachments.count == 1 ? "" : "s")")
                        .foregroundStyle(Theme.fg3).fixedSize()
                }
            }
            .font(Theme.mono(12.5))
            if let error = form.error ?? model.startWorkError {
                Text(error).font(Theme.ui(12)).foregroundStyle(Theme.err)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sunkenWell()
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
    }

    /// Where the first pane runs: here, or on a host in zmx (or plain ssh, which a dropped link ends).
    private func runsWhere(_ form: StartWorkForm) -> String {
        guard let host = form.plan.location.hostName else { return "Will run in pane 1" }
        if case let .connected(info) = model.hostStatus(host), info.zmxPath != nil {
            return "Will run on @\(host) in zmx"
        }
        return "Will run on @\(host) · not persistent"
    }

    /// Cancel and Start, for the mouse: exactly ⎋ (in NORMAL) and ⌘↩.
    private func actions(_ form: StartWorkForm) -> some View {
        let label = form.promotion != nil ? "Promote" : form.chat == nil ? "Start" : "Start chat"
        return HStack(spacing: 10) {
            Button("Cancel") { model.cancelStartWork() }
                .buttonStyle(.calm(.secondary))
                .opacity(model.startingWork ? 0.5 : 1)
                .disabled(model.startingWork)
            Button(model.startingWork ? "Starting…" : label) { model.startWorkClicked() }
                .buttonStyle(.calm(.primary))
                .axID("start-work-start")
                .opacity(model.startingWork ? 0.5 : 1)
                .disabled(model.startingWork)
        }
    }

    /// Three hints at the foot, their keys always shown, and the buttons for the mouse.
    private func footer(_ form: StartWorkForm) -> some View {
        HStack(spacing: 18) {
            ForEach(Array(StartWorkFoot.hints(editing: form.editing).enumerated()), id: \.offset) { _, hint in
                HStack(spacing: 7) {
                    HStack(spacing: 3) {
                        ForEach(Array(hint.key.split(separator: " ").enumerated()), id: \.offset) { _, part in
                            KeyCap(text: String(part), always: true)
                        }
                    }
                    Text(hint.label).foregroundStyle(Theme.fg3)
                }
                .fixedSize()
            }
            Spacer(minLength: 12)
            actions(form)
        }
        .font(Theme.ui(12.5))
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    /// What the work is, one chip each; the pick sets the branch prefix.
    private func kindField(_ form: StartWorkForm) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout {
                ForEach(WorkKind.allCases, id: \.self) { kind in
                    let picked = form.kind == kind
                    Text(kind.rawValue)
                        .font(Theme.mono(12.5, weight: .medium))
                        .foregroundStyle(Theme.kind(kind))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(
                            Theme.kind(kind).opacity(picked ? 0.2 : 0.1)
                        ))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(
                            picked ? Theme.kind(kind) : .clear,
                            lineWidth: 1.5
                        ))
                        .tap { model.clickStartWork { $0.pickKind(kind) } }
                }
            }
            Text("Sets the branch prefix \(form.kind.prefix(in: form.branchPrefixes))/")
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
    }

    private func choice(
        _ label: String, detail: String? = nil, selected: Bool, secondary: Bool = false, focused: Bool,
        org: Repo? = nil
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return HStack(spacing: 7) {
            if let org { OrgTile(org: org.org, color: org.color, size: 14) }
            Text(label).font(Theme.mono(12.5, weight: selected ? .semibold : .regular)).lineLimit(1).fixedSize()
            if let detail { Text(detail).font(Theme.mono(10.5)).foregroundStyle(selected ? Theme.fg2 : Theme.fg3) }
        }
        .foregroundStyle(Theme.fg)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(shape.fill(selected ? Theme.raised2 : Theme.raised.opacity(0.7)))
        .overlay(shape.strokeBorder(
            focused ? Theme.busy : selected ? Theme.fg3 : secondary ? Theme.fg4 : .clear,
            style: StrokeStyle(lineWidth: focused ? 1.5 : 1, dash: secondary && !focused ? [3, 2] : [])
        ))
    }

    private func toggle(
        _ label: String, _ on: Bool, _ option: StartWorkForm.Option, _ form: StartWorkForm
    ) -> some View {
        let focused = form.field == .options && form.options.firstIndex(of: option) == form.optionCursor
        return HStack(spacing: 8) {
            Capsule()
                .fill(on ? Theme.busy : Theme.raised2)
                .frame(width: 32, height: 18)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle().fill(Theme.fg).frame(width: 14, height: 14).padding(2)
                }
            Text(label).font(Theme.ui(12.5)).foregroundStyle(focused ? Theme.fg : Theme.fg2).fixedSize()
        }
        .padding(4)
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(
            focused ? Theme.busy : .clear,
            lineWidth: 1.5
        ))
        .contentShape(Rectangle())
        .tap { model.clickStartWork { $0.toggleOption(option) } }
    }
}
