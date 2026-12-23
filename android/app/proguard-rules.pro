# Razorpay Checkout (M22), from Razorpay's Flutter docs. Release builds are
# shrunk, and Flutter's Gradle plugin picks this file up by name.
-keepattributes *Annotation*
-dontwarn com.razorpay.**
-keep class com.razorpay.** {*;}
-optimizations !method/inlining/
-keepclasseswithmembers class * {
  public void onPayment*(...);
}
