package dev.vinaybyte.debugandroid.cli

import dev.vinaybyte.debugandroid.adb.DebugException
import dev.vinaybyte.debugandroid.cli.models.CliDebugError
import dev.vinaybyte.debugandroid.cli.models.CliDetachedResult
import dev.vinaybyte.debugandroid.cli.models.CliErrorCode
import dev.vinaybyte.debugandroid.cli.models.CliExceptionBreakpointResult
import dev.vinaybyte.debugandroid.cli.models.CliShutdownResult
import dev.vinaybyte.debugandroid.cli.models.CliStatusResult
import dev.vinaybyte.debugandroid.cli.models.CliVersionResult
import dev.vinaybyte.debugandroid.cli.models.CliWatchpointResult
import dev.vinaybyte.debugandroid.cli.models.DaemonIpcRequest
import dev.vinaybyte.debugandroid.cli.models.DaemonRequest
import dev.vinaybyte.debugandroid.cli.models.toCli
import dev.vinaybyte.debugandroid.jdi.JdiSessionManager
import dev.vinaybyte.debugandroid.models.VariableScope
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.PrintWriter
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.Executors

@OptIn(ExperimentalSerializationApi::class)
object DaemonServer {
    private val sessionManager = JdiSessionManager()
    private val compactJson = Json {
        encodeDefaults = true
        explicitNulls = false
        ignoreUnknownKeys = true
    }
    private val prettyJson = Json {
        prettyPrint = true
        encodeDefaults = true
        explicitNulls = false
        ignoreUnknownKeys = true
    }

    fun isDaemonRunning(): Boolean {
        return try {
            Socket(DaemonConfig.HOST, DaemonConfig.PORT).use { true }
        } catch (_: Exception) {
            false
        }
    }

    fun startDaemon() {
        if (isDaemonRunning()) {
            val result = CliStatusResult("Debug-Android daemon is already running on port ${DaemonConfig.PORT}.")
            println(compactJson.encodeToString(result))
            return
        }

        registerShutdownHook(
            runtime = Runtime.getRuntime(),
            onShutdown = { sessionManager.detachAllSessions() }
        )

        val serverSocket = ServerSocket(
            DaemonConfig.PORT,
            DaemonConfig.BACKLOG,
            InetAddress.getByName(DaemonConfig.HOST)
        )
        val startResult =
            CliStatusResult("🤖 Debug-Android Daemon started on ${DaemonConfig.HOST}:${DaemonConfig.PORT}...")
        println(compactJson.encodeToString(startResult))

        val executor = Executors.newCachedThreadPool()
        while (true) {
            val socket = serverSocket.accept()
            executor.submit { handleClient(socket) }
        }
    }

    internal fun registerShutdownHook(
        runtime: Runtime,
        onShutdown: () -> Unit
    ): Thread {
        val hook = Thread(
            { onShutdown() },
            "debug-android-shutdown-hook"
        )
        runtime.addShutdownHook(hook)
        return hook
    }

    @Suppress("TooGenericExceptionCaught", "SwallowedException")
    private fun handleClient(socket: Socket) {
        try {
            val reader = BufferedReader(InputStreamReader(socket.getInputStream()))
            val writer = PrintWriter(socket.getOutputStream(), true)

            val line = reader.readLine() ?: return

            val response = try {
                val ipcRequest = compactJson.decodeFromString<DaemonIpcRequest>(line)
                processCommand(ipcRequest.request, ipcRequest.pretty)
            } catch (e: Exception) {
                compactJson.encodeToString(
                    CliDebugError(CliErrorCode.CLI_ERROR.name, "Invalid command format: ${e.message}", false)
                )
            }
            writer.println(response)
        } catch (e: Exception) {
            // Socket handling error
        } finally {
            socket.close()
        }
    }

