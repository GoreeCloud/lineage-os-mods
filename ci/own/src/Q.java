package com.goreecloud.switchproof;
import android.app.Service; import android.content.Intent; import android.os.*;
/** Android's system interface looks for this service of the switcher. It only writes down what is asked. */
public class Q extends Service { public IBinder onBind(Intent i) { G.log("system interface connected"); return new Binder() { protected boolean onTransact(int c, Parcel d, Parcel r, int f) throws RemoteException { G.log("asked " + c + " by " + getCallingUid()); if (c == INTERFACE_TRANSACTION) return super.onTransact(c, d, r, f); if (r != null) r.writeNoException(); return true; } }; } }
