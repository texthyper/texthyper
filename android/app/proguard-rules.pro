-keepattributes *Annotation*, InnerClasses
-keepclassmembers class com.texthyper.app.** {
    *** Companion;
}
-keepclasseswithmembers class com.texthyper.app.** {
    kotlinx.serialization.KSerializer serializer(...);
}

# Play's in-app review library refers to this annotation without shipping it.
-dontwarn com.google.android.gms.common.annotation.NoNullnessRewrite
