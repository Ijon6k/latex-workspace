#!/usr/bin/env bash
# =====================================================================
#  latex.sh — menjalankan LaTeX di dalam container (Podman / Docker)
#
#  Contoh:
#    ./latex.sh build panduan                      # -> panduan/output/panduan-06-Desember-2026-v1-<sha>.pdf
#    ./latex.sh build laporan --name final         # cari di ./laporan lalu ./projects/laporan
#    ./latex.sh build laporan -o revisi --overwrite
#    ./latex.sh release laporan v1.0               # PDF rilis + git tag + template catatan otomatis
#    ./latex.sh release laporan v1.0 -m "Versi 1"  # pesan inline (seperti git commit -m)
#    ./latex.sh release laporan v1.0 -F notes.md --push # catatan Markdown dari file + GitHub Release
#    ./latex.sh watch laporan                      # compile otomatis tiap file disimpan
#    ./latex.sh clean laporan                      # hapus folder build/ sementara
#    ./latex.sh open laporan                       # buka latest.pdf proyek
#    ./latex.sh outputs [proyek]                   # daftar PDF di folder output/
#    ./latex.sh new laporan [--git]                # bikin proyek baru di projects/laporan/
#    ./latex.sh shell laporan                      # masuk ke container (bash)
#    ./latex.sh list                               # daftar proyek (root + projects/)
#    ./latex.sh pull                               # unduh image TeX Live
#    ./latex.sh doctor                             # cek container engine, image, git, dan gh CLI
# =====================================================================
set -euo pipefail

IMAGE="${LATEX_IMAGE:-docker.io/texlive/texlive:latest}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECTS_ROOT="$ROOT/projects"
OUT_ROOT="$ROOT/output"

if [ -t 1 ]; then
  C_DIM=$'\033[2m'; C_B=$'\033[1m'; C_R=$'\033[31m'; C_G=$'\033[32m'; C_Y=$'\033[33m'; C_0=$'\033[0m'
else
  C_DIM=''; C_B=''; C_R=''; C_G=''; C_Y=''; C_0=''
fi

die()  { printf '%serror:%s %s\n' "$C_R" "$C_0" "$*" >&2; exit 1; }
warn() { printf '%speringatan:%s %s\n' "$C_Y" "$C_0" "$*" >&2; }
info() { printf '%s%s%s\n' "$C_DIM" "$*" "$C_0"; }
ok()   { printf '%s%s%s\n' "$C_G" "$*" "$C_0"; }

install_hint() {
  local pkg_arch="$1" pkg_dnf="$2" pkg_apt="$3"
  printf '  Arch   : sudo pacman -S %s\n' "$pkg_arch" >&2
  printf '  Fedora : sudo dnf install %s\n' "$pkg_dnf" >&2
  printf '  Ubuntu : sudo apt install %s\n' "$pkg_apt" >&2
}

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
    install_hint "podman" "podman" "podman"
    printf '  atau docker: pacman -S docker | dnf install docker | apt install docker.io\n' >&2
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

bulan_id() {
  case "$1" in
    01) printf 'Januari' ;;
    02) printf 'Februari' ;;
    03) printf 'Maret' ;;
    04) printf 'April' ;;
    05) printf 'Mei' ;;
    06) printf 'Juni' ;;
    07) printf 'Juli' ;;
    08) printf 'Agustus' ;;
    09) printf 'September' ;;
    10) printf 'Oktober' ;;
    11) printf 'November' ;;
    12) printf 'Desember' ;;
    *)  printf '%s' "$1" ;;
  esac
}

# Resolusi lokasi proyek: cek ./<p> dulu (misal panduan), lalu ./projects/<p>
project_dir() {
  local p="${1:-panduan}"
  p="${p%/}"
  if [ -d "$ROOT/$p" ] && [ -f "$ROOT/$p/main.tex" ]; then
    printf '%s' "$ROOT/$p"
  elif [ -d "$PROJECTS_ROOT/$p" ] && [ -f "$PROJECTS_ROOT/$p/main.tex" ]; then
    printf '%s' "$PROJECTS_ROOT/$p"
  elif [ -d "$ROOT/$p" ] || [ -d "$PROJECTS_ROOT/$p" ]; then
    die "'main.tex' tidak ditemukan di dalam proyek '$p'"
  else
    die "proyek '$p' tidak ditemukan di $ROOT maupun $PROJECTS_ROOT"
  fi
}

