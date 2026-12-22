import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

private func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

struct ContentView: View {
    @EnvironmentObject var engine: EngineManager
    @EnvironmentObject var voice: VoiceManager
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    private var useDualPaneLayout: Bool {
        horizontalSizeClass == .regular || engine.displayMetrics.isWideCanvas
    }

    private static func measureDisplay(_ proxy: GeometryProxy) -> FoldDisplayMetrics {
        let w = proxy.size.width.rounded()
        let h = proxy.size.height.rounded()
        var divRect: CGRect = .zero
        var occCount = 0
        if #available(iOS 27.1, *) {
            if let div = proxy.reservedRegions(kind: .division).first(where: { $0.isActive }) {
                divRect = div.frame.integral
            }
            occCount = proxy.reservedRegions(kind: .occlusion).filter(\.isActive).count
        }
        return FoldDisplayMetrics(width: w, height: h, divisionRect: divRect, occlusionCount: occCount)
    }

    var body: some View {
        Group {
            if useDualPaneLayout {
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    DuoSidebarView()
                        .navigationSplitViewColumnWidth(
                            min: 240,
                            ideal: engine.displayMetrics.idealSidebarWidth,
                            max: 380
                        )
                } detail: {
                    switch engine.selectedTab {
                    case 0:
                        ProbeView()
                    case 1:
                        ModelsView()
                    default:
                        ChatView(isDualPane: true)
                    }
                }
                .navigationSplitViewStyle(.balanced)
            } else {
                TabView(selection: $engine.selectedTab) {
                    ProbeView()
                        .tabItem { Label("Probe", systemImage: "cpu") }
                        .tag(0)
                    ModelsView()
                        .tabItem { Label("Models", systemImage: "externaldrive") }
                        .tag(1)
                    ChatView(isDualPane: false)
                        .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }
                        .tag(2)
                }
            }
        }
        .onGeometryChange(for: FoldDisplayMetrics.self) { proxy in
            Self.measureDisplay(proxy)
        } action: { newMetrics in
            if engine.displayMetrics != newMetrics {
                engine.displayMetrics = newMetrics
            }
        }
    }
}

struct DuoSidebarView: View {
    @EnvironmentObject var engine: EngineManager
    @EnvironmentObject var voice: VoiceManager
    @State private var searchText = ""

