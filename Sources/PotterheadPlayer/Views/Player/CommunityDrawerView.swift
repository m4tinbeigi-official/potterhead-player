import PotterheadCore
import SwiftUI

struct CommunityDrawerView: View {
    let episodeId: String
    let engine: PlayerEngine
    let env: AppEnvironment
    let onClose: () -> Void

    @State private var comments: [CommentItem] = []
    @State private var sortMode = "newest"
    @State private var isLoading = true
    @State private var commentText = ""
    @State private var pinToCurrentTime = true
    @State private var isSpoiler = false
    @State private var userScore = 0
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var isSubmitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.left.and.text.bubble.right.fill")
                        .foregroundStyle(env.accentColor)
                    Text("دیدگاه‌ها و امتیاز")
                        .font(CinemaTheme.vazir(15, weight: .heavy))
                        .foregroundStyle(CinemaTheme.textPrimary)
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CinemaTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            // 1..10 Rating Picker
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("امتیاز این قسمت:")
                        .font(CinemaTheme.vazir(12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.textSecondary)
                    Spacer()
                    if engine.ratingSummary.count > 0 {
                        Text("★ \(Formatters.formatScore(engine.ratingSummary.average)) (\(PhoneUtils.toPersianDigits("\(engine.ratingSummary.count)")) رای)")
                            .font(CinemaTheme.vazir(12, weight: .bold))
                            .foregroundStyle(env.accentColor)
                            .monospacedDigit()
                    }
                }
                HStack(spacing: 3) {
                    ForEach(1...10, id: \.self) { score in
                        Button {
                            Task { await rate(score) }
                        } label: {
                            Text(PhoneUtils.toPersianDigits("\(score)"))
                                .font(CinemaTheme.vazir(11, weight: .bold))
                                .foregroundStyle(score <= userScore ? CinemaTheme.obsidian : CinemaTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(score <= userScore ? env.accentColor : CinemaTheme.obsidian)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.surface))

            // Composer
            VStack(alignment: .leading, spacing: 8) {
                TextEditor(text: $commentText)
                    .font(CinemaTheme.vazir(12.5))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 68)
                    .background(RoundedRectangle(cornerRadius: 8).fill(CinemaTheme.obsidian))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(CinemaTheme.border, lineWidth: 0.8))

                HStack(spacing: 10) {
                    Toggle("لحظه \(Formatters.formatTime(engine.currentTime))", isOn: $pinToCurrentTime)
                    Toggle("اسپویلر", isOn: $isSpoiler)
                    Spacer()
                    Button("ارسال") {
                        Task { await submitComment() }
                    }
                    .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor))
                    .disabled(isSubmitting || commentText.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
                }
                .font(CinemaTheme.vazir(11))
                .toggleStyle(.checkbox)

                if let msg = statusMessage {
                    Text(msg).font(CinemaTheme.vazir(11)).foregroundStyle(CinemaTheme.statusReady)
                }
                if let err = errorMessage {
                    Text(err).font(CinemaTheme.vazir(11)).foregroundStyle(CinemaTheme.statusError)
                }
            }

            // Sort chips
            HStack(spacing: 6) {
                sortChip("جدیدترین", value: "newest")
                sortChip("محبوب‌ترین", value: "popular")
                sortChip("تایم‌لاین", value: "timestamp")
            }

            // Comments list
            if isLoading {
                Spacer()
                HStack { Spacer(); ProgressView().tint(env.accentColor); Spacer() }
                Spacer()
            } else if comments.isEmpty {
                Spacer()
                Text("هنوز دیدگاهی ثبت نشده است. اولین نفر باشید.")
                    .font(CinemaTheme.vazir(12))
                    .foregroundStyle(CinemaTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(comments) { c in
                            commentRow(c)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 340)
        .background(CinemaTheme.slate.opacity(0.95))
        .overlay(alignment: .leading) {
            Rectangle().fill(CinemaTheme.border.opacity(0.8)).frame(width: 1)
        }
        .task(id: "\(episodeId)-\(sortMode)") {
            await loadComments()
        }
    }

    private func commentRow(_ c: CommentItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(CinemaTheme.houseColor(c.houseKey))
                    .frame(width: 8, height: 8)
                Text(c.displayName)
                    .font(CinemaTheme.vazir(12, weight: .bold))
                    .foregroundStyle(CinemaTheme.textPrimary)
                Spacer()
                if let ts = c.timestampSec {
                    Button {
                        Task { await engine.seek(to: ts) }
                    } label: {
                        Text(Formatters.formatTime(ts))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(env.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(env.accentColor.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }
            }

            if c.isSpoiler == true {
                Text("حاوی اسپویلر")
                    .font(CinemaTheme.vazir(10, weight: .semibold))
                    .foregroundStyle(CinemaTheme.statusWarn)
            }

            Text(c.body)
                .font(CinemaTheme.vazir(12.5))
                .foregroundStyle(CinemaTheme.textPrimary.opacity(0.9))
                .lineSpacing(3)

            HStack(spacing: 14) {
                Button {
                    Task { await like(c) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "heart")
                        Text(PhoneUtils.toPersianDigits("\(c.likesCount)"))
                            .monospacedDigit()
                    }
                    .font(CinemaTheme.vazir(11))
                    .foregroundStyle(CinemaTheme.textSecondary)
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        _ = try? await env.api.reportComment(commentId: c.id)
                        statusMessage = "گزارش دیدگاه ثبت شد."
                    }
                } label: {
                    Text("گزارش")
                        .font(CinemaTheme.vazir(10.5))
                        .foregroundStyle(CinemaTheme.textMuted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.surface))
    }

    private func sortChip(_ title: String, value: String) -> some View {
        let active = sortMode == value
        return Button {
            sortMode = value
        } label: {
            Text(title)
                .font(CinemaTheme.vazir(11, weight: .semibold))
                .foregroundStyle(active ? CinemaTheme.obsidian : CinemaTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(active ? env.accentColor : CinemaTheme.obsidian))
        }
        .buttonStyle(.plain)
    }

    private func loadComments() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let res = try await env.api.fetchComments(episodeId: episodeId, sort: sortMode)
            comments = res.items
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func submitComment() async {
        isSubmitting = true
        errorMessage = nil
        statusMessage = nil
        defer { isSubmitting = false }
        do {
            let res = try await env.api.postComment(
                episodeId: episodeId,
                body: commentText.trimmingCharacters(in: .whitespacesAndNewlines),
                timestampSec: pinToCurrentTime ? engine.currentTime : nil,
                isSpoiler: isSpoiler
            )
            commentText = ""
            statusMessage = res.message ?? "دیدگاه منتشر شد."
            if let created = res.comment, res.status == "approved" {
                comments.insert(created, at: 0)
            }
            await engine.loadTimelineCommentMarkers(episodeId: episodeId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func like(_ c: CommentItem) async {
        if let res = try? await env.api.likeComment(commentId: c.id),
           let idx = comments.firstIndex(where: { $0.id == c.id }) {
            comments[idx].likesCount = res.likesCount
        }
    }

    private func rate(_ score: Int) async {
        userScore = score
        if let res = try? await env.api.submitRating(episodeId: episodeId, score: score, house: env.auth.currentUser?.house) {
            engine.updateRatingSummary(res.ratingSummary)
            statusMessage = "امتیاز شما (\(PhoneUtils.toPersianDigits("\(score)"))) ثبت شد."
        }
    }
}
