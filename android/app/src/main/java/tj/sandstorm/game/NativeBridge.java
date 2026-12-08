package tj.sandstorm.game;

import android.webkit.JavascriptInterface;

/** Only pure, bounded computation is exposed. No filesystem, network or platform APIs. */
public final class NativeBridge {
    private static final boolean AVAILABLE;
    static {
        boolean loaded;
        try { System.loadLibrary("sandstorm_core"); loaded = true; }
        catch (UnsatisfiedLinkError error) { loaded = false; }
        AVAILABLE = loaded;
    }
    @JavascriptInterface public boolean isAvailable() { return AVAILABLE; }
    @JavascriptInterface public String separate(String packed) {
        if (!AVAILABLE || packed == null || packed.length() > 65536) return "";
        return nativeSeparate(packed);
    }
    private static native String nativeSeparate(String packed);
}