    @Suppress("TooGenericExceptionCaught", "MagicNumber", "LongMethod", "CyclomaticComplexMethod")
    private fun processCommand(request: DaemonRequest, pretty: Boolean = false): String {
        val serializer = if (pretty) prettyJson else compactJson
        return try {
            when (request) {
                is DaemonRequest.Launch -> {
                    val session = sessionManager.launchAndAttach(request.appId, request.suspend)
                    serializer.encodeToString(session.getStatus().toCli())
                }
                is DaemonRequest.Attach -> {
                    val session = sessionManager.attachToRunningApp(request.appId, request.suspend)
                    serializer.encodeToString(session.getStatus().toCli())
                }
                is DaemonRequest.Detach -> {
                    val ok = sessionManager.detachSession(request.sessionId)
                    serializer.encodeToString(CliDetachedResult(ok))
                }
                is DaemonRequest.Shutdown -> {
                    sessionManager.detachAllSessions()
                    val result = serializer.encodeToString(CliShutdownResult(true, "Daemon shut down successfully"))
                    Thread {
                        try {
                            Thread.sleep(100)
                        } catch (_: Throwable) {}
                        kotlin.system.exitProcess(0)
                    }.start()
                    result
                }
                is DaemonRequest.Break -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val bp = session.setBreakpoint(
                        file = request.file,
                        line = request.line,
                        packageName = request.packageName
                    )
                    serializer.encodeToString(bp.toCli())
                }
                is DaemonRequest.RemoveBreak -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val ok = session.removeBreakpoint(request.breakpointId)
                    serializer.encodeToString(CliStatusResult(if (ok) "removed" else "not_found"))
                }
                is DaemonRequest.CatchException -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val bpId = session.setExceptionBreakpoint(
                        className = request.className,
                        notifyCaught = request.notifyCaught,
                        notifyUncaught = request.notifyUncaught
                    )
                    serializer.encodeToString(CliExceptionBreakpointResult(bpId))
                }
                is DaemonRequest.RemoveCatchException -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val ok = session.removeExceptionBreakpoint(request.exceptionBreakpointId)
                    serializer.encodeToString(CliStatusResult(if (ok) "removed" else "not_found"))
                }
                is DaemonRequest.Watch -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val wpId = session.setWatchpoint(
                        request.className,
                        request.fieldName,
                        access = request.access,
                        modify = request.modify
                    )
                    serializer.encodeToString(CliWatchpointResult(wpId))
                }
                is DaemonRequest.RemoveWatch -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val ok = session.removeWatchpoint(request.watchpointId)
                    serializer.encodeToString(CliStatusResult(if (ok) "removed" else "not_found"))
                }
                is DaemonRequest.Threads -> {
                    val session = sessionManager.getSession(request.sessionId)
                    serializer.encodeToString(session.listThreads().map { it.toCli() })
                }
                is DaemonRequest.Locals -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val vars = session.getVariables(request.threadId, VariableScope.LOCAL)
                    serializer.encodeToString(vars.map { it.toCli() })
                }
                is DaemonRequest.PauseState -> {
                    val session = sessionManager.getSession(request.sessionId)
                    serializer.encodeToString(session.getPauseState(request.threadId).toCli())
                }
                is DaemonRequest.SetVar -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val mutated = session.setVariable(
                        threadId = request.threadId,
                        varName = request.varName,
                        newValueStr = request.newValue
                    )
                    serializer.encodeToString(mutated.toCli())
                }
                is DaemonRequest.Eval -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val evalRes = session.evaluateExpression(request.threadId, request.expression)
                    serializer.encodeToString(evalRes.toCli())
                }
                is DaemonRequest.Resume -> {
                    val session = sessionManager.getSession(request.sessionId)
                    session.resumeAll()
                    serializer.encodeToString(CliStatusResult("resumed all threads"))
                }
                is DaemonRequest.Poll -> {
                    val session = sessionManager.getSession(request.sessionId)
                    serializer.encodeToString(session.pollEvents(request.cursor, request.withStacktrace).toCli())
                }
                is DaemonRequest.Frames -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val frames = session.getStackFrames(request.threadId)
                    serializer.encodeToString(frames.map { it.toCli() })
                }
                is DaemonRequest.Coroutine -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val vars = session.getCoroutineFrame(request.continuationObjectId)
                    serializer.encodeToString(vars.mapValues { it.value.toCli() })
                }
                is DaemonRequest.Inspect -> {
                    val session = sessionManager.getSession(request.sessionId)
                    val result = session.inspectObject(
                        objectId = request.objectId,
                        fieldsFilter = null,
                        maxDepth = request.maxDepth,
                        includeStatic = request.includeStatic,
                        includeInternal = request.includeInternal
                    )
                    serializer.encodeToString(result.toCli())
                }
                is DaemonRequest.Points -> {
                    val session = sessionManager.getSession(request.sessionId)
                    serializer.encodeToString(session.getPoints().toCli())
                }
                is DaemonRequest.Step -> {
                    val session = sessionManager.getSession(request.sessionId)
                    session.stepExecution(request.threadId, request.action)
                    serializer.encodeToString(CliStatusResult("step_${request.action.name.lowercase()}"))
                }
                is DaemonRequest.GetVersion -> {
                    serializer.encodeToString(CliVersionResult(VERSION))
                }
            }
        } catch (e: DebugException) {
            serializer.encodeToString(e.toDebugError().toCli())
        } catch (e: Exception) {
            serializer.encodeToString(CliDebugError("INTERNAL_ERROR", e.message ?: "Unknown error", false))
        }
    }
}
