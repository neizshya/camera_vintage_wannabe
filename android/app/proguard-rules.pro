# Keep camera_android_camerax classes/fields accessed via reflection for PRO mode
# (manual ISO, Shutter Speed, and Manual Focus via Camera2CameraControl interop).
-keep class io.flutter.plugins.camerax.CameraAndroidCameraxPlugin {
    io.flutter.plugins.camerax.ProxyApiRegistrar proxyApiRegistrar;
}
-keep class io.flutter.plugins.camerax.ProxyApiRegistrar {
    public *;
}
-keep class io.flutter.plugins.camerax.CameraXLibraryPigeonProxyApiRegistrar {
    public io.flutter.plugins.camerax.CameraXLibraryPigeonInstanceManager getInstanceManager();
}
-keep class io.flutter.plugins.camerax.CameraXLibraryPigeonInstanceManager {
    private java.util.HashMap strongInstances;
    private java.util.HashMap weakInstances;
}
