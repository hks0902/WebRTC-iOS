//
//  ViewController.swift
//  WebRTC
//
//  Created by Stasel on 20/05/2018.
//  Copyright © 2018 Stasel. All rights reserved.
//

import AVFoundation
import UIKit
import WebRTC

class MainViewController: UIViewController {

    private let signalClient: SignalingClient
    private let webRTCClient: WebRTCClient
    private lazy var videoViewController = VideoViewController(webRTCClient: self.webRTCClient)

    @IBOutlet private weak var speakerButton: UIButton?
    @IBOutlet private weak var signalingStatusLabel: UILabel?
    @IBOutlet private weak var localSdpStatusLabel: UILabel?
    @IBOutlet private weak var localCandidatesLabel: UILabel?
    @IBOutlet private weak var remoteSdpStatusLabel: UILabel?
    @IBOutlet private weak var remoteCandidatesLabel: UILabel?
    @IBOutlet private weak var muteButton: UIButton?
    @IBOutlet private weak var webRTCStatusLabel: UILabel?

    private var signalingConnected: Bool = false {
        didSet {
            DispatchQueue.main.async {
                if self.signalingConnected {
                    self.signalingStatusLabel?.text = "Connected"
                    self.signalingStatusLabel?.textColor = UIColor.green
                } else {
                    self.signalingStatusLabel?.text = "Not connected"
                    self.signalingStatusLabel?.textColor = UIColor.red
                }
            }
        }
    }

    private var hasLocalSdp: Bool = false {
        didSet {
            DispatchQueue.main.async {
                self.localSdpStatusLabel?.text = self.hasLocalSdp ? "✅" : "❌"
            }
        }
    }

    private var localCandidateCount: Int = 0 {
        didSet {
            DispatchQueue.main.async {
                self.localCandidatesLabel?.text = "\(self.localCandidateCount)"
            }
        }
    }

    private var hasRemoteSdp: Bool = false {
        didSet {
            DispatchQueue.main.async {
                self.remoteSdpStatusLabel?.text = self.hasRemoteSdp ? "✅" : "❌"
            }
        }
    }

    private var remoteCandidateCount: Int = 0 {
        didSet {
            DispatchQueue.main.async {
                self.remoteCandidatesLabel?.text = "\(self.remoteCandidateCount)"
            }
        }
    }

    private var speakerOn: Bool = false {
        didSet {
            let title = "Speaker: \(self.speakerOn ? "On" : "Off" )"
            self.speakerButton?.setTitle(title, for: .normal)
        }
    }

    private var mute: Bool = false {
        didSet {
            let title = "Mute: \(self.mute ? "on" : "off")"
            self.muteButton?.setTitle(title, for: .normal)
        }
    }

    init(signalClient: SignalingClient, webRTCClient: WebRTCClient) {
        self.signalClient = signalClient
        self.webRTCClient = webRTCClient
        super.init(nibName: String(describing: MainViewController.self), bundle: Bundle.main)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // self.title = "WebRTC Demo"
        self.signalingConnected = false
        self.hasLocalSdp = false
        self.hasRemoteSdp = false
        self.localCandidateCount = 0
        self.remoteCandidateCount = 0
        self.speakerOn = false
        self.webRTCStatusLabel?.text = "New"

        self.webRTCClient.delegate = self
        self.signalClient.delegate = self
        self.signalClient.connect()
        self.setupDemoUI()
    }

    @IBAction private func offerDidTap(_ sender: UIButton) {
        self.webRTCClient.offer { (sdp) in
            self.hasLocalSdp = true
            self.signalClient.send(sdp: sdp)
        }
    }

    @IBAction private func answerDidTap(_ sender: UIButton) {
        self.webRTCClient.answer { (localSdp) in
            self.hasLocalSdp = true
            self.signalClient.send(sdp: localSdp)
        }
    }

