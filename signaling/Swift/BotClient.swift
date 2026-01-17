import Foundation
import WebRTC

class BotClient: PartialWebRTCClientDelegate, SignalClientDelegate {

    private let signalingClient: SignalingClient
    private let webRTCClient: WebRTCClient
    private var isConnected = false

    init() {
        // 1. WebSocket Connection to Localhost
        let url = URL(string: "ws://localhost:8080")!  // Server connecting to itself via WS
        let webSocket = NativeWebSocket(url: url)

        // 2. Initialize Clients
        self.signalingClient = SignalingClient(webSocket: webSocket)

        // STUN Server
        let iceServers = ["stun:stun.l.google.com:19302"]
        self.webRTCClient = WebRTCClient(iceServers: iceServers)

        // 3. Set Delegates
        self.signalingClient.delegate = self
        self.webRTCClient.delegate = self

        // 4. Connect
        self.signalingClient.connect()
    }

    func startCall() {
        guard isConnected else {
            print("Bot: Not connected to signaling server yet.")
            return
        }
        print("Bot: Creating Offer...")
        self.webRTCClient.offer { [weak self] sdp in
            guard let self = self else { return }
            print("Bot: Offer created, sending to client...")
            self.signalingClient.send(sdp: sdp)
        }
    }

    // MARK: - Signaling Delegate
    func signalClientDidConnect(_ signalClient: SignalingClient) {
        self.isConnected = true
        print("Bot: Connected to Signaling Server!")
    }

    func signalClientDidDisconnect(_ signalClient: SignalingClient) {
        self.isConnected = false
        print("Bot: Disconnected from Signaling Server")
    }

    func signalClient(
        _ signalClient: SignalingClient, didReceiveRemoteSdp sdp: RTCSessionDescription
    ) {
        print("Bot: Received Remote SDP (Type: \(sdp.type.rawValue))")
        self.webRTCClient.set(remoteSdp: sdp) { error in
            if let error = error {
                print("Bot: Failed to set remote SDP: \(error)")
            }
        }
    }

    func signalClient(
        _ signalClient: SignalingClient, didReceiveCandidate candidate: RTCIceCandidate
    ) {
        print("Bot: Received Candidate")
        self.webRTCClient.set(remoteCandidate: candidate) { error in
            if let error = error {
                print("Bot: Failed to set candidate: \(error)")
            }
        }
    }

    // MARK: - WebRTC Delegate
    func webRTCClient(_ client: WebRTCClient, didDiscoverLocalCandidate candidate: RTCIceCandidate)
    {
        print("Bot: Discovered Local Candidate")
        self.signalingClient.send(candidate: candidate)
    }

    func webRTCClient(_ client: WebRTCClient, didChangeConnectionState state: RTCIceConnectionState)
    {
        print("Bot: Connection State Changed: \(state.rawValue)")
        if state == .connected {
            print("Bot: Connection established! Sending welcome message...")
            // Wait slightly for DataChannel to be fully ready
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.0) {
                let message = "안녕하세요 저는 익시오 비서입니다."
                if let data = message.data(using: .utf8) {
                    self.webRTCClient.sendData(data)
                    print("Bot: Welcome message sent.")
                }
            }
        }
    }

    func webRTCClient(_ client: WebRTCClient, didReceiveData data: Data) {
        // No-op for bot
    }
}

// Helper to conform to WebRTCClientDelegate (which has 3 methods)
// We only need to implement them in the class, but since I defined the class as conforming,
// I implemented them directly in the class above.
// Defining a dummy protocol just to suppress any potential "missing method" confusion if interface changes.
protocol PartialWebRTCClientDelegate: WebRTCClientDelegate {}
