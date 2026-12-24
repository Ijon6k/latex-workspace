# LaTeX Workspace

Workspace LaTeX berbasis container untuk menulis dan mengompilasi dokumen. TeX Live, D2, dan Mermaid berjalan di dalam container (Podman atau Docker), jadi tidak ada yang dipasang ke sistem host. Setelah image diunduh, compile berjalan lokal dan offline.

```text
latex-workspace/
├── latex.sh                      skrip utama (build, watch, release, new, doctor)
├── diagram.sh                    render diagram D2 (.d2) dan Mermaid (.mmd)
├── containers/d2.Containerfile   image D2 + rsvg-convert
├── Makefile                      pintasan perintah harian
├── AGENTS.md                     aturan untuk AI coding agent
├── latex.code-workspace.example  contoh multi-root workspace
├── panduan/                      buku panduan LaTeX (sekaligus proyek contoh)
├── output/                       symlink ke <proyek>/output/ (gitignored)
└── projects/                     proyek pribadi, tiap folder bisa punya Git sendiri (gitignored)
```

## Prasyarat

Yang dibutuhkan hanya Podman atau Docker, `make`, dan `git`. `gh` opsional untuk GitHub Releases. Skrip memakai Podman kalau ada, kalau tidak memakai Docker; bisa dipaksa lewat `CONTAINER_ENGINE=podman` atau `CONTAINER_ENGINE=docker`.

```bash
# Arch / CachyOS / Manjaro
sudo pacman -S podman make git github-cli      # atau docker

# Fedora / RHEL
sudo dnf install podman make git gh            # atau docker

# Debian / Ubuntu
sudo apt install podman make git gh            # atau docker.io
```

## Mulai

```bash
git clone https://github.com/Ijon6k/latex-workspace.git
cd latex-workspace

./latex.sh pull                   # unduh image TeX Live (~6 GB)
./diagram.sh setup                # opsional: build image D2 + tarik Mermaid CLI
make doctor                       # cek container engine, image, git, gh

./latex.sh build panduan          # compile proyek contoh
./latex.sh open panduan           # buka output/panduan/latest.pdf
```

## Proyek

`projects/` di-ignore oleh repo induk. Setiap dokumen di dalamnya bisa punya repo Git sendiri, dan `latex.sh` membaca nama proyek dari `./<nama>` maupun `./projects/<nama>`.

```bash
./latex.sh new laporan --git      # buat projects/laporan/ + .gitignore + git init
./latex.sh build laporan          # compile -> projects/laporan/output/laporan-<tgl>-v1.pdf
./latex.sh open laporan           # buka latest.pdf
```

Kalau memakai VS Code atau editor multi-root lain, salin `latex.code-workspace.example` menjadi `latex.code-workspace` lalu buka lewat *File > Open Workspace from File*. File itu sudah di-gitignore.

## Penamaan PDF dan Rilis

PDF tidak di-commit ke Git. Nama file memuat tanggal, versi, dan short SHA commit proyek (plus `-dirty` kalau working tree belum bersih):

| Kondisi repo proyek | Contoh nama file |
|---|---|
| Repo bersih | `laporan-06-Desember-2026-v1-a3f9c2e.pdf` |
| Ada perubahan belum di-commit | `laporan-06-Desember-2026-v2-a3f9c2e-dirty.pdf` |
| Belum memakai Git | `laporan-06-Desember-2026-v1.pdf` |

```bash
# catatan rilis otomatis (metadata proyek, SHA, jumlah halaman, git log)
./latex.sh release laporan v1.0 --push

# pesan inline
./latex.sh release laporan v1.0 -m "Versi final" --push

# catatan Markdown dari file, bisa digabung -m
./latex.sh release laporan v1.0 -m "Versi final" -F notes.md --push
```

Tanpa `--push`, PDF rilis dan git tag hanya dibuat lokal. `release` menolak jalan jika masih ada perubahan belum di-commit (kecuali `--allow-dirty`). Kalau proyek belum memakai Git, PDF rilis lokal tetap dibuat. Kalau `gh` belum terpasang atau belum login, tag tetap terkirim dan skrip mencetak langkah unggah manual.

## Diagram (D2 dan Mermaid)

Diagram ditulis sebagai teks, lalu dirender oleh container sekali jalan (`podman run --rm` / `docker run --rm`).

| Alat | Image container | Dipakai untuk |
|---|---|---|
| LaTeX | `docker.io/texlive/texlive:latest` | `.tex` + `.bib` (`latexmk` + `biber`) |
| D2 | `localhost/latex-d2:latest` | diagram arsitektur, container bersarang, grid, `--sketch` |
| Mermaid CLI | `docker.io/minlag/mermaid-cli:latest` | flowchart, sequence, ER diagram, `handDrawn` |

1. Simpan sumber di `<proyek>/diagrams/*.d2` atau `*.mmd`.
2. Render ke `<proyek>/images/*.png` (300 DPI, latar putih):
   ```bash
   ./diagram.sh render laporan
   ./diagram.sh render laporan --sketch
   ```
