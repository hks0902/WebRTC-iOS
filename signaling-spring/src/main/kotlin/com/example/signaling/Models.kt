package com.example.signaling

import com.fasterxml.jackson.annotation.JsonIgnoreProperties

@JsonIgnoreProperties(ignoreUnknown = true)
data class SignalingMessage(
        val type: String,
        val payload: Any // Can be LinkedHashMap when deserialized generically
)

@JsonIgnoreProperties(ignoreUnknown = true)
data class SessionDescriptionPayload(val type: String, val sdp: String)

@JsonIgnoreProperties(ignoreUnknown = true)
data class IceCandidatePayload(val sdp: String, val sdpMLineIndex: Int, val sdpMid: String?)
