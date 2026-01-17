package com.example.signaling

import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import dev.onvoid.webrtc.*
import dev.onvoid.webrtc.RTCRtpReceiver
import dev.onvoid.webrtc.RTCRtpTransceiver
import dev.onvoid.webrtc.media.MediaStream
import java.nio.ByteBuffer
import java.nio.charset.StandardCharsets
import java.util.concurrent.Executors
import java.util.logging.Logger
import org.springframework.stereotype.Component
import org.springframework.web.socket.WebSocketSession

@Component
class BotClient {

    private val logger = Logger.getLogger(BotClient::class.java.name)
    private val factory = PeerConnectionFactory()
    private var peerConnection: RTCPeerConnection? = null
    private var activeSession: WebSocketSession? = null
    private val mapper = jacksonObjectMapper()
    private val executor = Executors.newSingleThreadExecutor()
    private var localDataChannel: RTCDataChannel? = null

    // Remove init block if static initialization is not required or done implicitly

    fun startCall(session: WebSocketSession) {
        this.activeSession = session
        logger.info("Bot starting call with session: ${session.id}")

        val config = RTCConfiguration()
        val iceServer = RTCIceServer()
        iceServer.urls.add("stun:stun.l.google.com:19302")
        config.iceServers.add(iceServer)

        peerConnection =
                factory.createPeerConnection(
                        config,
                        object : PeerConnectionObserver { // Changed to PeerConnectionObserver
                            override fun onIceCandidate(candidate: RTCIceCandidate) {
                                // Send candidate to client
                                val payload =
                                        IceCandidatePayload(
                                                candidate.sdp,
                                                candidate.sdpMLineIndex,
                                                candidate.sdpMid
                                        )
                                val msg = mapOf("type" to "IceCandidate", "payload" to payload)
                                sendToClient(msg)
                            }
                            override fun onIceConnectionChange(state: RTCIceConnectionState) {
                                logger.info("ICE Connection State: $state")
                            }
                            // Implement other required methods (noop)
                            override fun onSignalingChange(state: RTCSignalingState?) {}
                            override fun onIceConnectionReceivingChange(receiving: Boolean) {}
                            override fun onIceGatheringChange(state: RTCIceGatheringState?) {}
                            override fun onIceCandidatesRemoved(
                                    candidates: Array<out RTCIceCandidate>?
                            ) {}
                            override fun onAddStream(stream: MediaStream?) {}
                            override fun onRemoveStream(stream: MediaStream?) {}
                            override fun onDataChannel(dataChannel: RTCDataChannel?) {
                                logger.info("Received Data Channel via signaling")
                                dataChannel?.let {
                                    it.registerObserver(
                                            object : RTCDataChannelObserver {
                                                override fun onBufferedAmountChange(amount: Long) {}
                                                override fun onStateChange() {
                                                    logger.info(
                                                            "Remote DataChannel State: ${it.state}"
                                                    )
                                                    if (it.state == RTCDataChannelState.OPEN) {
                                                        sendWelcomeMessage(it)
                                                    }
                                                }
                                                override fun onMessage(
                                                        buffer: RTCDataChannelBuffer?
                                                ) {
                                                    // Handle incoming messages if needed
                                                }
                                            }
                                    )
                                    // Make it accessible for sending if needed
                                }
                            }
                            override fun onTrack(
                                    transceiver: RTCRtpTransceiver?
                            ) {} // Added onTrack override
                            override fun onRenegotiationNeeded() {}
                            override fun onAddTrack(
                                    receiver: RTCRtpReceiver?,
                                    mediaStreams: Array<out MediaStream>?
                            ) {}
                        }
                )

        // Create Data Channel
        val dcInit = RTCDataChannelInit()
        val dc = peerConnection?.createDataChannel("WebRTCData", dcInit)
        this.localDataChannel = dc

        dc?.registerObserver(
                object : RTCDataChannelObserver {
                    override fun onBufferedAmountChange(amount: Long) {}
                    override fun onStateChange() {
                        val state = dc.state
                        logger.info("Local DataChannel State: $state")
                        if (state == RTCDataChannelState.OPEN) {
                            sendWelcomeMessage(dc)
                        }
                    }
                    override fun onMessage(buffer: RTCDataChannelBuffer?) {}
                }
        )

        // Create Offer
        peerConnection?.createOffer(
                RTCOfferOptions(),
                object : CreateSessionDescriptionObserver {
                    override fun onSuccess(desc: RTCSessionDescription) {
                        peerConnection?.setLocalDescription(
                                desc,
                                object : SetSessionDescriptionObserver {
                                    override fun onSuccess() {
                                        val payload = SessionDescriptionPayload("offer", desc.sdp)
                                        val msg =
                                                mapOf(
                                                        "type" to "SessionDescription",
                                                        "payload" to payload
                                                )
                                        sendToClient(msg)
                                    }
                                    override fun onFailure(error: String?) {
                                        logger.severe("Set Local SDP Failed: $error")
                                    }
                                }
                        )
                    }
                    override fun onFailure(error: String?) {
                        logger.severe("Create Offer Failed: $error")
                    }
                }
        )
    }

