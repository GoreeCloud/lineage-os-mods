package com.goreecloud.shadeproof;
import android.app.*; import android.os.*; import android.view.*; import android.widget.*;
/** Own lock page. It lies on top of Android's lock and only Android can open the lock. */
public class K extends Activity {
  static K me; float y;
  protected void onCreate(Bundle b) { super.onCreate(b); me = this; setShowWhenLocked(true); getWindow().setDecorFitsSystemWindows(false);
    LinearLayout l = new LinearLayout(this); l.setOrientation(1); l.setGravity(Gravity.CENTER); l.setBackgroundColor(0xff174ea6);
    for (String s : new String[]{"10:48", "OWN LOCK PAGE", "Swipe up to unlock"}) { TextView v = new TextView(this); v.setText(s); v.setTextColor(-1); v.setTextSize(s.length() == 5 ? 90 : 24); v.setGravity(17); l.addView(v); }
    l.setOnTouchListener((v, e) -> { if (e.getAction() == 0) y = e.getRawY(); if (e.getAction() == 1 && y - e.getRawY() > 200) ask(); return true; }); setContentView(l);
    log("own lock page shown, phone locked: " + getSystemService(KeyguardManager.class).isDeviceLocked()); }
  void ask() { getSystemService(KeyguardManager.class).requestDismissKeyguard(this, new KeyguardManager.KeyguardDismissCallback() { public void onDismissSucceeded() { log("unlocked by Android"); finish(); } public void onDismissCancelled() { log("still locked"); } public void onDismissError() { log("dismiss error"); } }); }
  static void log(String s) { android.util.Log.i("GCPROOF", s); }
}
