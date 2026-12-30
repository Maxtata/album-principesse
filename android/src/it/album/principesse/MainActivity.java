package it.album.principesse;

import android.Manifest;
import android.app.Activity;
import android.content.ContentValues;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.MediaStore;
import android.speech.tts.TextToSpeech;
import android.util.Base64;
import android.view.View;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.util.Locale;

/** Mostra l'album contenuto nell'app. Ogni richiesta e' servita dai file interni. */
public class MainActivity extends Activity {
    private static final String HOST = "album.principesse.invalid";
    private WebView web;
    private TextToSpeech voce;
    private volatile boolean vocePronta;
    private long indietro;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        web = new WebView(this);
        web.setBackgroundColor(0xfff884b0);
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setTextZoom(100);
        web.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                if ("blob".equals(u.getScheme()) || "data".equals(u.getScheme())) return null;
                String p = u.getPath() == null || u.getPath().length() < 2 ? "index.html" : u.getPath().substring(1);
                try {
                    if (!HOST.equals(u.getHost())) throw new IOException();
                    String t = p.endsWith(".html") ? "text/html" : p.endsWith(".png") ? "image/png" : "application/json";
                    return new WebResourceResponse(t, p.endsWith(".png") ? null : "utf-8", getAssets().open(p));
                } catch (IOException e) {
                    return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", null, new ByteArrayInputStream(new byte[0]));
                }
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                return !HOST.equals(r.getUrl().getHost());
            }
        });
        web.addJavascriptInterface(new Ponte(), "Album");
        setContentView(web);
        web.loadUrl("https://" + HOST + "/index.html");
        voce = new TextToSpeech(this, stato -> {
            if (stato == TextToSpeech.SUCCESS && voce != null) {
                int r = voce.setLanguage(Locale.ITALIAN);
                voce.setPitch(1.3f);
                vocePronta = r >= TextToSpeech.LANG_AVAILABLE;
            }
        });
    }

    /** Funzioni richiamate dalla pagina. */
    private class Ponte {
        @JavascriptInterface
        public void parla(String testo) {
            if (vocePronta) voce.speak(testo, TextToSpeech.QUEUE_FLUSH, null, "bravissima");
        }

        @JavascriptInterface
        public boolean salva(String base64, String nome) {
            if (Build.VERSION.SDK_INT < 29
                    && checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                runOnUiThread(() -> requestPermissions(new String[] {Manifest.permission.WRITE_EXTERNAL_STORAGE}, 1));
                return false;
            }
            boolean ok = false;
            try {
                byte[] dati = Base64.decode(base64, Base64.DEFAULT);
                if (Build.VERSION.SDK_INT >= 29) {
                    ContentValues c = new ContentValues();
                    c.put(MediaStore.Images.Media.DISPLAY_NAME, nome);
                    c.put(MediaStore.Images.Media.MIME_TYPE, "image/png");
                    c.put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Principesse");
                    Uri u = getContentResolver().insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, c);
                    try (OutputStream o = getContentResolver().openOutputStream(u)) {
                        o.write(dati);
                    }
                    ok = true;
                } else {
                    Bitmap m = BitmapFactory.decodeByteArray(dati, 0, dati.length);
                    ok = MediaStore.Images.Media.insertImage(getContentResolver(), m, nome, null) != null;
                }
            } catch (Exception e) {
                android.util.Log.e("Album", "salvataggio non riuscito", e);
            }
            String t = ok ? "Disegno salvato nella Galleria" : "Non riesco a salvare il disegno";
            runOnUiThread(() -> Toast.makeText(MainActivity.this, t, Toast.LENGTH_LONG).show());
            return ok;
        }
    }

    @Override
    public void onWindowFocusChanged(boolean attiva) {
        super.onWindowFocusChanged(attiva);
        if (attiva) getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
    }

    @Override
    public void onBackPressed() {
        // Dentro un gioco torna alla schermata iniziale; da li' chiede conferma e poi esce.
        web.evaluateJavascript("!!(window.indietro&&indietro())", r -> { if (!"true".equals(r)) esci(); });
    }

    private void esci() {
        long ora = System.currentTimeMillis();
        if (ora - indietro < 2500) {
            moveTaskToBack(true);
        } else {
            indietro = ora;
            Toast.makeText(this, "Premi ancora per uscire", Toast.LENGTH_SHORT).show();
        }
    }

    @Override
    protected void onPause() { super.onPause(); web.onPause(); }

    @Override
    protected void onResume() { super.onResume(); web.onResume(); }

    @Override
    protected void onDestroy() {
        if (voce != null) voce.shutdown();
        web.destroy();
        super.onDestroy();
    }
}
