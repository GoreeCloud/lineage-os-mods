package com.goreecloud.shadeproof;
import android.app.*; import android.content.*; import android.os.*; import android.provider.Settings; import android.widget.*;
/** Own settings page: changes some settings itself and opens Android's page for others. */
public class S extends Activity {
  interface T { Object run() throws Throwable; }
  void t(String n, T x) { try { K.log("setting " + n + ": " + x.run()); } catch (Throwable e) { Throwable c = e.getCause() != null ? e.getCause() : e; K.log("setting " + n + ": FAILED " + String.valueOf(c.getMessage()).split("\n")[0]); } }
  protected void onCreate(Bundle b) { super.onCreate(b); TextView v = new TextView(this); v.setText("OWN SETTINGS"); v.setTextSize(40); v.setPadding(60, 200, 0, 0); setContentView(v); K.log("own settings opened"); new Thread(this::all).start(); }
  void all() { ContentResolver r = getContentResolver();
    t("screen timeout", () -> { Settings.System.putInt(r, "screen_off_timeout", 120000); return Settings.System.getInt(r, "screen_off_timeout"); });
    t("text size", () -> { Settings.System.putFloat(r, "font_scale", 1.15f); float f = Settings.System.getFloat(r, "font_scale"); Settings.System.putFloat(r, "font_scale", 1f); return f; });
    t("location", () -> { Settings.Secure.putInt(r, "location_mode", 0); int f = Settings.Secure.getInt(r, "location_mode"); Settings.Secure.putInt(r, "location_mode", 3); return f == 0; });
    t("private DNS", () -> { Settings.Global.putString(r, "private_dns_mode", "off"); return Settings.Global.getString(r, "private_dns_mode"); });
    t("battery saver", () -> getSystemService(PowerManager.class).getClass().getMethod("setPowerSaveModeEnabled", boolean.class).invoke(getSystemService(PowerManager.class), true));
    t("color theme", () -> { Settings.Secure.putString(r, "theme_customization_overlay_packages", "{}"); return "written"; });
    t("time zone", () -> { AlarmManager a = getSystemService(AlarmManager.class); String z = java.util.TimeZone.getDefault().getID(); a.setTimeZone("America/Chicago"); return z + " -> " + java.util.TimeZone.getDefault().getID(); });
    t("mute notifications of an app", () -> { Object o = getSystemService(NotificationManager.class); Object n = o.getClass().getMethod("getService").invoke(null); return n.getClass().getMethod("areNotificationsEnabledForPackage", String.class, int.class).invoke(n, "com.android.settings", 1000); });
    t("saved Wi-Fi networks", () -> getSystemService(android.net.wifi.WifiManager.class).getConfiguredNetworks().size());
    t("app list", () -> getPackageManager().getInstalledApplications(0).size());
    t("hide the icon of Android's settings", () -> { Intent i = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage("com.android.settings"); java.util.List<android.content.pm.ResolveInfo> l = getPackageManager().queryIntentActivities(i, 0); ComponentName c = new ComponentName("com.android.settings", l.get(0).activityInfo.name); getPackageManager().setComponentEnabledSetting(c, 2, 1); int n = getPackageManager().queryIntentActivities(i, 0).size(); getPackageManager().setComponentEnabledSetting(c, 0, 1); return l.size() + " -> " + n; });
    for (String a : new String[]{"WIFI_SETTINGS", "SECURITY_SETTINGS", "APPLICATION_SETTINGS", "PRIVACY_SETTINGS", "SYNC_SETTINGS", "BIOMETRIC_ENROLL", "DISPLAY_SETTINGS", "SYSTEM_UPDATE_SETTINGS"}) t("Android's page " + a, () -> getPackageManager().resolveActivity(new Intent("android.settings." + a), 0) != null ? "there" : "missing");
    t("done", () -> "end"); }
}
