import SwiftUI

enum DictationPanelMode: Equatable {
    case dictation
    case models
}

@MainActor
@Observable
final class DictationPanelState {
    var mode: DictationPanelMode = .dictation
    var isPresented: Bool = false
    var searchText: String = ""
    var statusFeedback: String? = nil
    var autoStartAfterDownload: Bool = false
}

struct DictationHUDView: View {
    let dictation: VoiceDictationManager
    let modelManager: TinyASRModelManager
    @Bindable var state: DictationPanelState
    let outerPadding: CGFloat
    let shortcutLabel: () -> String
    let onFinishAndPaste: () -> Void
    let onCopyOnly: () -> Void
    let onCancel: () -> Void
    let onStartDictation: () -> Void

    private let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    private var cardWidth: CGFloat { 384 }
    private var cardHeight: CGFloat {
        state.mode == .models ? 470 : 236
    }

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            Group {
                switch state.mode {
                case .dictation:
                    dictationCard
                case .models:
                    modelsCard
                }
            }
            .frame(width: cardWidth, height: cardHeight)
            .glassEffect(.regular, in: cardShape)
            .shadow(color: .black.opacity(0.24), radius: 24, x: 0, y: 12)
        }
        .scaleEffect(state.isPresented ? 1.0 : 0.92)
        .offset(y: state.isPresented ? 0 : 10)
        .opacity(state.isPresented ? 1.0 : 0.0)
        .padding(outerPadding)
        .background(Color.clear)
    }

    // MARK: - Dictation Card

    private var dictationCard: some View {
        VStack(spacing: 0) {
            dictationHeader

            Divider().opacity(0.18)

            dictationBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.18)

            dictationFooter
        }
    }

    private var dictationHeader: some View {
        HStack(spacing: 8) {
            statusIndicator

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    state.mode = .models
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(modelManager.selectedLanguageDisplayName)
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .bold))
                        .opacity(0.7)
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .contentShape(Capsule())
                .glassEffect(.regular.interactive(), in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Change language or download offline models")

            Spacer(minLength: 4)

            if dictation.phase == .listening {
                Text(formattedDuration(dictation.recordingDuration))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Text(shortcutLabel())
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .glassEffect(.regular, in: Capsule())

            Button {
                onCancel()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Close (Esc)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var statusIndicator: some View {
        switch dictation.phase {
        case .listening:
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 8, height: 8)
                    .shadow(color: .red.opacity(0.6), radius: 4)
                Text("Listening")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
            }
        case .loadingModel:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text("Loading...")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        case .finalizing:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text("Finalizing...")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        case .error:
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                Text("Error")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
            }
        case .idle:
            HStack(spacing: 5) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text("Voice")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
            }
        }
    }

    @ViewBuilder
    private var dictationBody: some View {
        let currentModel = modelManager.selectedModel
        let downloadState = modelManager.state(for: currentModel)

        if let feedback = state.statusFeedback {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.green)
                Text(feedback)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .padding(16)
        } else if case .downloading(let progress, let statusText) = downloadState {
            VStack(spacing: 10) {
                Text("Downloading \(currentModel.name)")
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)

                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 280)

                HStack {
                    Text(statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") {
                        state.autoStartAfterDownload = false
                        modelManager.cancelDownload(for: currentModel)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                }
                .frame(maxWidth: 280)
            }
            .padding(16)
        } else if !modelManager.isSelectedModelReady {
            VStack(spacing: 10) {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(.secondary)

                Text("\(currentModel.name) (\(currentModel.sizeLabel))")
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)

                Text("Download once for 100% offline speech-to-text.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if case .failed(let msg) = downloadState {
                    Text(msg)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.red)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 8) {
                    Button {
                        state.autoStartAfterDownload = true
                        modelManager.downloadModel(currentModel)
                    } label: {
                        Label("Download Model", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .glassEffect(.regular.tint(.accentColor).interactive(), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            state.mode = .models
                        }
                    } label: {
                        Text("All Languages")
                            .font(.system(size: 11.5, weight: .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .glassEffect(.regular.interactive(), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
        } else if case .error(let message) = dictation.phase {
            VStack(spacing: 10) {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    if message.localizedCaseInsensitiveContains("microphone") {
                        Button("Open Microphone Settings") {
                            dictation.openMicrophoneSettings()
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                        .buttonStyle(.plain)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .glassEffect(.regular.tint(.orange).interactive(), in: Capsule())
                    }

                    Button("Try Again") {
                        onStartDictation()
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .buttonStyle(.plain)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .glassEffect(.regular.interactive(), in: Capsule())
                }
            }
        } else {
            VStack(spacing: 8) {
                waveformView
                    .frame(height: 24)
                    .padding(.top, 8)
                    .padding(.horizontal, 16)

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: dictation.isRTL ? .trailing : .leading, spacing: 4) {
                            if dictation.liveTranscript.isEmpty {
                                Text(dictation.phase == .loadingModel ? "Loading offline neural model..." : "Speak now... (press \(shortcutLabel()) or Return when done)")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.tertiary)
                                    .frame(maxWidth: .infinity, alignment: dictation.isRTL ? .trailing : .leading)
                            } else {
                                transcriptTextView
                                    .frame(maxWidth: .infinity, alignment: dictation.isRTL ? .trailing : .leading)
                                    .environment(\.layoutDirection, dictation.isRTL ? .rightToLeft : .leftToRight)
                            }
                            Color.clear.frame(height: 1).id("transcriptBottom")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: dictation.liveTranscript) { _, _ in
                        proxy.scrollTo("transcriptBottom", anchor: .bottom)
                    }
                }
            }
        }
    }

    private var transcriptTextView: some View {
        let committed = dictation.committedText
        let partial = dictation.partialText
        let separator = (!committed.isEmpty && !partial.isEmpty && !committed.hasSuffix("\n")) ? " " : ""

        return (
            Text(committed).foregroundColor(.primary)
            + Text(separator + partial).foregroundColor(.secondary)
        )
        .font(.system(size: 14, weight: .regular))
        .multilineTextAlignment(dictation.isRTL ? .trailing : .leading)
        .textSelection(.enabled)
    }

    private var waveformView: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(Array(dictation.levelHistory.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(dictation.phase == .listening ? Color.red.opacity(0.75) : Color.secondary.opacity(0.35))
                    .frame(width: 4, height: max(4, CGFloat(level) * 24))
                    .animation(.linear(duration: 0.08), value: level)
            }
        }
    }

    private var dictationFooter: some View {
        HStack(spacing: 8) {
            Button("Cancel") {
                onCancel()
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
            .buttonStyle(.plain)

            Spacer()

            if dictation.phase == .listening {
                Button {
                    onCopyOnly()
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .contentShape(Capsule())
                        .glassEffect(.regular.interactive(), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    onFinishAndPaste()
                } label: {
                    Label("Done & Paste", systemImage: "checkmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .contentShape(Capsule())
                        .glassEffect(.regular.tint(.accentColor).interactive(), in: Capsule())
                }
                .buttonStyle(.plain)
            } else if dictation.phase == .idle && modelManager.isSelectedModelReady && state.statusFeedback == nil {
                Button {
                    onStartDictation()
                } label: {
                    Label("Start Listening", systemImage: "mic.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .contentShape(Capsule())
                        .glassEffect(.regular.tint(.red).interactive(), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    // MARK: - Models & Languages Card

    private var filteredModels: [TinyASRModelInfo] {
        let query = state.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return TinyASRModelCatalog.models }
        return TinyASRModelCatalog.models.filter { model in
            if model.name.localizedCaseInsensitiveContains(query) { return true }
            if model.file.localizedCaseInsensitiveContains(query) { return true }
            return model.langs.contains { code in
                code.localizedCaseInsensitiveContains(query)
                    || TinyASRModelInfo.displayName(for: code).localizedCaseInsensitiveContains(query)
            }
        }
    }

    private var downloadedCount: Int {
        TinyASRModelCatalog.models.filter { modelManager.state(for: $0).isDownloaded }.count
    }

    private var modelsCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        state.mode = .dictation
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .buttonStyle(.plain)

                Text("Offline Voice Models")
                    .font(.system(size: 13, weight: .semibold))

                Spacer()

                Button {
                    onCancel()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Search bar
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                TextField("Search 75 languages (e.g. Persian, English)...", text: $state.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                if !state.searchText.isEmpty {
                    Button {
                        state.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            // Sub-language selector if current model has multiple languages
            if modelManager.selectedModel.langs.count > 1 {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Active Language in \(modelManager.selectedModel.name):")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 14)

                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(modelManager.selectedModel.langs, id: \.self) { code in
                                let isActive = (modelManager.selectedLanguageCode == code)
                                Button {
                                    modelManager.selectedLanguageCode = code
                                } label: {
                                    Text(TinyASRModelInfo.displayName(for: code))
                                        .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                                        .foregroundStyle(isActive ? .primary : .secondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .glassEffect(
                                            isActive ? .regular.tint(.accentColor).interactive() : .regular.interactive(),
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                    .scrollIndicators(.hidden)
                }
                .padding(.bottom, 8)
            }

            Divider().opacity(0.18)

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(filteredModels) { model in
                        modelRow(for: model)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)

            Divider().opacity(0.18)

            HStack {
                Text("\(downloadedCount) downloaded • 100% offline")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)

                Spacer()

                if modelManager.isSelectedModelReady {
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            state.mode = .dictation
                        }
                        onStartDictation()
                    } label: {
                        Label("Start Dictation", systemImage: "mic.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .glassEffect(.regular.tint(.red).interactive(), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    private func modelRow(for model: TinyASRModelInfo) -> some View {
        let dlState = modelManager.state(for: model)
        let isSelected = (modelManager.selectedModelFile == model.file)

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(model.name)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if isSelected {
                        Text("Active")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.accentColor, in: Capsule())
                    }
                }

                HStack(spacing: 6) {
                    Text(model.sizeLabel)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.secondary)

                    Text(model.langs.prefix(4).joined(separator: ", ") + (model.langs.count > 4 ? " +\(model.langs.count - 4)" : ""))
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }

                if case .downloading(let progress, let status) = dlState {
                    HStack(spacing: 6) {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                        Text(status)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.top, 2)
                } else if case .failed(let msg) = dlState {
                    Text(msg)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            switch dlState {
            case .notDownloaded, .failed:
                Button {
                    modelManager.downloadModel(model, selectAfterDownload: true)
                } label: {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Download \(model.sizeLabel)")

            case .downloading:
                Button {
                    modelManager.cancelDownload(for: model)
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.red)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Cancel download")

            case .downloaded:
                HStack(spacing: 4) {
                    if !isSelected {
                        Button("Use") {
                            modelManager.select(model: model)
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .buttonStyle(.plain)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .glassEffect(.regular.interactive(), in: Capsule())
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(.green)
                    }

                    Button {
                        if isSelected {
                            dictation.cancelDictation()
                            dictation.engine.unloadModel()
                        }
                        modelManager.deleteModel(model)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 26)
                            .contentShape(Circle())
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Delete local model")
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.clear)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.primary.opacity(0.03))
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture {
            if dlState.isDownloaded {
                modelManager.select(model: model)
            }
        }
    }

    private func formattedDuration(_ duration: TimeInterval) -> String {
        let total = max(0, Int(duration))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}
