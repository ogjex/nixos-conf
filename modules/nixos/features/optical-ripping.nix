# Disc ripping with MakeMKV (desktops), plus `rip-movie`:
#   rip-movie            guess the title from the disc label, confirm it on TMDB, rip
#   rip-movie waterworld 1995   look it up on TMDB first, then scan and rip
#   rip-movie -l zeitgeist      lookup only: print the folder name, no disc needed
#   Rips the main feature (longest title, or -t N)
#   -> file it as  <mediaDir>/movies/Title (Year) [tmdbid-N]/Title (Year) [tmdbid-N].mkv
#
# Hosts set where the Jellyfin library lives, e.g. in hosts/nix-desk-alpha:
#   my.ripping.nfsExport = "nas.lan:/export/media";   # mounted on demand at mediaDir
#
# TMDB token (free account -> Settings -> API -> "API Read Access Token"):
#   put it in ~/.config/rip-movie/tmdb-token (chmod 600)
{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.optical-ripping =
    { config, lib, pkgs, ... }:
    let
      cfg = config.my.ripping;

      rip-movie = pkgs.writeShellApplication {
        name = "rip-movie";
        runtimeInputs = with pkgs; [
          makemkv mkvtoolnix curl jq fzf rsync util-linux coreutils gnused gnugrep gawk findutils
        ];
        text = ''
          usage() {
            echo "usage: rip-movie [-t TITLE_ID] [-a LANGS] [-l] [search words...]"
            echo "  no words : guess the name from the disc label"
            echo "  words    : look up TMDB first, then scan and rip the disc"
            echo "  -l       : lookup only, print the Jellyfin folder name (no disc needed)"
            echo "  -t N     : rip title N instead of the longest"
            echo "  -a LANGS : keep only these audio/subtitle languages, first one is the default,"
            echo "             e.g. -a dan,eng  or  -a eng  (ISO codes: dan, eng, swe, nor, deu, fra...)"
          }
          title_id=""
          lookup_only=""
          langs=""
          while getopts "t:a:lh" opt; do
            case "$opt" in
              t) title_id="$OPTARG" ;;
              a) langs="$(tr -d ' ' <<<"$OPTARG" | tr '[:upper:]' '[:lower:]')" ;;
              l) lookup_only=1 ;;
              *) usage; exit 0 ;;
            esac
          done
          shift $((OPTIND - 1))
          [ -z "$lookup_only" ] || [ $# -gt 0 ] || { echo "-l needs search words"; exit 1; }

          token_file="$HOME/.config/rip-movie/tmdb-token"
          [ -r "$token_file" ] || { echo "Missing TMDB token in $token_file (see optical-ripping.nix)"; exit 1; }
          token="$(tr -d '[:space:]' < "$token_file")"

          library="${cfg.mediaDir}/movies"
          staging="${cfg.stagingDir}"

          # Read the disc: sets disc_name and titles ("<id> <seconds> <h:mm:ss>" per line)
          scan_disc() {
            # The drive needs 10-30 s after closing the tray before the disc is readable,
            # so retry for up to ~2 minutes instead of giving up on the first try.
            local attempt
            titles=""
            for attempt in 1 2 3 4 5 6; do
              echo "Scanning disc (attempt $attempt, max 3 min)..."
              # A drive that stops responding can make makemkvcon hang forever,
              # so give each scan at most 3 minutes (then SIGKILL 10 s later).
              info="$(timeout -k 10 180 makemkvcon -r --cache=1 info disc:0 2>/dev/null || true)"
              titles="$(grep -E '^TINFO:[0-9]+,9,0,' <<<"$info" \
                | sed -E 's/^TINFO:([0-9]+),9,0,"(([0-9]+):([0-9]+):([0-9]+))"$/\1 \3 \4 \5 \2/' \
                | awk '{ print $1, $2*3600 + $3*60 + $4, $5 }' || true)"
              [ -z "$titles" ] || break
              if [ -z "$info" ]; then
                echo "  no answer from the drive (scan timed out?), waiting 10 s..."
              else
                echo "  disc not readable yet, waiting 10 s..."
              fi
              sleep 10
            done
            if [ -z "$titles" ]; then
              echo "No readable disc in the drive. Last MakeMKV messages:"
              grep '^MSG:' <<<"$info" | sed -E 's/^MSG:[0-9]+,[0-9]+,[0-9]+,"([^"]*)".*/  \1/' | tail -5 || true
              echo "Check: sudo dmesg | tail -20   (USB resets/I/O errors = power or cable)"
              exit 1
            fi
            # disc name: CINFO:2 (title), else CINFO:32 (volume label), else unknown
            disc_name="$(grep -E '^CINFO:(2|32),0,' <<<"$info" | head -1 | sed -E 's/^CINFO:[0-9]+,0,"(.*)"$/\1/' || true)"
            disc_name="''${disc_name:-unknown}"
          }

          # Ask TMDB about $query until a movie is picked: sets name ("Title (Year) [tmdbid-N]")
          lookup() {
            local pick="" year results
            while [ -z "$pick" ]; do
              year=""
              if [[ "$query" =~ ^(.*)\ ((19|20)[0-9]{2})$ ]]; then
                query="''${BASH_REMATCH[1]}"; year="''${BASH_REMATCH[2]}"
              fi
              echo "Searching TMDB for: $query''${year:+ ($year)}"
              results="$(curl -fsSG https://api.themoviedb.org/3/search/movie \
                  -H "Authorization: Bearer $token" \
                  --data-urlencode "query=$query" \
                  ''${year:+--data-urlencode "year=$year"} \
                | jq -r '.results[:10][]
                    | ((.release_date // "")[0:4]) as $y
                    | (if $y == "" then "\(.title) [tmdbid-\(.id)]"
                       else "\(.title) (\($y)) [tmdbid-\(.id)]" end)')" \
                || { echo "TMDB request failed (token?)"; exit 1; }
              if [ -n "$results" ]; then
                pick="$(fzf --height=15 --reverse --prompt="Movie> " \
                          --header="Enter = use this   Esc = search with other words" <<<"$results" || true)"
              else
                echo "No matches."
              fi
              if [ -z "$pick" ]; then
                read -rp "Search TMDB for (add the year at the end if you know it): " query
                [ -n "$query" ] || exit 1
              fi
            done
            # safe file name: "Star Wars: A New Hope" -> "Star Wars - A New Hope"
            name="$(sed -e 's#: # - #g' -e 's#[/\\:*?"<>|]##g' <<<"$pick")"
          }

          if [ $# -gt 0 ]; then
            # words given: TMDB first, disc afterwards
            query="$*"
            lookup
            if [ -n "$lookup_only" ]; then
              echo "$name"
              exit 0
            fi
            scan_disc
          else
            # no words: guess from the disc label, DUNE_2021_DISC1_WS -> "dune 2021"
            scan_disc
            query="$(tr '_.' '  ' <<<"$disc_name" | tr '[:upper:]' '[:lower:]' \
              | sed -E 's/\b(disc|disk|d)[ ]?[0-9]+\b//g; s/\b(ws|fs|16x9|4x3|pal|ntsc|r[0-9]|dvd|bluray|bd|se|ce|widescreen|fullscreen|special edition)\b//g; s/ +/ /g; s/^ //; s/ $//')"
            echo "Disc label: $disc_name"
            lookup
          fi

          mkdir -p "$staging"
          mkdir -p "$library" || { echo "Library $library not reachable (NFS down?)"; exit 1; }
          dest_dir="$library/$name"
          dest="$dest_dir/$name.mkv"
          [ ! -e "$dest" ] || { echo "Already in the library: $dest"; exit 1; }

          echo "Movie: $name"
          echo "Titles of 20 min or more on the disc:"
          awk '$2 >= 1200 { printf "  title %s  %s\n", $1, $3 }' <<<"$titles"
          if [ -z "$title_id" ]; then
            title_id="$(sort -k2,2nr <<<"$titles" | head -1 | cut -d' ' -f1)"
          fi
          echo "Will rip title $title_id (use -t N for another)."

          # 3. rip
          work="$(mktemp -d "$staging/rip.XXXXXX")"
          echo "Ripping title $title_id -> $work"
          if [ -n "$langs" ]; then
            # makemkvcon has no command-line option for track selection; it reads
            # app_DefaultSelectionString from ~/.MakeMKV/settings.conf. Use a temporary
            # HOME with a copy of your settings plus a selection rule for these languages:
            # keep video + tracks in LANGS (and tracks with no language), first language first.
            IFS=, read -ra lang_list <<<"$langs"
            rule="-sel:all,+sel:(''${langs//,/|}|nolang),-sel:mvcvideo,=100:all"
            weight=$(( 10 * ''${#lang_list[@]} ))
            for l in "''${lang_list[@]}"; do
              rule="$rule,-$weight:$l"; weight=$(( weight - 10 ))
            done
            mk_home="$work/.home"
            mkdir -p "$mk_home/.MakeMKV"
            grep -v '^app_DefaultSelectionString' "$HOME/.MakeMKV/settings.conf" 2>/dev/null \
              > "$mk_home/.MakeMKV/settings.conf" || true
            echo "app_DefaultSelectionString = \"$rule\"" >> "$mk_home/.MakeMKV/settings.conf"
            echo "Keeping languages: $langs"
            HOME="$mk_home" makemkvcon --noscan mkv disc:0 "$title_id" "$work"
          else
            makemkvcon --noscan mkv disc:0 "$title_id" "$work"
          fi
          src="$(find "$work" -maxdepth 1 -name '*.mkv' -printf '%s %p\n' | sort -nr | head -1 | cut -d' ' -f2-)"
          [ -n "$src" ] || { echo "MakeMKV produced no file; leaving $work for inspection."; exit 1; }

          if [ -n "$langs" ]; then
            # mark the first audio track (= first language) as default, the others not
            n_audio="$(mkvmerge -J "$src" | jq '[.tracks[] | select(.type == "audio")] | length')"
            if [ "$n_audio" -gt 0 ]; then
              edits=()
              for i in $(seq 1 "$n_audio"); do
                edits+=(--edit "track:a$i" --set "flag-default=$([ "$i" -eq 1 ] && echo 1 || echo 0)")
              done
              mkvpropedit -q "$src" "''${edits[@]}"
            fi
            echo "Audio tracks:"
            mkvmerge -J "$src" | jq -r '.tracks[] | select(.type == "audio")
              | "  \(.properties.language // "und")  \(.codec)  \(.properties.audio_channels // "?")ch\(if .properties.default_track then "  (default)" else "" end)"'
          fi

          # 4. file it
          mkdir -p "$dest_dir"
          rsync -a --info=progress2 --chmod=D755,F644 --remove-source-files "$src" "$dest"
          rm -rf "$work"
          eject /dev/sr0 || true
          echo "Done: $dest"
          echo "Jellyfin picks it up at the next library scan (or: Dashboard > Libraries > Scan)."
        '';
      };
    in
    {
      options.my.ripping = {
        nfsExport = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "nas.lan:/export/media";
          description = "NFS export holding the Jellyfin library; mounted on demand at mediaDir.";
        };
        mediaDir = lib.mkOption {
          type = lib.types.str;
          default = "/mnt/media";
          description = "Library root; rip-movie writes to <mediaDir>/movies.";
        };
        stagingDir = lib.mkOption {
          type = lib.types.str;
          default = "/home/${user}/rips";
          description = "Local scratch space for rips before they are moved to the library.";
        };
      };

      config = {
        # MakeMKV talks to the drive through the SCSI generic device /dev/sgX.
        boot.kernelModules = [ "sg" ];
        users.users.${user}.extraGroups = [ "cdrom" ];

        environment.systemPackages = with pkgs; [
          makemkv # unfree; allowUnfree is set in base/nix.nix
          mkvtoolnix
          mediainfo
          rip-movie
        ];

        fileSystems = lib.mkIf (cfg.nfsExport != null) {
          ${cfg.mediaDir} = {
            device = cfg.nfsExport;
            fsType = "nfs";
            options = [ "nfsvers=4.2" "x-systemd.automount" "noauto" "x-systemd.idle-timeout=600" "_netdev" ];
          };
        };

        systemd.tmpfiles.rules = [ "d ${cfg.stagingDir} 0755 ${user} users -" ];
      };
    };
}
