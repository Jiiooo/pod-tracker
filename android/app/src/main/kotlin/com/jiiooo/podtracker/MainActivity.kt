package com.jiiooo.podtracker

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Splash sistem dibuang tanpa pudar: frame pertama Flutter menggambar pod redup
        // yang sama di tempat yang sama, dan pudarnya menutupi awal animasi.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        super.onCreate(savedInstanceState)
    }
}
