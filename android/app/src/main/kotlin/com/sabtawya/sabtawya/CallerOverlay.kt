package com.sabtawya.sabtawya

import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView

/// The caller's name written on the screen: a card floating over the call
/// screen while the phone rings. Needs «الظهور فوق التطبيقات»; without it
/// nothing is shown and the notification stays the only signal. Android does
/// not draw it above the lock screen. Gone on a tap, when the call is
/// answered or ends, and after a minute.
object CallerOverlay {
    private const val TIMEOUT_MS = 60_000L

    private val handler = Handler(Looper.getMainLooper())
    private var card: View? = null
    private val timeout = Runnable { card?.let { remove(it) } }

    fun allowed(context: Context): Boolean = Settings.canDrawOverlays(context)

    fun show(context: Context, label: String) {
        val app = context.applicationContext
        if (!allowed(app)) return
        hide()
        val view = build(app, label)

        @Suppress("DEPRECATION")
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            WindowManager.LayoutParams.TYPE_PHONE
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            // Touches outside the card, and the keys, stay with the call.
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        )
        // Under the heads-up «incoming call» banner, which is drawn over this
        // card, and above the full call screen's answer buttons.
        params.gravity = Gravity.TOP
        params.y = dp(app, 200)
        try {
            windows(app).addView(view, params)
            card = view
            handler.postDelayed(timeout, TIMEOUT_MS)
        } catch (e: Exception) {
            // This phone refused the window: the notification is still there.
        }
    }

    fun hide() {
        card?.let { remove(it) }
    }

    private fun remove(view: View) {
        handler.removeCallbacks(timeout)
        card = null
        try {
            windows(view.context).removeView(view)
        } catch (e: Exception) {
            // Already gone.
        }
    }

    private fun windows(context: Context) =
        context.getSystemService(Context.WINDOW_SERVICE) as WindowManager

    private fun dp(context: Context, value: Int): Int =
        (value * context.resources.displayMetrics.density).toInt()

    private fun build(context: Context, label: String): View {
        val box = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setPadding(dp(context, 20), dp(context, 14), dp(context, 20), dp(context, 14))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#1E2A4A"))
                cornerRadius = dp(context, 18).toFloat()
            }
        }
        fun line(text: String, size: Float, color: Int, bold: Boolean) =
            TextView(context).apply {
                this.text = text
                textSize = size
                setTextColor(color)
                gravity = Gravity.CENTER
                if (bold) setTypeface(typeface, Typeface.BOLD)
            }
        box.addView(line("اتصال من", 14f, Color.parseColor("#C9D1E8"), false))
        box.addView(line(label, 20f, Color.WHITE, true))
        // A margin on each side of the card.
        return LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(context, 16), 0, dp(context, 16), 0)
            addView(
                box,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ),
            )
            setOnClickListener { hide() }
        }
    }
}
