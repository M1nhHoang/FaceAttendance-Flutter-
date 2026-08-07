package ai.azvision.faceattendance

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    /**
     * Hold the display on for as long as the app is in front.
     *
     * The tablet stands on a wall and nobody touches it between one person
     * arriving and the next, so the display timeout -- a minute or two on a
     * device nobody has configured -- blanks the kiosk, and whoever walks up
     * next finds a dark slab and has to wake it before they can check in.
     *
     * The flag is set on the window rather than taken as a wake lock, so it
     * needs no permission and the system drops it the moment this activity
     * leaves the foreground: it cannot outlive the app or keep the rest of the
     * device awake. It is deliberately not scoped to the kiosk screen, because
     * enrolment and the day's log are read from the same stand, often with both
     * hands busy holding somebody's face in frame.
     */
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }
}
