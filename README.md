# SMath via Nix

This repository packages **SMath Studio 1.3.0.9126 (Mono build)** as a Nix flake.

## Platform note

- Linux: supported by this flake.
- macOS: native Mono/WinForms execution is not supported on modern 64-bit macOS.
- macOS/Linux fallback: use the Nix-built Docker image with noVNC.

## Native build (Linux)

```bash
nix build .#smath
```

## Native run (Linux)

```bash
nix run .#smath
```

## Open your worksheet directly (Linux native)

```bash
nix run .#smath -- '/Users/willyrgf/Downloads/Calculo Sistema elétrico datacenter.sm'
```

## Fully Nix-packaged Docker workflow (recommended on macOS)

1. Ensure Docker daemon is running (Docker Desktop/Colima).
2. Run this single command:

```bash
nix run .#smathDockerRun -- '/Users/willyrgf/Downloads/Calculo Sistema elétrico datacenter.sm'
```

3. `smathDockerRun` auto-opens `http://localhost:6080/vnc.html` using the first browser found in `PATH`:
   `firefox`, `brave`, then `chromium`.
   If none is found, it prints the URL for manual opening.

This uses:
- `.#dockerClient` (Docker CLI from Nix)
- `.#smathDockerImage` (Linux image from Nix)
- `.#smathDockerRun` (Nix-packaged launcher)

Architecture note:
- Apple Silicon hosts build/load `linux/arm64`.
- x86_64 hosts build/load `linux/amd64`.
- `smathDockerRun` always reloads from the Nix store tarball, so local stale tags are overwritten.

## Manual Docker commands (all Nix-packaged)

Build image tarball via Nix:

```bash
nix build .#smathDockerImage
```

Load image via Nix-packaged Docker CLI:

```bash
nix run .#dockerClient -- load < result
```

Run with file mount:

```bash
nix run .#dockerClient -- run --rm -it \
  -p 6080:6080 \
  -v '/Users/willyrgf/Downloads:/work:ro' \
  -e "SMATH_FILE=/work/Calculo Sistema elétrico datacenter.sm" \
  smath-studio-nix:1.3.0.9126
```

Runtime notes:
- `Gtk not found ... using built-in colorscheme` is expected in this minimal container.
- `libcups not found ... printing support` is expected unless CUPS is added.

## Optional: install native `smath` command (Linux)

```bash
nix profile install .#smath
smath '/Users/willyrgf/Downloads/Calculo Sistema elétrico datacenter.sm'
```
