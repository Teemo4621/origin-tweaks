package dev.origintweaks.origin_tweaks;

interface IShellService {
    void destroy() = 16777114;

    boolean grantSecureSettings(String packageName) = 1;

    String installHelper(in ParcelFileDescriptor apk, long size) = 2;

    boolean grantUsageStats(String packageName) = 3;

    boolean whitelistDoze(String packageName) = 4;

    String setFixedPerformance(boolean enabled) = 5;

    boolean allowNotificationListener(String component) = 6;

    boolean startActivity(String component) = 7;

    boolean setDnd(boolean on) = 8;
}
