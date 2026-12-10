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

    /** [what] is one of the fixed switches in ShellUserService.SWITCHES. */
    boolean setSwitch(String what, boolean on) = 8;

    boolean setBrightness(int percent) = 9;

    /** Brightness slider position in percent, or -1. */
    int getBrightness() = 10;

    boolean forceStop(String packageName) = 11;

    /** SSID of the connected Wi-Fi network, or null. */
    String wifiSsid() = 12;

    List<String> wifiNetworks() = 13;

    boolean setVolume(int stream, int index) = 14;
}
