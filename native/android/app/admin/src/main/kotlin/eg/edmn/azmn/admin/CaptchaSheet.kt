package eg.edmn.azmn.admin

import android.annotation.SuppressLint
import android.webkit.JavascriptInterface
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType

/**
 * The provider's challenge (SEC-194), drawn the way the Flutter `CaptchaChallengeSheet` draws it: a title with a close
 * button, the page in a web view, a spinner until it loads, and the page's sentence when it will not load.
 *
 * The rules are not here: [AdminCaptcha] holds the page URL, which navigations are allowed, what counts as a token, and
 * the one-retry rule. This composable carries the platform web view only. The page hands the token back on the JavaScript
 * interface named [AdminCaptcha.HANDLER], and the token goes straight to the caller: it is never logged and never stored.
 *
 * [onToken] is called with the token, or with null when the operator closed the challenge; the caller shows the server's
 * refusal in that case instead of looping back into another challenge.
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun CaptchaSheet(pageUrl: String, onToken: (String?) -> Unit) {
    var loading by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }

    Dialog(
        onDismissRequest = { onToken(null) },
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(shape = RoundedCornerShape(AzmnRadii.card), color = AzmnColors.background) {
            Column(Modifier.fillMaxWidth().padding(AzmnSpacing.md)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = stringResource(R.string.captcha_title),
                        style = AzmnType.cardTitle.textStyle(),
                        color = AzmnColors.textPrimary,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        text = stringResource(R.string.cancel),
                        style = AzmnType.secondary.textStyle(),
                        color = AzmnColors.primary,
                        modifier = Modifier
                            .clickable { onToken(null) }
                            .padding(AzmnSpacing.xs),
                    )
                }
                Spacer(Modifier.height(AzmnSpacing.xs))
                Box(Modifier.fillMaxWidth().height(420.dp)) {
                    if (failed) {
                        Text(
                            text = stringResource(R.string.captcha_load_failed),
                            style = AzmnType.secondary.textStyle(),
                            color = AzmnColors.textSecondary,
                            modifier = Modifier.align(Alignment.Center).padding(AzmnSpacing.lg),
                        )
                    } else {
                        AndroidView(
                            modifier = Modifier.fillMaxWidth().height(420.dp),
                            factory = { context ->
                                WebView(context).apply {
                                    settings.javaScriptEnabled = true
                                    addJavascriptInterface(
                                        object {
                                            @JavascriptInterface
                                            fun postMessage(message: String) {
                                                val token = AdminCaptcha.token(message) ?: return
                                                // The interface is called on a WebView thread; the sheet's state is not.
                                                post { onToken(token) }
                                            }
                                        },
                                        AdminCaptcha.HANDLER,
                                    )
                                    webViewClient = object : WebViewClient() {
                                        override fun shouldOverrideUrlLoading(
                                            view: WebView,
                                            request: WebResourceRequest,
                                        ): Boolean = !AdminCaptcha.navigationAllowed(
                                            page = pageUrl,
                                            target = request.url.toString(),
                                            isMainFrame = request.isForMainFrame,
                                        )

                                        override fun onPageFinished(view: WebView, url: String) {
                                            loading = false
                                        }

                                        override fun onReceivedError(
                                            view: WebView,
                                            request: WebResourceRequest,
                                            error: WebResourceError,
                                        ) {
                                            if (request.isForMainFrame) {
                                                failed = true
                                                loading = false
                                            }
                                        }
                                    }
                                    loadUrl(pageUrl)
                                }
                            },
                        )
                        if (loading) {
                            CircularProgressIndicator(Modifier.align(Alignment.Center))
                        }
                    }
                }
            }
        }
    }
}