    @IBAction private func speakerDidTap(_ sender: UIButton) {
        if self.speakerOn {
            self.webRTCClient.speakerOff()
        } else {
            self.webRTCClient.speakerOn()
        }
        self.speakerOn = !self.speakerOn
    }

    @IBAction private func videoDidTap(_ sender: UIButton) {
        self.present(videoViewController, animated: true, completion: nil)
    }

    @IBAction private func muteDidTap(_ sender: UIButton) {
        self.mute = !self.mute
        if self.mute {
            self.webRTCClient.muteAudio()
        } else {
            self.webRTCClient.unmuteAudio()
        }
    }

    @IBAction func sendDataDidTap(_ sender: UIButton) {
        let alert = UIAlertController(
            title: "Send a message to the other peer",
            message: "This will be transferred over WebRTC data channel",
            preferredStyle: .alert)
        alert.addTextField { (textField) in
            textField.placeholder = "Message to send"
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        alert.addAction(
            UIAlertAction(
                title: "Send", style: .default,
                handler: { [weak self, unowned alert] _ in
                    guard let dataToSend = alert.textFields?.first?.text?.data(using: .utf8) else {
                        return
                    }
                    self?.webRTCClient.sendData(dataToSend)
                }))
        self.present(alert, animated: true, completion: nil)
    }
    // MARK: - Demo Scenario UI & State

    enum CallState {
        case idle
        case incoming
        case connected
    }

    private var callState: CallState = .idle {
        didSet {
            DispatchQueue.main.async {
                self.updateUI(for: self.callState)
            }
        }
    }

    private var incomingCallView: UIView?
    private var connectedCallView: UIView?
    private var dialerCallView: UIView?  // New Dialer View
    private var messageLabel: UILabel?
    private var timerLabel: UILabel?
    private var callTimer: Timer?
    private var callDuration: Int = 0
    private let synthesizer = AVSpeechSynthesizer()

    private func setupDemoUI() {
        // 1. Dialer View (Idle State)
        let dialerView = UIView(frame: self.view.bounds)
        dialerView.backgroundColor = .white  // Opaque background to hide default UI
        dialerView.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        let keypadStack = UIStackView()
        keypadStack.axis = .vertical
        keypadStack.spacing = 20
        keypadStack.distribution = .fillEqually
        keypadStack.translatesAutoresizingMaskIntoConstraints = false

        let keys = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["*", "0", "#"]]
        for row in keys {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.spacing = 30
            rowStack.distribution = .fillEqually

            for key in row {
                let button = UIButton(type: .system)
                button.setTitle(key, for: .normal)
                button.titleLabel?.font = UIFont.systemFont(ofSize: 30)
                button.setTitleColor(.black, for: .normal)
                button.layer.borderWidth = 1
                button.layer.borderColor = UIColor.lightGray.cgColor
                button.layer.cornerRadius = 35
                rowStack.addArrangedSubview(button)
            }
            keypadStack.addArrangedSubview(rowStack)
        }

        let callButton = UIButton(type: .system)
        if #available(iOS 13.0, *) {
            callButton.setImage(UIImage(systemName: "phone.fill"), for: .normal)
        }
        callButton.setTitle("통화", for: .normal)
        callButton.backgroundColor = .green
        callButton.tintColor = .white
        callButton.layer.cornerRadius = 35
        callButton.translatesAutoresizingMaskIntoConstraints = false

        dialerView.addSubview(keypadStack)
        dialerView.addSubview(callButton)

        NSLayoutConstraint.activate([
            keypadStack.centerXAnchor.constraint(equalTo: dialerView.centerXAnchor),
            keypadStack.centerYAnchor.constraint(equalTo: dialerView.centerYAnchor, constant: -50),
            keypadStack.widthAnchor.constraint(equalToConstant: 280),
            keypadStack.heightAnchor.constraint(equalToConstant: 380),

            callButton.topAnchor.constraint(equalTo: keypadStack.bottomAnchor, constant: 40),
            callButton.centerXAnchor.constraint(equalTo: dialerView.centerXAnchor),
            callButton.widthAnchor.constraint(equalToConstant: 70),
            callButton.heightAnchor.constraint(equalToConstant: 70),
        ])

