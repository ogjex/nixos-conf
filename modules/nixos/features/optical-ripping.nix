diff --git a/modules/nixos/features/optical-ripping.nix b/modules/nixos/features/optical-ripping.nix
index 4ab1119..fbb0520 100644
--- a/modules/nixos/features/optical-ripping.nix
+++ b/modules/nixos/features/optical-ripping.nix
@@ -54,13 +54,29 @@ in

           # Read the disc: sets disc_name and titles ("<id> <seconds> <h:mm:ss>" per line)
           scan_disc() {
-            echo "Scanning disc (takes ~30 s)..."
-            info="$(makemkvcon -r --cache=1 info disc:0 2>/dev/null || true)"
-            disc_name="$(grep '^CINFO:2,0,' <<<"$info" | sed -E 's/^CINFO:2,0,"(.*)"$/\1/' || true)"
-            [ -n "$disc_name" ] || { echo "No readable disc in the drive."; exit 1; }
-            titles="$(grep -E '^TINFO:[0-9]+,9,0,' <<<"$info" \
-              | sed -E 's/^TINFO:([0-9]+),9,0,"(([0-9]+):([0-9]+):([0-9]+))"$/\1 \3 \4 \5 \2/' \
-              | awk '{ print $1, $2*3600 + $3*60 + $4, $5 }' || true)"
+            # The drive needs 10-30 s after closing the tray before the disc is readable,
+            # so retry for up to ~2 minutes instead of giving up on the first try.
+            local attempt
+            titles=""
+            for attempt in 1 2 3 4 5 6; do
+              echo "Scanning disc (attempt $attempt, takes ~30 s)..."
+              info="$(makemkvcon -r --cache=1 info disc:0 2>/dev/null || true)"
+              titles="$(grep -E '^TINFO:[0-9]+,9,0,' <<<"$info" \
+                | sed -E 's/^TINFO:([0-9]+),9,0,"(([0-9]+):([0-9]+):([0-9]+))"$/\1 \3 \4 \5 \2/' \
+                | awk '{ print $1, $2*3600 + $3*60 + $4, $5 }' || true)"
+              [ -z "$titles" ] || break
+              echo "  disc not readable yet, waiting 10 s..."
+              sleep 10
+            done
+            if [ -z "$titles" ]; then
+              echo "No readable disc in the drive. Last MakeMKV messages:"
+              grep '^MSG:' <<<"$info" | sed -E 's/^MSG:[0-9]+,[0-9]+,[0-9]+,"([^"]*)".*/  \1/' | tail -5 || true
+              echo "Check: sudo dmesg | tail -20   (USB resets/I/O errors = power or cable)"
+              exit 1
+            fi
+            # disc name: CINFO:2 (title), else CINFO:32 (volume label), else unknown
+            disc_name="$(grep -E '^CINFO:(2|32),0,' <<<"$info" | head -1 | sed -E 's/^CINFO:[0-9]+,0,"(.*)"$/\1/' || true)"
+            disc_name="''${disc_name:-unknown}"
           }

           # Ask TMDB about $query until a movie is picked: sets name ("Title (Year) [tmdbid-N]")