3. Sisipkan dengan `\includegraphics[width=0.95\textwidth]{nama_diagram.png}`.

Render satu file:

```bash
./diagram.sh d2 projects/laporan/diagrams/arsitektur.d2 --layout elk
./diagram.sh mmd projects/laporan/diagrams/alur.mmd --hand-drawn
```

## Referensi Perintah

### `latex.sh`

| Perintah | Fungsi |
|---|---|
| `./latex.sh build <p>` | Compile proyek ke `<p>/output/` + symlink `output/<p>/latest.pdf` |
| `./latex.sh build <p> --name x [-f]` | Build dengan nama file kustom (`-f` untuk menimpa) |
| `./latex.sh release <p> <tag> -m "..." [--push]` | Build PDF rilis, buat tag Git, opsional push + GitHub Release |
| `./latex.sh watch <p>` | Compile ulang setiap file disimpan |
| `./latex.sh open <p>` | Buka `latest.pdf` proyek |
| `./latex.sh clean <p>` | Hapus folder sementara `build/` |
| `./latex.sh outputs [p]` | Daftar PDF hasil build |
| `./latex.sh new <nama> [--git]` | Buat proyek baru di `projects/<nama>/` |
| `./latex.sh shell <p>` | Masuk ke container pada `/work` |
| `./latex.sh list` | Tampilkan semua proyek dan status SHA Git |
| `./latex.sh pull` | Tarik / perbarui image TeX Live |
| `./latex.sh doctor` | Cek container engine, image, Git, `gh`, dan ruang disk |

### `diagram.sh`

| Perintah | Fungsi |
|---|---|
| `./diagram.sh setup` | Build image D2 dan tarik Mermaid CLI |
| `./diagram.sh render <p> [--sketch] [--pdf]` | Render semua `*.d2` dan `*.mmd` ke `<p>/images/` |
| `./diagram.sh d2 <file.d2> [--sketch] [--theme N] [--layout dagre\|elk]` | Render satu file D2 |
| `./diagram.sh mmd <file.mmd> [--hand-drawn] [--theme neutral\|default]` | Render satu file Mermaid |
| `./diagram.sh doctor` | Cek image D2 dan Mermaid CLI |

### `Makefile`

| Perintah | Sama dengan |
|---|---|
| `make` | `./latex.sh build panduan` |
| `make PROJECT=laporan` | `./latex.sh build laporan` |
| `make PROJECT=laporan OUT=final OVERWRITE=1` | Build nama kustom dan timpa |
| `make release PROJECT=laporan TAG=v1.0 MSG="Versi final"` | Rilis lokal + tag Git |
| `make release PROJECT=laporan TAG=v1.0 MSG="Final" PUSH=1` | Rilis + push tag + GitHub Release |
| `make new PROJECT=laporan GIT=1` | `./latex.sh new laporan --git` |
| `make diagrams-setup` | `./diagram.sh setup` |
| `make diagrams PROJECT=laporan [SKETCH=1]` | `./diagram.sh render laporan [--sketch]` |
| `make build-all` | Build semua proyek |
| `make outputs` | `./latex.sh outputs` |
| `make doctor` | Cek TeX Live, D2, Mermaid, Git, `gh` |

## Catatan Container

- Engine dipilih otomatis: Podman kalau ada, lalu Docker. Override dengan `CONTAINER_ENGINE=docker` atau `CONTAINER_ENGINE=podman`.
- `--security-opt label=disable` supaya bind mount jalan di distro dengan SELinux aktif tanpa mengganggu Arch/Ubuntu.
- Di Podman rootless, file hasil build otomatis milik user host; Mermaid CLI dipetakan lewat `--userns=keep-id:uid=1001,gid=1001`.
- Di Docker, container dijalankan dengan `--user $(id -u):$(id -g)` dan `HOME=/tmp` supaya file hasil build dan PNG tetap milik user host.

## Masalah Umum

| Gejala | Solusi |
|---|---|
| Image belum ada | `./latex.sh pull` atau `./diagram.sh setup` |
| `permission denied` di `build/` | Jalankan lewat `./latex.sh`, jangan `podman`/`docker run` manual |
| Sitasi `[?]` atau nomor halaman salah | `./latex.sh clean <p> && ./latex.sh build <p>` |
| Error kompilasi | Baca `<proyek>/build/main.log` (`-halt-on-error` menghentikan compile di error pertama) |
| `release` menolak karena dirty | Commit dulu di folder proyek, atau pakai `--allow-dirty` |
| `gh` belum login saat `--push` | Tag sudah terkirim; jalankan `gh auth login` lalu ulangi, atau unggah PDF manual di tab Releases |

## Buku Panduan

`panduan/` berisi sumber buku panduan LaTeX sekaligus contoh proyek lengkap: alur compile, perintah harian, cara kerja container, diagram D2/Mermaid, versi dan rilis PDF, plus cheatsheet dua halaman.

```bash
./latex.sh build panduan
./latex.sh open panduan
```
