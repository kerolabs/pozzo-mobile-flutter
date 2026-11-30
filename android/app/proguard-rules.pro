# ML Kit text recognition refers to the recognizers of Chinese, Devanagari, Japanese and Korean, which
# are separate libraries the app does not include: it only reads Latin text from receipts. Without
# these rules R8 stops the release build on the missing classes.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
