import PotterheadCore
import SwiftUI

struct DownloadsView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var itemToDelete: OfflineMediaItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("دانلودها و آرشیو آفلاین امن")
                            .font(CinemaTheme.vazir(24, weight: .heavy))
                            .foregroundStyle(CinemaTheme.textPrimary)
                        Text("فایل‌ها با رمزگذاری AES-256-GCM و کلید محلی Keychain نگهداری می‌شوند و فقط درون Potterhead Player پخش می‌گردند.")
                            .font(CinemaTheme.vazir(12.5))
                            .foregroundStyle(CinemaTheme.textSecondary)
                    }
                    Spacer()
                    BadgePill(
                        text: "حجم استفاده‌شده: \(Formatters.formatBytes(env.vault.totalBytesUsed))",
                        foreground: env.accentColor,
                        background: CinemaTheme.slate,
                        border: env.accentColor.opacity(0.45)
                    )
                }

                // Active / Paused / Failed Queue
                if !env.downloads.tasks.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("در حال دانلود و صف")
                            .font(CinemaTheme.vazir(17, weight: .bold))
                            .foregroundStyle(env.accentColor)

                        ForEach(env.downloads.tasks) { task in
                            activeTaskRow(task)
                        }
                    }
                }

                // Completed Offline Library
                VStack(alignment: .leading, spacing: 12) {
                    Text("آماده تماشای آفلاین")
                        .font(CinemaTheme.vazir(17, weight: .bold))
                        .foregroundStyle(CinemaTheme.statusReady)

                    if env.vault.items.isEmpty {
                        EmptyStateView(
                            icon: "arrow.down.circle",
                            title: "هنوز ویدیویی دانلود نکرده‌اید",
                            subtitle: "از صفحه هر فیلم یا سریال روی آیکون دانلود بزنید تا برای تماشای آفلاین داخل پلیر ذخیره شود.",
                            accent: env.accentColor
                        )
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(env.vault.items) { item in
                                offlineItemRow(item)
                            }
                        }
                    }
                }
            }
            .padding(36)
        }
        .background(CinemaTheme.obsidian)
        .alert("حذف فایل آفلاین؟", isPresented: Binding(
            get: { itemToDelete != nil },
            set: { if !$0 { itemToDelete = nil } }
        )) {
            Button("انصراف", role: .cancel) { itemToDelete = nil }
            Button("حذف از مک", role: .destructive) {
                if let item = itemToDelete {
                    env.vault.deleteItem(item)
                }
                itemToDelete = nil
            }
        } message: {
            Text("فایل رمزگذاری‌شده «\(itemToDelete?.episodeTitleFa ?? "")» از حافظه امن اپلیکیشن حذف می‌شود.")
        }
    }

    private func activeTaskRow(_ task: DownloadTaskRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(task.titleFa) · \(task.codeLabel)")
                        .font(CinemaTheme.vazir(14, weight: .bold))
                        .foregroundStyle(CinemaTheme.textPrimary)
                    Text("\(task.episodeTitleFa) — \(task.qualityLabelFa)")
                        .font(CinemaTheme.vazir(12))
                        .foregroundStyle(CinemaTheme.textSecondary)
                }
                Spacer()
                HStack(spacing: 8) {
                    if task.state == .downloading || task.state == .queued {
                        Button {
                            env.downloads.pause(taskId: task.id)
                        } label: {
                            Label("توقف", systemImage: "pause.fill")
                        }
                        .buttonStyle(SecondaryGhostButtonStyle())
                    } else {
                        Button {
                            env.downloads.resume(taskId: task.id)
                        } label: {
                            Label("ادامه", systemImage: "play.fill")
                        }
                        .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor))
                    }
                    Button {
                        env.downloads.cancelAndRemove(taskId: task.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(SecondaryGhostButtonStyle(borderColor: CinemaTheme.statusError.opacity(0.6)))
                }
            }

            ProgressView(value: task.progressFraction)
                .tint(task.state == .failed ? CinemaTheme.statusError : env.accentColor)

            HStack {
                Text(stateLabel(task.state))
                    .foregroundStyle(task.state == .failed ? CinemaTheme.statusError : CinemaTheme.textSecondary)
                if let err = task.errorMessage {
                    Text("· \(err)")
                        .foregroundStyle(CinemaTheme.statusError)
                        .lineLimit(1)
                }
                Spacer()
                Text("\(Formatters.formatBytes(task.bytesDownloaded)) از \(Formatters.formatBytes(task.expectedSizeBytes)) (\(PhoneUtils.toPersianDigits("\(Int(task.progressFraction * 100))"))٪)")
                    .foregroundStyle(CinemaTheme.textSecondary)
                    .monospacedDigit()
            }
            .font(CinemaTheme.vazir(11.5))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(CinemaTheme.slate))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(CinemaTheme.border, lineWidth: 0.8))
    }

    private func offlineItemRow(_ item: OfflineMediaItem) -> some View {
        HStack(spacing: 16) {
            OfflineArtworkView(
                data: env.vault.loadArtworkData(item),
                fallbackTitle: item.episodeTitleFa,
                cornerRadius: 9
            )
            .frame(width: 152, height: 86)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(item.codeLabel)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(CinemaTheme.statusReady)
                    Text(item.titleFa)
                        .font(CinemaTheme.vazir(14, weight: .bold))
                        .foregroundStyle(CinemaTheme.textPrimary)
                }
                Text(item.episodeTitleFa)
                    .font(CinemaTheme.vazir(13))
                    .foregroundStyle(CinemaTheme.textSecondary)
                HStack(spacing: 8) {
                    BadgePill(text: item.quality)
                    BadgePill(text: Formatters.formatBytes(item.sizeBytes))
                    BadgePill(text: "رمزگذاری‌شده", foreground: CinemaTheme.statusReady, background: CinemaTheme.statusReady.opacity(0.12), border: CinemaTheme.statusReady.opacity(0.4))
                    if item.lastPositionSec > 5 {
                        BadgePill(text: "ادامه از \(Formatters.formatTimePersian(item.lastPositionSec))")
                    }
                }
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    env.playOffline(item)
                } label: {
                    Label("پخش آفلاین", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor))

                Button {
                    itemToDelete = item
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(CinemaTheme.statusError)
                }
                .buttonStyle(SecondaryGhostButtonStyle(borderColor: CinemaTheme.statusError.opacity(0.45)))
                .help("حذف فایل آفلاین")
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(CinemaTheme.slate))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(CinemaTheme.border.opacity(0.75), lineWidth: 0.8))
    }

    private func stateLabel(_ state: DownloadTaskState) -> String {
        switch state {
        case .queued: return "در صف دانلود"
        case .downloading: return "در حال دانلود و رمزگذاری..."
        case .paused: return "متوقف‌شده"
        case .failed: return "خطا در دانلود"
        case .completed: return "تکمیل‌شده"
        }
    }
}
