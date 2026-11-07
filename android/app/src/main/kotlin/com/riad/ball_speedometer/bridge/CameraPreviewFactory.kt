package com.riad.ball_speedometer.bridge

import android.content.Context
import android.graphics.Color
import android.view.View
import android.view.ViewGroup
import androidx.camera.view.PreviewView
import androidx.lifecycle.Observer
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Platform view `com.riad.ball_speedometer/camera_preview`: a CameraX PreviewView shown by a Dart
 * `AndroidView`, i.e. Texture Layer Hybrid Composition. TLHC can only render a TextureView, so
 * the view uses ImplementationMode.COMPATIBLE, set before any SurfaceProvider is attached.
 */
class CameraPreviewFactory(private val host: Host) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    /** The plugin side; called on the main thread. */
    interface Host {
        fun onPreviewCreated(view: PreviewView)
        fun onPreviewDisposed(view: PreviewView)
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val view = PreviewView(context).apply {
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            scaleType = PreviewView.ScaleType.FILL_CENTER
            layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            setBackgroundColor(Color.BLACK)
        }
        return CameraPreviewPlatformView(view, host)
    }
}

private class CameraPreviewPlatformView(
    private val previewView: PreviewView,
    private val host: CameraPreviewFactory.Host,
) : PlatformView {
    private var disposed = false

    // PreviewView does not refresh its child transform when the layout keeps its size (180° turn)
    // or when a new stream starts; re-assigning the scale type forces the refresh.
    private val layoutListener = View.OnLayoutChangeListener { _, _, _, _, _, _, _, _, _ -> refreshTransform() }
    private val streamObserver = Observer<PreviewView.StreamState> { state ->
        if (state == PreviewView.StreamState.STREAMING) previewView.post { refreshTransform() }
    }

    init {
        previewView.addOnLayoutChangeListener(layoutListener)
        previewView.previewStreamState.observeForever(streamObserver)
        host.onPreviewCreated(previewView)
    }

    override fun getView(): View = previewView

    override fun dispose() {
        if (disposed) return
        disposed = true
        previewView.removeOnLayoutChangeListener(layoutListener)
        previewView.previewStreamState.removeObserver(streamObserver)
        host.onPreviewDisposed(previewView)
    }

    private fun refreshTransform() {
        if (disposed) return
        previewView.scaleType = previewView.scaleType
    }
}
