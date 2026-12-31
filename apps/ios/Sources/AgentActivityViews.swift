import PDFKit
import SwiftUI
import UIKit
import WebKit

// MARK: - Animated Aether Orbit Logo (App Icon inside a rotating Matrix orbital ring)

struct AetherOrbitLogoView: View {
    var size: CGFloat = 64
    var isActive: Bool = true

    var body: some View {
        let matrixGreen = Color(red: 0.14, green: 0.90, blue: 0.45)
        let mintGlow = Color(red: 0.68, green: 1.0, blue: 0.80)
        let ringStroke = max(1.3, size * 0.036)
        let innerSize = size * 0.74

        TimelineView(.animation(minimumInterval: isActive ? (1.0 / 30.0) : 1.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let angle = isActive ? (t * 68.0).truncatingRemainder(dividingBy: 360.0) : 0.0
            let counterAngle = isActive ? (-t * 42.0).truncatingRemainder(dividingBy: 360.0) : 0.0
            let rad = angle * Double.pi / 180.0
            let orbitRadius = size * 0.49
            let dotSize = max(3.2, size * 0.085)

            ZStack {
                // Soft emerald ambient halo
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [matrixGreen.opacity(0.32), Color.clear],
                            center: .center,
                            startRadius: innerSize * 0.25,
                            endRadius: size * 0.64
                        )
                    )
                    .frame(width: size * 1.24, height: size * 1.24)

                // Outer faint dashed counter-rotating tech ring (shown on medium/large sizes)
                if size >= 28 {
                    Circle()
                        .stroke(
                            matrixGreen.opacity(0.24),
                            style: StrokeStyle(lineWidth: max(0.8, ringStroke * 0.55), dash: [3, 4])
                        )
                        .frame(width: size * 1.04, height: size * 1.04)
                        .rotationEffect(.degrees(counterAngle))
                }

                // Main rotating luminous emerald orbital ring
                Circle()
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                Color.clear,
                                matrixGreen.opacity(0.18),
                                matrixGreen.opacity(0.85),
                                mintGlow,
                                Color.clear
                            ]),
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: ringStroke, lineCap: .round)
                    )
                    .frame(width: size * 0.98, height: size * 0.98)
                    .rotationEffect(.degrees(angle))

                // Orbiting glowing satellite dot
                if size >= 22 && isActive {
                    Circle()
                        .fill(mintGlow)
                        .frame(width: dotSize, height: dotSize)
                        .shadow(color: matrixGreen, radius: 4)
                        .offset(
                            x: CGFloat(cos(rad)) * orbitRadius,
                            y: CGFloat(sin(rad)) * orbitRadius
                        )
                }

                // Center circular Aether app icon
                Image("AetherLogo")
                    .resizable()
                    .scaledToFill()
                    .frame(width: innerSize, height: innerSize)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(matrixGreen.opacity(0.38), lineWidth: max(0.8, size * 0.018))
                    )
            }
            .frame(width: size, height: size)
        }
    }
}

// MARK: - 2-Level Collapsible Antigravity-Style Thinking & Steps Accordion

struct AgentActivityAccordionView: View {
    let reasoning: String?
    let toolCalls: [AgentToolRecord]
    let isStreaming: Bool
    let statusPhaseText: String
    let onApproveTool: () -> Void
    let onApproveToolTurbo: () -> Void
    let onDenyTool: () -> Void

    @State private var isGroupExpanded = false
    @State private var expandedThinking = false
    @State private var expandedToolIds: Set<String> = []

