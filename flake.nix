{
  description = "SMath Studio packaged for Nix";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      lib = nixpkgs.lib;
      version = "1.3.0.9126";
      smathSrc = {
        url = "https://smath.com/en-US/files/Download/nw5Lk/SMathStudioDesktop.1_3_0_9126.Mono.tar.gz";
        hash = "sha256-UD0FN+9ZvhULtGN7vmIoOLJpelreAIF8pnU3V2MyIms=";
      };
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = lib.genAttrs systems;
    in {
      packages = forAllSystems (system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          dockerTargetSystem =
            if pkgs.stdenv.hostPlatform.isAarch64 then
              "aarch64-linux"
            else
              "x86_64-linux";
          dockerArchitecture =
            if dockerTargetSystem == "aarch64-linux" then
              "arm64"
            else
              "amd64";
          dockerPlatform =
            if dockerArchitecture == "arm64" then
              "linux/arm64/v8"
            else
              "linux/amd64";
          linuxPkgs = import nixpkgs {
            system = dockerTargetSystem;
            config.allowUnfree = true;
          };
          linuxFontConfig = pkgs.writeTextDir "etc/fonts/fonts.conf" ''
            <?xml version="1.0"?>
            <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
            <fontconfig>
              <include ignore_missing="yes">${linuxPkgs.fontconfig.out}/etc/fonts/fonts.conf</include>
              <dir>${linuxPkgs.dejavu_fonts}/share/fonts</dir>
              <cachedir>/var/cache/fontconfig</cachedir>
              <cachedir>/tmp/.cache/fontconfig</cachedir>
            </fontconfig>
          '';
        in rec {
          smathBasePayload = pkgs.stdenvNoCC.mkDerivation {
            pname = "smath-base-payload";
            inherit version;
            src = pkgs.fetchurl smathSrc;

            dontUnpack = true;
            dontConfigure = true;
            dontBuild = true;

            installPhase = ''
              mkdir -p "$out/lib/smath"
              tar -xzf "$src" -C "$out/lib/smath"
            '';
          };

          dataExchangePlugin =
            let
              dataExchangePluginGuid = "5dce7298-9e5f-4120-9a2e-49b16daa02a3";
            in
            pkgs.stdenv.mkDerivation {
              pname = "smath-plugin-data-exchange";
              version = "1.1";
              src = pkgs.fetchsvn {
                url = "https://smath.com/svn/public/plugins/DataExchange";
                rev = "3557";
                hash = "sha256-RnoEnmN8Mg5r4ETa3wlvoPdqGHRfp5sRphw3kuMomlI=";
              };

              nativeBuildInputs = [ pkgs.mono ];
              dontConfigure = true;
              dontFixup = true;

              buildPhase = ''
                export HOME="$TMPDIR"
                xbuild DataExchange.csproj \
                  /p:Configuration=Release \
                  /p:SMathDir=${smathBasePayload}/lib/smath
              '';

              installPhase = ''
                mkdir -p "$out/plugins/${dataExchangePluginGuid}"
                cp bin/Release/* "$out/plugins/${dataExchangePluginGuid}/"
                if [ -f Resources/ICSharpCode.SharpZipLib.dll ] && [ ! -f "$out/plugins/${dataExchangePluginGuid}/ICSharpCode.SharpZipLib.dll" ]; then
                  cp Resources/ICSharpCode.SharpZipLib.dll "$out/plugins/${dataExchangePluginGuid}/"
                fi
                if [ -f Resources/License.SharpZipLib.txt ] && [ ! -f "$out/plugins/${dataExchangePluginGuid}/License.SharpZipLib.txt" ]; then
                  cp Resources/License.SharpZipLib.txt "$out/plugins/${dataExchangePluginGuid}/"
                fi
              '';
            };

          smathPayload =
            let
              dataExchangePluginGuid = "5dce7298-9e5f-4120-9a2e-49b16daa02a3";
            in
            pkgs.runCommand "smath-payload-${version}" {} ''
              mkdir -p "$out/lib"
              cp -a ${smathBasePayload}/lib/smath "$out/lib/"
              chmod -R u+w "$out/lib/smath"
              mkdir -p "$out/lib/smath/plugins/${dataExchangePluginGuid}"
              cp -a ${dataExchangePlugin}/plugins/${dataExchangePluginGuid}/. "$out/lib/smath/plugins/${dataExchangePluginGuid}/"
            '';

          smath =
            if pkgs.stdenv.isDarwin then
              pkgs.writeShellScriptBin "smath" ''
                cat >&2 <<'MSG'
                SMath native runtime on macOS is not supported with current Mono WinForms.
                The Mono WinForms stack on macOS uses Carbon paths that are not usable in 64-bit modern macOS.

                Use one of these options instead:
                1) Run this package on Linux (native host or VM), then open your .sm file there.
                2) Use SMath Studio in the Cloud: https://smath.com/en-US/view/SMathStudioCloud
                3) Use the Nix Docker image via `nix run .#smathDockerRun`.
                MSG
                exit 1
              ''
            else
              pkgs.stdenvNoCC.mkDerivation {
                pname = "smath-studio";
                inherit version;

                src = smathPayload;

                dontUnpack = true;
                dontConfigure = true;
                dontBuild = true;

                installPhase = ''
                  runHook preInstall

                  mkdir -p "$out/lib/smath" "$out/bin"
                  cp -a "$src/lib/smath/." "$out/lib/smath/"

                  cat > "$out/bin/smath" <<EOF
                  #!${pkgs.runtimeShell}
                  set -euo pipefail
                  export FONTCONFIG_FILE="${pkgs.fontconfig.out}/etc/fonts/fonts.conf"
                  SMATH_HOME="$out/lib/smath"
                  cd "\$SMATH_HOME"
                  exec ${pkgs.mono}/bin/mono "./SMathStudio_Desktop.exe" "\$@"
                  EOF
                  chmod +x "$out/bin/smath"

                  runHook postInstall
                '';

                meta = {
                  description = "SMath Studio computer algebra system (Mono build)";
                  homepage = "https://smath.com/en-US/view/SMathStudio/download";
                  license = pkgs.lib.licenses.unfree;
                  sourceProvenance = [ pkgs.lib.sourceTypes.binaryBytecode ];
                  platforms = pkgs.lib.platforms.linux;
                  mainProgram = "smath";
                };
              };

          smathLinuxLauncher = pkgs.runCommand "smath-linux-launcher-${version}" {} ''
            mkdir -p "$out/bin"
            cat > "$out/bin/smath-linux" <<'EOF'
            #!/bin/bash
            set -euo pipefail
            export FONTCONFIG_FILE="${linuxFontConfig}/etc/fonts/fonts.conf"
            export FONTCONFIG_PATH="${linuxFontConfig}/etc/fonts"
            export XDG_CACHE_HOME="''${XDG_CACHE_HOME:-/tmp/.cache}"
            mkdir -p "$XDG_CACHE_HOME/fontconfig" /var/cache/fontconfig
            SMATH_HOME="${smathPayload}/lib/smath"
            cd "$SMATH_HOME"
            exec ${linuxPkgs.mono}/bin/mono "./SMathStudio_Desktop.exe" "$@"
            EOF
            chmod +x "$out/bin/smath-linux"
          '';

          smathDockerEntrypoint = pkgs.runCommand "smath-docker-entrypoint-${version}" {} ''
            mkdir -p "$out/bin"
            cat > "$out/bin/smath-docker-entrypoint" <<'EOF'
            #!/bin/bash
            set -euo pipefail

            export DISPLAY=:99
            export HOME="''${HOME:-/tmp}"
            export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/tmp/runtime}"
            mkdir -p "$XDG_RUNTIME_DIR" /work /tmp/smath

            app_pid=""
            bootstrap_pid=""
            child_pid=""
            ws_pid=""
            vnc_pid=""
            xvfb_pid=""

            cleanup() {
              for pid in "$app_pid" "$bootstrap_pid" "$child_pid" "$ws_pid" "$vnc_pid" "$xvfb_pid"; do
                if [[ -n "$pid" ]]; then
                  kill "$pid" >/dev/null 2>&1 || true
                fi
              done
            }
            trap cleanup EXIT INT TERM

            ${linuxPkgs."xorg-server"}/bin/Xvfb :99 -screen 0 "''${SMATH_SCREEN:-1920x1080x24}" -nolisten tcp -ac >/tmp/smath/xvfb.log 2>&1 &
            xvfb_pid=$!
            sleep 1

            ${linuxPkgs.x11vnc}/bin/x11vnc -display :99 -rfbport 5900 -forever -shared -nopw -listen 0.0.0.0 -xkb >/tmp/smath/x11vnc.log 2>&1 &
            vnc_pid=$!

            NOVNC_WEB="${linuxPkgs.novnc}/share/webapps/novnc"
            if [[ ! -d "$NOVNC_WEB" ]]; then
              NOVNC_WEB="${linuxPkgs.novnc}/share/novnc"
            fi

            ${linuxPkgs.python3Packages.websockify}/bin/websockify --web="$NOVNC_WEB" 0.0.0.0:6080 localhost:5900 >/tmp/smath/websockify.log 2>&1 &
            ws_pid=$!

            target_file="''${SMATH_FILE:-}"
            if [[ "$#" -gt 0 ]]; then
              target_file="$1"
            fi

            echo "SMath is starting in the container."

            if [[ -n "$target_file" ]]; then
              /bin/smath-linux "$target_file" >/tmp/smath/smath.log 2>&1 &
            else
              /bin/smath-linux >/tmp/smath/smath.log 2>&1 &
            fi
            bootstrap_pid=$!

            # Desktop bootstrap hands off to Solver.exe (or Writer.exe) and exits early.
            for _ in $(seq 1 80); do
              child_pid="$(${linuxPkgs.procps}/bin/pgrep -f '(Solver|Writer)\.exe' | head -n1 || true)"
              if [[ -n "$child_pid" ]]; then
                app_pid="$child_pid"
                break
              fi
              if ! kill -0 "$bootstrap_pid" 2>/dev/null; then
                # Allow a short grace period for child process creation after bootstrap exit.
                for _ in $(seq 1 20); do
                  child_pid="$(${linuxPkgs.procps}/bin/pgrep -f '(Solver|Writer)\.exe' | head -n1 || true)"
                  if [[ -n "$child_pid" ]]; then
                    app_pid="$child_pid"
                    break 2
                  fi
                  sleep 0.1
                done
                break
              fi
              sleep 0.25
            done

            if [[ -n "$app_pid" ]]; then
              while kill -0 "$app_pid" 2>/dev/null; do
                sleep 1
              done
            elif kill -0 "$bootstrap_pid" 2>/dev/null; then
              wait "$bootstrap_pid"
            fi
            EOF
            chmod +x "$out/bin/smath-docker-entrypoint"
          '';

          smathDockerImage = pkgs.dockerTools.buildLayeredImage {
            name = "smath-studio-nix";
            tag = version;
            architecture = dockerArchitecture;
            contents = [
              linuxPkgs.bash
              linuxPkgs.coreutils
              linuxPkgs.findutils
              linuxPkgs.gnugrep
              linuxPkgs.gawk
              linuxPkgs.procps
              linuxPkgs.dejavu_fonts
              linuxPkgs.mono
              linuxPkgs.fontconfig
              linuxFontConfig
              linuxPkgs.novnc
              linuxPkgs.python3Packages.websockify
              linuxPkgs.x11vnc
              linuxPkgs."xorg-server"
              smathPayload
              smathLinuxLauncher
              smathDockerEntrypoint
            ];
            config = {
              Entrypoint = [ "/bin/smath-docker-entrypoint" ];
              WorkingDir = "/work";
              Env = [
                "SMATH_SCREEN=1920x1080x24"
              ];
              ExposedPorts = {
                "5900/tcp" = { };
                "6080/tcp" = { };
              };
            };
          };

          dockerClient = pkgs.docker-client;

          smathDockerRun = pkgs.writeShellApplication {
            name = "smath-docker-run";
            runtimeInputs = [ pkgs.docker-client pkgs.coreutils ];
            text = ''
              set -euo pipefail

              image="smath-studio-nix:${version}"
              expected_arch="${dockerArchitecture}"
              platform="${dockerPlatform}"

              if ! docker info >/dev/null 2>&1; then
                echo "Docker daemon is not reachable. Start Docker Desktop (or another Docker daemon) and retry." >&2
                exit 1
              fi

              # Always load from the Nix store tarball to avoid stale local tags.
              echo "Loading $image for architecture $expected_arch from Nix store..."
              docker load < ${smathDockerImage}

              current_arch="$(docker image inspect "$image" --format '{{.Architecture}}' 2>/dev/null || true)"
              if [ "$current_arch" != "$expected_arch" ]; then
                echo "Loaded image architecture mismatch: expected $expected_arch, got $current_arch" >&2
                exit 1
              fi

              run_args=(
                --rm
                --platform "$platform"
                -p 6080:6080
              )

              if [ -t 0 ] && [ -t 1 ]; then
                run_args+=(-it)
              fi

              if [ -n "''${SMATH_SCREEN:-}" ]; then
                run_args+=(-e "SMATH_SCREEN=$SMATH_SCREEN")
              fi

              if [ "$#" -gt 0 ]; then
                file="$1"
                abs_file="$(realpath "$file")"
                run_args+=(
                  -v "$abs_file:/work/input.sm:ro"
                  -e "SMATH_FILE=/work/input.sm"
                )
              else
                run_args+=(
                  -v "$PWD:/work:rw"
                )
              fi

              novnc_url="http://localhost:6080/vnc.html"
              browser=""
              browser_mode=""
              for candidate in firefox brave chromium; do
                if command -v "$candidate" >/dev/null 2>&1; then
                  browser="$candidate"
                  browser_mode="path"
                  break
                fi
              done

              if [ -z "$browser" ] && command -v open >/dev/null 2>&1; then
                for app_name in "Firefox" "Brave Browser" "Chromium"; do
                  if open -Ra "$app_name" >/dev/null 2>&1; then
                    browser="$app_name"
                    browser_mode="macos-app"
                    break
                  fi
                done
              fi

              if [ -n "$browser" ] && [ "$browser_mode" = "path" ]; then
                echo "Opening $novnc_url using $browser..."
                (
                  sleep 2
                  "$browser" "$novnc_url" >/dev/null 2>&1 || true
                ) &
              elif [ -n "$browser" ] && [ "$browser_mode" = "macos-app" ]; then
                echo "Opening $novnc_url using macOS app \"$browser\"..."
                (
                  sleep 2
                  open -a "$browser" "$novnc_url" >/dev/null 2>&1 || true
                ) &
              else
                echo "No supported browser found (PATH: firefox/brave/chromium, macOS apps: Firefox/Brave Browser/Chromium)." >&2
                echo "Open manually: $novnc_url"
              fi

              exec docker run "''${run_args[@]}" "$image"
            '';
          };

          default = smath;
        });

      apps = forAllSystems (system:
        let
          package = self.packages.${system}.smath;
          dockerRun = self.packages.${system}.smathDockerRun;
        in {
          default = {
            type = "app";
            program = "${dockerRun}/bin/smath-docker-run";
          };

          smath = {
            type = "app";
            program = "${package}/bin/smath";
          };

          smathDockerRun = {
            type = "app";
            program = "${dockerRun}/bin/smath-docker-run";
          };
        });
    };
}
