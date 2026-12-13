package io.github.bilibilichengbuwan.yusea_go

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import io.github.bilibilichengbuwan.yusea_go.files.FilesPlugin
import io.github.bilibilichengbuwan.yusea_go.links.LinksPlugin
import io.github.bilibilichengbuwan.yusea_go.notify.NotifyPlugin
import io.github.bilibilichengbuwan.yusea_go.phone.PhonePlugin
import io.github.bilibilichengbuwan.yusea_go.remote.RemoteBackgroundService
import io.github.bilibilichengbuwan.yusea_go.runtime.RuntimePlugin
import io.github.bilibilichengbuwan.yusea_go.share.SharePlugin
import io.github.bilibilichengbuwan.yusea_go.shortcuts.ShortcutsPlugin
import io.github.bilibilichengbuwan.yusea_go.update.UpdatePlugin
import io.github.bilibilichengbuwan.yusea_go.voice.VoicePlugin
import io.github.bilibilichengbuwan.yusea_go.wechat.WechatBackgroundService

/** Activity and the companion service own leases on this same process engine. */
object DshFlutterEngine {
    const val ENGINE_ID = "dsh-main"

    @Synchronized
    fun getOrCreate(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        cache.get(ENGINE_ID)?.let { return it }
        val appContext = context.applicationContext
        return FlutterEngine(appContext).also { engine ->
            val runtime = RuntimePlugin()
            engine.plugins.add(runtime)
            engine.plugins.add(PhonePlugin())
            engine.plugins.add(NotifyPlugin())
            engine.plugins.add(FilesPlugin())
            engine.plugins.add(LinksPlugin())
            engine.plugins.add(UpdatePlugin())
            engine.plugins.add(VoicePlugin())
            engine.plugins.add(SharePlugin())
            engine.plugins.add(ShortcutsPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.diagnostics.DiagnosticsPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.media.MediaPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.media.MediaVideoPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.icons.LauncherIconPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.theme.DynamicColorPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.feel.FeelPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.performance.PerformancePlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.pet.PetOverlayPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.islands.IslandsPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.nativemedia.NativeMediaPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.nativefiles.NativeFilesPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.web.WebFilesPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.launch.LaunchPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.launch.LaunchClipPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.icons.PictureShortcutPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.usage.UsagePlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.companion.CompanionVoicePlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.speech.SpeechPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.companion.CompanionWidgetPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.companion.CompanionReminderPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.companion.CompanionMapPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.companion.CompanionEmbeddingPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.companion.CompanionNoticesPlugin())
            engine.plugins.add(io.github.bilibilichengbuwan.yusea_go.companion.CompanionAlwaysOnPlugin())
            // A disconnect can arrive after MainActivity has detached from this cached engine.
            MethodChannel(
                engine.dartExecutor.binaryMessenger, "io.github.bilibilichengbuwan.yusea_go/remote_background",
            ).setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestRemoteLocation" -> runtime.requestRemoteLocation(result)
                    "setRemoteActive", "setRemoteAudio", "setRemoteLocation" -> {
                        val enabled = call.arguments as? Boolean
                        if (enabled == null) {
                            result.error("bad_args", "Expected a boolean", null)
                        } else {
                            when (call.method) {
                                "setRemoteActive" -> RemoteBackgroundService.setRemoteActive(appContext, enabled)
                                "setRemoteAudio" -> RemoteBackgroundService.setRemoteAudio(enabled)
                                "setRemoteLocation" -> RemoteBackgroundService.setRemoteLocation(enabled)
                            }
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
            MethodChannel(
                engine.dartExecutor.binaryMessenger, "io.github.bilibilichengbuwan.yusea_go/wechat_background",
            ).setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        WechatBackgroundService.start(appContext)
                        result.success(null)
                    }
                    "stop" -> {
                        WechatBackgroundService.stop(appContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
            engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
            cache.put(ENGINE_ID, engine)
        }
    }

}