project_slug() {
  basename "${1%/}"
}

# Cek apakah direktori proyek dikelola Git (tanpa salah mewarisi repo induk
# ketika proyek berada di dalam projects/ yang di-gitignore).
project_is_git() {
  local dir="$1"
  command -v git >/dev/null 2>&1 || return 1
  git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 1
  local top dir_real
  top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || return 1
  dir_real="$(realpath "$dir")"
  case "$dir_real" in
    "$PROJECTS_ROOT"/*)
      # Di dalam projects/, hanya dianggap repo Git jika punya .git sendiri
      [ "$top" = "$dir_real" ] || [[ "$top" == "$PROJECTS_ROOT"/* ]]
      ;;
    *)
      return 0
      ;;
  esac
}

project_git_has_head() {
  local dir="$1"
  project_is_git "$dir" && git -C "$dir" rev-parse --verify HEAD >/dev/null 2>&1
}

project_git_sha() {
  local dir="$1"
  project_git_has_head "$dir" || return 1
  git -C "$dir" rev-parse --short HEAD 2>/dev/null
}

project_git_dirty() {
  local dir="$1"
  project_is_git "$dir" || return 1
  # Cek status terbatas pada folder proyek (penting untuk panduan/ di repo induk)
  [ -n "$(git -C "$dir" status --porcelain -- . 2>/dev/null)" ]
}

git_suffix() {
  local dir="$1"
  local sha
  if sha="$(project_git_sha "$dir")"; then
    if project_git_dirty "$dir"; then
      printf -- '-%s-dirty' "$sha"
    else
      printf -- '-%s' "$sha"
    fi
  fi
}

# Tautkan output/<slug> -> ../<rel-path-ke-dir>/output agar mudah diakses dari root
link_root_output() {
  local slug="$1"
  local out_dir="$2"
  mkdir -p "$OUT_ROOT"
  local rel_target
  rel_target="$(realpath --relative-to="$OUT_ROOT" "$out_dir")"
  if [ -d "$OUT_ROOT/$slug" ] && [ ! -L "$OUT_ROOT/$slug" ]; then
    # Jangan timpa direktori nyata secara paksa
    return 0
  fi
  ln -sfn "$rel_target" "$OUT_ROOT/$slug"
}

publish_output() {
  local slug="$1"
  local dir="$2"
  local src_pdf="$3"
  local custom_name="${4:-}"
  local overwrite="${5:-0}"

  local out_dir="$dir/output"
  mkdir -p "$out_dir"

  local target_file=""
  if [ -n "$custom_name" ]; then
    local base="${custom_name%.pdf}"
    if [ "$overwrite" -eq 1 ] || [ ! -e "$out_dir/${base}.pdf" ]; then
      target_file="${base}.pdf"
    else
      local v=2
      while [ -e "$out_dir/${base}-v${v}.pdf" ]; do
        v=$((v + 1))
      done
      target_file="${base}-v${v}.pdf"
    fi
  else
    local dd bln thn base suffix
    dd="$(date +%d)"
    bln="$(bulan_id "$(date +%m)")"
    thn="$(date +%Y)"
    base="${slug}-${dd}-${bln}-${thn}"
    suffix="$(git_suffix "$dir")"
    if [ "$overwrite" -eq 1 ]; then
      target_file="${base}-v1${suffix}.pdf"
    else
      local v=1
      while compgen -G "$out_dir/${base}-v${v}*.pdf" >/dev/null 2>&1; do
        v=$((v + 1))
      done
      target_file="${base}-v${v}${suffix}.pdf"
    fi
  fi

  cp "$src_pdf" "$out_dir/$target_file"
  ln -sfn "$target_file" "$out_dir/latest.pdf"
  link_root_output "$slug" "$out_dir"

  local rel_out
  rel_out="$(realpath --relative-to="$ROOT" "$out_dir/$target_file")"
  ok   "output  -> $rel_out"
  info "symlink -> output/$slug/latest.pdf"
}

# Jalankan perintah di container. Folder proyek di-mount ke /work.
# Podman rootless memetakan root container ke user host, jadi file hasil
# build tetap milik user (bukan root). HOME dipindah ke /tmp agar TeX
# bisa menulis cache font.
run() {
  local dir="$1"; shift
  local tty=()
  if [ -t 0 ] && [ -t 1 ]; then tty=(-it); fi
  local user=()
  if [ "$ENGINE" = "docker" ]; then user=(--user "$(id -u):$(id -g)"); fi

  "$ENGINE" run --rm ${tty[@]+"${tty[@]}"} \
    --security-opt label=disable \
    ${user[@]+"${user[@]}"} \
    -e HOME=/tmp \
    -e TEXMFVAR=/tmp/texmf-var \
    -e TEXMFCONFIG=/tmp/texmf-config \
    -v "$dir":/work \
    -w /work \
    "$IMAGE" "$@"
}

LATEXMK_OPTS=(
  -pdf
  -interaction=nonstopmode
  -halt-on-error
  -file-line-error
  -synctex=1
  -outdir=build
)

cmd="${1:-help}"
shift || true

case "$cmd" in
  build)
    name="panduan"
    custom_name=""
    overwrite=0
    if [ $# -gt 0 ] && [[ "$1" != -* ]]; then
      name="$1"
      shift
    fi
    while [ $# -gt 0 ]; do
      case "$1" in
        --name|-o|--out)
          [ $# -ge 2 ] || die "opsi $1 memerlukan nilai nama file"
          custom_name="$2"
          shift 2
          ;;
        --overwrite|-f)
          overwrite=1
          shift
          ;;
        *)
          die "opsi tidak dikenal untuk build: $1"
          ;;
      esac
    done
    dir="$(project_dir "$name")"
    slug="$(project_slug "$dir")"
    info "compile '$slug' ..."
    run "$dir" latexmk "${LATEXMK_OPTS[@]}" main.tex
    publish_output "$slug" "$dir" "$dir/build/main.pdf" "$custom_name" "$overwrite"
    ;;

  release)
    [ $# -ge 2 ] || die "pakai: ./latex.sh release <proyek> <tag> [-m \"catatan\"] [-F notes.md] [--push] [--allow-dirty]"
    name="$1"; tag="$2"; shift 2
    msg=""
    notes_file=""
    do_push=0
    allow_dirty=0
    while [ $# -gt 0 ]; do
      case "$1" in
        -m|--message)
          [ $# -ge 2 ] || die "opsi $1 memerlukan teks catatan rilis"
          msg="$2"
          shift 2
          ;;
        -F|--notes-file)
          [ $# -ge 2 ] || die "opsi $1 memerlukan path berkas Markdown"
          notes_file="$2"
          shift 2
          ;;
        --push)
          do_push=1
          shift
          ;;
        --allow-dirty)
          allow_dirty=1
          shift
          ;;
        *)
          die "opsi tidak dikenal untuk release: $1"
          ;;
      esac
    done

    if [ -n "$notes_file" ] && [ ! -f "$notes_file" ]; then
      die "berkas catatan rilis tidak ditemukan: $notes_file"
    fi

    dir="$(project_dir "$name")"
    slug="$(project_slug "$dir")"
    tag_msg="${msg:-Rilis $slug $tag}"

    has_git=0
    sha=""
    dirty_suffix=""
    if project_is_git "$dir"; then
      has_git=1
      if ! project_git_has_head "$dir"; then
        die "repo Git di '$dir' belum punya commit pertama. Jalankan dulu: git -C \"$dir\" add . && git -C \"$dir\" commit -m \"init\""
      fi
      if project_git_dirty "$dir"; then
        if [ "$allow_dirty" -eq 0 ]; then
          printf '%serror:%s masih ada perubahan belum di-commit di %s.\n' "$C_R" "$C_0" "$dir" >&2
          printf '  Commit dulu:\n' >&2
          printf '    cd "%s" && git status\n' "$dir" >&2
          printf '    git add . && git commit -m "siap rilis %s"\n' "$tag" >&2
          printf '  Atau jalankan ulang dengan --allow-dirty jika tetap ingin rilis.\n' >&2
          exit 1
        else
          warn "working tree kotor (--allow-dirty aktif); nama PDF akan ditandai -dirty"
          dirty_suffix="-dirty"
        fi
      fi
      sha="$(project_git_sha "$dir")"
    else
      warn "proyek '$slug' belum memakai Git — membuat PDF rilis lokal tanpa tag/SHA"
      info "  (untuk mengaktifkan Git: cd \"$dir\" && git init -b main)"
    fi

    info "compile rilis '$slug' ($tag) ..."
    run "$dir" latexmk "${LATEXMK_OPTS[@]}" main.tex

    if [ -n "$sha" ]; then
      rel_base="${slug}-${tag}-${sha}${dirty_suffix}"
    else
      rel_base="${slug}-${tag}"
    fi
    publish_output "$slug" "$dir" "$dir/build/main.pdf" "$rel_base" 1
    release_pdf="$dir/output/${rel_base}.pdf"

    if [ "$has_git" -eq 0 ]; then
      ok "PDF rilis lokal siap -> $release_pdf"
      exit 0
    fi

    # Buat annotated tag lokal
    if git -C "$dir" rev-parse -q --verify "refs/tags/$tag" >/dev/null 2>&1; then
      tag_commit="$(git -C "$dir" rev-list -n 1 "$tag")"
      head_commit="$(git -C "$dir" rev-parse HEAD)"
      if [ "$tag_commit" = "$head_commit" ]; then
        info "tag '$tag' sudah ada pada commit HEAD saat ini"
      else
        die "tag '$tag' sudah dipakai commit lain ($tag_commit). Pilih nama tag baru atau hapus tag lama dengan: git -C \"$dir\" tag -d \"$tag\""
      fi
    else
      git -C "$dir" tag -a "$tag" -m "$tag_msg"
      ok "git tag dibuat -> $tag ($sha)"
    fi

    if [ "$do_push" -eq 0 ]; then
      info "mode lokal selesai. Untuk push tag & unggah PDF ke GitHub Releases, jalankan:"
      info "  ./latex.sh release $slug $tag -m \"$tag_msg\" --push"
      exit 0
    fi

    # Push ke remote origin via git (SSH/HTTPS sesuai konfigurasi repo)
    if ! git -C "$dir" remote get-url origin >/dev/null 2>&1; then
      warn "remote 'origin' belum disetel pada repo '$slug'."
      printf '  Setel remote dulu, misal:\n' >&2
      printf '    git -C "%s" remote add origin git@github.com:<username>/<repo>.git\n' "$dir" >&2
      printf '  Lalu jalankan ulang dengan --push.\n' >&2
      exit 0
    fi

    info "push commit dan tag '$tag' ke origin ..."
    git -C "$dir" push origin HEAD
    git -C "$dir" push origin "$tag"
    ok "git push origin $tag berhasil"

    # Unggah PDF asset ke GitHub Releases via gh CLI (fallback ramah jika belum setup)
    if ! command -v gh >/dev/null 2>&1; then
      warn "GitHub CLI (gh) belum terpasang. Tag '$tag' sudah berhasil di-push via git."
      printf '  Install gh sesuai distro untuk otomatis upload PDF ke GitHub Releases:\n' >&2
      install_hint "github-cli" "gh" "gh"
      printf '  Lalu login: gh auth login\n' >&2
      printf '  Atau unggah manual file PDF berikut di tab Releases GitHub:\n' >&2
      printf '    %s\n' "$release_pdf" >&2
      exit 0
    fi

    if ! gh auth status >/dev/null 2>&1; then
      warn "gh belum login. Tag '$tag' sudah berhasil di-push via git."
      printf '  Login dulu dengan: gh auth login\n' >&2
      printf '  Lalu jalankan ulang: ./latex.sh release %s %s -m "%s" --push\n' "$slug" "$tag" "$tag_msg" >&2
      printf '  Atau unggah manual: %s\n' "$release_pdf" >&2
      exit 0
    fi

    # Siapkan catatan rilis (3 mode: -F file Markdown | -m inline | template otomatis)
    tmp_notes=""
    gh_notes_args=()
    if [ -n "$notes_file" ]; then
      notes_abs="$(realpath "$notes_file")"
      gh_notes_args=(--notes-file "$notes_abs")
    elif [ -n "$msg" ]; then
      gh_notes_args=(--notes "$msg")
    else
      tmp_notes="$(mktemp /tmp/latex-release-notes-XXXXXX.md)"
      trap 'rm -f "$tmp_notes"' EXIT
      rel_date="$(date '+%d') $(bulan_id "$(date +%m)") $(date '+%Y %H:%M %Z')"
      pages_info="-"
      if command -v pdfinfo >/dev/null 2>&1; then
        pages_info="$(pdfinfo "$release_pdf" 2>/dev/null | awk '/^Pages:/ {print $2 " halaman"}')"
        [ -n "$pages_info" ] || pages_info="-"
      fi
      prev_tag="$(git -C "$dir" describe --tags --abbrev=0 "${tag}^" 2>/dev/null || true)"
      if [ -n "$prev_tag" ]; then
        changelog="$(git -C "$dir" log "${prev_tag}..HEAD" --pretty=format:'- `%h` %s (%ad)' --date=short)"
      else
        changelog="$(git -C "$dir" log -n 5 --pretty=format:'- `%h` %s (%ad)' --date=short)"
      fi
      cat > "$tmp_notes" <<EOF
## Rilis \`$slug\` (\`$tag\`)

| Metadata | Nilai |
|---|---|
| **Proyek** | \`$slug\` |
| **Tag** | \`$tag\` |
| **Commit** | \`$sha${dirty_suffix}\` |
| **Tanggal Build** | $rel_date |
| **Berkas PDF** | \`$(basename "$release_pdf")\` ($pages_info) |

### Ringkasan Perubahan
$changelog
EOF
      gh_notes_args=(--notes-file "$tmp_notes")
    fi

    info "mengunggah PDF ke GitHub Release ($tag) ..."
    if ( cd "$dir" && gh release view "$tag" >/dev/null 2>&1 ); then
      ( cd "$dir" && gh release upload "$tag" "$release_pdf" --clobber )
      ( cd "$dir" && gh release edit "$tag" --title "$slug $tag" "${gh_notes_args[@]}" )
      ok "asset PDF & catatan diperbarui pada GitHub Release '$tag'"
    else
      ( cd "$dir" && gh release create "$tag" "$release_pdf" --title "$slug $tag" "${gh_notes_args[@]}" )
      ok "GitHub Release '$tag' berhasil dibuat beserta PDF"
    fi
    ;;

  watch)
    name="${1:-panduan}"
    dir="$(project_dir "$name")"
    slug="$(project_slug "$dir")"
    info "watch '$slug' — simpan file untuk compile ulang, Ctrl+C untuk stop"
    run "$dir" latexmk "${LATEXMK_OPTS[@]}" -pvc -view=none main.tex
    ;;

  clean)
    name="${1:-panduan}"
    dir="$(project_dir "$name")"
    slug="$(project_slug "$dir")"
    rm -rf "$dir/build"
    ok "build sementara '$slug' dihapus (arsip di output/$slug/ tetap aman)"
    ;;

  open)
    name="${1:-panduan}"
    dir="$(project_dir "$name")"
    slug="$(project_slug "$dir")"
    target="$dir/output/latest.pdf"
    [ -f "$target" ] || target="$dir/build/main.pdf"
    [ -f "$target" ] || die "PDF belum ada. jalankan: ./latex.sh build $slug"
    xdg-open "$target" >/dev/null 2>&1 &
    ok "membuka $target"
    ;;

  outputs)
    proj="${1:-}"
    if [ -n "$proj" ]; then
      dir="$(project_dir "$proj")"
      slug="$(project_slug "$dir")"
      [ -d "$dir/output" ] || die "belum ada output untuk proyek '$slug'"
      info "$(realpath --relative-to="$ROOT" "$dir/output"):"
      ls -lh "$dir/output"
    else
      found=0
      for base_dir in "$ROOT" "$PROJECTS_ROOT"; do
        [ -d "$base_dir" ] || continue
        for d in "$base_dir"/*/; do
          [ -d "${d}output" ] || continue
          found=1
          p="$(basename "$d")"
          rel="$(realpath --relative-to="$ROOT" "${d}output")"
          printf '%s%s/%s\n' "$C_B" "$rel" "$C_0"
          ls -1 "${d}output" | sed 's/^/  /'
        done
      done
      [ "$found" -eq 1 ] || info "belum ada folder output di proyek mana pun"
    fi
    ;;

  shell)
    name="${1:-panduan}"
    dir="$(project_dir "$name")"
    info "masuk container di /work (ketik 'exit' untuk keluar)"
    run "$dir" bash
    ;;

  new)
    name=""
    init_git=0
    while [ $# -gt 0 ]; do
      case "$1" in
        --git) init_git=1; shift ;;
        -*) die "opsi tidak dikenal untuk new: $1" ;;
        *)
          [ -z "$name" ] || die "terlalu banyak argumen untuk new: $1"
          name="$1"; shift
          ;;
      esac
    done
    [ -n "$name" ] || die "nama proyek kosong. contoh: ./latex.sh new laporan --git"
    target_dir="$PROJECTS_ROOT/$name"
    [ -e "$target_dir" ] && die "proyek '$name' sudah ada di $target_dir"

    mkdir -p "$target_dir/diagrams" "$target_dir/images"
    cat > "$target_dir/main.tex" <<'EOF'
