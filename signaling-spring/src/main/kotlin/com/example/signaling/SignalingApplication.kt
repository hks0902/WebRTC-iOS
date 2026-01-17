package com.example.signaling

import java.util.Scanner
import kotlin.system.exitProcess
import org.springframework.boot.CommandLineRunner
import org.springframework.boot.autoconfigure.SpringBootApplication
import org.springframework.boot.runApplication
import org.springframework.context.annotation.Lazy

@SpringBootApplication
class SignalingApplication(
        private val handler: SignalingHandler,
        @Lazy private val botClient: BotClient
) : CommandLineRunner {

    override fun run(vararg args: String?) {
        Thread {
                    println("🚀 Spring Boot Signaling Server Started.")
                    println("commands: 'c' to call, 'q' to quit")
                    val scanner = java.util.Scanner(System.`in`)
                    while (scanner.hasNextLine()) {
                        val line = scanner.nextLine().trim()
                        if (line == "c") {
                            println("📞 Bot initiating call...")
                            // We need a session target. For now, pick the first one.
                            val session = handler.sessions.firstOrNull()
                            if (session != null) {
                                botClient.startCall(session)
                            } else {
                                println("❌ No client connected.")
                            }
                        } else if (line == "q") {
                            kotlin.system.exitProcess(0)
                        } else {
                            // Treat any other input as text to send via DataChannel
                            if (line.isNotEmpty()) {
                                println("📤 Sending text: $line")
                                botClient.sendText(line)
                            }
                        }
                    }
                }
                .start()
    }
}

fun main(args: Array<String>) {
    runApplication<SignalingApplication>(*args)
}
