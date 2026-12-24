# Panduan AI Agent — LaTeX Workspace (Container)

Workspace ini adalah *engine* penulisan dokumen LaTeX berbasis container (**Podman atau Docker**) (tanpa instalasi TeX Live, D2, atau Mermaid di OS host).

## Struktur Repositori
- `latex.sh` — skrip utama untuk `build`, `watch`, `clean`, `open`, `outputs`, `release`, `new`, `shell`, `list`, `pull`, dan `doctor` via `docker.io/texlive/texlive:latest`.
- `diagram.sh` + `containers/d2.Containerfile` — generator diagram deklaratif berbasis **D2** (`.d2`, `localhost/latex-d2:latest`) dan **Mermaid CLI** (`.mmd`, `docker.io/minlag/mermaid-cli:latest`).
- `Makefile` — jalan pintas perintah harian (`make`, `make diagrams`, `make release`, `make doctor`, dst.).
- `panduan/` — proyek contoh sekaligus buku panduan resmi workspace ini (ikut di repositori utama).
- `projects/` — folder khusus proyek dokumen pribadi (di-`.gitignore` oleh repo utama; masing-masing sub-folder dapat memiliki repo Git sendiri dan dibuka bersama lewat file `.code-workspace`).
- `output/` — direktori pintasan (*symlink*) ke folder `<proyek>/output/` masing-masing proyek (di-`.gitignore`).

## Resolusi Path Proyek & Output
1. `latex.sh` dan `diagram.sh` otomatis mencari proyek di `./<nama>` lebih dulu (misal `panduan`), lalu otomatis memeriksa `./projects/<nama>`. Pengguna dan agen cukup menyebut nama pendek proyek (contoh: `./latex.sh build laporan`).
2. Setiap build menghasilkan PDF di `<proyek>/output/` dengan penamaan tanggal + versi + short SHA commit Git jika folder proyek adalah repo Git (`<proyek>-<DD>-<Bulan>-<YYYY>-v<N>-<sha>[-dirty].pdf`), memperbarui `latest.pdf`, dan menautkan symlink di `output/<proyek>`.
3. Folder `build/` dan `output/` selalu di-`.gitignore`. Arsip PDF milestone diunggah sebagai *asset* **GitHub Releases** melalui `./latex.sh release <proyek> <tag> -m "<catatan>" [--push]`.

## Aturan Wajib Saat Bekerja di Workspace Ini
1. **Container-only**: jangan memasang TeX Live, D2, atau Mermaid langsung ke sistem host. Selalu gunakan `./latex.sh`, `./diagram.sh`, atau target `Makefile`.
2. **Alur diagram**: untuk diagram arsitektur/alur baru, prioritaskan sumber teks di `<proyek>/diagrams/*.d2` (untuk arsitektur/sistem bersarang) atau `*.mmd` (untuk *flowchart*/*sequence*), lalu render lewat `./diagram.sh render <proyek>` sebelum di-include dengan `\includegraphics`.
3. **Verifikasi build**: setiap perubahan `.tex` wajib dikompilasi ulang dengan `./latex.sh build <proyek>` (atau `make PROJECT=<proyek>`) dan diperiksa log build-nya (`<proyek>/build/main.log`) agar bebas error serta `Overfull \hbox`.
4. **Rilis aman**: jangan menjalankan `--push` pada `./latex.sh release` kecuali diminta eksplisit oleh pengguna. Pastikan working tree bersih sebelum membuat tag rilis.
5. **Menjaga integritas isi**: saat menyunting gaya bahasa dokumen, jangan pernah mengubah angka, rumus, hasil eksperimen, atau kunci sitasi.
