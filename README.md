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
nix run .#smath -- '/path/to/worksheet.sm'
```

## Fully Nix-packaged Docker workflow (recommended on macOS)

1. Ensure Docker daemon is running (Docker Desktop/Colima).
2. Run this single command:

```bash
nix run .#smathDockerRun -- '/path/to/worksheet.sm'
```

Equivalent default-app command:

```bash
nix run . -- '/path/to/worksheet.sm'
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

## Run directly from GitHub (no clone)

You can run this flake directly from GitHub using `github:willyrgf/smath-studio-macos`.

Default app (currently `smathDockerRun`):

```bash
nix run github:willyrgf/smath-studio-macos -- '/path/to/worksheet.sm'
```

Explicit Docker app:

```bash
nix run github:willyrgf/smath-studio-macos#smathDockerRun -- '/path/to/worksheet.sm'
```

Explicit Linux native app:

```bash
nix run github:willyrgf/smath-studio-macos#smath -- '/path/to/worksheet.sm'
```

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
  -v '/path/to:/work:ro' \
  -e "SMATH_FILE=/work/worksheet.sm" \
  smath-studio-nix:1.3.0.9126
```

Runtime notes:
- `Gtk not found ... using built-in colorscheme` is expected in this minimal container.
- `libcups not found ... printing support` is expected unless CUPS is added.

## Default TeX export plugin

This flake preinstalls **Data Exchange** (`5dce7298-9e5f-4120-9a2e-49b16daa02a3`) by default.

For `.tex` export this uses Data Exchange's XeLaTeX exporter (instead of TeX File Type), which generally preserves more worksheet structure.

## Optional: install native `smath` command (Linux)

```bash
nix profile install .#smath
smath '/path/to/worksheet.sm'
```
