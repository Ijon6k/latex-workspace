#!/usr/bin/env bash
# =====================================================================
#  diagram.sh — render diagram D2 (.d2) & Mermaid (.mmd) via container (Podman / Docker)
#
#  Contoh:
#    ./diagram.sh setup                                   # build image D2 + pull Mermaid CLI
#    ./diagram.sh render laporan                         # render semua *.d2 & *.mmd di proyek -> images/
#    ./diagram.sh render laporan --sketch                # gaya sketch organik (D2) + handDrawn (Mermaid)
#    ./diagram.sh d2 projects/laporan/diagrams/arch.d2   # render 1 file D2 -> images/arch.png
#    ./diagram.sh mmd projects/laporan/diagrams/flow.mmd # render 1 file Mermaid -> images/flow.png
#    ./diagram.sh doctor                                  # cek status kedua image diagram
# =====================================================================
set -euo pipefail

D2_IMAGE="${D2_IMAGE:-localhost/latex-d2:latest}"
MMD_IMAGE="${MMD_IMAGE:-docker.io/minlag/mermaid-cli:latest}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECTS_ROOT="$ROOT/projects"

if [ -t 1 ]; then
  C_DIM=$'\033[2m'; C_B=$'\033[1m'; C_R=$'\033[31m'; C_G=$'\033[32m'; C_0=$'\033[0m'
else
  C_DIM=''; C_B=''; C_R=''; C_G=''; C_0=''
fi

die()  { printf '%serror:%s %s\n' "$C_R" "$C_0" "$*" >&2; exit 1; }
info() { printf '%s%s%s\n' "$C_DIM" "$*" "$C_0"; }
ok()   { printf '%s%s%s\n' "$C_G" "$*" "$C_0"; }

ENGINE="${CONTAINER_ENGINE:-}"
if [ -z "$ENGINE" ]; then
  if command -v podman >/dev/null 2>&1; then
    ENGINE="podman"
  elif command -v docker >/dev/null 2>&1; then
    ENGINE="docker"
  fi
fi

case "$ENGINE" in
  podman|docker) ;;
  "")
    printf '%serror:%s podman atau docker tidak ditemukan. Install salah satu:\n' "$C_R" "$C_0" >&2
    printf '  Arch   : sudo pacman -S podman\n' >&2
    printf '  Fedora : sudo dnf install podman\n' >&2
    printf '  Ubuntu : sudo apt install podman\n' >&2
    exit 1
    ;;
  *)
    printf '%serror:%s CONTAINER_ENGINE tidak dikenal: %s (pakai podman atau docker)\n' "$C_R" "$C_0" "$ENGINE" >&2
    exit 1
    ;;
esac

image_exists() {
  "$ENGINE" image inspect "$1" >/dev/null 2>&1
}

ensure_d2() {
  image_exists "$D2_IMAGE" || die "image '$D2_IMAGE' belum ada. jalankan: ./diagram.sh setup"
}

ensure_mmd() {
  image_exists "$MMD_IMAGE" || die "image '$MMD_IMAGE' belum ada. jalankan: ./diagram.sh setup"
}

resolve_project_dir() {
  local p="${1:-panduan}"
  p="${p%/}"
  if [ -d "$ROOT/$p" ]; then
    printf '%s' "$ROOT/$p"
  elif [ -d "$PROJECTS_ROOT/$p" ]; then
    printf '%s' "$PROJECTS_ROOT/$p"
  else
    die "proyek '$p' tidak ditemukan di $ROOT maupun $PROJECTS_ROOT"
  fi
}