    private var filteredThreads: [ChatThread] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return engine.threads }
        return engine.threads.filter { thread in
            if thread.title.lowercased().contains(q) { return true }
            return thread.messages.contains { $0.content.lowercased().contains(q) }
        }
    }

    private var contextFillFraction: Double {
        guard engine.currentContextCapacity > 0 else { return 0 }
        return min(1.0, Double(engine.currentContextPos) / Double(engine.currentContextCapacity))
    }

    var body: some View {
        List {
            Section("Workspace") {
                sidebarNavRow(
                    title: "Chat",
                    icon: "bubble.left.and.bubble.right",
                    badge: engine.isGenerating ? "Live" : (engine.loadedModelName != nil ? "Ready" : nil),
                    tag: 2
                )
                sidebarNavRow(
                    title: "Models",
                    icon: "externaldrive",
                    badge: engine.localModels.isEmpty ? nil : "\(engine.localModels.count)",
                    tag: 1
                )
                sidebarNavRow(
                    title: "Probe & Display",
                    icon: "cpu",
                    badge: engine.displayMetrics.hasVerticalFold ? "Book" : (engine.displayMetrics.hasHorizontalFold ? "Flex" : nil),
                    tag: 0
                )
            }

            Section("Engine Status") {
                if let loaded = engine.loadedModelName {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(engine.isGenerating ? Color.orange : Color.green)
                                .frame(width: 8, height: 8)
                            Text(loaded)
                                .font(.caption.bold())
                                .lineLimit(2)
                        }
                        if engine.currentContextCapacity > 0 {
                            VStack(alignment: .leading, spacing: 2) {
                                ProgressView(value: contextFillFraction)
                                    .tint(contextFillFraction >= 0.85 ? Color.red : (contextFillFraction >= 0.65 ? Color.orange : Color.blue))
                                Text("KV \(engine.currentContextPos) / \(engine.currentContextCapacity) tok\(engine.modelHasVision ? " - Vision" : "")")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                } else {
                    Button {
                        engine.selectedTab = 1
                    } label: {
                        Label("Load a Model Pack", systemImage: "square.and.arrow.down")
                            .font(.subheadline)
                    }
                }
            }

            Section("Conversations") {
                if filteredThreads.isEmpty {
                    Text(searchText.isEmpty ? "Start chatting and threads will save here." : "No matching chats.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filteredThreads) { thread in
                        let isActive = thread.id == engine.activeThreadId && engine.selectedTab == 2
                        Button {
                            voice.stopSpeaking()
                            engine.selectThread(thread)
                            engine.selectedTab = 2
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(thread.title)
                                            .font(.subheadline.bold())
                                            .foregroundStyle(isActive ? Color.blue : Color.primary)
                                            .lineLimit(1)
                                        if isActive {
                                            Text("Active")
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Color.blue.opacity(0.15))
                                                .foregroundStyle(.blue)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    HStack(spacing: 6) {
                                        Text("\(thread.messages.count) msgs")
                                        Text(thread.updatedAt, style: .relative)
                                        if !thread.compactedSummary.isEmpty {
                                            Text("Compacted")
                                                .foregroundStyle(.purple)
                                        }
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(engine.isGenerating)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                engine.deleteThread(thread)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .searchable(text: $searchText, prompt: "Search chats")
        .navigationTitle("TensorFold")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    voice.stopSpeaking()
                    engine.startNewChat(saveCurrent: true)
                    engine.selectedTab = 2
                } label: {
                    Label("New Chat", systemImage: "square.and.pencil")
                }
                .disabled(engine.isGenerating)
            }
        }
    }

    @ViewBuilder
    private func sidebarNavRow(title: String, icon: String, badge: String?, tag: Int) -> some View {
        let isSelected = engine.selectedTab == tag
        Button {
            dismissKeyboard()
            engine.selectedTab = tag
        } label: {
            HStack {
                Label(title, systemImage: icon)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.blue : Color.primary)
                Spacer()
                if let badge = badge {
                    Text(badge)
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(isSelected ? Color.blue.opacity(0.16) : Color.secondary.opacity(0.14))
                        .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                        .clipShape(Capsule())
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ProbeView: View {
    @EnvironmentObject var engine: EngineManager
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private func sizeClassName(_ sc: UserInterfaceSizeClass?) -> String {
        switch sc {
        case .regular: return "Regular"
        case .compact: return "Compact"
        default: return "Unspecified"
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Status") {
                    HStack {
                        if engine.probeRunning { ProgressView().padding(.trailing, 6) }
                        Text(engine.probeStatus).font(.subheadline)
                    }
                    Button("Run Hardware, Memory & NVMe Probe") {
                        engine.runFullAutoProbe()
                    }
                    .disabled(engine.probeRunning)
                    Text("Runs on demand so normal app launch opens directly into Chat.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Dual Display & Fold Geometry") {
                    let dm = engine.displayMetrics
                    LabeledContent("Display Mode", value: dm.postureDescription)
                    LabeledContent("Active Layout", value: (horizontalSizeClass == .regular || dm.isWideCanvas) ? "2-Pane Dual Display" : "Compact Tabs")
                    LabeledContent("Window Size", value: "\(Int(dm.width)) x \(Int(dm.height)) pt")
                    LabeledContent("Size Classes (H / V)", value: "\(sizeClassName(horizontalSizeClass)) / \(sizeClassName(verticalSizeClass))")
                    if dm.divisionRect != .zero {
                        let r = dm.divisionRect
                        LabeledContent("Fold Division Region", value: "x:\(Int(r.minX)) y:\(Int(r.minY)) (\(Int(r.width))x\(Int(r.height)) pt)")
                    } else {
                        LabeledContent("Fold Division Region", value: "None (Flat / Single)")
                    }
                    LabeledContent("Active Occlusion Regions", value: "\(dm.occlusionCount)")
                }

                if let p = engine.probe {
                    Section("Apple Silicon GPU & Metal 4") {
                        LabeledContent("Device", value: p.deviceName)
                        LabeledContent("Architecture", value: "\(p.archName) (gen \(p.gpuGeneration))")
                        LabeledContent("OS Version", value: p.osVersion)
                        LabeledContent("Metal 4 Queue", value: p.hasMetal4 ? "YES" : "NO")
                        LabeledContent("Metal 4 NAX Tensor Units", value: p.hasTensorUnits ? "YES" : "NO")
                        LabeledContent("Qwen4 Shaders Compiled", value: "\(p.shadersPassed)/\(p.shadersTotal) (\(String(format: "%.0f ms", p.shaderCompileMs)))")
                    }

                    Section("Memory Ceiling (Live)") {
                        LabeledContent("Physical RAM", value: String(format: "%.2f GiB", p.physicalMemoryGiB))
                        LabeledContent("os_proc_available_memory", value: String(format: "%.2f GiB", p.procAvailableMemoryGiB))
                        LabeledContent("Metal Recommended Working Set", value: String(format: "%.2f GiB", p.recommendedMaxWorkingSetGiB))
                        LabeledContent("Metal Max Buffer Length", value: String(format: "%.2f GiB", p.maxBufferLengthGiB))
                        LabeledContent("Process Physical Footprint", value: String(format: "%.3f GiB", p.physFootprintGiB))
                    }

                    Section("Qwen4 Metal 4 Shader Compile Report") {
                        Text(p.shaderReport)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }

                if let r = engine.memoryRamp {
                    Section("Safe Metal Allocation Ramp") {
                        LabeledContent("Peak Allocated (128 MiB steps)", value: "\(r.allocatedMB) MiB (\(String(format: "%.2f GiB", Double(r.allocatedMB) / 1024.0)))")
                        LabeledContent("Metal Allocated at Peak", value: String(format: "%.2f GiB", r.metalAllocatedAtPeakGiB))
                        LabeledContent("Footprint at Peak", value: String(format: "%.2f GiB", r.physFootprintAtPeakGiB))
                        LabeledContent("Available Before -> Peak -> After", value: String(format: "%.2f -> %.2f -> %.2f GiB", r.procAvailableBeforeGiB, r.procAvailableAtPeakGiB, r.procAvailableAfterGiB))
                        LabeledContent("Stop Reason", value: r.stoppedByHeadroom ? "Headroom Guard" : (r.stoppedByAllocFail ? "Alloc Fail" : "Target Reached"))
                    }
                }

                if let n = engine.nvmeBench {
                    Section("NVMe Uncached pread() Benchmark") {
                        LabeledContent("4 KB Random (PLE lookup)", value: String(format: "%.1f us (%.0f IOPS)", n.ple4kbAvgUs, n.ple4kbIops))
                        LabeledContent("768 KB Random (2bpw Expert)", value: String(format: "%.2f ms (%.0f MB/s)", n.expert768kbAvgMs, n.expert768kbMBs))
                    }
                }
            }
            .navigationTitle("TensorFold Metal 4 Probe")
        }
    }
}

struct ModelsView: View {
    @EnvironmentObject var engine: EngineManager
    @EnvironmentObject var voice: VoiceManager
    @FocusState private var isFieldFocused: Bool

    private var selectedHfShortName: String {
        engine.hfRepoId
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "/")
            .last
            .map(String.init) ?? "Model Pack"
    }

    var body: some View {
        NavigationStack {
            List {
                if let err = engine.lastError {
                    Section("Error") {
                        Text(err).foregroundStyle(.red).font(.caption)
                    }
                }

                Section("Runtime Settings") {
                    Picker("Context Length", selection: $engine.contextLength) {
                        Text("2,048").tag(UInt32(2048))
                        Text("4,096").tag(UInt32(4096))
                        Text("8,192").tag(UInt32(8192))
                        Text("16,384").tag(UInt32(16384))
                        Text("32,768").tag(UInt32(32768))
                    }
                    Picker("Max Output Tokens", selection: $engine.maxNewTokens) {
                        Text("512").tag(UInt32(512))
                        Text("1,024").tag(UInt32(1024))
                        Text("2,048").tag(UInt32(2048))
                        Text("4,096").tag(UInt32(4096))
                        Text("8,192").tag(UInt32(8192))
                        Text("16,384").tag(UInt32(16384))
                    }
                    Picker("GPU Expert Cache", selection: $engine.expertCacheMB) {
                        Text("Auto (from Jetsam headroom)").tag(UInt32(0))
                        Text("256 MiB (minimal)").tag(UInt32(256))
                        Text("384 MiB (safe)").tag(UInt32(384))
                        Text("512 MiB").tag(UInt32(512))
                        Text("768 MiB").tag(UInt32(768))
                        Text("1,024 MiB").tag(UInt32(1024))
                        Text("1,536 MiB").tag(UInt32(1536))
                        Text("2,048 MiB").tag(UInt32(2048))
                        Text("3,072 MiB").tag(UInt32(3072))
                        Text("4,096 MiB").tag(UInt32(4096))
                        Text("6,144 MiB").tag(UInt32(6144))
                        Text("8,192 MiB").tag(UInt32(8192))
                        Text("10,240 MiB").tag(UInt32(10240))
                    }
                    Picker("Vision Detail Budget", selection: $engine.visionMaxTokens) {
                        Text("64 tokens (fastest, ~256px)").tag(UInt32(64))
                        Text("128 tokens (fast, ~384px)").tag(UInt32(128))
                        Text("192 tokens (balanced, ~448px)").tag(UInt32(192))
                        Text("256 tokens (high detail, ~512px)").tag(UInt32(256))
                    }
                    Toggle("Auto-Load Last Model on Launch", isOn: $engine.autoLoadLastModel)
                    Toggle("Auto-Compact Context at 85%", isOn: $engine.autoCompactEnabled)
                    Toggle("OTF Q8 Decode Backbone", isOn: $engine.useQ8Backbone)
                    if engine.loadedModelName != nil {
                        Button("Reload Model with Current Settings") {
                            engine.reloadCurrentModel()
                        }
                        .disabled(engine.isGenerating || engine.isLoadingModel)
                    }
                }

                Section("Tools & Voice") {
                    Toggle("Enable On-Device Tools", isOn: $engine.toolsEnabled)
                    Toggle("Allow Web Fetch Tool", isOn: $engine.allowWebFetch)
                        .disabled(!engine.toolsEnabled)
                    Toggle("Auto-Speak Assistant Replies", isOn: $voice.autoSpeakEnabled)
                    Toggle("Hands-Free Auto-Send After Mic", isOn: $voice.autoSendAfterDictation)
                }

                Section("Local Models (Documents/Models)") {
                    if engine.isLoadingModel {
                        VStack(alignment: .leading, spacing: 6) {
                            ProgressView(value: Double(engine.loadProgress))
                            Text("\(engine.loadStage): \(engine.loadDetail)").font(.caption)
                        }
                    }
                    if engine.localModels.isEmpty {
                        Text("No models found yet. Copy a pack into Documents/Models via devicectl or Files.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(engine.localModels) { m in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(m.name).font(.headline)
                                    Text(String(format: "%.2f GiB (%d files)%@", Double(m.totalBytes) / (1024*1024*1024), m.fileCount, m.hasVisionShard ? " - Vision" : ""))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if engine.loadedModelName == m.name {
                                    Button("Unload", role: .destructive) { engine.unloadModel() }
                                } else {
                                    Button("Load") { engine.loadModel(m) }
                                        .disabled(engine.isLoadingModel)
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    engine.deleteLocalModel(m)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .disabled(engine.isLoadingModel || engine.isGenerating)
                            }
                        }
                    }
                    Button("Refresh List") { engine.refreshLocalModels() }
                }

                Section("Download Model Pack from Hugging Face") {
                    ForEach(engine.hfPresets) { preset in
                        let isSelected = engine.hfRepoId.trimmingCharacters(in: .whitespacesAndNewlines) == preset.repo
                        Button {
                            engine.hfRepoId = preset.repo
                            isFieldFocused = false
                            dismissKeyboard()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.title)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.primary)
                                    Text(preset.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if isSelected {
                                    Text("Selected")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.blue.opacity(0.15))
                                        .foregroundStyle(.blue)
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(engine.isDownloading)
                    }
                    TextField("owner/repo", text: $engine.hfRepoId, axis: .vertical)
                        .lineLimit(1...2)
                        .font(.system(.caption, design: .monospaced))
                        .focused($isFieldFocused)
                        .submitLabel(.done)
                        .onSubmit {
                            isFieldFocused = false
                            dismissKeyboard()
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if engine.isDownloading {
                        ProgressView(value: engine.downloadProgress)
                    }
                    if !engine.downloadStatus.isEmpty {
                        Text(engine.downloadStatus)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        isFieldFocused = false
                        dismissKeyboard()
                        engine.downloadPackFromHuggingFace()
                    } label: {
                        HStack {
                            Image(systemName: "arrow.down.circle.fill")
                            Text("Download \(selectedHfShortName)")
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(engine.isDownloading || engine.hfRepoId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if engine.isDownloading {
                        Button("Cancel Download", role: .destructive) {
                            engine.cancelDownload()
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                Section("LAN Pack Server (Fast Local Wi-Fi Transfer)") {
                    TextField("http://<mac-ip>:8765", text: $engine.downloadURLText)
                        .focused($isFieldFocused)
                        .submitLabel(.done)
                        .onSubmit {
                            isFieldFocused = false
                            dismissKeyboard()
                            engine.fetchLanPacks()
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        isFieldFocused = false
                        dismissKeyboard()
                        engine.fetchLanPacks()
                    } label: {
                        HStack {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                            Text(engine.isFetchingLanPacks ? "Browsing LAN Packs..." : "Browse LAN Packs")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(engine.isFetchingLanPacks || engine.downloadURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if engine.isDownloading {
                        ProgressView(value: engine.downloadProgress)
                        Button("Cancel Download", role: .destructive) {
                            engine.cancelDownload()
                        }
                        .frame(maxWidth: .infinity)
                    }
                    if !engine.downloadStatus.isEmpty {
                        Text(engine.downloadStatus)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    if !engine.lanPacks.isEmpty {
                        ForEach(engine.lanPacks) { pack in
                            let installed = engine.localModels.contains { $0.name == pack.name }
                            Button {
                                isFieldFocused = false
                                dismissKeyboard()
                                engine.downloadLanPack(pack)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: installed ? "arrow.clockwise.circle.fill" : "arrow.down.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(engine.isDownloading ? Color.secondary : Color.blue)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(pack.name)
                                            .font(.subheadline.bold())
                                            .foregroundStyle(.primary)
                                        Text(String(format: "%.2f GiB - %@ (%d files)%@", Double(pack.total_bytes) / (1024*1024*1024), pack.format, pack.file_count, pack.has_vision ? " - Vision" : ""))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(installed ? "Verify" : "Download")
                                        .font(.caption.bold())
                                        .foregroundStyle(engine.isDownloading ? Color.secondary : Color.blue)
                                }
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(engine.isDownloading)
                        }
                    } else {
                        Button("Download Default LAN Pack") {
                            isFieldFocused = false
                            dismissKeyboard()
                            engine.downloadPackFromLAN()
                        }
                        .disabled(engine.isDownloading || engine.downloadURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if isFieldFocused {
                        Button("Done") {
                            isFieldFocused = false
                            dismissKeyboard()
                        }
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        isFieldFocused = false
                        dismissKeyboard()
                    } label: {
                        Label("Hide Keyboard", systemImage: "keyboard.chevron.compact.down")
                    }
                }
            }
            .navigationTitle("Models")
        }
    }
}

private struct ChatScrollMetrics: Equatable {
    let contentHeight: CGFloat
    let visibleHeight: CGFloat
    let distanceFromBottom: CGFloat
}

struct ChatView: View {
    var isDualPane: Bool = false

    @EnvironmentObject var engine: EngineManager
    @EnvironmentObject var voice: VoiceManager

    @State private var allowNextNewline = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showDocumentPicker = false
    @State private var showChatHistory = false
    @State private var copiedMessageId: UUID?
    @State private var isPinnedToBottom = true
    @State private var isUserScrolling = false
    @FocusState private var isDraftFocused: Bool

    private var streamingScrollKey: Int {
        guard let last = engine.messages.last else { return 0 }
        return last.content.count + last.thinking.count + last.toolRecords.count * 1024 + last.statsLine.count
    }

    private var contextFillFraction: Double {
        guard engine.currentContextCapacity > 0 else { return 0 }
        return min(1.0, Double(engine.currentContextPos) / Double(engine.currentContextCapacity))
    }

    private var contextBarColor: Color {
        if contextFillFraction >= 0.85 { return .red }
        if contextFillFraction >= 0.65 { return .orange }
        return .blue
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !engine.liveHud.isEmpty {
                    VStack(spacing: 3) {
                        HStack(spacing: 6) {
                            Text(engine.liveHud)
                                .font(.system(.caption2, design: .monospaced))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            if !engine.compactedSummary.isEmpty {
                                Text("Compacted")
                                    .font(.system(.caption2, design: .rounded).bold())
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color.purple.opacity(0.2))
                                    .foregroundStyle(.purple)
                                    .clipShape(Capsule())
                            }
                        }
                        if engine.currentContextCapacity > 0 {
                            ProgressView(value: contextFillFraction)
                                .tint(contextBarColor)
                                .scaleEffect(y: 0.6, anchor: .center)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background(.ultraThinMaterial)
                }

                if engine.isLoadingModel {
                    VStack(spacing: 8) {
                        ProgressView(value: Double(engine.loadProgress))
                        Text("Loading \(engine.loadDetail) (\(engine.loadStage))...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding()
                } else if engine.loadedModelName == nil {
                    VStack(spacing: 10) {
                        Text("No model loaded yet")
                            .font(.headline)
                        Text("Open the Models tab and tap Load on your local Qwen4-35B-A3B pack before sending messages.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Open Models Tab") {
                            isDraftFocused = false
                            dismissKeyboard()
                            engine.selectedTab = 1
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding()
                    .onTapGesture {
                        isDraftFocused = false
                        dismissKeyboard()
                    }
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(engine.messages) { msg in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 12) {
                                        Text(msg.role == "user" ? "You" : (engine.loadedModelName ?? "Qwen4"))
                                            .font(.caption.bold())
                                            .foregroundStyle(msg.role == "user" ? .blue : .green)
                                        Spacer()
                                        if msg.role == "assistant", !msg.content.isEmpty {
                                            Button {
                                                UIPasteboard.general.string = msg.content
                                                copiedMessageId = msg.id
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                                    if copiedMessageId == msg.id { copiedMessageId = nil }
                                                }
                                            } label: {
                                                Image(systemName: copiedMessageId == msg.id ? "checkmark" : "doc.on.doc")
                                                    .font(.caption)
                                                    .foregroundStyle(copiedMessageId == msg.id ? .green : .secondary)
                                            }
                                            .buttonStyle(.plain)
                                            .accessibilityLabel("Copy message")

                                            if msg.id == engine.messages.last?.id && !engine.isGenerating {
                                                Button {
                                                    voice.stopSpeaking()
                                                    engine.regenerateLastMessage(voice: voice)
                                                } label: {
                                                    Image(systemName: "arrow.clockwise")
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                }
                                                .buttonStyle(.plain)
                                                .accessibilityLabel("Regenerate reply")
                                            }

                                            Button {
                                                if voice.isSpeaking {
                                                    voice.stopSpeaking()
                                                } else {
                                                    voice.speakFullMessage(msg.content)
                                                }
                                            } label: {
                                                Image(systemName: voice.isSpeaking ? "stop.circle" : "speaker.wave.2")
                                                    .font(.caption)
                                            }
                                            .buttonStyle(.plain)
                                            .foregroundStyle(.secondary)
                                        }
                                    }

                                    if let att = msg.attachmentTitle, !att.isEmpty {
                                        Label(att, systemImage: "doc.text.fill")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.blue.opacity(0.15))
                                            .foregroundStyle(.blue)
                                            .clipShape(Capsule())
                                    }

                                    if let img = msg.image {
                                        Image(uiImage: img)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(maxHeight: 200)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }

                                    if !msg.thinking.isEmpty {
                                        DisclosureGroup("Thinking (\(msg.thinking.count) chars)") {
                                            Text(msg.thinking)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                    }

                                    if !msg.toolRecords.isEmpty {
                                        ForEach(msg.toolRecords) { rec in
                                            DisclosureGroup {
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Text("Args: \(rec.argumentsSummary)")
                                                        .font(.system(.caption2, design: .monospaced))
                                                        .foregroundStyle(.secondary)
                                                    Text(rec.output)
                                                        .font(.system(.caption2, design: .monospaced))
                                                        .foregroundStyle(rec.isError ? .red : .primary)
                                                        .textSelection(.enabled)
                                                        .frame(maxWidth: .infinity, alignment: .leading)
                                                }
                                                .padding(.top, 2)
                                            } label: {
                                                Label(
                                                    String(format: "%@ (%.0f ms)", rec.name, rec.durationMs),
                                                    systemImage: rec.isError ? "exclamationmark.triangle" : "wrench.and.screwdriver"
                                                )
                                                .font(.caption.bold())
                                                .foregroundStyle(rec.isError ? .red : .orange)
                                            }
                                            .padding(6)
                                            .background(Color.orange.opacity(0.08))
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                        }
                                    }

                                    if msg.content.isEmpty && engine.isGenerating {
                                        Text("...")
                                            .foregroundStyle(.secondary)
                                    } else if msg.role == "assistant" {
                                        MarkdownMessageView(text: stripIncompleteToolCall(msg.content))
                                    } else {
                                        Text(msg.content)
                                            .textSelection(.enabled)
                                    }

                                    if !msg.statsLine.isEmpty {
                                        Text(msg.statsLine)
                                            .font(.system(.caption2, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }

                                    if msg.role == "assistant" && msg.hitMaxOutput && msg.id == engine.messages.last?.id && !engine.isGenerating {
                                        Button {
                                            engine.continueLastMessage(voice: voice)
                                        } label: {
                                            Label("Continue Writing", systemImage: "arrow.right.circle.fill")
                                                .font(.caption.bold())
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)
                                        .padding(.top, 2)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.secondary.opacity(0.1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .id(msg.id)
                            }
                            Color.clear
                                .frame(height: 1)
                                .id("chat-bottom")
                        }
                        .padding()
                        .frame(maxWidth: isDualPane ? 860 : .infinity, minHeight: 200, alignment: .topLeading)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            isDraftFocused = false
                            dismissKeyboard()
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onScrollPhaseChange { _, newPhase in
                        isUserScrolling = (newPhase == .interacting || newPhase == .decelerating)
                    }
                    .onScrollGeometryChange(for: ChatScrollMetrics.self) { geo in
                        let distance = max(0, geo.contentSize.height - geo.visibleRect.maxY)
                        return ChatScrollMetrics(
                            contentHeight: geo.contentSize.height.rounded(),
                            visibleHeight: geo.visibleRect.height.rounded(),
                            distanceFromBottom: distance.rounded()
                        )
                    } action: { oldValue, newValue in
                        if isUserScrolling {
                            if newValue.distanceFromBottom > 32 {
                                isPinnedToBottom = false
                            } else if newValue.distanceFromBottom <= 24 {
                                isPinnedToBottom = true
                            }
                            return
                        }
                        if isPinnedToBottom && (newValue.contentHeight > oldValue.contentHeight || newValue.visibleHeight < oldValue.visibleHeight) {
                            proxy.scrollTo("chat-bottom", anchor: .bottom)
                        }
                    }
                    .onChange(of: engine.messages.count) { _, _ in
                        isPinnedToBottom = true
                        proxy.scrollTo("chat-bottom", anchor: .bottom)
                    }
                    .onChange(of: streamingScrollKey) { _, _ in
                        if isPinnedToBottom && !isUserScrolling {
                            proxy.scrollTo("chat-bottom", anchor: .bottom)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if !isPinnedToBottom && !engine.messages.isEmpty {
                            Button {
                                isPinnedToBottom = true
                                withAnimation(.easeOut(duration: 0.2)) {
                                    proxy.scrollTo("chat-bottom", anchor: .bottom)
                                }
                            } label: {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.title2)
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .blue)
                                    .shadow(radius: 3)
                            }
                            .padding(.trailing, 14)
                            .padding(.bottom, 10)
                            .accessibilityLabel("Scroll to bottom")
                        }
                    }
                }

                if engine.displayMetrics.hasHorizontalFold && !isDraftFocused {
                    HStack(spacing: 6) {
                        Capsule()
                            .fill(Color.secondary.opacity(0.35))
                            .frame(width: 44, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: max(18, engine.displayMetrics.divisionRect.height))
                    .background(Color.secondary.opacity(0.06))
                }

                if !engine.statusBanner.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.75)
                        Text(engine.statusBanner).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                if let err = engine.lastError ?? voice.voiceError {
                    Text(err).font(.caption).foregroundStyle(.red).padding(.horizontal)
                }

                if let preview = engine.composerImage {
                    HStack(spacing: 8) {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Text("Photo (\(Int(preview.size.width))x\(Int(preview.size.height)))")
                                    .font(.caption.bold())
                                if !engine.modelHasVision {
                                    Text("No vision shard")
                                        .font(.caption2)
                                        .foregroundStyle(.red)
                                }
                            }
                            HStack(spacing: 4) {
                                ForEach([UInt32(64), 128, 192, 256], id: \.self) { tok in
                                    Button("\(tok)t") {
                                        engine.visionMaxTokens = tok
                                    }
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(engine.visionMaxTokens == tok ? Color.blue : Color.secondary.opacity(0.2))
                                    .foregroundStyle(engine.visionMaxTokens == tok ? Color.white : Color.primary)
                                    .clipShape(Capsule())
                                }
                                Button("OCR") {
                                    Task {
                                        let ocr = await ImageRgbConverter.recognizeText(in: preview)
                                        await MainActor.run {
                                            if ocr.isEmpty {
                                                engine.lastError = "No text detected in photo."
                                            } else {
                                                let prefix = engine.composerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : "\(engine.composerDraft)\n\n"
                                                engine.composerDraft = "\(prefix)[OCR text from photo]:\n\(ocr)"
                                            }
                                        }
                                    }
                                }
                                .font(.caption2.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.2))
                                .foregroundStyle(.orange)
                                .clipShape(Capsule())
                            }
                        }
                        Spacer()
                        Button {
                            engine.composerImage = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial)
                }

                if let doc = engine.composerDocument {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text.fill")
                            .font(.title3)
                            .foregroundStyle(.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(doc.filename)
                                .font(.caption.bold())
                                .lineLimit(1)
                            let pagesPart = doc.pageCount.map { "\($0)p, " } ?? ""
                            let truncPart = doc.wasTruncated ? " (trimmed)" : ""
                            Text("\(pagesPart)~\(doc.estimatedTokens) tok\(truncPart)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            engine.composerDocument = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial)
                }

                composerBar
            }
            .navigationTitle(engine.loadedModelName == nil ? "TensorFold Chat" : "Qwen4-35B")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: isDualPane) { _, wide in
                if wide {
                    showChatHistory = false
                }
            }
            .toolbar {
                if !isDualPane {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            showChatHistory = true
                        } label: {
                            Image(systemName: "line.3.horizontal")
                        }
                        .disabled(engine.isGenerating)
                        .accessibilityLabel("Chat History")
                    }
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        isDraftFocused = false
                        dismissKeyboard()
                    } label: {
                        Label("Hide Keyboard", systemImage: "keyboard.chevron.compact.down")
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if isDraftFocused {
                        Button {
                            isDraftFocused = false
                            dismissKeyboard()
                        } label: {
                            Image(systemName: "keyboard.chevron.compact.down")
                        }
                        .accessibilityLabel("Hide Keyboard")
                    }

                    Button {
                        voice.stopSpeaking()
                        engine.startNewChat(saveCurrent: true)
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .disabled(engine.isGenerating || engine.messages.isEmpty)
                    .accessibilityLabel("New Chat")

                    Menu {
                        Picker("Max Output Tokens", selection: $engine.maxNewTokens) {
                            Text("512 tokens").tag(UInt32(512))
                            Text("1,024 tokens").tag(UInt32(1024))
                            Text("2,048 tokens").tag(UInt32(2048))
                            Text("4,096 tokens").tag(UInt32(4096))
                            Text("8,192 tokens").tag(UInt32(8192))
                            Text("16,384 tokens").tag(UInt32(16384))
                        }
                        Divider()
                        Toggle("Thinking Mode", isOn: $engine.enableThinking)
                        Toggle("On-Device Tools", isOn: $engine.toolsEnabled)
                        Toggle("Auto-Compact at 85%", isOn: $engine.autoCompactEnabled)
                        Divider()
                        Button {
                            engine.compactHistoryNow()
                        } label: {
                            Label("Compact History Now", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .disabled(engine.isGenerating || engine.loadedModelName == nil || engine.messages.count < 2)

                        if !engine.messages.isEmpty {
                            ShareLink(item: engine.currentThreadMarkdown()) {
                                Label("Export Chat as Markdown", systemImage: "square.and.arrow.up")
                            }
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Generation Settings")

                    Button {
                        if voice.isSpeaking {
                            voice.stopSpeaking()
                        } else {
                            voice.autoSpeakEnabled.toggle()
                        }
                    } label: {
                        Image(systemName: voice.isSpeaking ? "speaker.wave.3.fill" : (voice.autoSpeakEnabled ? "speaker.wave.2.fill" : "speaker.slash"))
                            .foregroundStyle(voice.autoSpeakEnabled || voice.isSpeaking ? .blue : .secondary)
                    }
                    .accessibilityLabel("Toggle Voice Output")
                }
            }
            .sheet(isPresented: $showChatHistory) {
                ChatHistorySheet(isPresented: $showChatHistory)
                    .environmentObject(engine)
                    .environmentObject(voice)
            }
            .fileImporter(
                isPresented: $showDocumentPicker,
                allowedContentTypes: [.pdf, .plainText, .utf8PlainText, .sourceCode, .json, .commaSeparatedText],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    Task {
                        let extracted = await Task.detached(priority: .userInitiated) {
                            DocumentExtractor.extract(from: url)
                        }.value
                        await MainActor.run {
                            if let doc = extracted {
                                engine.composerDocument = doc
                            } else {
                                engine.lastError = "Could not extract text from \(url.lastPathComponent)."
                            }
                        }
                    }
                case .failure(let err):
                    engine.lastError = "File pick failed: \(err.localizedDescription)"
                }
            }
            .fullScreenCover(isPresented: $showCamera, onDismiss: {
                if engine.composerImage == nil {
                    engine.resumeExpertCacheAfterUI()
                }
            }) {
                CameraPicker { img in
                    engine.logBreadcrumb("camera_captured \(Int(img.size.width))x\(Int(img.size.height))")
                    engine.composerImage = img
                }
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
            .onChange(of: showPhotoPicker) { _, presented in
                if !presented && selectedPhotoItem == nil && engine.composerImage == nil {
                    engine.resumeExpertCacheAfterUI()
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem = newItem else { return }
                Task {
                    let downsampled: UIImage? = await Task.detached(priority: .userInitiated) {
                        if let file = try? await newItem.loadTransferable(type: TransferableImageFile.self) {
                            defer { try? FileManager.default.removeItem(at: file.url) }
                            if let img = ImageRgbConverter.downsample(url: file.url, maxSide: 640) {
                                return img
                            }
                        }
                        guard let data = try? await newItem.loadTransferable(type: Data.self) else { return nil }
                        return ImageRgbConverter.downsample(data: data, maxSide: 640)
                    }.value
                    await MainActor.run {
                        if let img = downsampled {
                            engine.logBreadcrumb("photo_picked \(Int(img.size.width))x\(Int(img.size.height))")
                            engine.composerImage = img
                        } else {
                            engine.lastError = "Could not load selected photo."
                            engine.resumeExpertCacheAfterUI()
                        }
                        selectedPhotoItem = nil
                    }
                }
            }
        }
    }

    private var canSendCurrentDraft: Bool {
        engine.loadedModelName != nil && !engine.isGenerating &&
            (!engine.composerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || engine.composerImage != nil || engine.composerDocument != nil)
    }

    private var composerBar: some View {
        HStack(spacing: 8) {
            Menu {
                Button {
                    Task {
                        await engine.suspendExpertCacheForUI()
                        showCamera = true
                    }
                } label: {
                    Label("Take Photo", systemImage: "camera")
                }
                Button {
                    Task {
                        await engine.suspendExpertCacheForUI()
                        showPhotoPicker = true
                    }
                } label: {
                    Label("Choose Photo", systemImage: "photo.on.rectangle")
                }
                Divider()
                Button {
                    showDocumentPicker = true
                } label: {
                    Label("Attach PDF / Text File", systemImage: "doc.badge.plus")
                }
            } label: {
                Image(systemName: (engine.composerImage != nil || engine.composerDocument != nil) ? "paperclip.circle.fill" : "plus.circle")
                    .font(.title3)
                    .foregroundStyle(.blue)
            }
            .disabled(engine.loadedModelName == nil || engine.isGenerating)

            Button {
                voice.toggleListening(
                    onTranscript: { partial in
                        engine.composerDraft = partial
                    },
                    onFinal: { finalText in
                        engine.composerDraft = finalText
                        if voice.autoSendAfterDictation && engine.loadedModelName != nil && !engine.isGenerating {
                            sendCurrentDraft()
                        }
                    }
                )
            } label: {
                Image(systemName: voice.isListening ? "mic.circle.fill" : "mic")
                    .font(.title3)
                    .foregroundStyle(voice.isListening ? Color.red : Color.blue)
            }
            .disabled(engine.isGenerating)

            Toggle("Think", isOn: $engine.enableThinking)
                .toggleStyle(.button)
                .font(.caption2)

            TextField(
                voice.isListening ? "Listening..." : (engine.loadedModelName == nil ? "Load model first..." : "Ask Qwen4..."),
                text: $engine.composerDraft,
                axis: .vertical
            )
            .focused($isDraftFocused)
            .textFieldStyle(.roundedBorder)
            .lineLimit(1...4)
            .submitLabel(.send)
            .onSubmit {
                if canSendCurrentDraft { sendCurrentDraft() }
            }
            .onKeyPress(keys: [.return]) { press in
                if press.modifiers.contains(.shift) {
                    allowNextNewline = true
                    return .ignored
                }
                if canSendCurrentDraft {
                    sendCurrentDraft()
                }
                return .handled
            }
            .onChange(of: engine.composerDraft) { oldValue, newValue in
                if allowNextNewline {
                    allowNextNewline = false
                    return
                }
                // On-screen iOS/iPadOS keyboards insert "\n" with axis: .vertical; treat a single Return press as Send (keep multi-line pastes).
                if newValue.count == oldValue.count + 1, newValue.hasSuffix("\n") {
                    engine.composerDraft = String(newValue.dropLast())
                    if canSendCurrentDraft {
                        sendCurrentDraft()
                    }
                }
            }

            if engine.isGenerating {
                Button {
                    engine.cancelGeneration()
                    voice.stopSpeaking()
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.red)
                }
            } else {
                Button {
                    sendCurrentDraft()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .disabled(!canSendCurrentDraft)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func stripIncompleteToolCall(_ raw: String) -> String {
        var s = ToolRuntime.parseToolCalls(from: raw).cleanedText
        if let start = s.range(of: "<tool_call>") {
            s = String(s[..<start.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }

    private func sendCurrentDraft() {
        isDraftFocused = false
        dismissKeyboard()
        if voice.isListening {
            voice.stopListening(triggerFinal: false)
        }
        isPinnedToBottom = true
        let prompt = engine.composerDraft
        let img = engine.composerImage
        let doc = engine.composerDocument
        engine.composerDraft = ""
        engine.composerImage = nil
        engine.composerDocument = nil
        engine.sendPrompt(prompt, image: img, document: doc, voice: voice)
    }
}

struct ChatHistorySheet: View {
    @EnvironmentObject var engine: EngineManager
    @EnvironmentObject var voice: VoiceManager
    @Binding var isPresented: Bool
    @State private var searchText = ""

    private var filteredThreads: [ChatThread] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return engine.threads }
        return engine.threads.filter { thread in
            if thread.title.lowercased().contains(q) { return true }
            return thread.messages.contains { $0.content.lowercased().contains(q) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if filteredThreads.isEmpty {
                    Text(searchText.isEmpty ? "No saved chats yet. Start a conversation and it saves automatically." : "No matching chats.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filteredThreads) { thread in
                        Button {
                            voice.stopSpeaking()
                            engine.selectThread(thread)
                            isPresented = false
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(thread.title)
                                            .font(.subheadline.bold())
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        if thread.id == engine.activeThreadId {
                                            Text("Active")
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Color.blue.opacity(0.15))
                                                .foregroundStyle(.blue)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    HStack(spacing: 6) {
                                        Text("\(thread.messages.count) msgs")
                                        Text(thread.updatedAt, style: .relative)
                                        if !thread.compactedSummary.isEmpty {
                                            Text("Compacted")
                                                .foregroundStyle(.purple)
                                        }
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                engine.deleteThread(thread)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search chats")
            .navigationTitle("Chats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { isPresented = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        voice.stopSpeaking()
                        engine.startNewChat(saveCurrent: true)
                        isPresented = false
                    } label: {
                        Label("New Chat", systemImage: "square.and.pencil")
                    }
                }
            }
        }
    }
}
