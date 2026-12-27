package com.goreecloud.switchproof;
import android.accessibilityservice.AccessibilityService; import android.content.*; import android.graphics.*; import android.os.*; import android.view.*; import android.view.accessibility.AccessibilityEvent;
/** A strip at the bottom: up is home, up and hold is the own switcher. */
public class G extends AccessibilityService {
  static void log(String s) { android.util.Log.i("GCPROOF", s); }
  public void onAccessibilityEvent(AccessibilityEvent e) {} public void onInterrupt() {}
  protected void onServiceConnected() {
    WindowManager wm = getSystemService(WindowManager.class); Handler h = new Handler(Looper.getMainLooper()); View v = new View(this); float[] y = {0}; boolean[] held = {false};
    Runnable hold = () -> { held[0] = true; log("hold: own switcher"); startActivity(new Intent(this, R.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); };
    v.setOnTouchListener((w, e) -> { int a = e.getActionMasked(); if (a != MotionEvent.ACTION_MOVE) log("bottom touched " + MotionEvent.actionToString(a));
      if (a == MotionEvent.ACTION_DOWN) { y[0] = e.getRawY(); held[0] = false; }
      if (a == MotionEvent.ACTION_MOVE && y[0] - e.getRawY() > 150 && !held[0]) { h.removeCallbacks(hold); h.postDelayed(hold, 250); }
      if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_CANCEL) { h.removeCallbacks(hold); if (!held[0] && y[0] - e.getRawY() > 150) log("up: home " + performGlobalAction(GLOBAL_ACTION_HOME)); }
      return true; });
    WindowManager.LayoutParams p = new WindowManager.LayoutParams(-1, 70, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS, PixelFormat.TRANSLUCENT); p.gravity = Gravity.BOTTOM; p.setFitInsetsTypes(0); wm.addView(v, p); log("bottom strip added");
  }
}
