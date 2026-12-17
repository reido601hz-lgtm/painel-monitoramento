package com.brok.painelkiosk;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Abre o app quando o tablet termina de ligar (alem de ele ser o launcher padrao). */
public class BootReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        if ("android.intent.action.BOOT_COMPLETED".equals(intent.getAction())) {
            Intent abrir = new Intent(context, MainActivity.class);
            abrir.addFlags(0x10000000); // FLAG_ACTIVITY_NEW_TASK
            context.startActivity(abrir);
        }
    }
}
