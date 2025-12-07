package com.example.dual_camera

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class DualCameraViewFactory(private val messenger: BinaryMessenger) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        return DualCameraView(context, viewId, messenger)
    }
}

class DualCameraView(
    context: Context,
    id: Int,
    messenger: BinaryMessenger
) : PlatformView {

    private val view: android.view.View = android.view.View(context)

    override fun getView(): android.view.View {
        return view
    }

    override fun dispose() {
        // Cleanup if needed
    }
}