    private var cleanReasoning: String {
        (reasoning ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasPendingApproval: Bool {
        toolCalls.contains(where: { $0.status == .pendingApproval })
    }

    private var isRunningTool: Bool {
        toolCalls.contains(where: { $0.status == .running })
    }

    private var effectiveGroupExpanded: Bool {
        isGroupExpanded || hasPendingApproval
    }

    private var headerTitle: String {
        if hasPendingApproval {
            return "Требуется разрешение на действие"
        }
        if isStreaming || isRunningTool {
            if !statusPhaseText.isEmpty {
                return statusPhaseText
            }
            if let running = toolCalls.last(where: { $0.status == .running }) {
                return "Выполняю: \(running.summary)…"
            }
            return "Думаю…"
        }
        if !toolCalls.isEmpty {
            let names = Array(NSOrderedSet(array: toolCalls.map(\.summary))).compactMap { $0 as? String }
            let preview = names.prefix(2).joined(separator: ", ") + (names.count > 2 ? "…" : "")
            return "Шаги (\(toolCalls.count)) · \(preview)"
        }
        return "Размышления (\(cleanReasoning.count) симв.)"
    }

    var body: some View {
        let matrixGreen = Color(red: 0.14, green: 0.88, blue: 0.44)
        let accentBorder = hasPendingApproval
            ? Color.orange.opacity(0.60)
            : ((isStreaming || isRunningTool) ? matrixGreen.opacity(0.42) : matrixGreen.opacity(0.18))

        VStack(alignment: .leading, spacing: 0) {
            // Level 1: Compact summary header (tap to reveal step list)
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isGroupExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    if isStreaming || isRunningTool {
                        AetherOrbitLogoView(size: 18, isActive: true)
                    } else if hasPendingApproval {
                        Image(systemName: "exclamationmark.shield.fill")
                            .font(.system(size: 13))
                            .foregroundColor(.orange)
                    } else {
                        Image(systemName: toolCalls.contains(where: { $0.status == .failed }) ? "exclamationmark.circle" : "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundColor(toolCalls.contains(where: { $0.status == .failed }) ? .orange : matrixGreen)
                    }

                    Text(headerTitle)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.88))
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Image(systemName: effectiveGroupExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(red: 0.48, green: 0.60, blue: 0.52))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Level 2: Compact expandable step rows (Thinking + each tool call)
            if effectiveGroupExpanded {
                Divider().background(matrixGreen.opacity(0.15))

                VStack(alignment: .leading, spacing: 4) {
                    if !cleanReasoning.isEmpty {
                        thinkingSubRow
                    }

                    ForEach(toolCalls) { rec in
                        toolSubRow(rec)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
            }
        }
        .background(Color(red: 0.045, green: 0.065, blue: 0.050))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(accentBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    @ViewBuilder
    private var thinkingSubRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    expandedThinking.toggle()
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "brain")
                        .font(.system(size: 11))
                        .foregroundColor(Color(red: 0.48, green: 0.88, blue: 0.62))
                        .frame(width: 16)
                    Text("Размышления (\(cleanReasoning.count) симв.)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.84))
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: expandedThinking ? "chevron.up" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.035))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expandedThinking {
                Text(cleanReasoning)
                    .font(.caption)
                    .foregroundColor(Color(red: 0.62, green: 0.72, blue: 0.65))
                    .textSelection(.enabled)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.42))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    @ViewBuilder
    private func toolSubRow(_ rec: AgentToolRecord) -> some View {
        let isOpen = expandedToolIds.contains(rec.id) || rec.status == .pendingApproval
        let badgeColor: Color = {
            switch rec.status {
            case .pendingApproval: return .orange
            case .running: return Color(red: 0.14, green: 0.88, blue: 0.44)
            case .completed: return Color(red: 0.14, green: 0.88, blue: 0.44)
            case .denied: return .secondary
            case .failed: return .red
            }
        }()

        let badgeLabel: String = {
            switch rec.status {
            case .pendingApproval: return "Ждёт"
            case .running: return "…"
            case .completed:
                if let ms = rec.durationMs { return "✓ \(ms) мс" }
                return "✓"
            case .denied: return "Отмена"
            case .failed: return "✗ err"
            }
        }()

        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    if expandedToolIds.contains(rec.id) {
                        expandedToolIds.remove(rec.id)
                    } else {
                        expandedToolIds.insert(rec.id)
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: toolIcon(rec.toolName))
                        .font(.system(size: 11))
                        .foregroundColor(badgeColor)
                        .frame(width: 16)

                    Text(rec.summary)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.90))
                        .lineLimit(1)

                    if !rec.commandOrCode.isEmpty {
                        Text(rec.commandOrCode.replacingOccurrences(of: "\n", with: " "))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if rec.status == .running {
                        ProgressView().scaleEffect(0.55)
                    } else {
                        Text(badgeLabel)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(badgeColor)
                    }

                    Image(systemName: isOpen ? "chevron.up" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.035))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Level 3: Full details card when user taps a specific step
            if isOpen {
                AgentToolCardView(
                    record: rec,
                    onApprove: onApproveTool,
                    onApproveTurbo: onApproveToolTurbo,
                    onDeny: onDenyTool
                )
            }
        }
    }

    private func toolIcon(_ name: String) -> String {
        switch name {
        case "run_python": return "chevron.left.forwardslash.chevron.right"
        case "plot_chart": return "chart.xyaxis.line"
        case "calc": return "function"
        case "get_time": return "clock"
        case "web_search": return "globe"
        case "fetch_url", "http_request": return "network"
        case "create_pdf": return "doc.richtext"
        case "create_file": return "doc.badge.plus"
        case "render_artifact": return "sparkles.rectangle.stack"
        case "generate_image": return "photo.badge.plus"
        case "get_weather": return "cloud.sun"
        case "convert_currency": return "dollarsign.circle"
        case "youtube_transcript": return "play.rectangle"
        case "generate_qr": return "qrcode"
        case "ocr_image": return "text.viewfinder"
        case "schedule_notification": return "bell.badge"
        case "run_shortcut": return "bolt.square"
        case "clipboard_read", "clipboard_write": return "doc.on.clipboard"
        case "save_memory": return "brain"
        case "open_url": return "arrow.up.forward.app"
        case "ssh_list_dir": return "folder"
        case "ssh_grep": return "magnifyingglass"
        default: return "terminal.fill"
        }
    }
}