\documentclass[12pt,a4paper]{article}
\usepackage[utf8]{inputenc}
\usepackage[T1]{fontenc}
\usepackage[indonesian]{babel}
\usepackage[margin=3cm]{geometry}
\usepackage{graphicx}
\graphicspath{{images/}}

\title{Judul Dokumen}
\author{Nama Penulis}
\date{\today}

\begin{document}
\maketitle

\section{Pendahuluan}
Tulis isi dokumen di sini.

\end{document}
EOF

    cat > "$target_dir/.gitignore" <<'EOF'
build/
output/
*.pdf
*.aux
*.bbl
*.bcf
*.blg
*.fdb_latexmk
*.fls
*.log
*.out
*.run.xml
*.synctex.gz
*.toc
*.lof
*.lot
.DS_Store
EOF

    if [ "$init_git" -eq 1 ]; then
      if command -v git >/dev/null 2>&1; then
        git -C "$target_dir" init -b main >/dev/null
        ok "git repo diinisialisasi di projects/$name/"
      else
        warn "git tidak ditemukan; lewati git init"
      fi
    fi

    ok "proyek baru dibuat: projects/$name/"
    info "1) edit projects/$name/main.tex"
    info "2) ./latex.sh build $name"
    info "3) (opsional) tambahkan \"projects/$name\" ke latex.code-workspace"
    ;;

  list)
    info "Proyek di workspace:"
    found=0
    for d in "$ROOT"/*/; do
      [ -f "${d}main.tex" ] || continue
      found=1
      p="$(basename "$d")"
      printf '  - %-18s (root)\n' "$p"
    done
    if [ -d "$PROJECTS_ROOT" ]; then
      for d in "$PROJECTS_ROOT"/*/; do
        [ -f "${d}main.tex" ] || continue
        found=1
        p="$(basename "$d")"
        tag_info="projects/$p"
        if sha="$(project_git_sha "$d" 2>/dev/null)"; then
          if project_git_dirty "$d"; then
            tag_info="$tag_info, git: $sha-dirty"
          else
            tag_info="$tag_info, git: $sha"
          fi
        fi
        printf '  - %-18s (%s)\n' "$p" "$tag_info"
      done
    fi
    [ "$found" -eq 1 ] || info "  (belum ada)"
    ;;

  pull)
    info "menarik image $IMAGE ..."
    "$ENGINE" pull "$IMAGE"
    ;;

  doctor)
    printf '%sContainer engine: %s%s\n' "$C_B" "$ENGINE" "$C_0"
    "$ENGINE" --version

    printf '\n%sImage LaTeX%s\n' "$C_B" "$C_0"
    if image_exists "$IMAGE"; then
      "$ENGINE" image inspect "$IMAGE" --format '  [OK] {{.RepoTags}}  ({{.Size}} bytes)'
    else
      printf '  [--] belum ada — jalankan: ./latex.sh pull\n'
    fi

    printf '\n%sGit & GitHub CLI (opsional untuk versioning/release)%s\n' "$C_B" "$C_0"
    if command -v git >/dev/null 2>&1; then
      printf '  [OK] %s\n' "$(git --version)"
    else
      printf '  [--] git belum terpasang (pacman -S git | dnf install git | apt install git)\n'
    fi
    if command -v gh >/dev/null 2>&1; then
      if gh auth status >/dev/null 2>&1; then
        printf '  [OK] %s (sudah login)\n' "$(gh --version | head -n 1)"
      else
        printf '  [!!] %s (belum login — jalankan: gh auth login)\n' "$(gh --version | head -n 1)"
      fi
    else
      printf '  [--] gh belum terpasang (pacman -S github-cli | dnf install gh | apt install gh)\n'
    fi

    printf '\n%sDisk%s\n' "$C_B" "$C_0"
    df -h "$ROOT" | tail -1
    ;;

  help|--help|-h)
    sed -n '3,21p' "${BASH_SOURCE[0]}" | sed 's/^#  \{0,1\}//'
    ;;

  *)
    die "perintah tidak dikenal: $cmd (coba: ./latex.sh help)"
    ;;
esac