    fun handleMessage(payload: String, session: WebSocketSession) {
        // Simple logic: If we receive an Answer, set it as remote description
        try {
            val root = mapper.readTree(payload)
            val type = root.path("type").asText()

            if (peerConnection == null) {
                // If we connect to a new client, we might want to store the session
                this.activeSession = session
                return
            }

            if (type == "SessionDescription") {
                val sdpNode = root.path("payload")
                val sdpType = sdpNode.path("type").asText()
                val sdpString = sdpNode.path("sdp").asText()

                if (sdpType == "answer") {
                    val desc = RTCSessionDescription(RTCSdpType.ANSWER, sdpString)
                    peerConnection?.setRemoteDescription(
                            desc,
                            object : SetSessionDescriptionObserver {
                                override fun onSuccess() {
                                    logger.info("Remote Answer Set")
                                }
                                override fun onFailure(error: String?) {
                                    logger.severe("Set Remote Answer Failed: $error")
                                }
                            }
                    )
                }
            } else if (type == "IceCandidate") {
                val candNode = root.path("payload")
                val sdp = candNode.path("sdp").asText()
                val sdpMLineIndex = candNode.path("sdpMLineIndex").asInt()
                val sdpMid = candNode.path("sdpMid").asText()

                val candidate = RTCIceCandidate(sdpMid, sdpMLineIndex, sdp)
                peerConnection?.addIceCandidate(candidate)
            }
        } catch (e: Exception) {
            logger.warning("Failed to parse message: ${e.message}")
        }
    }

    private fun sendToClient(msg: Any) {
        activeSession?.let {
            if (it.isOpen) {
                val json = mapper.writeValueAsString(msg)
                it.sendMessage(
                        org.springframework.web.socket.BinaryMessage(
                                json.toByteArray(StandardCharsets.UTF_8)
                        )
                )
            }
        }
    }

    fun sendText(text: String) {
        localDataChannel?.let { channel ->
            executor.submit {
                try {
                    val buffer = ByteBuffer.wrap(text.toByteArray(StandardCharsets.UTF_8))
                    channel.send(RTCDataChannelBuffer(buffer, false))
                    logger.info("Bot sent text: $text")
                } catch (e: Exception) {
                    logger.severe("Failed to send text: ${e.message}")
                }
            }
        }
                ?: logger.warning("DataChannel is not open.")
    }

    private fun sendWelcomeMessage(channel: RTCDataChannel) {
        executor.submit {
            try {
                Thread.sleep(1000)
                val msg = "안녕하세요 저는 익시오 비서 아이유 입니다."
                val buffer = ByteBuffer.wrap(msg.toByteArray(StandardCharsets.UTF_8))
                channel.send(RTCDataChannelBuffer(buffer, false))
                logger.info("Bot sent welcome message: $msg")
            } catch (e: Exception) {
                logger.severe("Failed to send welcome message: ${e.message}")
            }
        }
    }
}