        self.view.addSubview(dialerView)
        self.dialerCallView = dialerView

        // 2. Incoming Call View
        let incomingView = UIView(frame: self.view.bounds)
        incomingView.backgroundColor = .black
        incomingView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        incomingView.isHidden = true

        let nameLabel = UILabel()
        nameLabel.text = "아이유"
        nameLabel.font = UIFont.systemFont(ofSize: 40, weight: .bold)
        nameLabel.textColor = .white
        nameLabel.textAlignment = .center
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        // Image View (IU)
        let imageView = UIImageView()
        imageView.image = UIImage(named: "iu.jpeg")
        imageView.contentMode = .scaleAspectFill
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.layer.cornerRadius = 100  // Half of 200
        imageView.clipsToBounds = true
        imageView.layer.borderWidth = 2
        imageView.layer.borderColor = UIColor.white.cgColor

        let statusLabel = UILabel()
        statusLabel.text = "익시오 비서"
        statusLabel.textColor = .lightGray
        statusLabel.textAlignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        let acceptButton = UIButton(type: .system)
        acceptButton.setTitle("수락", for: .normal)
        acceptButton.backgroundColor = .green
        acceptButton.setTitleColor(.white, for: .normal)
        acceptButton.layer.cornerRadius = 35
        acceptButton.translatesAutoresizingMaskIntoConstraints = false
        acceptButton.addTarget(self, action: #selector(acceptCall), for: .touchUpInside)

        let declineButton = UIButton(type: .system)
        declineButton.setTitle("거절", for: .normal)
        declineButton.backgroundColor = .red
        declineButton.setTitleColor(.white, for: .normal)
        declineButton.layer.cornerRadius = 35
        declineButton.translatesAutoresizingMaskIntoConstraints = false
        declineButton.addTarget(self, action: #selector(declineCall), for: .touchUpInside)

        incomingView.addSubview(nameLabel)
        incomingView.addSubview(imageView)
        incomingView.addSubview(statusLabel)
        incomingView.addSubview(acceptButton)
        incomingView.addSubview(declineButton)

        NSLayoutConstraint.activate([
            nameLabel.centerXAnchor.constraint(equalTo: incomingView.centerXAnchor),
            nameLabel.topAnchor.constraint(
                equalTo: incomingView.safeAreaLayoutGuide.topAnchor, constant: 60),

            imageView.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 30),
            imageView.centerXAnchor.constraint(equalTo: incomingView.centerXAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 200),
            imageView.heightAnchor.constraint(equalToConstant: 200),

            statusLabel.topAnchor.constraint(equalTo: imageView.bottomAnchor, constant: 20),
            statusLabel.centerXAnchor.constraint(equalTo: incomingView.centerXAnchor),

            acceptButton.bottomAnchor.constraint(
                equalTo: incomingView.safeAreaLayoutGuide.bottomAnchor, constant: -50),
            acceptButton.rightAnchor.constraint(equalTo: incomingView.centerXAnchor, constant: -20),
            acceptButton.widthAnchor.constraint(equalToConstant: 70),
            acceptButton.heightAnchor.constraint(equalToConstant: 70),

            declineButton.bottomAnchor.constraint(
                equalTo: incomingView.safeAreaLayoutGuide.bottomAnchor, constant: -50),
            declineButton.leftAnchor.constraint(equalTo: incomingView.centerXAnchor, constant: 20),
            declineButton.widthAnchor.constraint(equalToConstant: 70),
            declineButton.heightAnchor.constraint(equalToConstant: 70),
        ])

        self.view.addSubview(incomingView)
        self.incomingCallView = incomingView

        // 3. Connected Call View
        let connectedView = UIView(frame: self.view.bounds)
        connectedView.backgroundColor = .black
        connectedView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        connectedView.isHidden = true

        let connectedNameLabel = UILabel()
        connectedNameLabel.text = "아이유"
        connectedNameLabel.font = UIFont.systemFont(ofSize: 30, weight: .bold)
        connectedNameLabel.textColor = .white
        connectedNameLabel.textAlignment = .center
        connectedNameLabel.translatesAutoresizingMaskIntoConstraints = false

        let timerLabel = UILabel()
        timerLabel.text = "00:00"
        timerLabel.textColor = .white
        timerLabel.font = UIFont.systemFont(ofSize: 20)
        timerLabel.textAlignment = .center
        timerLabel.translatesAutoresizingMaskIntoConstraints = false
        self.timerLabel = timerLabel

        let msgLabel = UILabel()
        msgLabel.text = "대화 대기중..."
        msgLabel.textColor = .yellow
        msgLabel.font = UIFont.systemFont(ofSize: 18)
        msgLabel.textAlignment = .center
        msgLabel.numberOfLines = 0
        msgLabel.translatesAutoresizingMaskIntoConstraints = false
        self.messageLabel = msgLabel

        let endButton = UIButton(type: .system)
        endButton.setTitle("종료", for: .normal)
        endButton.backgroundColor = .red
        endButton.setTitleColor(.white, for: .normal)
        endButton.layer.cornerRadius = 35
        endButton.translatesAutoresizingMaskIntoConstraints = false
        endButton.addTarget(self, action: #selector(endCall), for: .touchUpInside)

        connectedView.addSubview(connectedNameLabel)
        connectedView.addSubview(timerLabel)
        connectedView.addSubview(msgLabel)
        connectedView.addSubview(endButton)

        NSLayoutConstraint.activate([
            connectedNameLabel.centerXAnchor.constraint(equalTo: connectedView.centerXAnchor),
            connectedNameLabel.topAnchor.constraint(
                equalTo: connectedView.safeAreaLayoutGuide.topAnchor, constant: 100),

            timerLabel.topAnchor.constraint(equalTo: connectedNameLabel.bottomAnchor, constant: 20),
            timerLabel.centerXAnchor.constraint(equalTo: connectedView.centerXAnchor),

            msgLabel.topAnchor.constraint(equalTo: timerLabel.bottomAnchor, constant: 20),
            msgLabel.leadingAnchor.constraint(equalTo: connectedView.leadingAnchor, constant: 20),
            msgLabel.trailingAnchor.constraint(
                equalTo: connectedView.trailingAnchor, constant: -20),

            endButton.bottomAnchor.constraint(
                equalTo: connectedView.safeAreaLayoutGuide.bottomAnchor, constant: -50),
            endButton.centerXAnchor.constraint(equalTo: connectedView.centerXAnchor),
            endButton.widthAnchor.constraint(equalToConstant: 70),
            endButton.heightAnchor.constraint(equalToConstant: 70),
        ])

        self.view.addSubview(connectedView)
        self.connectedCallView = connectedView
    }

    private func updateUI(for state: CallState) {
        switch state {
        case .idle:
            self.dialerCallView?.isHidden = false
            self.incomingCallView?.isHidden = true
            self.connectedCallView?.isHidden = true
            self.view.bringSubviewToFront(self.dialerCallView!)
            self.stopTimer()
        case .incoming:
            self.incomingCallView?.isHidden = false
            self.connectedCallView?.isHidden = true
            self.view.bringSubviewToFront(self.incomingCallView!)
        case .connected:
            self.incomingCallView?.isHidden = true
            self.connectedCallView?.isHidden = false
            self.view.bringSubviewToFront(self.connectedCallView!)
            self.startTimer()
        }
    }

    @objc private func acceptCall() {
        self.callState = .connected
        // Existing answer logic
        self.webRTCClient.answer { (localSdp) in
            self.hasLocalSdp = true
            self.signalClient.send(sdp: localSdp)
        }
    }

    @objc private func declineCall() {
        self.callState = .idle
        // Logic to disconnect or reject? signalClient doesn't support reject messages yet
        // Just reset state for demo
    }

    @objc private func endCall() {
        self.callState = .idle
        // Disconnect logic if needed
    }

    private func startTimer() {
        self.callDuration = 0
        self.timerLabel?.text = "00:00"
        self.callTimer?.invalidate()
        self.callTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) {
            [weak self] _ in
            guard let self = self else { return }
            self.callDuration += 1
            let min = self.callDuration / 60
            let sec = self.callDuration % 60
            self.timerLabel?.text = String(format: "%02d:%02d", min, sec)
        }
    }