# Render satu file .d2 -> PNG 300 DPI (via SVG + rsvg-convert di dalam container)
render_d2_file() {
  local src="$1"
  local dst="$2"
  local sketch="${3:-0}"
  local theme="${4:-0}"
  local layout="${5:-dagre}"
  local width_px="${6:-2200}"

  ensure_d2
  [ -f "$src" ] || die "file D2 tidak ditemukan: $src"

  local src_abs dst_abs src_rel dst_rel
  src_abs="$(realpath "$src")"
  mkdir -p "$(dirname "$dst")"
  dst_abs="$(realpath -m "$dst")"

  src_rel="${src_abs#"$ROOT"/}"
  dst_rel="${dst_abs#"$ROOT"/}"
  [ "$src_rel" != "$src_abs" ] || die "file harus berada di dalam workspace $ROOT"

  local d2_flags=(--theme="$theme" --layout="$layout" --pad=28)
  if [ "$sketch" -eq 1 ]; then
    d2_flags+=(--sketch)
  fi

  local tmp_svg="/tmp/$(basename "$src_rel" .d2).svg"
  local user=()
  if [ "$ENGINE" = "docker" ]; then user=(--user "$(id -u):$(id -g)" -e HOME=/tmp); fi
  info "d2  : $src_rel -> $dst_rel (theme=$theme, layout=$layout, sketch=$sketch)"

  if [[ "$dst_rel" == *.svg ]]; then
    "$ENGINE" run --rm \
      --security-opt label=disable \
      ${user[@]+"${user[@]}"} \
      -v "$ROOT":/work \
      -w /work \
      "$D2_IMAGE" "${d2_flags[@]}" "$src_rel" "$dst_rel"
  elif [[ "$dst_rel" == *.pdf ]]; then
    "$ENGINE" run --rm \
      --security-opt label=disable \
      ${user[@]+"${user[@]}"} \
      --entrypoint /bin/sh \
      -v "$ROOT":/work \
      -w /work \
      "$D2_IMAGE" -c "d2 ${d2_flags[*]} \"$src_rel\" \"$tmp_svg\" && rsvg-convert -f pdf -o \"$dst_rel\" \"$tmp_svg\""
  else
    "$ENGINE" run --rm \
      --security-opt label=disable \
      ${user[@]+"${user[@]}"} \
      --entrypoint /bin/sh \
      -v "$ROOT":/work \
      -w /work \
      "$D2_IMAGE" -c "d2 ${d2_flags[*]} \"$src_rel\" \"$tmp_svg\" && rsvg-convert -b white -w $width_px -o \"$dst_rel\" \"$tmp_svg\""
  fi
  ok "  -> $dst_rel"
}

# Render satu file .mmd -> PNG resolusi tinggi (scale=3, latar putih) via Mermaid CLI
render_mmd_file() {
  local src="$1"
  local dst="$2"
  local hand_drawn="${3:-0}"
  local theme="${4:-neutral}"
  local scale="${5:-3}"

  ensure_mmd
  [ -f "$src" ] || die "file Mermaid tidak ditemukan: $src"

  local src_abs dst_abs src_rel dst_rel
  src_abs="$(realpath "$src")"
  mkdir -p "$(dirname "$dst")"
  dst_abs="$(realpath -m "$dst")"

  src_rel="${src_abs#"$ROOT"/}"
  dst_rel="${dst_abs#"$ROOT"/}"
  [ "$src_rel" != "$src_abs" ] || die "file harus berada di dalam workspace $ROOT"

  local look="classic"
  if [ "$hand_drawn" -eq 1 ]; then look="handDrawn"; fi

  local cfg_host
  cfg_host="$(mktemp /tmp/mmd-cfg-XXXXXX.json)"
  trap 'rm -f "$cfg_host"' RETURN
  printf '{"theme":"%s","look":"%s","flowchart":{"curve":"basis"}}\n' "$theme" "$look" > "$cfg_host"
  chmod 644 "$cfg_host"

  local user=()
  if [ "$ENGINE" = "docker" ]; then
    user=(--user "$(id -u):$(id -g)" -e HOME=/tmp)
  else
    user=(--userns=keep-id:uid=1001,gid=1001)
  fi

  info "mmd : $src_rel -> $dst_rel (theme=$theme, look=$look, scale=$scale)"
  "$ENGINE" run --rm \
    --security-opt label=disable \
    ${user[@]+"${user[@]}"} \
    -v "$ROOT":/data \
    -v "$cfg_host":/tmp/mmd-cfg.json:ro \
    "$MMD_IMAGE" \
    -i "/data/$src_rel" \
    -o "/data/$dst_rel" \
    -c /tmp/mmd-cfg.json \
    -b white \
    -s "$scale"
  ok "  -> $dst_rel"
}

cmd="${1:-help}"
shift || true

