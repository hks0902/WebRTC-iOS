package com.example.signaling

import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import java.util.concurrent.CopyOnWriteArraySet
import java.util.logging.Logger
import org.springframework.context.annotation.Lazy
import org.springframework.stereotype.Component
import org.springframework.web.socket.CloseStatus
import org.springframework.web.socket.TextMessage
import org.springframework.web.socket.WebSocketSession
import org.springframework.web.socket.handler.TextWebSocketHandler

@Component
class SignalingHandler(@Lazy private val botClient: BotClient) : TextWebSocketHandler() {

    private val logger = Logger.getLogger(SignalingHandler::class.java.name)
    val sessions = CopyOnWriteArraySet<WebSocketSession>()
    private val mapper = jacksonObjectMapper()

    override fun afterConnectionEstablished(session: WebSocketSession) {
        sessions.add(session)
        logger.info("Client connected: ${session.id}. Total clients: ${sessions.size}")
    }

    override fun afterConnectionClosed(session: WebSocketSession, status: CloseStatus) {
        sessions.remove(session)
        logger.info("Client disconnected: ${session.id}. Total clients: ${sessions.size}")
    }

    override fun handleTextMessage(session: WebSocketSession, message: TextMessage) {
        val payload = message.payload
        logger.info("Received Text message: $payload")
        // iOS client sends Binary, so this might not be hit, but good for testing
        botClient.handleMessage(payload, session)
    }

    override fun handleBinaryMessage(
            session: WebSocketSession,
            message: org.springframework.web.socket.BinaryMessage
    ) {
        // Safe conversion of ByteBuffer to String
        val payload = java.nio.charset.StandardCharsets.UTF_8.decode(message.payload).toString()
        logger.info("Received Binary message: $payload")

        // 1. Broadcast to other clients (as Binary)
        sessions.filter { it.id != session.id && it.isOpen }.forEach {
            it.sendMessage(
                    org.springframework.web.socket.BinaryMessage(
                            payload.toByteArray(java.nio.charset.StandardCharsets.UTF_8)
                    )
            )
        }

        // 2. Pass to Bot
        botClient.handleMessage(payload, session)
    }

    fun sendMessageTo(session: WebSocketSession, message: Any) {
        if (session.isOpen) {
            val json = mapper.writeValueAsString(message)
            session.sendMessage(
                    org.springframework.web.socket.BinaryMessage(
                            json.toByteArray(java.nio.charset.StandardCharsets.UTF_8)
                    )
            )
        }
    }
}
