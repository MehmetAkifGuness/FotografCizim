package com.example.fotograf_cizim

import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import org.opencv.android.OpenCVLoader
import org.opencv.core.Core
import org.opencv.core.CvType
import org.opencv.core.Mat
import org.opencv.core.Rect
import org.opencv.core.Scalar
import org.opencv.imgproc.Imgproc

internal class OpenCvBridge(messenger: BinaryMessenger) {
    private val channel = MethodChannel(
        messenger,
        "com.example.fotograf_cizim/opencv",
        StandardMethodCodec.INSTANCE,
        messenger.makeBackgroundTaskQueue(),
    )
    @Volatile private var closed = false
    private var version: String? = null

    init {
        channel.setMethodCallHandler(::handleCall)
    }

    fun close() {
        closed = true
        channel.setMethodCallHandler(null)
    }

    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        if (closed) {
            result.error("bridge_closed", "The OpenCV bridge is detached.", null)
            return
        }
        val response = try {
            when (call.method) {
                "getStatus" -> status()
                "probeRgba" -> {
                    val started = SystemClock.elapsedRealtimeNanos()
                    probe(call.arguments) + ("nativeMicros" to elapsedMicros(started))
                }
                "grabCutRgba" -> grabCut(call.arguments)
                else -> {
                    result.notImplemented()
                    return
                }
            }
        } catch (error: InvalidInput) {
            result.error("invalid_input", error.message, null)
            return
        } catch (error: InsufficientSamples) {
            result.error(error.code, "Not enough GrabCut samples.", null)
            return
        } catch (_: OpenCvUnavailable) {
            result.error("opencv_unavailable", "Could not initialize native OpenCV.", null)
            return
        } catch (_: LinkageError) {
            result.error("opencv_unavailable", "Could not load native OpenCV.", null)
            return
        } catch (_: Exception) {
            result.error("opencv_failure", "The native OpenCV operation failed.", null)
            return
        }
        result.success(response)
    }

    private fun status(): Map<String, Any> {
        val started = SystemClock.elapsedRealtimeNanos()
        val wasLoaded = version != null
        val loadedVersion = requireOpenCv()
        return mapOf(
            "version" to loadedVersion,
            "initializationMicros" to if (wasLoaded) 0L else elapsedMicros(started),
        )
    }

    private fun requireOpenCv(): String {
        version?.let { return it }
        if (!OpenCVLoader.initLocal()) throw OpenCvUnavailable()
        val loadedVersion = Core.getVersionString()
        if (loadedVersion.isBlank()) throw OpenCvUnavailable()
        version = loadedVersion
        return loadedVersion
    }

    private fun grabCut(arguments: Any?): Map<String, Any> {
        val args = arguments as? Map<*, *>
        val width = args?.get("width") as? Int
        val height = args?.get("height") as? Int
        val rgba = args?.get("rgbaBytes") as? ByteArray
        val initial = args?.get("initialLabels") as? ByteArray
        val iterations = args?.get("iterations") as? Int
        if (width == null || height == null || width !in 1..1024 || height !in 1..1024 ||
            iterations == null || iterations !in 1..5 || rgba == null || initial == null ||
            rgba.size.toLong() != width.toLong() * height * 4 || initial.size != width * height
        ) {
            throw InvalidInput("Invalid GrabCut dimensions, byte counts or iterations.")
        }
        var foreground = 0
        for (index in initial.indices) {
            val label = initial[index].toInt()
            if (label !in Imgproc.GC_BGD..Imgproc.GC_PR_FGD ||
                (rgba[index * 4 + 3] == 0.toByte() && label != Imgproc.GC_BGD)
            ) {
                throw InvalidInput("Invalid GrabCut label for the input pixel.")
            }
            if (label == Imgproc.GC_FGD || label == Imgproc.GC_PR_FGD) foreground++
        }
        if (foreground < 5) throw InsufficientSamples("insufficient_foreground")
        if (initial.size - foreground < 5) throw InsufficientSamples("insufficient_background")

        requireOpenCv()
        val mats = ArrayList<Mat>(4)
        try {
            val bgr = Mat().also(mats::add)
            rgbaToBgr(width, height, rgba, bgr)
            val labels = Mat(height, width, CvType.CV_8UC1).also(mats::add)
            check(labels.put(0, 0, initial) == initial.size)
            val backgroundModel = Mat().also(mats::add)
            val foregroundModel = Mat().also(mats::add)
            val started = SystemClock.elapsedRealtimeNanos()
            Imgproc.grabCut(
                bgr, labels, Rect(), backgroundModel, foregroundModel,
                iterations, Imgproc.GC_INIT_WITH_MASK,
            )
            val nativeMicros = elapsedMicros(started)
            check(labels.rows() == height && labels.cols() == width && labels.type() == CvType.CV_8UC1)
            val output = ByteArray(initial.size)
            check(labels.get(0, 0, output) == output.size)
            check(output.indices.all { index ->
                output[index].toInt() in Imgproc.GC_BGD..Imgproc.GC_PR_FGD &&
                    (initial[index].toInt() > Imgproc.GC_FGD || initial[index] == output[index])
            })
            return mapOf(
                "width" to width,
                "height" to height,
                "resultLabels" to output,
                "nativeMicros" to nativeMicros,
            )
        } finally {
            for (mat in mats.asReversed()) mat.release()
        }
    }

    private fun rgbaToBgr(width: Int, height: Int, rgbaBytes: ByteArray, bgr: Mat) {
        val rgba = Mat(height, width, CvType.CV_8UC4)
        try {
            check(rgba.put(0, 0, rgbaBytes) == rgbaBytes.size)
            Imgproc.cvtColor(rgba, bgr, Imgproc.COLOR_RGBA2BGR)
            check(bgr.rows() == height && bgr.cols() == width && bgr.type() == CvType.CV_8UC3)
        } finally {
            rgba.release()
        }
    }

    private fun probe(arguments: Any?): Map<String, Any> {
        val args = arguments as? Map<*, *>
        val width = args?.get("width") as? Int
        val height = args?.get("height") as? Int
        val rgbaBytes = args?.get("rgbaBytes") as? ByteArray
        if (width == null || height == null || width !in 1..1600 || height !in 1..1600 ||
            rgbaBytes == null || rgbaBytes.size.toLong() != width.toLong() * height * 4
        ) {
            throw InvalidInput("Expected a straight RGBA byte array with dimensions in 1..1600.")
        }

        requireOpenCv()
        val colorStarted = SystemClock.elapsedRealtimeNanos()
        val bgr = Mat()
        try {
            rgbaToBgr(width, height, rgbaBytes, bgr)
            val matColorMicros = elapsedMicros(colorStarted)

            val maskStarted = SystemClock.elapsedRealtimeNanos()
            val mask = Mat()
            try {
                // Diagnostic threshold for the red samples in the synthetic smoke test.
                Core.inRange(bgr, Scalar(0.0, 0.0, 128.0), Scalar(127.0, 127.0, 255.0), mask)
                val maskMicros = elapsedMicros(maskStarted)
                check(mask.rows() == height && mask.cols() == width && mask.type() == CvType.CV_8UC1)
                val maskBytes = ByteArray(width * height)
                check(mask.get(0, 0, maskBytes) == maskBytes.size)
                val corners = ByteArray(12)
                val pixel = ByteArray(3)
                for (index in 0..3) {
                    val row = if (index < 2) 0 else height - 1
                    val col = if (index % 2 == 0) 0 else width - 1
                    check(bgr.get(row, col, pixel) == pixel.size)
                    pixel.copyInto(corners, index * pixel.size)
                }
                return mapOf(
                    "width" to width,
                    "height" to height,
                    "maskBytes" to maskBytes,
                    "bgrCorners" to corners,
                    "matColorMicros" to matColorMicros,
                    "maskMicros" to maskMicros,
                )
            } finally {
                mask.release()
            }
        } finally {
            bgr.release()
        }
    }

    private fun elapsedMicros(started: Long) = (SystemClock.elapsedRealtimeNanos() - started) / 1_000

    private class InvalidInput(message: String) : IllegalArgumentException(message)
    private class InsufficientSamples(val code: String) : IllegalArgumentException()
    private class OpenCvUnavailable : IllegalStateException()
}
