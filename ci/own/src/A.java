package com.goreecloud.shadeproof;
import android.accessibilityservice.AccessibilityService;
import android.app.*; import android.content.*; import android.graphics.*; import android.os.*; import android.provider.Settings;
import android.service.notification.StatusBarNotification; import android.view.*; import android.view.accessibility.AccessibilityEvent; import android.widget.*;
public class A extends AccessibilityService {
  WindowManager wm; View panel; float y0; Handler h = new Handler(Looper.getMainLooper());
  interface T { Object run() throws Throwable; }
  void t(String n, T x) { try { android.util.Log.i("GCPROOF", n + ": " + x.run()); } catch (Throwable e) { Throwable c = e.getCause() != null ? e.getCause() : e; android.util.Log.i("GCPROOF", n + ": FAILED " + c.getClass().getSimpleName() + " " + String.valueOf(c.getMessage()).split("\n")[0]); } }
  static Object call(Object o, String m, Class<?>[] p, Object... a) throws Throwable { return o.getClass().getMethod(m, p).invoke(o, a); }
  public void onAccessibilityEvent(AccessibilityEvent e) {} public void onInterrupt() {}
  WindowManager.LayoutParams lp(int height, int flags) { WindowManager.LayoutParams p = new WindowManager.LayoutParams(-1, height, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, flags | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS, PixelFormat.TRANSLUCENT); p.gravity = Gravity.TOP; p.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS; p.setFitInsetsTypes(0); return p; }
  protected void onServiceConnected() {
    wm = getSystemService(WindowManager.class);
    t("turn Android's shade off", () -> { Object s = getSystemService("statusbar"); call(s, "disable", new Class<?>[]{int.class}, 0x00010000 | 0x00020000 | 0x00100000 | 0x00800000); return "accepted"; });
    TextView strip = new TextView(this); strip.setText("   6:42   GoreeCloud                     84 %"); strip.setTextColor(-1); strip.setTextSize(15); strip.setGravity(16); strip.setBackgroundColor(0xff17133f); float[] y = {0};
    strip.setOnTouchListener((v, e) -> { if (e.getAction() != MotionEvent.ACTION_MOVE) android.util.Log.i("GCPROOF", "strip touched " + MotionEvent.actionToString(e.getAction()) + " at " + e.getRawY()); if (e.getAction() == MotionEvent.ACTION_DOWN) y[0] = e.getRawY(); if ((e.getAction() == MotionEvent.ACTION_MOVE || e.getAction() == MotionEvent.ACTION_CANCEL) && e.getRawY() - y[0] > 24) show(); return true; });
    t("own strip over the status bar", () -> { wm.addView(strip, lp(100, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE)); return "added"; }); h.postDelayed(() -> android.util.Log.i("GCPROOF", "strip on screen: " + strip.isAttachedToWindow() + " " + strip.isShown() + " " + strip.getWidth() + "x" + strip.getHeight()), 3000);
    registerReceiver(new BroadcastReceiver() { public void onReceive(Context c, Intent i) { if (getSystemService(KeyguardManager.class).isDeviceSecure()) t("own lock page started when the screen went off", () -> { startActivity(new Intent(A.this, K.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_NO_ANIMATION)); return "asked"; }); } }, new IntentFilter(Intent.ACTION_SCREEN_OFF));
  }
  void show() {
    if (panel != null) return;
    LinearLayout l = new LinearLayout(this); l.setOrientation(1); l.setPadding(60, 160, 60, 60); l.setBackgroundColor(0xff17133f);
    line(l, "GoreeCloud shade", 60); int n = 0;
    try { for (StatusBarNotification s : L.me.getActiveNotifications()) { Notification x = s.getNotification(); line(l, x.extras.getCharSequence("android.title") + " | " + x.extras.getCharSequence("android.text"), 34); n++; if (x.actions != null) for (Notification.Action a : x.actions) line(l, "   button: " + a.title + (a.getRemoteInputs() != null ? " (reply)" : ""), 30); } } catch (Throwable e) { line(l, String.valueOf(e), 30); }
    l.setOnTouchListener((v, e) -> { if (e.getAction() == MotionEvent.ACTION_DOWN) y0 = e.getRawY(); if (e.getAction() == MotionEvent.ACTION_UP && y0 - e.getRawY() > 200) { wm.removeView(panel); panel = null; t("closed by a swipe up", () -> "yes"); } return true; }); int k = n; long t0 = SystemClock.uptimeMillis(); t("own shade opened by a swipe", () -> { wm.addView(l, lp(-1, 0)); panel = l; return k + " notifications shown, window ready in " + (SystemClock.uptimeMillis() - t0) + " ms"; });
  }
  void line(LinearLayout l, String s, int size) { TextView v = new TextView(this); v.setText(s); v.setTextColor(-1); v.setTextSize(0, size); v.setPadding(0, 14, 0, 14); l.addView(v); }
  void tests() {
    Context c = this;
    t("permissions missing", () -> { StringBuilder b = new StringBuilder(); PackageInfoHolder.each(c, b); return b.length() == 0 ? "none" : b; });
    android.net.wifi.WifiManager w = getSystemService(android.net.wifi.WifiManager.class);
    t("Wi-Fi off", () -> w.setWifiEnabled(false)); SystemClock.sleep(3000); t("Wi-Fi state after off", () -> w.isWifiEnabled()); t("Wi-Fi on", () -> w.setWifiEnabled(true)); SystemClock.sleep(3000); t("Wi-Fi state after on", () -> w.isWifiEnabled());
    android.bluetooth.BluetoothAdapter b = getSystemService(android.bluetooth.BluetoothManager.class).getAdapter();
    t("Bluetooth state", () -> b.isEnabled()); t("Bluetooth off", () -> b.disable()); SystemClock.sleep(3000); t("Bluetooth after off", () -> b.isEnabled()); t("Bluetooth on", () -> b.enable()); SystemClock.sleep(3000); t("Bluetooth after on", () -> b.isEnabled());
    android.telephony.TelephonyManager m = getSystemService(android.telephony.TelephonyManager.class);
    t("mobile data off", () -> { m.setDataEnabled(false); SystemClock.sleep(1500); return m.isDataEnabled(); }); t("mobile data on", () -> { m.setDataEnabled(true); SystemClock.sleep(1500); return m.isDataEnabled(); });
    t("airplane mode", () -> { Object cm = getSystemService("connectivity"); call(cm, "setAirplaneMode", new Class<?>[]{boolean.class}, true); SystemClock.sleep(2500); int on = Settings.Global.getInt(getContentResolver(), "airplane_mode_on", 0); call(cm, "setAirplaneMode", new Class<?>[]{boolean.class}, false); return "on=" + on; });
    t("dark theme", () -> { UiModeManager u = getSystemService(UiModeManager.class); u.setNightMode(UiModeManager.MODE_NIGHT_YES); SystemClock.sleep(800); int r = u.getNightMode(); u.setNightMode(UiModeManager.MODE_NIGHT_NO); return r == 2; });
    t("brightness", () -> { Settings.System.putInt(getContentResolver(), "screen_brightness", 77); return Settings.System.getInt(getContentResolver(), "screen_brightness", 0); });
    t("auto-rotate", () -> Settings.System.putInt(getContentResolver(), "accelerometer_rotation", 1));
    t("do not disturb", () -> { L.me.requestInterruptionFilter(2); SystemClock.sleep(800); int f = L.me.getCurrentInterruptionFilter(); L.me.requestInterruptionFilter(1); return "filter " + f; });
    t("media sessions", () -> getSystemService(android.media.session.MediaSessionManager.class).getActiveSessions(new ComponentName(c, L.class)).size());
    t("volume", () -> { android.media.AudioManager a = getSystemService(android.media.AudioManager.class); a.setStreamVolume(3, 7, 0); return a.getStreamVolume(3); });
    t("flashlight", () -> { android.hardware.camera2.CameraManager q = getSystemService(android.hardware.camera2.CameraManager.class); for (String i : q.getCameraIdList()) if (Boolean.TRUE.equals(q.getCameraCharacteristics(i).get(android.hardware.camera2.CameraCharacteristics.FLASH_INFO_AVAILABLE))) { q.setTorchMode(i, true); q.setTorchMode(i, false); return "works"; } return "no light here"; });
    t("snooze and dismiss", () -> { StatusBarNotification[] s = L.me.getActiveNotifications(); int d = 0; StringBuilder w2 = new StringBuilder(); for (StatusBarNotification x : s) w2.append(x.isClearable() ? 'c' : 'f'); android.util.Log.i("GCPROOF", "clearable or fixed: " + w2); for (StatusBarNotification x : s) if (x.isClearable() && d++ == 0) L.me.cancelNotification(x.getKey()); SystemClock.sleep(800); return s.length + " -> " + L.me.getActiveNotifications().length; });
    t("done", () -> "end");
  }
  static class PackageInfoHolder { static void each(Context c, StringBuilder b) throws Throwable { android.content.pm.PackageInfo p = c.getPackageManager().getPackageInfo(c.getPackageName(), 4096); for (int i = 0; i < p.requestedPermissions.length; i++) if ((p.requestedPermissionsFlags[i] & 2) == 0) b.append(p.requestedPermissions[i].replace("android.permission.", "")).append(' '); } }
}