    private func stopTimer() {
        self.callTimer?.invalidate()
        self.callTimer = nil
    }

    private func speak(text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        self.synthesizer.speak(utterance)
    }

    // Update viewDidLoad to setup UI
    /*
    override func viewDidLoad() {
        ... original ...
        self.setupDemoUI()
    }
    */

    // Update webRTCClient(_:didReceiveData:)
    /*
    func webRTCClient(_ client: WebRTCClient, didReceiveData data: Data) {
         DispatchQueue.main.async {
            if let message = String(data: data, encoding: .utf8) {
                // Determine if it's the welcome message
                if self.callState == .connected {
                    self.speak(text: message)
                }
            }
         }
    }
    */

}

extension MainViewController: SignalClientDelegate {
    func signalClientDidConnect(_ signalClient: SignalingClient) {
        self.signalingConnected = true
    }

    func signalClientDidDisconnect(_ signalClient: SignalingClient) {
        self.signalingConnected = false
    }

    func signalClient(
        _ signalClient: SignalingClient, didReceiveRemoteSdp sdp: RTCSessionDescription
    ) {
        print("Received remote sdp")
        self.webRTCClient.set(remoteSdp: sdp) { (error) in
            self.hasRemoteSdp = true
            // Trigger Incoming Call Screen
            self.callState = .incoming
        }
    }

