package com.goreecloud.switchproof;
import android.app.Activity; import android.os.Bundle; import android.widget.TextView;
public class H extends Activity { protected void onCreate(Bundle b) { super.onCreate(b); TextView t = new TextView(this); t.setText("\n\n\n   Own home"); t.setTextSize(30); t.setBackgroundColor(0xffece6ff); setContentView(t); } protected void onResume() { super.onResume(); G.log("home shown"); } }
