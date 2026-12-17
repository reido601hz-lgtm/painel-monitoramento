package com.brok.painelkiosk;

import android.app.Activity;
import android.os.Bundle;
import android.util.Log;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

/**
 * Painel BROK no tablet: uma tela cheia com um WebView so'.
 *
 * Mudanca em relacao ao app antigo (2026-12-14): em vez de abrir direto o endereco do PC (e ficar na
 * pagina de erro do WebView se o PC estivesse desligado), abre a pagina local assets/inicio.html. Ela
 * mostra o relogio, testa o PC a cada poucos segundos e entra no painel quando ele responde. Se uma
 * pagina do PC falhar depois (rede caiu no meio do carregamento), volta para a pagina local.
 *
 * O resto e' igual ao app antigo (ids de layout e de view fixos porque o manifest, o layout e o
 * resources.arsc vieram dele sem mudar): sem titulo, tela cheia, tela sempre ligada, botao Voltar
 * desligado, WebView com JavaScript e DOM storage, ponte JS "PainelKiosk.log".
 */
public class MainActivity extends Activity {

    static final String TAG = "PainelKiosk";

    /** Pagina local dentro do APK. O endereco do PC fica so' la (inicio.html). */
    static final String INICIO = "file:///android_asset/inicio.html";

    /** ids do app antigo: R.layout.activity_main e R.id.webview. */
    private static final int LAYOUT_ACTIVITY_MAIN = 0x7f020000;
    private static final int ID_WEBVIEW = 0x7f040000;

    private WebView webView;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        requestWindowFeature(1); // FEATURE_NO_TITLE
        getWindow().setFlags(1024, 1024); // FLAG_FULLSCREEN
        getWindow().addFlags(128); // FLAG_KEEP_SCREEN_ON
        setContentView(LAYOUT_ACTIVITY_MAIN);
        webView = (WebView) findViewById(ID_WEBVIEW);
        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setUseWideViewPort(true);
        s.setCacheMode(WebSettings.LOAD_DEFAULT);
        webView.setInitialScale(100);
        webView.addJavascriptInterface(new JsBridge(), TAG);
        webView.setWebViewClient(new Cliente());
        webView.loadUrl(INICIO);
    }

    @Override
    protected void onResume() {
        super.onResume();
        // como no app antigo: toda vez que o app volta ao primeiro plano a pagina recarrega
        webView.loadUrl(INICIO);
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) {
            // LAYOUT_STABLE | LAYOUT_HIDE_NAVIGATION | LAYOUT_FULLSCREEN | HIDE_NAVIGATION | FULLSCREEN
            webView.setSystemUiVisibility(1798);
        }
    }

    @Override
    public void onBackPressed() {
        // o botao Voltar nao faz nada (kiosque)
    }

    /** Segue os links dentro do proprio WebView e, se uma pagina do PC falhar, volta para a local. */
    private class Cliente extends WebViewClient {
        @Override
        public boolean shouldOverrideUrlLoading(WebView view, String url) {
            view.loadUrl(url);
            return true;
        }

        @Override
        public void onReceivedError(WebView view, int errorCode, String description, String failingUrl) {
            Log.i(TAG, "erro " + errorCode + " (" + description + ") em " + failingUrl);
            if (failingUrl != null && !failingUrl.startsWith("file:")) {
                view.loadUrl(INICIO);
            }
        }
    }

    /** Ponte JS -> logcat: window.PainelKiosk.log("texto"). */
    private class JsBridge {
        @SuppressWarnings("unused")
        public void log(String mensagem) {
            Log.i(TAG, "JS: " + mensagem);
        }
    }
}
