package org.sammy.radiance

import android.app.Activity
import android.content.SharedPreferences
import android.os.Bundle
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView

/**
 * Minimal URL settings screen (design decision 3): one field pre-filled with the
 * stored URL, an inline validation error, and Save. Reached only through the hold
 * gesture — exported=false, no intent filter. Save validates via [UrlValidation]:
 * invalid shows the inline error and stays; valid persists and finishes, letting
 * MainActivity.onResume apply the change.
 */
class SettingsActivity : Activity() {

    private lateinit var prefs: SharedPreferences
    private lateinit var errorView: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        prefs = getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
        // System bars and the soft keyboard stay visible; the Save button stays
        // reachable above the keyboard (design decision 3).
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        setTitle(R.string.settings_title)

        val field = EditText(this).apply {
            id = R.id.url_field
            hint = getString(R.string.url_field_label)
            setText(prefs.getString(KEY_URL, DEFAULT_URL))
            setSelection(text?.length ?: 0)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            setSingleLine()
        }
        errorView = TextView(this).apply {
            id = R.id.url_error
            setText(R.string.url_invalid)
            setTextColor(getColor(R.color.error_red))
            visibility = View.GONE
        }
        val save = Button(this).apply {
            id = R.id.save_button
            setText(R.string.url_save)
            setOnClickListener { saveUrl(field) }
        }

        val dp = resources.displayMetrics.density
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(
                (24 * dp).toInt(), (24 * dp).toInt(),
                (24 * dp).toInt(), (24 * dp).toInt()
            )
            addView(
                field,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                )
            )
            addView(
                errorView,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { topMargin = (8 * dp).toInt() }
            )
            addView(
                save,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply {
                    topMargin = (16 * dp).toInt()
                    gravity = Gravity.END
                }
            )
        }
        setContentView(layout)
    }

    private fun saveUrl(field: EditText) {
        val url = UrlValidation.validateRadianceUrl(field.text.toString())
        if (url == null) {
            errorView.visibility = View.VISIBLE
            return
        }
        prefs.edit().putString(KEY_URL, url).apply()
        finish()
    }
}