case "$cmd" in
  setup|pull)
    info "1/2 membangun image D2 lokal ($D2_IMAGE) dari containers/d2.Containerfile ..."
    "$ENGINE" build -t "$D2_IMAGE" -f "$ROOT/containers/d2.Containerfile" "$ROOT/containers"
    ok "image D2 siap -> $D2_IMAGE"

    info "2/2 menarik image Mermaid CLI ($MMD_IMAGE) ..."
    "$ENGINE" pull "$MMD_IMAGE"
    ok "image Mermaid CLI siap -> $MMD_IMAGE"
    ;;

  d2)
    [ $# -ge 1 ] || die "pakai: ./diagram.sh d2 <file.d2> [output.png] [--sketch] [--theme N] [--layout dagre|elk]"
    src="$1"; shift
    dst=""
    sketch=0; theme=0; layout="dagre"; width_px=2200
    if [ $# -gt 0 ] && [[ "$1" != -* ]]; then dst="$1"; shift; fi
    while [ $# -gt 0 ]; do
      case "$1" in
        --sketch) sketch=1; shift ;;
        --theme)  theme="$2"; shift 2 ;;
        --layout) layout="$2"; shift 2 ;;
        --width)  width_px="$2"; shift 2 ;;
        *) die "opsi d2 tidak dikenal: $1" ;;
      esac
    done
    if [ -z "$dst" ]; then
      local_dir="$(dirname "$src")"
      parent_dir="$(dirname "$local_dir")"
      base="$(basename "$src" .d2)"
      if [ "$(basename "$local_dir")" = "diagrams" ]; then
        dst="$parent_dir/images/${base}.png"
      else
        dst="${src%.d2}.png"
      fi
    fi
    render_d2_file "$src" "$dst" "$sketch" "$theme" "$layout" "$width_px"
    ;;

  mmd|mermaid)
    [ $# -ge 1 ] || die "pakai: ./diagram.sh mmd <file.mmd> [output.png] [--hand-drawn] [--theme neutral|default|base]"
    src="$1"; shift
    dst=""
    hand=0; theme="neutral"; scale=3
    if [ $# -gt 0 ] && [[ "$1" != -* ]]; then dst="$1"; shift; fi
    while [ $# -gt 0 ]; do
      case "$1" in
        --hand-drawn|--sketch) hand=1; shift ;;
        --theme) theme="$2"; shift 2 ;;
        --scale) scale="$2"; shift 2 ;;
        *) die "opsi mmd tidak dikenal: $1" ;;
      esac
    done
    if [ -z "$dst" ]; then
      local_dir="$(dirname "$src")"
      parent_dir="$(dirname "$local_dir")"
      base="$(basename "$src" .mmd)"
      if [ "$(basename "$local_dir")" = "diagrams" ]; then
        dst="$parent_dir/images/${base}.png"
      else
        dst="${src%.mmd}.png"
      fi
    fi
    render_mmd_file "$src" "$dst" "$hand" "$theme" "$scale"
    ;;

  render)
    proj="${1:-panduan}"
    shift || true
    sketch=0; d2_theme=0; d2_layout="dagre"; mmd_theme="neutral"; ext="png"
    while [ $# -gt 0 ]; do
      case "$1" in
        --sketch|--hand-drawn) sketch=1; shift ;;
        --theme)  d2_theme="$2"; shift 2 ;;
        --layout) d2_layout="$2"; shift 2 ;;
        --mmd-theme) mmd_theme="$2"; shift 2 ;;
        --pdf) ext="pdf"; shift ;;
        *) die "opsi render tidak dikenal: $1" ;;
      esac
    done

    proj_dir="$(resolve_project_dir "$proj")"
    diag_dir="$proj_dir/diagrams"
    img_dir="$proj_dir/images"
    [ -d "$diag_dir" ] || die "folder '$diag_dir' tidak ditemukan"
    mkdir -p "$img_dir"

    count=0
    shopt -s nullglob
    for f in "$diag_dir"/*.d2; do
      base="$(basename "$f" .d2)"
      render_d2_file "$f" "$img_dir/${base}.${ext}" "$sketch" "$d2_theme" "$d2_layout"
      count=$((count + 1))
    done
    for f in "$diag_dir"/*.mmd; do
      base="$(basename "$f" .mmd)"
      render_mmd_file "$f" "$img_dir/${base}.${ext}" "$sketch" "$mmd_theme"
      count=$((count + 1))
    done
    shopt -u nullglob

    [ "$count" -gt 0 ] || die "tidak ada file .d2 atau .mmd di $diag_dir"
    ok "selesai: $count diagram dirender ke $(realpath --relative-to="$ROOT" "$img_dir")/"
    ;;

  doctor)
    printf '%sDiagram Images (%s)%s\n' "$C_B" "$ENGINE" "$C_0"
    if image_exists "$D2_IMAGE"; then
      "$ENGINE" image inspect "$D2_IMAGE" --format '  [OK] D2      : {{.RepoTags}}  ({{.Size}} bytes)'
    else
      printf '  [--] D2      : belum ada — jalankan: ./diagram.sh setup\n'
    fi
    if image_exists "$MMD_IMAGE"; then
      "$ENGINE" image inspect "$MMD_IMAGE" --format '  [OK] Mermaid : {{.RepoTags}}  ({{.Size}} bytes)'
    else
      printf '  [--] Mermaid : belum ada — jalankan: ./diagram.sh setup\n'
    fi
    ;;

  help|--help|-h)
    sed -n '3,12p' "${BASH_SOURCE[0]}" | sed 's/^#  \{0,1\}//'
    ;;

  *)
    die "perintah tidak dikenal: $cmd (coba: ./diagram.sh help)"
    ;;
esac
