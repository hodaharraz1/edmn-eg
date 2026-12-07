package eg.edmn.azmn.customer

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File

/** A file the user chose: the name to send it under and the bytes, which never touch the disk after this point. */
class PickedFile(val name: String, val bytes: ByteArray)

/** The longest side the client ships; the server caps larger images again. Same number as the Flutter pipeline. */
private const val PHOTO_MAX_SIDE = 1600
private const val PHOTO_JPEG_QUALITY = 80

/**
 * Decode, bound to 1600px on the longest side and re-encode as JPEG q80. The re-encode is what drops the EXIF block, the
 * shooting location above all: the Flutter client does the same, and the server does it again. Null when the bytes are
 * not an image.
 */
fun preparePhoto(bytes: ByteArray): ByteArray? {
    val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
    val longest = maxOf(decoded.width, decoded.height)
    val scaled = if (longest <= PHOTO_MAX_SIDE) {
        decoded
    } else {
        val ratio = PHOTO_MAX_SIDE.toFloat() / longest
        Bitmap.createScaledBitmap(
            decoded,
            (decoded.width * ratio).toInt().coerceAtLeast(1),
            (decoded.height * ratio).toInt().coerceAtLeast(1),
            true,
        )
    }
    val out = ByteArrayOutputStream()
    scaled.compress(Bitmap.CompressFormat.JPEG, PHOTO_JPEG_QUALITY, out)
    if (scaled !== decoded) scaled.recycle()
    decoded.recycle()
    return out.toByteArray()
}

/** The camera and gallery entry points every photo upload needs, already through [preparePhoto]. */
class PhotoPicker internal constructor(
    val capture: () -> Unit,
    val gallery: () -> Unit,
)

/**
 * Camera capture and gallery pick. Both hand back JPEG bytes with no EXIF, or nothing when the user cancels or the file
 * is not an image. The camera writes one temporary file in the app cache through a FileProvider uri, and it is deleted
 * as soon as it has been read, so nothing stays on disk.
 */
@Composable
fun rememberPhotoPicker(onPicked: (PickedFile) -> Unit): PhotoPicker {
    val context = LocalContext.current
    val target = remember { mutableStateOf<File?>(null) }
    val captureLauncher = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val file = target.value
        target.value = null
        if (!ok || file == null || !file.exists()) return@rememberLauncherForActivityResult
        try {
            preparePhoto(file.readBytes())?.let { onPicked(PickedFile("camera.jpg", it)) }
        } finally {
            file.delete()
        }
    }
    val galleryLauncher = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        readBytes(context, uri)?.let { bytes -> preparePhoto(bytes)?.let { onPicked(PickedFile("gallery.jpg", it)) } }
    }
    return remember(context) {
        PhotoPicker(
            capture = {
                val file = File.createTempFile("capture", ".jpg", context.cacheDir)
                target.value = file
                captureLauncher.launch(FileProvider.getUriForFile(context, context.packageName + ".files", file))
            },
            gallery = { galleryLauncher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) },
        )
    }
}

/**
 * A receipt or an evidence file: the formats the server sniffs and accepts (jpeg, png, webp, and pdf when allowed). HEIC
 * is deliberately absent: the server rejects it, so offering it would let a user pick a file that can never upload.
 */
@Composable
fun rememberFilePicker(allowPdf: Boolean = true, onPicked: (PickedFile) -> Unit): () -> Unit {
    val context = LocalContext.current
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val bytes = readBytes(context, uri) ?: return@rememberLauncherForActivityResult
        onPicked(PickedFile(nameOf(context, uri), bytes))
    }
    val mime = if (allowPdf) {
        arrayOf("image/jpeg", "image/png", "image/webp", "application/pdf")
    } else {
        arrayOf("image/jpeg", "image/png", "image/webp")
    }
    return remember(mime) { { launcher.launch(mime) } }
}

/** Saving a private attachment is an explicit user action; nothing is written to disk while merely viewing. */
@Composable
fun rememberFileSaver(): (String, ByteArray) -> Unit {
    val context = LocalContext.current
    val pending = remember { mutableStateOf<Pair<String, ByteArray>?>(null) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/pdf")) { uri ->
        val file = pending.value
        pending.value = null
        if (uri == null || file == null) return@rememberLauncherForActivityResult
        context.contentResolver.openOutputStream(uri)?.use { it.write(file.second) }
    }
    return remember(context) {
        { name: String, bytes: ByteArray ->
            pending.value = name to bytes
            launcher.launch(name)
        }
    }
}

private fun readBytes(context: Context, uri: Uri): ByteArray? = try {
    context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
} catch (_: Exception) {
    null
}

private fun nameOf(context: Context, uri: Uri): String {
    val cursor = context.contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)
    return cursor?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "file"
}