// MARK: - Generated File / PDF Card with Preview & Native iOS Share Sheet

struct AgentGeneratedFileCardView: View {
    let file: AgentGeneratedFile
    @State private var showPreview = false
    @State private var showShare = false

    private var isPDF: Bool {
        file.mimeType.lowercased().contains("pdf") || file.fileName.lowercased().hasSuffix(".pdf")
    }

    var body: some View {
        let matrixGreen = Color(red: 0.14, green: 0.88, blue: 0.44)
        HStack(spacing: 11) {
            Image(systemName: isPDF ? "doc.richtext.fill" : "doc.text.fill")
                .font(.system(size: 20))
                .foregroundColor(isPDF ? Color(red: 0.96, green: 0.42, blue: 0.42) : matrixGreen)
                .frame(width: 38, height: 38)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(file.fileName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("\(isPDF ? "PDF документ" : file.mimeType) · \(file.formattedSize)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            Spacer(minLength: 4)

            Button {
                showPreview = true
            } label: {
                Text("Открыть")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(matrixGreen)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                showShare = true
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(11)
        .background(Color(red: 0.05, green: 0.075, blue: 0.055))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(matrixGreen.opacity(0.32), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .sheet(isPresented: $showPreview) {
            AgentFilePreviewSheet(file: file)
        }
        .sheet(isPresented: $showShare) {
            ActivityShareSheet(items: [file.fileURL])
        }
    }
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct PDFKitRepresentedView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> PDFView {
        let pv = PDFView()
        pv.autoScales = true
        pv.backgroundColor = .systemBackground
        pv.document = PDFDocument(url: url)
        return pv
    }
    func updateUIView(_ uiView: PDFView, context: Context) {}
}

private struct AgentFilePreviewSheet: View {
    let file: AgentGeneratedFile
    @Environment(\.dismiss) private var dismiss
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            Group {
                if file.fileName.lowercased().hasSuffix(".pdf") {
                    PDFKitRepresentedView(url: file.fileURL)
                } else if file.fileName.lowercased().hasSuffix(".html") || file.fileName.lowercased().hasSuffix(".htm"),
                          let html = try? String(contentsOf: file.fileURL, encoding: .utf8) {
                    ArtifactWebView(html: html)
                } else {
                    ScrollView {
                        Text((try? String(contentsOf: file.fileURL, encoding: .utf8)) ?? "Файл недоступен для текстового просмотра — нажмите «Поделиться».")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.white)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .background(Color.black)
                }
            }
            .navigationTitle(file.fileName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        showShare = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                ActivityShareSheet(items: [file.fileURL])
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Interactive HTML/JS Artifact Card & Fullscreen Runner

struct AgentHTMLArtifactCardView: View {
    let artifact: AgentHTMLArtifact
    @State private var showRunner = false

    var body: some View {
        let matrixGreen = Color(red: 0.14, green: 0.88, blue: 0.44)
        HStack(spacing: 11) {
            Image(systemName: "sparkles.rectangle.stack.fill")
                .font(.system(size: 19))
                .foregroundColor(matrixGreen)
                .frame(width: 38, height: 38)
                .background(matrixGreen.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(artifact.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("Интерактивное приложение · HTML/JS")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Spacer(minLength: 6)

            Button {
                showRunner = true
            } label: {
                Label("Запустить", systemImage: "play.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(matrixGreen)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(11)
        .background(Color(red: 0.05, green: 0.075, blue: 0.055))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(matrixGreen.opacity(0.36), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .fullScreenCover(isPresented: $showRunner) {
            NavigationStack {
                ArtifactWebView(html: artifact.html)
                    .ignoresSafeArea(edges: .bottom)
                    .navigationTitle(artifact.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Закрыть") { showRunner = false }
                                .fontWeight(.semibold)
                        }
                    }
            }
            .preferredColorScheme(.dark)
        }
    }
}

private struct ArtifactWebView: UIViewRepresentable {
    let html: String
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.isOpaque = false
        wv.backgroundColor = .black
        wv.loadHTMLString(html, baseURL: nil)
        return wv
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
