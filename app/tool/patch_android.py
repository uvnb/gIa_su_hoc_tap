"""Vá thư mục android/ do `flutter create` sinh ra cho đúng yêu cầu spec (mục 14.1).

Chạy SAU khi đã tạo khung Android:
    cd app
    flutter create --org vn.dmtlab --project-name cu_to_mo --platforms android .
    python tool/patch_android.py

Việc làm:
  1. minSdk = 30 (Android 11 – Masstel Tab 10 Edu bản cũ).
  2. AndroidManifest: quyền INTERNET, CAMERA, RECORD_AUDIO + <queries> cho nhận dạng giọng nói và TTS,
     tên app "Albert Einstein".
  3. Bản DEBUG cho phép HTTP (cleartext) để thử với backend trong mạng LAN; bản release chỉ HTTPS.
Script chạy lại nhiều lần vẫn an toàn (idempotent).
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ANDROID = ROOT / "android"

PERMISSIONS = [
    "android.permission.INTERNET",
    "android.permission.CAMERA",
    "android.permission.RECORD_AUDIO",
    "android.permission.REQUEST_INSTALL_PACKAGES",  # cập nhật app từ xa (bố mẹ bấm "Cài đặt")
]
QUERIES = """    <queries>
        <intent>
            <action android:name="android.speech.RecognitionService" />
        </intent>
        <intent>
            <action android:name="android.intent.action.TTS_SERVICE" />
        </intent>
        <intent>
            <action android:name="android.intent.action.PROCESS_TEXT" />
            <data android:mimeType="text/plain" />
        </intent>
    </queries>
