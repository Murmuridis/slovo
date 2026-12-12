package nl.mikem.slovo_startsa

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.provider.Settings
import java.io.File
import java.io.FileNotFoundException

/**
 * Обновление приложения: скачанный APK лежит в кэше (cache/updates),
 * установщику системы его отдаёт ApkProvider (без сторонних библиотек).
 */
object Updates {
    fun dir(ctx: Context): File =
        File(ctx.cacheDir, "updates").also { it.mkdirs() }

    fun authority(ctx: Context) = ctx.packageName + ".apk"

    /** "ok" — окно установки открыто; "permission" — нужно разрешение; иначе текст ошибки. */
    fun install(ctx: Context, path: String): String {
        val f = File(path)
        if (!f.isFile || f.parentFile?.canonicalPath != dir(ctx).canonicalPath) {
            return "Файл обновления не найден"
        }
        if (Build.VERSION.SDK_INT >= 26 && !ctx.packageManager.canRequestPackageInstalls()) {
            try {
                val i = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:" + ctx.packageName)
                )
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                ctx.startActivity(i)
            } catch (_: Exception) {
            }
            return "permission"
        }
        return try {
            val uri = Uri.parse("content://" + authority(ctx) + "/" + Uri.encode(f.name))
            val i = Intent(Intent.ACTION_VIEW)
            i.setDataAndType(uri, "application/vnd.android.package-archive")
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            ctx.startActivity(i)
            "ok"
        } catch (e: Exception) {
            "Не удалось открыть установщик: " + (e.message ?: "")
        }
    }
}

class ApkProvider : ContentProvider() {
    private fun fileFor(uri: Uri): File {
        val ctx = context ?: throw FileNotFoundException()
        val name = uri.lastPathSegment ?: throw FileNotFoundException()
        if (name.contains('/') || name.contains("..") || !name.endsWith(".apk")) {
            throw FileNotFoundException()
        }
        val f = File(Updates.dir(ctx), name)
        if (!f.isFile) throw FileNotFoundException()
        return f
    }

    override fun onCreate() = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor =
        ParcelFileDescriptor.open(fileFor(uri), ParcelFileDescriptor.MODE_READ_ONLY)

    override fun query(
        uri: Uri, projection: Array<out String>?, selection: String?,
        selectionArgs: Array<out String>?, sortOrder: String?
    ): Cursor? {
        val f = try { fileFor(uri) } catch (_: Exception) { return null }
        val cols = arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val c = MatrixCursor(cols)
        c.addRow(arrayOf<Any>(f.name, f.length()))
        return c
    }

    override fun getType(uri: Uri) = "application/vnd.android.package-archive"
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(
        uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?
    ) = 0
}