    func signalClient(
        _ signalClient: SignalingClient, didReceiveCandidate candidate: RTCIceCandidate
    ) {
        self.webRTCClient.set(remoteCandidate: candidate) { error in
            print("Received remote candidate")
            self.remoteCandidateCount += 1
        }
    }
}

extension MainViewController: WebRTCClientDelegate {

    func webRTCClient(_ client: WebRTCClient, didDiscoverLocalCandidate candidate: RTCIceCandidate)
    {
        print("discovered local candidate")
        self.localCandidateCount += 1
        self.signalClient.send(candidate: candidate)
    }

    func webRTCClient(_ client: WebRTCClient, didChangeConnectionState state: RTCIceConnectionState)
    {
        // ... original ...
        let textColor: UIColor
        switch state {
        case .connected, .completed:
            textColor = .green
        case .disconnected:
            textColor = .orange
        case .failed, .closed:
            textColor = .red
        case .new, .checking, .count:
            textColor = .black
        @unknown default:
            textColor = .black
        }
        DispatchQueue.main.async {
            self.webRTCStatusLabel?.text = state.description.capitalized
            self.webRTCStatusLabel?.textColor = textColor
        }
    }

    func webRTCClient(_ client: WebRTCClient, didReceiveData data: Data) {
        DispatchQueue.main.async {
            if let message = String(data: data, encoding: .utf8) {
                // Update UI for debugging
                self.messageLabel?.text = message

                // Speak message if connected
                print("Received message: \(message)")
                if self.callState == .connected {
                    self.speak(text: message)
                } else {
                    print("Received message in state \(self.callState), forcing speak")
                    self.speak(text: message)
                }
            }
        }
    }
}