"""


def patch_gradle() -> None:
    for name in ("build.gradle.kts", "build.gradle"):
        f = ANDROID / "app" / name
        if not f.exists():
            continue
        s = f.read_text(encoding="utf-8")
        new = re.sub(r"minSdk\s*=\s*[\w.]+", "minSdk = 30", s)              # Kotlin DSL / AGP mới
        new = re.sub(r"minSdkVersion\s+[\w.]+", "minSdkVersion 30", new)   # Groovy cũ
        if new != s:
            f.write_text(new, encoding="utf-8")
            print(f"✔ {f.relative_to(ROOT)}: minSdk = 30")
        else:
            print(f"• {f.relative_to(ROOT)}: không thấy minSdk – hãy tự đặt minSdk = 30")
        return
    print("✘ Không thấy android/app/build.gradle(.kts). Đã chạy `flutter create .` chưa?")
    sys.exit(1)


def patch_lint() -> None:
    """Tắt lint khi build release: lint của AGP đôi khi tự lỗi khi quét plugin (camera_android_camerax),
    làm hỏng cả bản build dù code không có vấn đề."""
    for name in ("build.gradle.kts", "build.gradle"):
        f = ANDROID / "app" / name
        if not f.exists():
            continue
        s = f.read_text(encoding="utf-8")
        if "checkReleaseBuilds" in s:
            return
        if name.endswith(".kts"):
            block = "android {\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n"
        else:
            block = "android {\n    lint {\n        checkReleaseBuilds false\n        abortOnError false\n    }\n"
        new = re.sub(r"^android\s*\{\s*\n", block, s, count=1, flags=re.M)
        if new != s:
            f.write_text(new, encoding="utf-8")
            print(f"✔ {f.relative_to(ROOT)}: tắt lint khi build release")
        return


def patch_abi() -> None:
    """Bỏ thư viện x86/x86_64 của plugin (sherpa-onnx ~40 MB) – máy tính bảng/điện thoại đều là ARM."""
    for name in ("build.gradle.kts", "build.gradle"):
        f = ANDROID / "app" / name
        if not f.exists():
            continue
        s = f.read_text(encoding="utf-8")
        if "lib/x86_64/**" in s:
            return
        if name.endswith(".kts"):
            block = ('android {\n    packaging {\n        jniLibs {\n'
                     '            excludes += setOf("lib/x86/**", "lib/x86_64/**")\n        }\n    }\n')
        else:
            block = ("android {\n    packagingOptions {\n        jniLibs {\n"
                     "            excludes += ['lib/x86/**', 'lib/x86_64/**']\n        }\n    }\n")
        new = re.sub(r"^android\s*\{\s*\n", block, s, count=1, flags=re.M)
        if new != s:
            f.write_text(new, encoding="utf-8")
            print(f"✔ {f.relative_to(ROOT)}: bỏ thư viện x86 khỏi APK")
        return


def patch_main_manifest() -> None:
    f = ANDROID / "app" / "src" / "main" / "AndroidManifest.xml"
    s = f.read_text(encoding="utf-8")
    for perm in PERMISSIONS:
        if perm not in s:
            s = re.sub(r"(<manifest[^>]*>\s*\n)", rf'\1    <uses-permission android:name="{perm}" />\n', s, count=1)
    # flutter create thường đã có <queries> cho PROCESS_TEXT → thay bằng bản đầy đủ
    if "android.speech.RecognitionService" not in s:
        if "<queries>" in s:
            s = re.sub(r"\s*<queries>.*?</queries>\s*\n", "\n" + QUERIES, s, flags=re.S)
        else:
            s = s.replace("</manifest>", QUERIES + "</manifest>")
    s = re.sub(r'android:label="[^"]*"', 'android:label="Albert Einstein"', s, count=1)
    f.write_text(s, encoding="utf-8")
    print(f"✔ {f.relative_to(ROOT)}: quyền + queries + tên app")


HOME_FILTER = """
            <!-- 🔒 Màn hình chính của máy (chế độ khóa cho bé): bật máy / bấm Home là vào app -->
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.HOME"/>
                <category android:name="android.intent.category.DEFAULT"/>
            </intent-filter>"""

KIOSK_ACTIVITY = """package __PKG__

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import java.io.File
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** 🔒 Khóa máy cho bé: ghim app (lock task / "Ghim ứng dụng" của Android), mở Cài đặt cho bố mẹ. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vn.dmtlab/kiosk").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "lock" -> { if (!isLocked()) startLockTask(); result.success(true) }
                    "unlock" -> { if (isLocked()) stopLockTask(); result.success(true) }
                    "isLocked" -> result.success(isLocked())
                    "keepOn" -> {
                        // Đang làm bài thi: giữ màn hình sáng (máy tắt màn sau 5 phút không chạm)
                        if (call.argument<Boolean>("on") == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(true)
                    }
                    "isHome" -> result.success(isDefaultHome())
                    "openSettings" -> { open(Settings.ACTION_SETTINGS); result.success(true) }
                    "openHomeSettings" -> { open(Settings.ACTION_HOME_SETTINGS); result.success(true) }
                    "battery" -> {
                        val bm = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                        result.success(mapOf(
                            "level" to bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY),
                            "charging" to bm.isCharging))
                    }
                    "updatesDir" -> result.success(File(filesDir, "updates").apply { mkdirs() }.absolutePath)
                    "canInstall" -> result.success(packageManager.canRequestPackageInstalls())
                    "openInstallPermission" -> {
                        if (isLocked()) stopLockTask()
                        startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "installApk" -> {
                        // bỏ ghim trước (lúc ghim không mở được trình cài đặt), Android hỏi bố mẹ "Cài đặt?"
                        if (isLocked()) stopLockTask()
                        val f = File(call.argument<String>("path")!!)
                        val uri = FileProvider.getUriForFile(this, "$packageName.updates", f)
                        startActivity(Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION))
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("kiosk", e.message, null)
            }
        }
    }

    private fun open(action: String) = startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))

    private fun isLocked(): Boolean =
        (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).lockTaskModeState !=
            ActivityManager.LOCK_TASK_MODE_NONE

    private fun isDefaultHome(): Boolean {
        val i = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        return packageManager.resolveActivity(i, PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo?.packageName == packageName
    }
}
"""


UPDATE_PROVIDER = """
        <!-- Cập nhật từ xa: chia sẻ tệp APK đã tải (thư mục files/updates) cho trình cài đặt của Android -->
        <provider
            android:name="androidx.core.content.FileProvider"
            android:authorities="${applicationId}.updates"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/update_paths" />
        </provider>
