package eg.edmn.azmn.customer

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import java.io.ByteArrayOutputStream

/**
 * The instrumented purchase tour's photos (src/androidTest, LocalPurchaseTourTest). The system camera and pickers run
 * outside the app, so an instrumented test cannot drive them on an emulator. While [enabled] is set, every upload
 * button takes a small generated JPEG instead, the same way the iOS tour's `-azmnUITestFiles` does. Nothing in the
 * app sets it: only the test does, before it starts the activity.
 */
object UiTestFiles {
    @Volatile
    var enabled: Boolean = false

    /** A plain 640×480 JPEG with a drawn frame, so it reads as a photo to the server's image checks. */
    fun sample(name: String): PickedFile {
        val bitmap = Bitmap.createBitmap(640, 480, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.rgb(236, 242, 248))
        val paint = Paint().apply { color = Color.rgb(20, 90, 160); strokeWidth = 12f; style = Paint.Style.STROKE }
        canvas.drawRect(40f, 40f, 600f, 440f, paint)
        canvas.drawLine(40f, 240f, 600f, 240f, paint)
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 85, out)
        bitmap.recycle()
        return PickedFile(name, out.toByteArray())
    }
}
