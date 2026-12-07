-keepattributes *Annotation*, InnerClasses
-keepclassmembers class com.texthyper.app.** {
    *** Companion;
}
-keepclasseswithmembers class com.texthyper.app.** {
    kotlinx.serialization.KSerializer serializer(...);
}
