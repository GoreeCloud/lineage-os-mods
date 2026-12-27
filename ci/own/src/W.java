package com.goreecloud.switchproof;
import android.app.PendingIntent; import android.content.Intent; import android.service.quickaccesswallet.*; import java.util.*;
/** Android asks the wallet app what a double press opens. */
public class W extends QuickAccessWalletService {
  public void onWalletCardsRequested(GetWalletCardsRequest q, GetWalletCardsCallback c) { c.onSuccess(new GetWalletCardsResponse(new ArrayList<>(), 0)); }
  public void onWalletDismissed() {} public void onWalletCardSelected(SelectWalletCardRequest r) {}
  public PendingIntent getGestureTargetActivityPendingIntent() { G.log("asked for the double press page"); return PendingIntent.getActivity(this, 5, new Intent(this, V.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE); }
}
