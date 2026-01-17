import Foundation

// 1. Start Signaling Server
print("🚀 Starting Signaling Server...")
let server = try WebSocketServer()
server.start()

// 2. Start Bot Client (Headless Peer)
print("🤖 Starting Bot Client...")
let bot = BotClient()

// 3. Input Handling (Non-blocking)
print("commands: 'c' to call, 'q' to quit")
let inputSource = DispatchSource.makeReadSource(
    fileDescriptor: STDIN_FILENO, queue: DispatchQueue.global())
inputSource.setEventHandler {
    let data = FileHandle.standardInput.availableData
    if let str = String(data: data, encoding: .utf8)?.trimmingCharacters(
        in: .whitespacesAndNewlines)
    {
        if str == "c" {
            print("📞 Bot initiating call...")
            DispatchQueue.main.async {
                bot.startCall()
            }
        } else if str == "q" {
            exit(0)
        }
    }
}
inputSource.resume()

// 4. Run Loop
RunLoop.main.run()
