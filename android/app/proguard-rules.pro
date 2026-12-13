# On-device text reading (photo doubts) bundles only the Latin-script model.
# The other scripts are optional, so tell the release build not to expect them.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
