package eg.edmn.azmn.customer

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            AzmnTheme { AzmnRoot() }
        }
    }
}

/**
 * Phase 0.1 has no screen: the app launches into the brand background and nothing else. The login screen is the first
 * thing that lands here, in 0.2.
 */
@Composable
private fun AzmnRoot() {
    Surface(modifier = Modifier.fillMaxSize(), color = AzmnColors.background) {}
}
