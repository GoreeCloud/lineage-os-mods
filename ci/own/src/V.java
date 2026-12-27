package com.goreecloud.switchproof;
import android.app.Activity; import android.os.Bundle; import android.widget.TextView;
public class V extends Activity { protected void onCreate(Bundle b) { super.onCreate(b); TextView t = new TextView(this); t.setText("\n\n\n   Listening..."); t.setTextSize(30); t.setTextColor(-1); t.setBackgroundColor(0xff543de0); setContentView(t); } protected void onResume() { super.onResume(); G.log("assistant shown, locked=" + getSystemService(android.app.KeyguardManager.class).isKeyguardLocked()); } }
