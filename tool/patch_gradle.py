"""Apply Neatly's settings to Flutter's freshly generated android/app/build.gradle.kts."""
import re
import sys

path = sys.argv[1]
s = open(path).read()

def must(cond, what):
    if not cond:
        sys.exit(f"patch_gradle: could not apply '{what}' - template changed:\n{s}")

# 1. imports + key.properties loading
s = "import java.io.FileInputStream\nimport java.util.Properties\n\n" + s
must("android {" in s, "android block")
s = s.replace("android {", '''val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {''', 1)

# 2. ids
s = re.sub(r'namespace\s*=\s*"[^"]*"', 'namespace = "com.growwww.neatly"', s)
s = re.sub(r'applicationId\s*=\s*"[^"]*"', 'applicationId = "com.growwww.neatly"', s)

# 3. minSdk 26 (StorageStatsManager, adaptive icons)
s, n = re.subn(r'minSdk\s*=\s*[^\n]+', 'minSdk = 26', s)
must(n == 1, "minSdk")

# 4. core library desugaring (needed by flutter_local_notifications)
s, n = re.subn(r'compileOptions\s*\{', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', s, count=1)
must(n == 1, "compileOptions")

# 5. release signing from key.properties, debug key as fallback
s, n = re.subn(r"\n([ \t]*)buildTypes\s*\{", r'''
\1signingConfigs {
\1    create("release") {
\1        if (keystorePropertiesFile.exists()) {
\1            keyAlias = keystoreProperties["keyAlias"] as String
\1            keyPassword = keystoreProperties["keyPassword"] as String
\1            storeFile = file(keystoreProperties["storeFile"] as String)
\1            storePassword = keystoreProperties["storePassword"] as String
\1        }
\1    }
\1}

\1buildTypes {''', s, count=1)
must(n == 1, "buildTypes")
s, n = re.subn(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
               'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") else signingConfigs.getByName("debug")', s, count=1)
must(n == 1, "release signingConfig")

# 6. desugaring library
s += '''
dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
'''
open(path, "w").write(s)
print("patch_gradle: OK")
