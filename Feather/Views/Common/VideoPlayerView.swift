//
//  VideoPlayerView.swift
//  Feather
//
//  Created by AI Assistant on 2025-01-27.
//

import SwiftUI
import AVKit

struct VideoPlayerView: View {
    let fileURL: URL
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var showingShareSheet = false
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                
                if let player = player {
                    VideoPlayer(player: player)
                        .onAppear {
                            player.play()
                        }
                        .onDisappear {
                            player.pause()
                        }
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "video.slash")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                        Text("无法播放视频")
                            .foregroundColor(.gray)
                    }
                }
            }
            .navigationTitle(fileURL.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("分享") {
                        showingShareSheet = true
                    }
                    .foregroundColor(.white)
                }
            }
        }
        .onAppear {
            setupPlayer()
        }
        .sheet(isPresented: $showingShareSheet) {
            ShareSheet(activityItems: [fileURL])
        }
    }
    
    private func setupPlayer() {
        player = AVPlayer(url: fileURL)
    }
}
