package tj.sandstorm.game;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.PermissionRequest;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.net.Uri;
import androidx.webkit.WebViewAssetLoader;
import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.util.Collections;

/** Offline Canvas host with pre-rendered model atlases; optional bounded NDK computation bridge. */
public final class MainActivity extends Activity {
    private static final String ROOT = "https://appassets.androidplatform.net/assets/game/";
    private WebView view;

    private static boolean isLocal(Uri uri) {
        return "https".equals(uri.getScheme()) && "appassets.androidplatform.net".equals(uri.getHost())
            && uri.getPort() == -1 && uri.getPath() != null && uri.getPath().startsWith("/assets/game/");
    }
    private static WebResourceResponse blocked() {
        return new WebResourceResponse("text/plain", "UTF-8", 403, "Blocked", Collections.emptyMap(),
            new ByteArrayInputStream("External resources are disabled".getBytes(StandardCharsets.UTF_8)));
    }
    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        view = new WebView(this);
        view.setBackgroundColor(0xff091523);
        view.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, true);
        WebView.setWebContentsDebuggingEnabled(BuildConfig.DEBUG);
        final WebSettings settings = view.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        settings.setSupportMultipleWindows(false);
        settings.setBlockNetworkLoads(true);
        settings.setMediaPlaybackRequiresUserGesture(false);
        final WebViewAssetLoader loader = new WebViewAssetLoader.Builder()
            .addPathHandler("/assets/", new WebViewAssetLoader.AssetsPathHandler(this)).build();
        view.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView web, WebResourceRequest request) {
                // Keep the bridge away from all untrusted pages, including external links.
                return !isLocal(request.getUrl());
            }
            @Override public WebResourceResponse shouldInterceptRequest(WebView web, WebResourceRequest request) {
                if (!"GET".equals(request.getMethod()) || !isLocal(request.getUrl())) return blocked();
                WebResourceResponse response = loader.shouldInterceptRequest(request.getUrl());
                if (response == null) return blocked();
                response.setResponseHeaders(Collections.singletonMap("Content-Security-Policy",
                    "default-src 'self' data: blob:; script-src 'self'; style-src 'self' 'unsafe-inline'; "
                    + "img-src 'self' data: blob:; connect-src 'self' data: blob:; frame-src 'none'; object-src 'none'"));
                return response;
            }
        });
        view.setWebChromeClient(new WebChromeClient() {
            @Override public void onPermissionRequest(PermissionRequest request) { request.deny(); }
        });
        view.setDownloadListener((url, agent, disposition, mime, length) -> { /* no external downloads */ });
        view.addJavascriptInterface(new NativeBridge(), "AndroidRTS");
        setContentView(view);
        hideSystemUI();
        view.loadUrl(ROOT + "index.html");
    }
    @SuppressWarnings("deprecation")
    private void hideSystemUI() {
        if (Build.VERSION.SDK_INT >= 30) {
            getWindow().setDecorFitsSystemWindows(false);
            WindowInsetsController c = getWindow().getInsetsController();
            if (c != null) { c.hide(WindowInsets.Type.systemBars()); c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE); }
        } else {
            getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                | View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
        }
    }
    @Override public void onWindowFocusChanged(boolean focus) { super.onWindowFocusChanged(focus); if (focus) hideSystemUI(); }
    @Override protected void onPause() {
        if (view != null) {
            view.evaluateJavascript("if(typeof G!=='undefined'&&G.running){G.paused=true;}", null);
            view.onPause(); view.pauseTimers();
        }
        super.onPause();
    }
    @Override protected void onResume() { super.onResume(); if (view != null) { view.onResume(); view.resumeTimers(); } }
    @Override protected void onDestroy() {
        if (view != null) { view.removeJavascriptInterface("AndroidRTS"); view.stopLoading(); view.destroy(); view = null; }
        super.onDestroy();
    }
    @SuppressWarnings("deprecation")
    @Override public void onBackPressed() {
        if (view != null) view.evaluateJavascript("if(typeof G!=='undefined'){G.paused=true;G.running=false;document.getElementById('menu').classList.remove('hidden');}", null);
        else super.onBackPressed();
    }
}