"""


def patch_kiosk() -> None:
    """App làm được màn hình chính (HOME) + MainActivity có kênh 'vn.dmtlab/kiosk' để ghim/bỏ ghim,
    cài bản cập nhật (FileProvider), đọc pin."""
    f = ANDROID / "app" / "src" / "main" / "AndroidManifest.xml"
    s = f.read_text(encoding="utf-8")
    if "FileProvider" not in s:
        s = s.replace("</application>", UPDATE_PROVIDER + "    </application>", 1)
    xml = ANDROID / "app" / "src" / "main" / "res" / "xml" / "update_paths.xml"
    xml.parent.mkdir(parents=True, exist_ok=True)
    xml.write_text('<?xml version="1.0" encoding="utf-8"?>\n<paths>\n'
                   '    <files-path name="updates" path="updates/" />\n</paths>\n', encoding="utf-8")
    f.write_text(s, encoding="utf-8")
    if "android.intent.category.HOME" not in s:
        s, n = re.subn(r'(<category android:name="android.intent.category.LAUNCHER"\s*/>\s*</intent-filter>)',
                       lambda m: m.group(1) + HOME_FILTER, s, count=1)
        if n != 1:
            print("✘ Không tìm thấy intent-filter LAUNCHER để thêm HOME")
            sys.exit(1)
        f.write_text(s, encoding="utf-8")
    # FileProvider (androidx.core) phải có trong classpath của module app
    for name, line in (("build.gradle.kts", 'implementation("androidx.core:core:1.13.1")'),
                       ("build.gradle", "implementation 'androidx.core:core:1.13.1'")):
        g = ANDROID / "app" / name
        if g.exists():
            gs = g.read_text(encoding="utf-8")
            if "androidx.core:core:" not in gs:
                g.write_text(gs.rstrip() + "\n\ndependencies {\n    " + line + "\n}\n", encoding="utf-8")
            break
    kts = list((ANDROID / "app" / "src" / "main").rglob("MainActivity.kt"))
    if not kts:
        print("✘ Không thấy MainActivity.kt")
        sys.exit(1)
    for kt in kts:
        pkg = re.search(r"^package\s+([\w.]+)", kt.read_text(encoding="utf-8"), flags=re.M).group(1)
        kt.write_text(KIOSK_ACTIVITY.replace("__PKG__", pkg), encoding="utf-8")
        print(f"✔ {kt.relative_to(ROOT)}: kênh khóa máy (ghim app) + app làm màn hình chính")


def allow_http_everywhere() -> None:
    """--allow-http: bản build THỬ NGHIỆM gọi được backend qua http:// trong mạng nhà (kể cả bản release).
    Bản phát hành thật phải dùng HTTPS và KHÔNG dùng cờ này."""
    f = ANDROID / "app" / "src" / "main" / "AndroidManifest.xml"
    s = f.read_text(encoding="utf-8")
    if "usesCleartextTraffic" not in s:
        s = s.replace("<application", '<application\n        android:usesCleartextTraffic="true"', 1)
        f.write_text(s, encoding="utf-8")
    print(f"✔ {f.relative_to(ROOT)}: cho phép HTTP (chỉ dùng cho bản thử nghiệm)")


def patch_debug_manifest() -> None:
    f = ANDROID / "app" / "src" / "debug" / "AndroidManifest.xml"
    if not f.exists():
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text('<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n</manifest>\n',
                     encoding="utf-8")
    s = f.read_text(encoding="utf-8")
    if "usesCleartextTraffic" not in s:
        s = s.replace("</manifest>", '    <application android:usesCleartextTraffic="true" />\n</manifest>')
        f.write_text(s, encoding="utf-8")
    print(f"✔ {f.relative_to(ROOT)}: cho phép HTTP khi debug (backend trong mạng LAN)")


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if not ANDROID.exists():
        print("✘ Chưa có thư mục android/. Chạy: flutter create --org vn.dmtlab --project-name cu_to_mo --platforms android .")
        sys.exit(1)
    patch_gradle()
    patch_lint()
    patch_abi()
    patch_main_manifest()
    patch_kiosk()
    patch_debug_manifest()
    if "--allow-http" in sys.argv:
        allow_http_everywhere()
    print("Xong! Chạy: flutter run --dart-define=API_BASE_URL=http://<IP-máy-tính>:8080 --dart-define=APP_SECRET=<APP_SHARED_SECRET>")
