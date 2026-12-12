import SwiftUI
import TiaoXiang

// 先在仓库根目录起后端：node examples/node-server.mjs（默认 http://localhost:8787，第一次摆 9 瓶示范）
// 后端不在本机的话，在 Scheme 的环境变量里加 TIAOXIANG_URL=http://你的地址:8787
@main
struct DemoApp: App {
    var body: some Scene { WindowGroup { DemoView() } }
}

struct DemoView: View {
    private var options: TiaoXiang.Options {
        let env = ProcessInfo.processInfo.environment
        let url = env["TIAOXIANG_URL"].flatMap(URL.init(string:)) ?? URL(string: "http://localhost:8787")!
        return TiaoXiang.Options(server: url)
    }
    var body: some View {
        VStack(spacing: 28) {
            Button("香水架") { TiaoXiang.open(.shelf, options: options) }
            Button("制香台") { TiaoXiang.open(.bench, options: options) }
        }
        .font(.title3)
        .tint(.primary)
        .onAppear {
            // 模拟器里带 -open shelf|bench 启动就直接开
            let a = ProcessInfo.processInfo.arguments
            if let i = a.firstIndex(of: "-open"), i + 1 < a.count {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { TiaoXiang.open(a[i + 1] == "bench" ? .bench : .shelf, options: options) }
            }
        }
    }
}
