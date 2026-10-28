// MARK: - PlaceholderViews.swift
// 简历 / 岗位 / 我的 —— TalentOS 风格的空状态占位页
import SwiftUI

/// 通用空状态卡片：图标 + 标题 + 描述 + 「开发中」徽标
struct EmptyStateCard: View {
    let icon: String
    let title: String
    let desc: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundStyle(LinearGradient(colors: [.brandBlue, .brandCyan],
                                                startPoint: .top, endPoint: .bottom))
            Text(title)
                .font(.headline)
                .foregroundStyle(.inkBlue)
            Text(desc)
                .font(.subheadline)
                .foregroundStyle(.bodyGray)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            Text("开发中 · 敬请期待")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(.iceBlue, in: Capsule())
                .foregroundStyle(.brandBlue)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .padding(.horizontal, 24)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }
}

// ProfileView 已升格为真页面（App/ProfileView.swift）——登录、账号、我的简历
