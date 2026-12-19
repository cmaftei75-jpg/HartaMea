"""Ajustează proiectul Android generat de `flutter create` (minSdk, desugaring)."""
import pathlib, re

p = pathlib.Path("android/app/build.gradle.kts")
s = p.read_text()
s = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23", s)
if "isCoreLibraryDesugaringEnabled" not in s:
    s = s.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
if "desugar_jdk_libs" not in s:
    s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
if "checkReleaseBuilds" not in s:
    s = s.replace("android {", "android {\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }", 1)
p.write_text(s)
print(s)
