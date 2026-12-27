package com.goreecloud.shadeproof;
import android.service.notification.*;
public class L extends NotificationListenerService {
  static L me;
  public void onListenerConnected() { me = this; android.util.Log.i("GCPROOF", "listener connected, sees " + getActiveNotifications().length); }
}
