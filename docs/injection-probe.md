# LiveContainer injection probe 0.1.2

Install only in a dedicated YTMusicUltimate/MaxMusic guest tweak folder. Remove the old debug dylib from the global folder first. This build deliberately continues even if the guest's bundle/class identity is not recognized, so it can distinguish a loader issue from a detection issue. It must not be placed globally.

After launching the guest, the startup alert should read Music Presence loaded. Open diagnostics or dismiss and tap RPC Debug. The probe writes only launch stages to MMPDebug-launch.txt in the guest Documents directory (no music metadata, credentials or network). If there is no alert/button, inspect the guest's Documents directory via LiveContainer's container management or Files, and look for a fresh timestamp. A marker confirms the constructor ran even if UIKit could not find a usable window. No marker is inconclusive if the guest Documents directory is unavailable.

Do not run both debug builds at once. No Discord publishing or VPS needed.